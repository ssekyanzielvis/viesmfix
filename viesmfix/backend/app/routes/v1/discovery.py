"""Unified Entertainment Discovery, Availability, Search, Recommendations,
and Availability Notification ("Notify Me") API routes.
"""

from __future__ import annotations

import asyncio
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from app.core.security import RoleChecker, get_current_user, get_optional_user
from app.services import catalog_store, discovery_service, series_store, tmdb_service

router = APIRouter()
_ADMIN_DEPS = [Depends(RoleChecker(["super_admin", "content_admin"]))]


def _uid(user: Optional[dict]) -> str:
    return str(user["sub"]) if user and user.get("sub") else "guest"


def _enrich_tmdb_movie(item: Dict[str, Any], overrides: Dict[str, Dict[str, Any]]) -> Dict[str, Any]:
    tid = item.get("tmdb_id")
    ov = overrides.get(str(tid)) if tid is not None else None
    if ov:
        av = discovery_service.derive_movie_availability(ov)
        return {**item, **av, "in_cms": True, "is_published": bool(ov.get("is_published", False))}
    return {**item, "availability_state": "metadata_only", "is_playable": False, "in_cms": False}


def _enrich_tmdb_series(item: Dict[str, Any], local_by_tmdb: Dict[int, Dict[str, Any]]) -> Dict[str, Any]:
    tid = item.get("tmdb_id")
    loc = local_by_tmdb.get(int(tid)) if tid is not None else None
    if loc:
        pub_eps = loc.get("published_episode_count") or 0
        tot_eps = loc.get("episode_count") or 0
        state = "available" if (tot_eps > 0 and pub_eps >= tot_eps) else ("partially_available" if pub_eps > 0 else "metadata_only")
        return {
            **item,
            "local_series_id": loc["id"],
            "availability_state": state,
            "is_playable": pub_eps > 0,
            "playable_episodes": pub_eps,
            "total_episodes": tot_eps,
            "in_cms": True,
        }
    return {
        **item,
        "local_series_id": None,
        "availability_state": "metadata_only",
        "is_playable": False,
        "playable_episodes": 0,
        "total_episodes": 0,
        "in_cms": False,
    }


# ── Unified Home Feed ─────────────────────────────────────────────────────────

@router.get("/home")
async def get_unified_home(user: Optional[dict] = Depends(get_optional_user)):
    uid = _uid(user)
    overrides = catalog_store.list_all_overrides()
    local_series = series_store.list_series(include_archived=False, published_only=False)
    local_by_tmdb = {int(s["tmdb_id"]): s for s in local_series if s.get("tmdb_id") is not None}

    playable_movies = discovery_service.get_playable_movies()
    playable_series = [
        {**s, "media_type": "tv", "availability_state": "available" if (s.get("published_episode_count", 0) >= max(1, s.get("episode_count", 0))) else "partially_available", "is_playable": True}
        for s in local_series
        if s.get("is_published") and (s.get("published_episode_count") or 0) > 0
    ]
    watch_now = playable_movies[:12] + playable_series[:12]

    coming_soon = discovery_service.get_coming_soon_items()
    continue_watching = series_store.get_continue_watching(uid, limit=12)
    new_episodes = discovery_service.get_recently_published_playable_episodes(limit=12)

    trending_movies, trending_tv, pop_movies, pop_tv, top_movies, top_tv = await asyncio.gather(
        tmdb_service.get_trending_movies("day", 1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        tmdb_service.get_trending_tv("day", 1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        tmdb_service.get_popular_movies(1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        tmdb_service.get_popular_tv(1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        tmdb_service.get_top_rated_movies(1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        tmdb_service.get_top_rated_tv(1) if tmdb_service.is_configured() else asyncio.sleep(0, result={"results": []}),
        return_exceptions=True,
    )

    def _safe_results(res: Any) -> List[Dict[str, Any]]:
        return res.get("results", []) if isinstance(res, dict) else []

    e_trending_m = [_enrich_tmdb_movie(x, overrides) for x in _safe_results(trending_movies)]
    e_trending_tv = [_enrich_tmdb_series(x, local_by_tmdb) for x in _safe_results(trending_tv)]
    e_pop_m = [_enrich_tmdb_movie(x, overrides) for x in _safe_results(pop_movies)]
    e_pop_tv = [_enrich_tmdb_series(x, local_by_tmdb) for x in _safe_results(pop_tv)]
    e_top_m = [_enrich_tmdb_movie(x, overrides) for x in _safe_results(top_movies)]
    e_top_tv = [_enrich_tmdb_series(x, local_by_tmdb) for x in _safe_results(top_tv)]

    trending_today = (e_trending_m[:10] + e_trending_tv[:10])
    featured = [x for x in (watch_now + trending_today) if x.get("background_url") or x.get("poster_url")][:8]

    return {
        "featured": featured,
        "trending_today": trending_today,
        "popular_movies": e_pop_m,
        "popular_series": e_pop_tv,
        "watch_now": watch_now,
        "recently_added": watch_now[:12],
        "continue_watching": continue_watching,
        "coming_soon": coming_soon,
        "top_rated_movies": e_top_m,
        "top_rated_series": e_top_tv,
        "recommended_to_watch": watch_now[:10],
        "recommended_to_discover": (e_top_m[:6] + e_top_tv[:6]),
        "new_episodes": new_episodes,
    }


# ── Movie & Series Details with Availability ──────────────────────────────────

@router.get("/movie/{tmdb_id}")
async def get_unified_movie_detail(tmdb_id: int, user: Optional[dict] = Depends(get_optional_user)):
    uid = _uid(user)
    ov = catalog_store.get_override(tmdb_id) or {}
    av = discovery_service.derive_movie_availability(ov) if ov else {"availability_state": "metadata_only", "is_playable": False}

    tmdb_data: Dict[str, Any] = {}
    similar: List[Dict[str, Any]] = []
    recs: List[Dict[str, Any]] = []
    if tmdb_service.is_configured():
        try:
            tmdb_data, sim_res, rec_res = await asyncio.gather(
                tmdb_service.get_movie_details(tmdb_id),
                tmdb_service.get_movie_similar(tmdb_id),
                tmdb_service.get_movie_recommendations(tmdb_id),
            )
            overrides = catalog_store.list_all_overrides()
            similar = [_enrich_tmdb_movie(x, overrides) for x in sim_res.get("results", [])[:12]]
            recs = [_enrich_tmdb_movie(x, overrides) for x in rec_res.get("results", [])[:12]]
        except Exception:
            pass

    if not tmdb_data and not ov:
        raise HTTPException(status_code=404, detail="Movie not found")

    merged = {**tmdb_data, **{k: v for k, v in ov.items() if v not in (None, "")}}
    merged["tmdb_id"] = tmdb_id
    merged["media_type"] = "movie"
    merged.update(av)
    merged["is_notified"] = discovery_service.is_subscribed_availability(uid, "movie", tmdb_id)
    merged["similar"] = similar
    merged["recommendations"] = recs
    return {"movie": merged}


@router.get("/series/{series_or_tmdb_id}")
async def get_unified_series_detail(
    series_or_tmdb_id: int,
    by_tmdb: bool = False,
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _uid(user)
    local_detail = None
    if by_tmdb:
        sr = series_store.find_series_by_tmdb_id(series_or_tmdb_id)
        if sr:
            local_detail = series_store.get_series_detail(int(sr["id"]), published_only=False)
    else:
        local_detail = series_store.get_series_detail(series_or_tmdb_id, published_only=False)

    store = series_store._load_store()
    if local_detail and local_detail.get("is_published") and not local_detail.get("is_archived"):
        av = discovery_service.derive_series_availability(local_detail)
        local_detail.update(av)
        sid = int(local_detail["id"])
        local_detail["media_type"] = "tv"
        local_detail["is_notified"] = discovery_service.is_subscribed_availability(uid, "tv", sid)
        local_detail["is_favorite"] = f"{uid}:{sid}" in store["series_favorites"]
        local_detail["is_watch_later"] = f"{uid}:{sid}" in (store.get("series_watch_later") or {})
        sr_rating = (store.get("series_ratings") or {}).get(f"{uid}:{sid}")
        local_detail["user_rating"] = sr_rating["rating"] if sr_rating else None
        for sn in local_detail.get("seasons", []):
            for ep in sn.get("episodes", []):
                ep_id = int(ep["id"])
                prog = store["progress"].get(f"{uid}:{ep_id}")
                ep["progress_seconds"] = prog["progress_seconds"] if prog else 0
                ep["total_seconds"] = prog["total_seconds"] if prog else (ep.get("duration") or 0)
                ep["completed"] = prog["completed"] if prog else False
                ep["is_favorite"] = f"{uid}:{ep_id}" in store["episode_favorites"]
                ep_rating = (store.get("episode_ratings") or {}).get(f"{uid}:{ep_id}")
                ep["user_rating"] = ep_rating["rating"] if ep_rating else None
        local_detail["user_progress"] = series_store.get_user_series_progress(uid, sid)
        return {"series": local_detail}

    # Metadata-only TMDB fallback
    tmdb_id = local_detail.get("tmdb_id") if local_detail else series_or_tmdb_id
    if tmdb_id and tmdb_service.is_configured():
        try:
            td = await tmdb_service.get_tv_details(int(tmdb_id))
            tid = int(tmdb_id)
            td["availability_state"] = "metadata_only"
            td["is_playable"] = False
            td["playable_episodes"] = 0
            td["total_episodes"] = td.get("number_of_episodes") or 0
            td["availability_label"] = "Metadata Only — Not Yet Available"
            td["is_notified"] = discovery_service.is_subscribed_availability(uid, "tv", tid)
            td["is_favorite"] = f"{uid}:{tid}" in store["series_favorites"]
            td["is_watch_later"] = f"{uid}:{tid}" in (store.get("series_watch_later") or {})
            sr_rating = (store.get("series_ratings") or {}).get(f"{uid}:{tid}")
            td["user_rating"] = sr_rating["rating"] if sr_rating else None
            return {"series": td}
        except Exception:
            pass

    raise HTTPException(status_code=404, detail="Series not found")


# ── Unified Search ────────────────────────────────────────────────────────────

@router.get("/search")
async def unified_search(
    q: str = Query(..., min_length=1),
    media_type: str = Query("all"),       # 'all' | 'movie' | 'tv'
    availability: str = Query("all"),     # 'all' | 'playable' | 'coming_soon'
    genre: Optional[str] = None,
    year: Optional[int] = None,
    language: Optional[str] = None,
    min_rating: Optional[float] = None,
    page: int = Query(1, ge=1),
):
    overrides = catalog_store.list_all_overrides()
    local_series = series_store.list_series(include_archived=False, published_only=False)
    local_by_tmdb = {int(s["tmdb_id"]): s for s in local_series if s.get("tmdb_id") is not None}

    results: List[Dict[str, Any]] = []
    total_pages = 1

    if tmdb_service.is_configured():
        raw = await tmdb_service.search_multi(q, media_type=media_type, page=page)
        total_pages = raw.get("total_pages", 1)
        for item in raw.get("results", []):
            if item.get("media_type") == "movie":
                results.append(_enrich_tmdb_movie(item, overrides))
            elif item.get("media_type") == "tv":
                results.append(_enrich_tmdb_series(item, local_by_tmdb))

    if availability == "playable":
        results = [r for r in results if r.get("is_playable")]
    elif availability == "coming_soon":
        results = [r for r in results if not r.get("is_playable")]
    if year is not None:
        results = [r for r in results if r.get("release_year") == year]
    if min_rating is not None:
        results = [r for r in results if float(r.get("vote_average") or 0) >= min_rating]
    if language:
        lang_l = language.strip().lower()
        results = [r for r in results if lang_l in str(r.get("original_language") or "").lower()]

    return {"page": page, "total_pages": total_pages, "results": results}


# ── Notify Me Subscriptions ───────────────────────────────────────────────────

class NotifySubscribeIn(BaseModel):
    media_type: str  # 'movie' | 'tv' | 'episode'
    content_id: int
    title: str
    tmdb_id: Optional[int] = None


@router.post("/notify-me")
async def subscribe_notify_me(payload: NotifySubscribeIn, user: Optional[dict] = Depends(get_optional_user)):
    uid = _uid(user)
    sub = discovery_service.subscribe_availability(
        uid, payload.media_type, payload.content_id, payload.title, payload.tmdb_id
    )
    return {"subscribed": True, "subscription": sub}


@router.delete("/notify-me")
async def unsubscribe_notify_me(
    media_type: str,
    content_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    uid = _uid(user)
    removed = discovery_service.unsubscribe_availability(uid, media_type, content_id)
    return {"subscribed": False, "removed": removed}


@router.get("/notify-me/status")
async def notify_me_status(
    media_type: str,
    content_id: int,
    user: Optional[dict] = Depends(get_optional_user),
):
    return {"subscribed": discovery_service.is_subscribed_availability(_uid(user), media_type, content_id)}


# ── Admin Unified Content Discovery & Publication Controls ────────────────────

def _resolve_poster_url(item: Dict[str, Any]) -> str:
    url = (item.get("poster_url") or "").strip()
    if url:
        return url
    path = (item.get("poster_path") or "").strip()
    if not path:
        return ""
    if path.startswith("http://") or path.startswith("https://"):
        return path
    return f"https://image.tmdb.org/t/p/w500/{path.lstrip('/')}"


def _resolve_movie_is_published(ov: Dict[str, Any]) -> bool:
    if ov.get("is_published") is not None:
        return bool(ov.get("is_published"))
    pub_status = str(ov.get("publication_status") or "").lower()
    status_str = str(ov.get("status") or "").upper()
    ia_approved = bool((ov.get("ia_rights") or {}).get("admin_approved"))
    return pub_status == "published" or status_str == "PUBLISHED" or ia_approved


@router.get("/admin/catalog", dependencies=_ADMIN_DEPS)
async def admin_unified_catalog(
    media_type: str = "all",      # 'all' | 'movie' | 'tv'
    availability: str = "all",    # 'all' | 'metadata_only' | 'partially_available' | 'published_playable' | 'uploading' | 'processing'
    publication_status: str = "all",  # 'all' | 'Draft' | 'Published' | 'Archived'
):
    items: List[Dict[str, Any]] = []
    if media_type in ("all", "movie"):
        for ov in catalog_store.list_all_overrides().values():
            if ov.get("is_deleted"):
                continue
            if str(ov.get("media_type", "movie")).lower() in ("tv", "tv_series"):
                continue
            is_pub = _resolve_movie_is_published(ov)
            av = discovery_service.derive_movie_availability(ov)
            items.append({
                "id": ov.get("id"),
                "tmdb_id": ov.get("tmdb_id") or ov.get("id"),
                "media_type": "movie",
                "title": ov.get("title") or "Untitled Movie",
                "poster_url": _resolve_poster_url(ov),
                "is_published": is_pub,
                "publication_status": ov.get("publication_status") or ("Published" if is_pub else "Draft"),
                "allow_public_discovery": ov.get("allow_public_discovery", True),
                "show_in_coming_soon": bool(ov.get("show_in_coming_soon", False)),
                "allow_notifications": bool(ov.get("allow_notifications", True)),
                **av,
            })

    if media_type in ("all", "tv"):
        for sr in series_store.list_series(include_archived=True, published_only=False):
            av = discovery_service.derive_series_availability_fast(sr)
            items.append({
                "id": sr["id"],
                "tmdb_id": sr.get("tmdb_id"),
                "media_type": "tv",
                "title": sr["title"],
                "poster_url": _resolve_poster_url(sr),
                "is_published": bool(sr.get("is_published", False)),
                "publication_status": sr.get("publication_status") or ("Archived" if sr.get("is_archived") else ("Published" if sr.get("is_published") else "Draft")),
                "allow_public_discovery": sr.get("allow_public_discovery", True),
                "show_in_coming_soon": bool(sr.get("show_in_coming_soon", False)),
                "allow_notifications": bool(sr.get("allow_notifications", True)),
                **av,
            })

    if availability != "all":
        items = [x for x in items if x.get("availability_state") == availability]
    if publication_status != "all":
        items = [x for x in items if str(x.get("publication_status", "")).lower() == publication_status.lower()]

    # Sort playable items and movies with active streams first, then by title
    items.sort(
        key=lambda x: (
            1 if x.get("is_playable") else 0,
            1 if x.get("is_published") else 0,
            1 if x.get("media_type") == "movie" else 0,
        ),
        reverse=True,
    )

    return {"items": items, "total": len(items)}


class BulkImportItemIn(BaseModel):
    tmdb_id: int
    media_type: str  # 'movie' | 'tv'
    publish_metadata: bool = True
    show_in_coming_soon: bool = True


class BulkImportTmdbIn(BaseModel):
    items: List[BulkImportItemIn]


@router.post("/admin/bulk-import-tmdb", dependencies=_ADMIN_DEPS)
async def admin_bulk_import_tmdb(payload: BulkImportTmdbIn):
    if not tmdb_service.is_configured():
        raise HTTPException(status_code=503, detail="TMDB_API_KEY is not configured")

    sem = asyncio.Semaphore(3)
    imported: List[Dict[str, Any]] = []
    failed: List[Dict[str, Any]] = []

    async def _import_one(item: BulkImportItemIn) -> None:
        async with sem:
            try:
                if item.media_type == "movie":
                    existing = catalog_store.get_override(item.tmdb_id)
                    if existing:
                        imported.append({"tmdb_id": item.tmdb_id, "media_type": "movie", "status": "already_exists"})
                        return
                    md = await tmdb_service.get_movie_details(item.tmdb_id)
                    catalog_store.upsert_catalog_item(item.tmdb_id, {
                        "id": item.tmdb_id,
                        "tmdb_id": item.tmdb_id,
                        "media_type": "movie",
                        "title": md["title"],
                        "description": md["description"],
                        "poster_url": md["poster_url"],
                        "background_url": md["background_url"],
                        "trailer_url": md["trailer_url"],
                        "genres": md["genres"],
                        "release_year": md["release_year"],
                        "vote_average": md["vote_average"],
                        "is_published": item.publish_metadata,
                        "publication_status": "Published" if item.publish_metadata else "Draft",
                        "video_availability": "unavailable",
                        "show_in_coming_soon": item.show_in_coming_soon,
                        "allow_public_discovery": True,
                    })
                    imported.append({"tmdb_id": item.tmdb_id, "media_type": "movie", "status": "imported", "title": md["title"]})
                else:
                    existing = series_store.find_series_by_tmdb_id(item.tmdb_id)
                    if existing:
                        imported.append({"tmdb_id": item.tmdb_id, "media_type": "tv", "status": "already_exists", "series_id": existing["id"]})
                        return
                    td = await tmdb_service.get_tv_details(item.tmdb_id)
                    res = series_store.upsert_tmdb_series_and_seasons(tmdb_detail=td, season_payloads=[])
                    if item.publish_metadata or item.show_in_coming_soon:
                        series_store.update_series(int(res["series"]["id"]), {
                            "is_published": item.publish_metadata,
                            "show_in_coming_soon": item.show_in_coming_soon,
                            "allow_public_discovery": True,
                        })
                    imported.append({"tmdb_id": item.tmdb_id, "media_type": "tv", "status": "imported", "series_id": res["series"]["id"], "title": td["title"]})
            except Exception as exc:
                failed.append({"tmdb_id": item.tmdb_id, "media_type": item.media_type, "error": str(exc)})

    await asyncio.gather(*[_import_one(i) for i in payload.items])
    return {"imported": imported, "failed": failed}


class PublicationSettingsIn(BaseModel):
    media_type: str  # 'movie' | 'tv'
    content_id: int
    is_published: Optional[bool] = None
    allow_public_discovery: Optional[bool] = None
    show_in_featured: Optional[bool] = None
    show_in_recommendations: Optional[bool] = None
    show_in_coming_soon: Optional[bool] = None
    allow_notifications: Optional[bool] = None
    scheduled_release_at: Optional[str] = None


@router.patch("/admin/publication", dependencies=_ADMIN_DEPS)
async def admin_update_publication_settings(payload: PublicationSettingsIn):
    updates = payload.model_dump(exclude_unset=True, exclude={"media_type", "content_id"})
    if payload.media_type == "movie":
        if "is_published" in updates:
            updates["publication_status"] = "Published" if updates["is_published"] else "Draft"
        updated = catalog_store.upsert_catalog_item(payload.content_id, updates)
        av = discovery_service.derive_movie_availability(updated)
        if av["is_playable"] and updated.get("allow_notifications", True):
            discovery_service.dispatch_availability_notifications("movie", payload.content_id, updated.get("title") or "Movie")
        return {"item": updated, **av}

    updated = series_store.update_series(payload.content_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"item": updated}
