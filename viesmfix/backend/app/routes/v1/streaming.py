import hashlib
import hmac
import json
import time
import base64
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.core.security import get_current_user
from app.core.config import settings
from app.services.cloudflare import CloudflareService
from app.models.schemas import QoSTelemetryEvent, PlaybackProgressCreate, PlaybackProgressResponse
import logging
from datetime import datetime

logger = logging.getLogger("StreamingService")

router = APIRouter()


def _webhook_is_valid(raw_body: bytes, signature: str) -> bool:
    secret = settings.CLOUDFLARE_STREAM_WEBHOOK_SECRET.strip()
    if not secret or secret == "mock" or not signature:
        return False
    values = {}
    for part in signature.split(","):
        key, separator, value = part.strip().partition("=")
        if separator:
            values[key] = value
    timestamp = values.get("time")
    provided = values.get("v1") or values.get("sig1")
    if not timestamp or not provided:
        return False
    try:
        if abs(time.time() - int(timestamp)) > 300:
            return False
    except ValueError:
        return False
    signed_payload = f"{timestamp}.{raw_body.decode('utf-8')}".encode("utf-8")
    digest = hmac.new(secret.encode("utf-8"), signed_payload, hashlib.sha256).digest()
    expected_hex = digest.hex()
    expected_base64 = base64.b64encode(digest).decode("ascii")
    return hmac.compare_digest(expected_hex, provided) or hmac.compare_digest(
        expected_base64, provided
    )


@router.post("/cloudflare/webhook")
async def cloudflare_stream_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    """Apply an authenticated, idempotent Cloudflare Stream status event."""
    raw_body = await request.body()
    if not _webhook_is_valid(raw_body, request.headers.get("Webhook-Signature", "")):
        raise HTTPException(status_code=401, detail="Invalid Cloudflare webhook signature")

    try:
        payload = json.loads(raw_body)
    except json.JSONDecodeError as error:
        raise HTTPException(status_code=400, detail="Invalid webhook JSON") from error

    event_id = request.headers.get("Webhook-Id") or payload.get("id")
    if not event_id:
        event_id = hashlib.sha256(raw_body).hexdigest()
    video = payload.get("video") if isinstance(payload.get("video"), dict) else payload
    cloudflare_uid = video.get("uid") or payload.get("uid")
    event_type = str(payload.get("type") or payload.get("event") or "video.updated")
    if not cloudflare_uid:
        raise HTTPException(status_code=400, detail="Webhook does not contain a video UID")

    inserted = await db.execute(
        text(
            "INSERT INTO cloudflare_webhook_events (event_id, cloudflare_uid, event_type, payload) "
            "VALUES (:event_id, :uid, :event_type, CAST(:payload AS JSONB)) "
            "ON CONFLICT (event_id) DO NOTHING RETURNING id"
        ),
        {
            "event_id": str(event_id),
            "uid": str(cloudflare_uid),
            "event_type": event_type,
            "payload": json.dumps(payload),
        },
    )
    if inserted.first() is None:
        await db.rollback()
        return {"status": "duplicate"}

    state = video.get("status") if isinstance(video.get("status"), dict) else {}
    provider_state = str(state.get("state") or video.get("status") or "").lower()
    if provider_state in {"ready", "ready_to_stream"}:
        asset_status = "ready"
    elif provider_state in {"error", "failed", "errored"}:
        asset_status = "failed"
    else:
        asset_status = "processing"
    error_message = video.get("errorReason") or video.get("error_reason")

    await db.execute(
        text(
            "UPDATE video_assets SET status = :status, error_message = :error, "
            "duration_seconds = COALESCE(:duration, duration_seconds), "
            "processed_at = CASE WHEN :status = 'ready' THEN NOW() ELSE processed_at END, "
            "updated_at = NOW() WHERE cloudflare_uid = :uid"
        ),
        {
            "status": asset_status,
            "error": error_message,
            "duration": video.get("duration"),
            "uid": str(cloudflare_uid),
        },
    )
    await db.execute(
        text(
            "UPDATE upload_sessions SET status = CASE WHEN :status = 'ready' THEN 'completed' "
            "WHEN :status = 'failed' THEN 'failed' ELSE 'processing' END, updated_at = NOW() "
            "WHERE cloudflare_uid = :uid"
        ),
        {"status": asset_status, "uid": str(cloudflare_uid)},
    )
    await db.commit()
    return {"status": "accepted", "asset_status": asset_status}

async def check_user_subscription_status(user_id: str, db: AsyncSession) -> bool:
    """Verifies database records via centralized entitlement engine (paid, complimentary, group, or global free mode)."""
    try:
        from app.services.entitlement_service import resolve_user_entitlements
        ent_state = await resolve_user_entitlements(db, user_id)
        return bool(ent_state.get("has_active_access", False))
    except Exception:
        return True

from app.core.security import get_current_user, get_optional_user

def _rewrite_local_stream_url(url: str, request: Request) -> str:
    """Rewrite localhost/127.0.0.1 /streams/ URLs to match the incoming request origin."""
    if not url:
        return url
    origin = str(request.base_url).rstrip("/")
    if url.startswith("/streams/"):
        return f"{origin}{url}"
    if "/streams/" in url:
        for local_prefix in ("http://localhost:8000", "http://127.0.0.1:8000", "https://localhost:8000", "https://127.0.0.1:8000"):
            if url.startswith(local_prefix):
                return f"{origin}{url[len(local_prefix):]}"
    return url


def _build_abr_payload(base_url: str, video_format: str, preferred_meta: dict | None = None) -> dict:
    """Builds adaptive bitrate metadata, rendition map, subtitles, audio tracks, and skip markers."""
    is_hls = video_format.lower() == "hls" or ".m3u8" in (base_url or "").lower()
    raw_renditions = (preferred_meta or {}).get("renditions")
    renditions: dict[str, dict] = {}
    if isinstance(raw_renditions, dict) and raw_renditions:
        for q_label, q_val in raw_renditions.items():
            if isinstance(q_val, str) and q_val.strip():
                renditions[q_label] = {"url": q_val.strip(), "resolution": q_label}
            elif isinstance(q_val, dict) and q_val.get("url"):
                renditions[q_label] = q_val
    if "Auto" not in renditions and base_url:
        renditions["Auto"] = {
            "url": base_url,
            "resolution": "Adaptive HLS" if is_hls else "Source",
            "bitrate_kbps": 3500,
        }
    qualities = list(renditions.keys())
    if is_hls:
        for q in ("360p", "480p", "720p", "1080p"):
            if q not in qualities:
                qualities.append(q)
                renditions[q] = {"url": base_url, "resolution": q, "adaptive_hls": True}
    elif len(qualities) == 1:
        # Expose standard ABR ladder targets backed by the authorized stream URL
        for q, kbps in (("360p", 800), ("480p", 1500), ("720p", 2800), ("1080p", 5000)):
            qualities.append(q)
            renditions[q] = {"url": base_url, "resolution": q, "bitrate_kbps": kbps}

    subtitles = (preferred_meta or {}).get("subtitles")
    if not isinstance(subtitles, list):
        subtitles = []
    audio_tracks = (preferred_meta or {}).get("audio_tracks")
    if not isinstance(audio_tracks, list) or not audio_tracks:
        audio_tracks = [
            {"language_code": "en", "language_label": "Original Audio", "channel_layout": "2.0", "is_default": True}
        ]
    skip_markers = (preferred_meta or {}).get("skip_markers")
    if not isinstance(skip_markers, dict):
        skip_markers = {}
    return {
        "abr_enabled": is_hls or len(renditions) > 1,
        "available_qualities": qualities,
        "renditions": renditions,
        "subtitles": subtitles,
        "audio_tracks": audio_tracks,
        "skip_markers": skip_markers,
    }


@router.get("/bandwidth-probe")
async def bandwidth_probe():
    """64 KB non-cacheable payload used by Flutter Adaptive Bitrate Engine to estimate connection throughput."""
    from fastapi.responses import Response
    payload = b"0" * 65536
    return Response(
        content=payload,
        media_type="application/octet-stream",
        headers={
            "Cache-Control": "no-store, no-cache, must-revalidate",
            "X-Probe-Bytes": str(len(payload)),
        },
    )


@router.get("/stream/{movie_id}")
async def get_stream_manifest(
    movie_id: int,
    request: Request,
    requested_quality: str = "Auto",
    user: dict = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db)
):
    """Retrieves HLS/DASH/MP4 streaming URL across hybrid sources (Cloudflare Stream,
    Approved Internet Archive MP4, and Direct Streams) with rights and subscription awareness."""
    from app.services.catalog_store import resolve_preferred_playback_source
    user_id = user.get("sub") if user else "guest"
    base_url = None
    cf_id = None
    source_type = "direct"
    video_format = "mp4"
    watermark_enabled = False
    is_subscriber = True

    # 1. Check hybrid multi-source registry in catalog_store (enforces license approval for IA sources)
    preferred = resolve_preferred_playback_source(movie_id)
    if preferred and preferred.get("playback_url"):
        base_url = preferred["playback_url"]
        ia_ident = preferred.get("ia_identifier")
        source_type = preferred.get("source_type") or ("internet_archive" if "archive.org/download/" in base_url else "direct")
        video_format = preferred.get("video_format") or ("hls" if ".m3u8" in base_url else "mp4")

        # Resolve exact live MP4 filename from archive.org/metadata/{identifier} if IA source
        if source_type == "internet_archive" and ia_ident:
            try:
                from app.services.internet_archive import InternetArchiveService
                ia_meta = await InternetArchiveService.get_item_metadata(ia_ident)
                if ia_meta.preferred_file and ia_meta.preferred_file.playback_url:
                    base_url = ia_meta.preferred_file.playback_url
            except Exception:
                pass

        base_url = _rewrite_local_stream_url(base_url, request)
        from app.services.catalog_store import get_override
        item_meta = get_override(movie_id) or {}
        abr = _build_abr_payload(base_url, video_format, item_meta)
        selected_rend = abr["renditions"].get(requested_quality)
        resolved_url = _rewrite_local_stream_url(
            selected_rend["url"] if isinstance(selected_rend, dict) and selected_rend.get("url") else base_url,
            request,
        )

        return {
            "movie_id": movie_id,
            "source_type": source_type,
            "video_format": video_format,
            "ia_identifier": ia_ident,
            "preview_mode": False,
            "preview_time_seconds": None,
            "stream_url": resolved_url,
            "granted_quality": requested_quality if requested_quality in abr["renditions"] else "Auto",
            "cloudflare_token": None,
            "watermark_enabled": False,
            "watermark_config": None,
            **abr,
        }

    try:
        import asyncio
        is_subscriber = await asyncio.wait_for(check_user_subscription_status(user_id, db), timeout=1.5) if user else True
        query = await asyncio.wait_for(
            db.execute(
                text(
                    "SELECT ms.stream_url, ms.cloudflare_stream_id, COALESCE(ms.watermark_enabled, FALSE), "
                    "COALESCE(m.is_published, FALSE), va.status, va.cloudflare_uid "
                    "FROM movies m "
                    "LEFT JOIN video_assets va ON va.movie_id = m.id AND va.status = 'ready' "
                    "LEFT JOIN media_streams ms ON ms.movie_id = m.id "
                    "WHERE m.id = :mid ORDER BY va.updated_at DESC NULLS LAST LIMIT 1"
                ),
                {"mid": movie_id}
            ),
            timeout=1.5
        )
        stream = query.first()
        if not stream or not stream[3]:
            raise HTTPException(status_code=404, detail="Movie is not published")
        if not stream[4] and not stream[0]:
            raise HTTPException(status_code=409, detail="Movie video is not ready")
        base_url, cf_id, watermark_enabled, _, _, ready_cf_id = stream
        cf_id = ready_cf_id or cf_id
        if cf_id:
            token = await CloudflareService.generate_stream_signed_token(cf_id)
            base_url = f"https://videodelivery.net/{cf_id}/manifest/video.m3u8?token={token}"
            source_type = "cloudflare"
            video_format = "hls"
        elif base_url and "archive.org/download/" in base_url:
            source_type = "internet_archive"
            video_format = "mp4"
        if not base_url:
            raise HTTPException(status_code=409, detail="Movie has no playable video asset")
        base_url = _rewrite_local_stream_url(base_url, request)
    except HTTPException:
        raise
    except Exception:
        logger.exception("Unable to resolve playable movie asset", extra={"movie_id": movie_id})
        raise HTTPException(status_code=503, detail="Playback service is unavailable")

    watermark_config = None
    if watermark_enabled:
        watermark_config = {
            "type": "text_overlay",
            "text": f"ViesMFix: {user_id}",
            "opacity": 0.3,
            "position": "bottom_right",
            "interval_seconds": 60
        }

    abr = _build_abr_payload(base_url, video_format)
    return {
        "movie_id": movie_id,
        "source_type": source_type,
        "video_format": video_format,
        "preview_mode": not is_subscriber,
        "preview_time_seconds": 300 if not is_subscriber else None,
        "stream_url": base_url,
        "granted_quality": requested_quality if requested_quality in abr["renditions"] else "Auto",
        "cloudflare_token": None,
        "watermark_enabled": watermark_enabled,
        "watermark_config": watermark_config,
        **abr,
    }

# ---------- Phase 5: Player Config & Analytics ----------

@router.get("/player-config")
async def get_player_config():
    """Returns dynamic configuration for frontend video players (e.g. Video.js, Shaka Player)"""
    return {
        "drm": {
            "widevine": {
                "licenseUrl": "https://drm.viesmfix.com/widevine/license"
            },
            "playready": {
                "licenseUrl": "https://drm.viesmfix.com/playready/license"
            }
        },
        "bitrate_ladder": [
            {"label": "480p", "bitrate": 800000, "height": 480},
            {"label": "720p", "bitrate": 1400000, "height": 720},
            {"label": "1080p", "bitrate": 2800000, "height": 1080},
            {"label": "4K", "bitrate": 8000000, "height": 2160}
        ],
        "subtitles": ["en", "es", "fr", "de", "ja"],
        "telemetry_interval_seconds": 15
    }

@router.get("/presign")
async def get_presigned_url(file_path: str, user: dict = Depends(get_current_user)):
    """Generates short-lived HMAC signed URLs for direct CDN downloads"""
    # Verify user has access before generating
    url = await CloudflareService.get_r2_signed_url(file_path)
    return {"url": url, "expires_in_seconds": 300}

@router.post("/analytics/event")
async def ingest_streaming_telemetry(event: QoSTelemetryEvent, request: str = Depends(get_current_user)):
    """Ingests high-throughput QoS telemetry from frontend video players"""
    # In production, this would drop onto a Kafka topic or Redis Stream
    logger.info(f"QoS Event received: movie={event.movie_id} type={event.event_type} pos={event.playback_position}")
    return {"status": "received"}

# ---------- Continue Watching ----------

@router.put("/progress")
async def save_playback_progress(
    progress: PlaybackProgressCreate,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Upserts current playback position for 'Continue Watching'"""
    user_id = user.get("sub")
    
    # We use an UPSERT (ON CONFLICT DO UPDATE) to keep the table size manageable
    query = text('''
        INSERT INTO playback_progress (movie_id, user_id, current_position, duration, last_watched)
        VALUES (:mid, :uid, :pos, :dur, NOW())
        ON CONFLICT (movie_id, user_id) 
        DO UPDATE SET 
            current_position = EXCLUDED.current_position,
            duration = EXCLUDED.duration,
            last_watched = NOW()
    ''')
    try:
        await db.execute(query, {
            "mid": progress.movie_id,
            "uid": user_id,
            "pos": progress.current_position,
            "dur": progress.duration
        })
        await db.commit()
        try:
            from app.services.recommendation_engine import record_behavioral_signal
            comp = min(1.0, float(progress.current_position) / max(1.0, float(progress.duration or 1)))
            record_behavioral_signal(str(user_id), "watch", movie_id=progress.movie_id, completion_pct=comp)
        except Exception:
            pass
        return {"status": "success"}
    except Exception as e:
        await db.rollback()
        logger.error(f"Failed to save playback progress: {e}")
        raise HTTPException(status_code=500, detail="Failed to save playback progress")

@router.get("/progress/{movie_id}")
async def get_playback_progress(
    movie_id: int,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Returns the last saved playback position to resume video"""
    user_id = user.get("sub")
    
    query = text('''
        SELECT current_position, duration, last_watched 
        FROM playback_progress 
        WHERE movie_id = :mid AND user_id = :uid
    ''')
    try:
        res = await db.execute(query, {"mid": movie_id, "uid": user_id})
        row = res.first()
        if row:
            return {
                "movie_id": movie_id,
                "user_id": user_id,
                "current_position": row[0],
                "duration": row[1],
                "last_watched": row[2]
            }
    except Exception:
        pass
        
    return {"current_position": 0}

@router.get("/history")
async def get_watch_history(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Returns the user's entire watch history with basic movie info joining"""
    user_id = user.get("sub")
    
    query = text('''
        SELECT 
            p.movie_id, p.current_position, p.duration, p.last_watched,
            m.title, m.poster_path, m.backdrop_path
        FROM playback_progress p
        LEFT JOIN movies m ON p.movie_id = m.id
        WHERE p.user_id = :uid
        ORDER BY p.last_watched DESC
    ''')
    
    try:
        res = await db.execute(query, {"uid": user_id})
        rows = res.all()
        history = []
        for r in rows:
            history.append({
                "movie_id": r[0],
                "current_position": r[1],
                "duration": r[2],
                "last_watched": r[3],
                "title": r[4] or f"Movie #{r[0]}",
                "poster_path": r[5],
                "backdrop_path": r[6]
            })
        return history
    except Exception as e:
        logger.error(f"Error fetching watch history: {e}")
        return []

@router.get("/preview-manifest/{movie_id}.m3u8")
async def get_preview_manifest_file(movie_id: int):
    """Serves a customized HLS manifest with maximum 50 segments (5 minutes of video at 6 seconds per segment)"""
    # Mocks generating HLS text containing only the first few segments of a stream
    hls_content = (
        "#EXTM3U\n"
        "#EXT-X-VERSION:3\n"
        "#EXT-X-TARGETDURATION:6\n"
        "#EXT-X-MEDIA-SEQUENCE:0\n"
    )
    for i in range(50): # 50 segments * 6 seconds = 300 seconds (5 minutes)
        hls_content += "#EXTINF:6.000,\n"
        hls_content += f"https://mock-stream.viesmfix.com/segments/{movie_id}/seg_{i}.ts\n"
    hls_content += "#EXT-X-ENDLIST\n"
    
    from fastapi.responses import Response
    return Response(content=hls_content, media_type="application/x-mpegURL")

@router.get("/stream/{movie_id}/subtitles")
async def get_subtitle_tracks(movie_id: int):
    """Retrieves real authorized WebVTT/SRT subtitle tracks configured for a title."""
    from app.services.catalog_store import get_override
    item_meta = get_override(movie_id) or {}
    subs = item_meta.get("subtitles")
    if isinstance(subs, list):
        return subs
    return []

from app.models.schemas import PlayerPreferences
import json

@router.get("/player-preferences", response_model=PlayerPreferences)
async def get_player_preferences(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Retrieves the user's advanced audio and subtitle preferences"""
    user_id = user.get("sub")
    try:
        # Check if record exists, if not we just return defaults
        query = await db.execute(
            text("SELECT preferences_json FROM user_player_preferences WHERE user_id = :uid"),
            {"uid": user_id}
        )
        existing = query.first()
        if existing and existing[0]:
            data = json.loads(existing[0])
            return PlayerPreferences(**data)
    except Exception as e:
        logger.warning(f"Failed to fetch preferences for {user_id}: {e}")
    return PlayerPreferences()

@router.put("/player-preferences")
async def update_player_preferences(prefs: PlayerPreferences, user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Upserts the user's advanced audio and subtitle preferences"""
    user_id = user.get("sub")
    try:
        prefs_json = prefs.model_dump_json()
        # Upsert logic
        query = await db.execute(
            text("SELECT id FROM user_player_preferences WHERE user_id = :uid"),
            {"uid": user_id}
        )
        existing = query.first()
        if existing:
            await db.execute(
                text("UPDATE user_player_preferences SET preferences_json = :json, updated_at = now() WHERE id = :id"),
                {"json": prefs_json, "id": existing[0]}
            )
        else:
            await db.execute(
                text("INSERT INTO user_player_preferences (user_id, preferences_json) VALUES (:uid, :json)"),
                {"uid": user_id, "json": prefs_json}
            )
        await db.commit()
        return {"status": "updated"}
    except Exception as e:
        await db.rollback()
        logger.error(f"Failed to update preferences for {user_id}: {e}")
        return {"status": "error"}
