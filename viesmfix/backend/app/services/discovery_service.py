"""Unified Entertainment Availability, Discovery, Recommendations, and
Availability Notification ("Notify Me") Service.

Separates Content Discovery (TMDB metadata) from Content Playback (verified
Cloudflare/authorized video sources + publication + rights approval).
"""

from __future__ import annotations

import json
import os
import threading
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from app.services import catalog_store, series_store

SUBS_PATH = os.path.join(catalog_store.DATA_DIR, "availability_subscriptions.json")
_LOCK = threading.RLock()


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


# ── Canonical Availability Derivation ─────────────────────────────────────────

def derive_movie_availability(movie: Dict[str, Any]) -> Dict[str, Any]:
    """Derive movie availability independently of publication visibility."""
    if movie.get("is_deleted") or movie.get("is_archived"):
        return {
            "availability_state": "archived",
            "is_playable": False,
            "availability_label": "Archived",
        }

    movie_id = movie.get("id") or movie.get("tmdb_id")
    preferred = catalog_store.resolve_preferred_playback_source(movie_id) if movie_id is not None else None
    vid_avail = str(movie.get("video_availability") or "").lower()
    upload_st = str(movie.get("upload_status") or "").lower()
    pub_status = str(movie.get("publication_status") or "").lower()
    status_str = str(movie.get("status") or "").upper()
    ia_approved = bool((movie.get("ia_rights") or {}).get("admin_approved"))
    if movie.get("is_published") is not None:
        is_published = bool(movie.get("is_published"))
    else:
        is_published = pub_status == "published" or status_str == "PUBLISHED" or ia_approved

    if upload_st == "uploading":
        return {
            "availability_state": "uploading",
            "is_playable": False,
            "availability_label": "Uploading Media",
        }
    if upload_st == "processing":
        return {
            "availability_state": "processing",
            "is_playable": False,
            "availability_label": "Processing Stream",
        }

    has_verified_source = bool(preferred and (preferred.get("playback_url") or preferred.get("url"))) or (
        vid_avail in ("available", "ready") and bool(movie.get("video_url") or movie.get("stream_url"))
    )

    if has_verified_source:
        if is_published or pub_status == "published":
            return {
                "availability_state": "published_playable",
                "is_playable": True,
                "availability_label": "Playable Stream Ready",
            }
        return {
            "availability_state": "ready_for_publication",
            "is_playable": False,
            "availability_label": "Stream Ready — Draft",
        }

    if vid_avail == "temporarily_unavailable":
        return {
            "availability_state": "temporarily_unavailable",
            "is_playable": False,
            "availability_label": "Temporarily Unavailable",
        }

    if is_published or pub_status == "published":
        return {
            "availability_state": "metadata_only",
            "is_playable": False,
            "availability_label": "Metadata Only — Coming Soon",
        }

    return {
        "availability_state": "awaiting_upload",
        "is_playable": False,
        "availability_label": "Awaiting Video Upload",
    }


def derive_series_availability_fast(sr: Dict[str, Any]) -> Dict[str, Any]:
    """O(1) series-level availability derivation from pre-aggregated list_series counts."""
    if sr.get("is_archived"):
        return {
            "availability_state": "archived",
            "is_playable": False,
            "playable_episodes": 0,
            "total_episodes": 0,
            "availability_label": "Archived",
        }

    total_eps = int(sr.get("episode_count") or 0)
    playable_eps = int(
        sr.get("playable_episode_count")
        if sr.get("playable_episode_count") is not None
        else (sr.get("published_episode_count") or 0)
    )

    if playable_eps == 0:
        state = "metadata_only"
        label = f"Metadata Only ({total_eps} episodes)" if total_eps > 0 else "Metadata Only — Coming Soon"
    elif playable_eps < total_eps:
        state = "partially_available"
        label = f"{playable_eps} of {total_eps} episodes available"
    else:
        state = "available"
        label = f"All {total_eps} episodes available"

    return {
        "availability_state": state,
        "is_playable": playable_eps > 0,
        "playable_episodes": playable_eps,
        "total_episodes": total_eps,
        "availability_label": label,
    }


def derive_episode_availability(ep: Dict[str, Any]) -> Dict[str, Any]:
    sources = ep.get("video_sources") or []
    return series_store.derive_episode_availability_details(ep, sources)


def derive_series_availability(detail: Dict[str, Any]) -> Dict[str, Any]:
    """Compute series-level availability (`metadata_only` | `partially_available` | `available`)
    and per-season counts (`X of Y episodes available`) from actual episode records.
    """
    if detail.get("is_archived"):
        return {
            "availability_state": "archived",
            "is_playable": False,
            "playable_episodes": 0,
            "total_episodes": 0,
            "availability_label": "Archived",
        }

    total_eps = 0
    playable_eps = 0
    has_coming_soon = False
    for sn in detail.get("seasons") or []:
        sn_total = 0
        sn_playable = 0
        for ep in sn.get("episodes") or []:
            ep_av = derive_episode_availability(ep)
            ep["availability_state"] = ep_av["availability_state"]
            ep["is_playable"] = ep_av["is_playable"]
            ep["availability_label"] = ep_av["availability_label"]
            if ep_av["availability_state"] in ("coming_soon", "upcoming"):
                has_coming_soon = True
            sn_total += 1
            if ep_av["is_playable"]:
                sn_playable += 1
        sn["total_episodes"] = sn_total
        sn["playable_episodes"] = sn_playable
        sn["availability_label"] = f"{sn_playable} of {sn_total} episodes available" if sn_total > 0 else "No episodes yet"
        total_eps += sn_total
        playable_eps += sn_playable

    if playable_eps == 0:
        state = "coming_soon" if has_coming_soon else "metadata_only"
        label = "Coming Soon" if has_coming_soon else "Metadata Only — Not Yet Available"
    elif playable_eps < total_eps:
        state = "partially_available"
        label = f"{playable_eps} of {total_eps} episodes available"
    else:
        state = "available"
        label = f"All {total_eps} episodes available"

    return {
        "availability_state": state,
        "is_playable": playable_eps > 0,
        "playable_episodes": playable_eps,
        "total_episodes": total_eps,
        "availability_label": label,
    }


# ── Availability Notification Subscriptions ("Notify Me") ─────────────────────

def _load_subs() -> List[Dict[str, Any]]:
    with _LOCK:
        os.makedirs(catalog_store.DATA_DIR, exist_ok=True)
        if not os.path.exists(SUBS_PATH):
            return []
        try:
            with open(SUBS_PATH, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            return data if isinstance(data, list) else []
        except Exception:
            return []


def _save_subs(subs: List[Dict[str, Any]]) -> None:
    with _LOCK:
        os.makedirs(catalog_store.DATA_DIR, exist_ok=True)
        tmp = f"{SUBS_PATH}.tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(subs, fh, indent=2)
        os.replace(tmp, SUBS_PATH)


def subscribe_availability(user_id: str, media_type: str, content_id: int, title: str, tmdb_id: Optional[int] = None) -> Dict[str, Any]:
    subs = _load_subs()
    existing = next(
        (s for s in subs if s["user_id"] == user_id and s["media_type"] == media_type and int(s["content_id"]) == int(content_id)),
        None,
    )
    if existing:
        existing["notified_at"] = None
        _save_subs(subs)
        return existing
    rec = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "media_type": media_type,
        "content_id": int(content_id),
        "tmdb_id": tmdb_id,
        "title": title,
        "notified_at": None,
        "created_at": _now_iso(),
    }
    subs.append(rec)
    _save_subs(subs)
    return rec


def unsubscribe_availability(user_id: str, media_type: str, content_id: int) -> bool:
    subs = _load_subs()
    filtered = [
        s for s in subs
        if not (s["user_id"] == user_id and s["media_type"] == media_type and int(s["content_id"]) == int(content_id))
    ]
    if len(filtered) == len(subs):
        return False
    _save_subs(filtered)
    return True


def is_subscribed_availability(user_id: str, media_type: str, content_id: int) -> bool:
    subs = _load_subs()
    return any(
        s["user_id"] == user_id and s["media_type"] == media_type and int(s["content_id"]) == int(content_id) and s.get("notified_at") is None
        for s in subs
    )


def dispatch_availability_notifications(media_type: str, content_id: int, title: str) -> int:
    """Create deduplicated in-app notifications for users subscribed to this content."""
    from app.routes.v1.notifications import IN_MEMORY_NOTIFICATIONS

    subs = _load_subs()
    sent = 0
    now = _now_iso()
    for s in subs:
        if s["media_type"] == media_type and int(s["content_id"]) == int(content_id) and s.get("notified_at") is None:
            IN_MEMORY_NOTIFICATIONS.insert(0, {
                "id": str(uuid.uuid4()),
                "user_id": s["user_id"],
                "type": "availability",
                "title": f"Now Available to Watch: {title}",
                "body": f"{title} is now playable on ViesMFix.",
                "is_read": False,
                "reference_id": str(content_id),
                "data": {"media_type": media_type, "content_id": content_id},
                "created_at": now,
            })
            s["notified_at"] = now
            sent += 1
    if sent > 0:
        _save_subs(subs)
    return sent


# ── Unified Catalog Helpers ───────────────────────────────────────────────────

def get_playable_movies() -> List[Dict[str, Any]]:
    overrides = catalog_store.list_all_overrides()
    playable: List[Dict[str, Any]] = []
    for item in overrides.values():
        if str(item.get("media_type", "movie")).lower() in ("tv", "tv_series"):
            continue
        av = derive_movie_availability(item)
        if av["is_playable"]:
            playable.append({
                **item,
                "tmdb_id": item.get("tmdb_id") or item.get("id"),
                "media_type": "movie",
                **av,
            })
    playable.sort(key=lambda x: str(x.get("updated_at") or x.get("created_at") or ""), reverse=True)
    return playable


def get_coming_soon_items() -> List[Dict[str, Any]]:
    items: List[Dict[str, Any]] = []
    for item in catalog_store.list_all_overrides().values():
        if item.get("show_in_coming_soon") and not item.get("is_deleted") and not item.get("is_archived"):
            av = derive_movie_availability(item)
            if not av["is_playable"]:
                items.append({**item, "media_type": "movie", **av})

    for sr in series_store.list_series(include_archived=False, published_only=True):
        if sr.get("show_in_coming_soon"):
            detail = series_store.get_series_detail(int(sr["id"]), published_only=True)
            av = derive_series_availability(detail) if detail else {"availability_state": "metadata_only", "is_playable": False}
            if not av["is_playable"]:
                items.append({**sr, "media_type": "tv", **av})
    return items


def get_recently_published_playable_episodes(limit: int = 15) -> List[Dict[str, Any]]:
    store = series_store._load_store()
    eps: List[Dict[str, Any]] = []
    for ep in store["episodes"].values():
        sr = store["series"].get(str(ep.get("series_id")))
        sn = store["seasons"].get(str(ep.get("season_id")))
        if not (sr and sn and sr.get("is_published") and not sr.get("is_archived") and sn.get("is_published") and ep.get("is_published")):
            continue
        sources = [s for s in store["video_sources"].values() if int(s["episode_id"]) == int(ep["id"])]
        av = derive_episode_availability({**ep, "video_sources": sources})
        if av["is_playable"]:
            eps.append({
                "episode_id": ep["id"],
                "series_id": sr["id"],
                "series_title": sr["title"],
                "poster_url": sr.get("poster_url") or "",
                "season_number": ep.get("season_number"),
                "episode_number": ep.get("episode_number"),
                "title": ep.get("title"),
                "thumbnail_url": ep.get("thumbnail_url") or sr.get("background_url") or "",
                "updated_at": ep.get("updated_at") or ep.get("created_at"),
            })
    eps.sort(key=lambda x: str(x.get("updated_at") or ""), reverse=True)
    return eps[:limit]
