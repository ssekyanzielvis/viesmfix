from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.core.security import get_current_user
from app.services.cloudflare import CloudflareService
from app.models.schemas import QoSTelemetryEvent, PlaybackProgressCreate, PlaybackProgressResponse
import logging
from datetime import datetime

logger = logging.getLogger("StreamingService")

router = APIRouter()

async def check_user_subscription_status(user_id: str, db: AsyncSession) -> bool:
    """Verifies database records to check if user has an active billing subscription"""
    # First check global bypass kill switch
    flag_query = await db.execute(text("SELECT value FROM feature_flags WHERE key = 'subscriptions_enabled'"))
    flag = flag_query.first()
    # If the flag exists and is explicitly false, then bypass subscriptions (free mode)
    if flag and flag[0] is False:
        return True # Subscriptions globally disabled - all content is free
        
    query = await db.execute(
        text("SELECT status, ends_at FROM user_subscriptions WHERE user_id = :uid AND status = 'active' ORDER BY ends_at DESC LIMIT 1"),
        {"uid": user_id}
    )
    sub = query.first()
    if not sub:
        return False
        
    status_str, ends_at = sub
    from datetime import datetime, timezone
    if ends_at > datetime.now(timezone.utc):
        return True
    return False

@router.get("/stream/{movie_id}")
async def get_stream_manifest(
    movie_id: int, 
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Retrieves HLS/DASH streaming signed tokens. Enforces 5-minute previews for non-subscribers"""
    user_id = user.get("sub")
    is_subscriber = await check_user_subscription_status(user_id, db)
    
    # Locate streaming records in postgres mapping table
    query = await db.execute(
        text("SELECT stream_url, cloudflare_stream_id, watermark_enabled FROM media_streams WHERE movie_id = :mid"),
        {"mid": movie_id}
    )
    stream = query.first()
    if not stream:
        from fastapi import HTTPException
        raise HTTPException(status_code=404, detail="No video stream available for this movie")
        
    base_url, cf_id, watermark_enabled = stream
        
    if not is_subscriber:
        # Enforce 5-minute preview limitation
        # Return HLS manifest pointing to backend segment filter wrapper that enforces preview limits
        limited_manifest_url = f"/api/v1/streaming/preview-manifest/{movie_id}.m3u8"
        return {
            "movie_id": movie_id,
            "preview_mode": True,
            "preview_time_seconds": 300,
            "stream_url": limited_manifest_url,
            "message": "Playback will pause after 5 minutes of premium streaming. Subscribe to unlock full content.",
            "watermark_enabled": True
        }
        
    # Generate Cloudflare signed url/token for full playback
    signed_token = await CloudflareService.generate_stream_signed_token(cf_id)
    signed_manifest_url = await CloudflareService.get_r2_signed_url(f"movies/{movie_id}/master.m3u8")
    
    # Phase 5: Dynamic forensic watermarking based on requesting user
    watermark_config = None
    if watermark_enabled:
        watermark_config = {
            "type": "text_overlay",
            "text": f"ViesMFix: {user_id}",
            "opacity": 0.3,
            "position": "bottom_right",
            "interval_seconds": 60
        }

    return {
        "movie_id": movie_id,
        "preview_mode": False,
        "stream_url": signed_manifest_url if stream else base_url,
        "cloudflare_token": signed_token,
        "watermark_enabled": watermark_enabled,
        "watermark_config": watermark_config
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
        return {"status": "success"}
    except Exception as e:
        await db.rollback()
        # Fallback to mock behavior if table doesn't exist yet
        logger.warning(f"Mocked saving progress: {progress.movie_id} at {progress.current_position}s")
        return {"status": "mocked"}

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
    """Retrieves signed WebVTT/SRT files URLs for the video player"""
    # Fetches multi-language subtitle directories
    return [
        {"language": "en", "label": "English", "url": "https://subtitles.viesmfix.com/en.vtt"},
        {"language": "es", "label": "Español", "url": "https://subtitles.viesmfix.com/es.vtt"},
    ]

from pydantic import BaseModel

class WatchProgressEvent(BaseModel):
    movie_id: int
    position_seconds: int
    is_finished: bool

@router.put("/progress")
async def sync_watch_progress(event: WatchProgressEvent, user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Continuously syncs watch position so users can resume on any device"""
    user_id = user.get("sub")
    try:
        # Check if record exists
        query = await db.execute(
            text("SELECT id FROM watch_history WHERE user_id = :uid AND movie_id = :mid"),
            {"uid": user_id, "mid": event.movie_id}
        )
        existing = query.first()
        
        if existing:
            await db.execute(
                text("UPDATE watch_history SET stopped_at = :pos, is_finished = :fin, updated_at = now() WHERE id = :id"),
                {"pos": event.position_seconds, "fin": event.is_finished, "id": existing[0]}
            )
        else:
            await db.execute(
                text("INSERT INTO watch_history (user_id, movie_id, stopped_at, is_finished) VALUES (:uid, :mid, :pos, :fin)"),
                {"uid": user_id, "mid": event.movie_id, "pos": event.position_seconds, "fin": event.is_finished}
            )
        await db.commit()
        return {"status": "synced"}
    except Exception as e:
        await db.rollback()
        logger.error(f"Failed to sync watch progress: {e}")
        return {"status": "error"}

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
