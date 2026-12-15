"""Public & Authenticated User routes for Series Discovery, Season/Episode
Browsing, Authorized Playback, Next/Previous Episode, Continue Watching,
Watch Progress, Mark-as-Watched, Favorites, Watch Later, and Ratings.
"""

from __future__ import annotations

from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import async_session
from app.core.security import get_optional_user
from app.services import series_store, tmdb_service
from app.services.cloudflare import CloudflareService
from app.services.entitlement_service import QUALITY_RANK, cap_quality, resolve_user_entitlements

router = APIRouter()


class EpisodeProgressIn(BaseModel):
    progress_seconds: int = 0
    total_seconds: int = 0
    completed: bool = False
    watch_delta_seconds: Optional[int] = None


class MarkWatchedIn(BaseModel):
    watched: bool = True


class RatingIn(BaseModel):
    rating: int = Field(..., ge=1, le=10)
    review: Optional[str] = None


class PlaybackFailureIn(BaseModel):
    reason: Optional[str] = None


def _user_id_from(user: Optional[dict]) -> str:
    if user and user.get("sub"):
        return str(user["sub"])
    return "guest"


@router.get("/")
async def discover_series(
    search: Optional[str] = None,
    genre: Optional[str] = None,
    content_kind: Optional[str] = None,
    content_type: Optional[str] = None,
):
    items = series_store.list_series(search=search, include_archived=False, published_only=True)
    if genre:
        g = genre.strip().lower()
        items = [s for s in items if any(g == str(x).lower() for x in (s.get("genres") or []))]
    if content_kind:
        items = [s for s in items if s.get("content_kind") == content_kind]
    if content_type:
        ct = content_type.strip().lower()
        items = [
            s for s in items
            if (s.get("content_type") or tmdb_service.resolve_tv_content_type(s)).lower() == ct
        ]
    return {"series": items, "total": len(items)}


@router.get("/continue-watching")
async def continue_watching(user: Optional[dict] = Depends(get_optional_user)):
    uid = _user_id_from(user)
    items = series_store.get_continue_watching(uid)
    return {"items": items}


@router.get("/discover/categories")
async def discover_series_by_category(
    category: str = "popular",
    page: int = Query(1, ge=1),
):
    """Fetch TMDB TV series for a discovery category, enriched with local CMS
    playback availability (`playable` vs `metadata_only` vs `tmdb_only`).
    """
    local_published = series_store.list_series(include_archived=False, published_only=True)
    local_by_tmdb = {
        int(s["tmdb_id"]): s for s in local_published if s.get("tmdb_id") is not None
    }

    if not tmdb_service.is_configured():
        return {
            "category": category,
            "page": 1,
            "total_pages": 1,
            "results": [
                {
                    **s,
                    "media_type": "tv",
                    "content_type": s.get("content_type") or tmdb_service.resolve_tv_content_type(s),
                    "local_series_id": s["id"],
                    "availability_status": "playable" if (s.get("published_episode_count") or 0) > 0 else "metadata_only",
                }
                for s in local_published
            ],
        }

    data = await tmdb_service.discover_by_category(category, page=page)
    enriched = []
    for item in data.get("results", []):
        tid = item.get("tmdb_id")
        local = local_by_tmdb.get(int(tid)) if tid is not None else None
        if local:
            status = "playable" if (local.get("published_episode_count") or 0) > 0 else "metadata_only"
            enriched.append({
                **item,
                "content_type": local.get("content_type") or item.get("content_type") or "tv_series",
                "local_series_id": local["id"],
                "availability_status": status,
                "published_episode_count": local.get("published_episode_count", 0),
            })
        else:
            enriched.append({
                **item,
                "local_series_id": None,
                "availability_status": "tmdb_only",
                "published_episode_count": 0,
            })

    return {
        "category": category,
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": enriched,
    }


@router.get("/search")
async def search_movies_and_series(
    q: str = Query(..., min_length=1),
    media_type: str = Query("all"),  # 'all' | 'movie' | 'tv'
    page: int = Query(1, ge=1),
):
    """Unified Movie + TV Series search with media_type filtering."""
    local_series = series_store.list_series(search=q, include_archived=False, published_only=True)
    local_by_tmdb = {int(s["tmdb_id"]): s for s in local_series if s.get("tmdb_id") is not None}

    tmdb_results: List[Dict[str, Any]] = []
    total_pages = 1
    if tmdb_service.is_configured():
        res = await tmdb_service.search_multi(q, media_type=media_type, page=page)
        total_pages = res.get("total_pages", 1)
        for item in res.get("results", []):
            if item.get("media_type") == "tv" and item.get("tmdb_id") in local_by_tmdb:
                loc = local_by_tmdb[item["tmdb_id"]]
                item["local_series_id"] = loc["id"]
                item["content_type"] = loc.get("content_type") or item.get("content_type") or "tv_series"
                item["availability_status"] = "playable" if (loc.get("published_episode_count") or 0) > 0 else "metadata_only"
            elif item.get("media_type") == "tv":
                item["local_series_id"] = None
                item["availability_status"] = "tmdb_only"
            tmdb_results.append(item)

    if media_type in ("all", "tv"):
        seen_tmdb = {r.get("tmdb_id") for r in tmdb_results if r.get("media_type") == "tv"}
        for loc in local_series:
            if loc.get("tmdb_id") not in seen_tmdb:
                tmdb_results.insert(0, {
                    "tmdb_id": loc.get("tmdb_id"),
                    "local_series_id": loc["id"],
                    "media_type": "tv",
                    "content_type": loc.get("content_type") or tmdb_service.resolve_tv_content_type(loc),
                    "title": loc["title"],
                    "description": loc.get("description") or "",
                    "poster_url": loc.get("poster_url") or "",
                    "background_url": loc.get("background_url") or "",
                    "release_year": loc.get("release_year"),
                    "availability_status": "playable" if (loc.get("published_episode_count") or 0) > 0 else "metadata_only",
                })

    return {"page": page, "total_pages": total_pages, "results": tmdb_results}


@router.get("/tmdb/{tmdb_id}/season/{season_number}")
async def get_public_tmdb_season(tmdb_id: int, season_number: int):
    """On-demand season & episode metadata for TMDB-discovered series, merged with local CMS episodes if imported."""
    local_sr = series_store.find_series_by_tmdb_id(tmdb_id)
    local_eps_by_num: Dict[int, Dict[str, Any]] = {}
    if local_sr:
        detail = series_store.get_series_detail(int(local_sr["id"]), published_only=False)
        if detail:
            sn = next((s for s in detail.get("seasons", []) if int(s.get("season_number", -1)) == int(season_number)), None)
            if sn:
                for ep in sn.get("episodes", []):
                    local_eps_by_num[int(ep["episode_number"])] = ep

    if not tmdb_service.is_configured():
        if local_eps_by_num:
            return {
                "season_number": season_number,
                "title": "Specials" if season_number == 0 else f"Season {season_number}",
                "episodes": list(local_eps_by_num.values()),
            }
        raise HTTPException(status_code=503, detail="TMDB is not configured")

    try:
        sn_data = await tmdb_service.get_tv_season(tmdb_id, season_number)
        today_iso = series_store._now_iso()[:10]
        for ep in sn_data.get("episodes", []):
            ep_num = int(ep.get("episode_number") or 0)
            loc_ep = local_eps_by_num.get(ep_num)
            if loc_ep and loc_ep.get("is_playable"):
                ep["id"] = loc_ep["id"]
                ep["is_playable"] = True
                ep["is_published"] = True
                ep["upload_status"] = loc_ep.get("upload_status", "published")
                ep["availability_state"] = "published_playable"
                ep["availability_label"] = "Playable"
                ep["skip_markers"] = loc_ep.get("skip_markers") or {}
            else:
                air_d = str(ep.get("air_date") or "")
                is_future = bool(air_d and len(air_d) >= 10 and air_d[:10] > today_iso)
                ep["is_playable"] = False
                ep["is_published"] = False
                ep["availability_state"] = "upcoming" if is_future else "metadata_only"
                ep["availability_label"] = f"Upcoming • {air_d[:10]}" if is_future else "Not Yet Available"
        return sn_data
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/{tmdb_id}/season/{season_number}/episode/{episode_number}")
async def get_public_tmdb_episode(tmdb_id: int, season_number: int, episode_number: int):
    if not tmdb_service.is_configured():
        raise HTTPException(status_code=503, detail="TMDB is not configured")
    try:
        ep = await tmdb_service.get_tv_episode(tmdb_id, season_number, episode_number)
        today_iso = series_store._now_iso()[:10]
        air_d = str(ep.get("air_date") or "")
        is_future = bool(air_d and len(air_d) >= 10 and air_d[:10] > today_iso)
        ep["is_playable"] = False
        ep["availability_state"] = "upcoming" if is_future else "metadata_only"
        ep["availability_label"] = f"Upcoming • {air_d[:10]}" if is_future else "Not Yet Available"
        return {"episode": ep}
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/{tmdb_id}/credits")
async def get_public_tmdb_credits(tmdb_id: int):
    if not tmdb_service.is_configured():
        raise HTTPException(status_code=503, detail="TMDB is not configured")
    try:
        return await tmdb_service.get_tv_aggregate_credits(tmdb_id)
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/{tmdb_id}/videos")
async def get_public_tmdb_videos(tmdb_id: int):
    if not tmdb_service.is_configured():
        raise HTTPException(status_code=503, detail="TMDB is not configured")
    try:
        return await tmdb_service.get_tv_videos(tmdb_id)
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/{tmdb_id}/recommendations")
async def get_public_tmdb_recommendations(tmdb_id: int, page: int = 1):
    if not tmdb_service.is_configured():
        return {"page": 1, "total_pages": 1, "results": []}
    try:
        return await tmdb_service.get_tv_recommendations(tmdb_id, page=page)
    except RuntimeError:
        return {"page": 1, "total_pages": 1, "results": []}


@router.get("/tmdb/{tmdb_id}/similar")
async def get_public_tmdb_similar(tmdb_id: int, page: int = 1):
    if not tmdb_service.is_configured():
        return {"page": 1, "total_pages": 1, "results": []}
    try:
        return await tmdb_service.get_tv_similar(tmdb_id, page=page)
    except RuntimeError:
        return {"page": 1, "total_pages": 1, "results": []}


@router.get("/episodes/{episode_id}")
async def get_public_episode_detail(
    episode_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _user_id_from(user)
    ep = series_store.get_episode_detail(episode_id, user_id=uid, published_only=False)
    if not ep:
        raise HTTPException(status_code=404, detail="Episode not found")
    return {"episode": ep}


@router.get("/episodes/{episode_id}/next")
async def get_next_episode(episode_id: int):
    store = series_store._load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep:
        raise HTTPException(status_code=404, detail="Episode not found")
    adj = series_store.get_adjacent_episodes(int(ep["series_id"]), int(episode_id), published_only=True)
    return {"next_episode": adj["next_episode"]}


@router.get("/episodes/{episode_id}/previous")
async def get_previous_episode(episode_id: int):
    store = series_store._load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep:
        raise HTTPException(status_code=404, detail="Episode not found")
    adj = series_store.get_adjacent_episodes(int(ep["series_id"]), int(episode_id), published_only=True)
    return {"previous_episode": adj["previous_episode"]}


def _rewrite_local_stream_url(url: str, request: Request) -> str:
    """Rewrite localhost/127.0.0.1 /streams/ URLs to match the incoming request origin."""
    if not url:
        return url
    origin = str(request.base_url).rstrip("/")
    if url.startswith("/streams/"):
        return f"{origin}{url}"
    if "/streams/" in url:
        for local_prefix in (
            "http://localhost:8000",
            "http://127.0.0.1:8000",
            "https://localhost:8000",
            "https://127.0.0.1:8000",
        ):
            if url.startswith(local_prefix):
                return f"{origin}{url[len(local_prefix):]}"
    return url


@router.get("/episodes/{episode_id}/playback")
async def get_episode_playback(
    episode_id: int,
    request: Request,
    requested_quality: str = Query("1080p"),
    enforce_tier: bool = Query(False),
    x_subscription_tier: Optional[str] = Header(default=None),
    user: Optional[dict] = Depends(get_optional_user),
):
    store = series_store._load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep or ep.get("is_archived"):
        raise HTTPException(status_code=404, detail="Episode not found")

    sn = store["seasons"].get(str(ep.get("season_id")))
    sr = store["series"].get(str(ep.get("series_id")))
    if not (sr and sn and sr.get("is_published") and not sr.get("is_archived") and sn.get("is_published") and ep.get("is_published")):
        raise HTTPException(status_code=403, detail="This episode is not published or authorized for playback")

    uid = _user_id_from(user)
    is_premium_content = bool(ep.get("is_premium") or sr.get("is_premium"))

    # Resolve authoritative subscription entitlements server-side (never let client header escalate tier)
    tier_code = "FREE" if uid == "guest" else "GOLD"
    max_stream_quality = "720p" if uid == "guest" else "1080p"
    can_watch_std = True
    can_watch_prem = uid != "guest"

    if uid != "guest":
        try:
            async with async_session() as db:
                ent_state = await resolve_user_entitlements(db, uid)
                ent = ent_state.get("entitlements") or {}
                tier_code = str(ent_state.get("effective_tier") or "FREE").upper()
                can_watch_std = bool(ent.get("can_watch_standard_series", True))
                can_watch_prem = bool(ent.get("can_watch_premium_series", True))
                max_stream_quality = str(ent.get("max_stream_quality") or "1080p")
        except Exception:
            pass
    elif enforce_tier:
        can_watch_std = False
        can_watch_prem = False
        max_stream_quality = "480p"

    if enforce_tier and is_premium_content and not can_watch_prem:
        raise HTTPException(
            status_code=403,
            detail=f"This premium series episode requires a Gold or Diamond subscription (current plan: {tier_code}).",
        )
    if enforce_tier and not is_premium_content and not can_watch_std:
        raise HTTPException(
            status_code=403,
            detail=f"Series streaming requires an active Silver, Gold, or Diamond subscription (current plan: {tier_code}).",
        )

    sources = [s for s in store["video_sources"].values() if int(s["episode_id"]) == int(episode_id) and s.get("status") == "ready"]
    granted_quality = cap_quality(requested_quality or ep.get("streaming_quality") or "1080p", max_stream_quality)
    # Prefer a source matching the granted/requested quality if multiple renditions exist
    primary = next(
        (s for s in sources if str(s.get("quality") or "").upper() == granted_quality.upper()),
        None,
    ) or next((s for s in sources if s.get("is_primary")), sources[0] if sources else None)

    stream_url = ep.get("video_url") or ""
    source_quality = (primary.get("quality") if primary else None) or ep.get("streaming_quality") or "1080p"
    if primary:
        if primary.get("cloudflare_uid"):
            cf_uid = primary["cloudflare_uid"]
            try:
                token = await CloudflareService.generate_stream_signed_token(cf_uid)
                stream_url = f"https://videodelivery.net/{cf_uid}/manifest/video.m3u8?token={token}"
            except Exception:
                stream_url = primary.get("hls_url") or primary.get("stream_url") or stream_url
        elif primary.get("r2_object_key"):
            stream_url = await CloudflareService.get_r2_signed_url(primary["r2_object_key"], expires_in=7200, method="GET")
        elif primary.get("hls_url") or primary.get("stream_url"):
            stream_url = primary.get("hls_url") or primary.get("stream_url") or stream_url

    if not stream_url:
        raise HTTPException(status_code=404, detail="No playable media source available for this episode")

    stream_url = _rewrite_local_stream_url(stream_url, request)
    granted_quality = cap_quality(requested_quality or source_quality, max_stream_quality)
    max_rank = QUALITY_RANK.get(max_stream_quality, 3)
    available_qualities = [q for q, r in (("480p", 1), ("720p", 2), ("1080p", 3), ("4K", 4)) if r <= max_rank]

    series_store.record_series_analytics_event(
        series_id=int(sr["id"]),
        season_id=int(sn["id"]),
        episode_id=int(ep["id"]),
        user_id=uid,
        event_type="episode_view",
    )

    adj = series_store.get_adjacent_episodes(int(sr["id"]), int(episode_id), published_only=True)
    subtitles = (store.get("episode_subtitles") or {}).get(str(episode_id)) or ep.get("subtitles") or []
    audio_tracks = (store.get("episode_audio_tracks") or {}).get(str(episode_id)) or ep.get("audio_tracks") or [
        {"language_code": "en", "language_label": "Original Audio", "channel_layout": "2.0", "is_default": True}
    ]
    skip_markers = series_store.build_episode_skip_markers(ep)

    prog = store["progress"].get(f"{uid}:{episode_id}")
    ep_out = dict(ep)
    ep_out["subtitles"] = subtitles
    ep_out["audio_tracks"] = audio_tracks
    ep_out["skip_markers"] = skip_markers

    return {
        "episode": ep_out,
        "series_title": sr.get("title"),
        "season_number": sn.get("season_number"),
        "stream_url": stream_url,
        "granted_quality": granted_quality,
        "max_allowed_quality": max_stream_quality,
        "available_qualities": available_qualities,
        "subscription_tier": tier_code,
        "subtitles": subtitles,
        "audio_tracks": audio_tracks,
        "skip_markers": skip_markers,
        "resume_seconds": prog["progress_seconds"] if prog and not prog.get("completed") else 0,
        "previous_episode": adj["previous_episode"],
        "next_episode": adj["next_episode"],
    }


@router.post("/episodes/{episode_id}/progress")
async def sync_episode_progress(
    episode_id: int,
    payload: EpisodeProgressIn,
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _user_id_from(user)
    rec = series_store.upsert_episode_progress(
        uid,
        episode_id,
        payload.progress_seconds,
        payload.total_seconds,
        payload.completed,
        watch_delta_seconds=payload.watch_delta_seconds,
    )
    if not rec:
        raise HTTPException(status_code=404, detail="Episode not found")
    adj = series_store.get_adjacent_episodes(int(rec["series_id"]), int(episode_id), published_only=True)
    return {"progress": rec, "next_episode": adj["next_episode"]}


@router.post("/episodes/{episode_id}/mark-watched")
async def mark_episode_watched_route(
    episode_id: int,
    payload: MarkWatchedIn = MarkWatchedIn(),
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _user_id_from(user)
    rec = series_store.mark_episode_watched(uid, episode_id, watched=payload.watched)
    if not rec:
        raise HTTPException(status_code=404, detail="Episode not found")
    return {"progress": rec}


@router.post("/seasons/{season_id}/mark-watched")
async def mark_season_watched_route(
    season_id: int,
    payload: MarkWatchedIn = MarkWatchedIn(),
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _user_id_from(user)
    updated = series_store.mark_season_watched(uid, season_id, watched=payload.watched)
    return {"season_id": season_id, "watched": payload.watched, "episodes_updated": len(updated)}


@router.post("/episodes/{episode_id}/failure")
async def report_episode_playback_failure(
    episode_id: int,
    payload: PlaybackFailureIn,
    user: Optional[dict] = Depends(get_optional_user),
):
    store = series_store._load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep:
        raise HTTPException(status_code=404, detail="Episode not found")
    series_store.record_series_analytics_event(
        series_id=int(ep["series_id"]),
        season_id=int(ep["season_id"]),
        episode_id=int(episode_id),
        user_id=_user_id_from(user),
        event_type="playback_failure",
    )
    return {"status": "recorded"}


@router.post("/episodes/{episode_id}/favorite")
async def toggle_episode_fav(
    episode_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    is_fav = series_store.toggle_episode_favorite(_user_id_from(user), episode_id)
    return {"episode_id": episode_id, "is_favorite": is_fav}


@router.post("/episodes/{episode_id}/rate")
async def rate_episode_route(
    episode_id: int,
    payload: RatingIn,
    user: Optional[dict] = Depends(get_optional_user),
):
    rec = series_store.rate_episode(_user_id_from(user), episode_id, payload.rating, payload.review)
    return {"episode_id": episode_id, "rating": rec["rating"], "review": rec["review"]}


@router.get("/{series_id}/seasons")
async def get_series_seasons(series_id: int):
    detail = series_store.get_series_detail(series_id, published_only=False)
    if not detail:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"series_id": series_id, "seasons": detail.get("seasons", [])}


@router.get("/{series_id}/seasons/{season_number}")
async def get_series_single_season(
    series_id: int,
    season_number: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    detail = series_store.get_series_detail(series_id, published_only=False)
    if not detail:
        raise HTTPException(status_code=404, detail="Series not found")
    uid = _user_id_from(user)
    store = series_store._load_store()
    sn = next((s for s in detail.get("seasons", []) if int(s.get("season_number", -1)) == int(season_number)), None)
    if not sn:
        if detail.get("tmdb_id") and tmdb_service.is_configured():
            return await get_public_tmdb_season(int(detail["tmdb_id"]), season_number)
        raise HTTPException(status_code=404, detail="Season not found")
    for ep in sn.get("episodes", []):
        ep_id = int(ep["id"])
        prog = store["progress"].get(f"{uid}:{ep_id}")
        ep["progress_seconds"] = prog["progress_seconds"] if prog else 0
        ep["total_seconds"] = prog["total_seconds"] if prog else (ep.get("duration") or 0)
        ep["completed"] = prog["completed"] if prog else False
        ep["is_favorite"] = f"{uid}:{ep_id}" in store["episode_favorites"]
    return sn


@router.get("/{series_id}/progress")
async def get_series_progress_route(
    series_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    prog = series_store.get_user_series_progress(_user_id_from(user), series_id)
    if not prog:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"progress": prog}


@router.get("/{series_id}")
async def get_public_series_detail(
    series_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    detail = series_store.get_series_detail(series_id, published_only=True)
    if not detail:
        raise HTTPException(status_code=404, detail="Series not found or not published")

    uid = _user_id_from(user)
    store = series_store._load_store()
    detail["is_favorite"] = f"{uid}:{series_id}" in store["series_favorites"]
    detail["is_watch_later"] = f"{uid}:{series_id}" in (store.get("series_watch_later") or {})
    sr_rating = (store.get("series_ratings") or {}).get(f"{uid}:{series_id}")
    detail["user_rating"] = sr_rating["rating"] if sr_rating else None

    for sn in detail.get("seasons", []):
        for ep in sn.get("episodes", []):
            ep_id = int(ep["id"])
            prog = store["progress"].get(f"{uid}:{ep_id}")
            ep["progress_seconds"] = prog["progress_seconds"] if prog else 0
            ep["total_seconds"] = prog["total_seconds"] if prog else (ep.get("duration") or 0)
            ep["completed"] = prog["completed"] if prog else False
            ep["is_favorite"] = f"{uid}:{ep_id}" in store["episode_favorites"]
            ep_rating = (store.get("episode_ratings") or {}).get(f"{uid}:{ep_id}")
            ep["user_rating"] = ep_rating["rating"] if ep_rating else None

    detail["user_progress"] = series_store.get_user_series_progress(uid, series_id)
    return {"series": detail}


@router.post("/{series_id}/favorite")
async def toggle_series_fav(
    series_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    is_fav = series_store.toggle_series_favorite(_user_id_from(user), series_id)
    return {"series_id": series_id, "is_favorite": is_fav}


@router.post("/{series_id}/watch-later")
async def toggle_series_watch_later_route(
    series_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    active = series_store.toggle_series_watch_later(_user_id_from(user), series_id)
    return {"series_id": series_id, "is_watch_later": active}


@router.post("/{series_id}/rate")
async def rate_series_route(
    series_id: int,
    payload: RatingIn,
    user: Optional[dict] = Depends(get_optional_user),
):
    rec = series_store.rate_series(_user_id_from(user), series_id, payload.rating, payload.review)
    return {"series_id": series_id, "rating": rec["rating"], "review": rec["review"]}
