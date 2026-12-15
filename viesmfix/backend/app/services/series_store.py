"""Persistent store and domain helpers for Series Management & Bulk Episode Uploads.

Provides atomic local persistence (under DATA_DIR/series_store.json) that mirrors
the Supabase PostgreSQL schema in `supabase/series_management_migration.sql`,
filename episode identification, duplicate detection, publication readiness gating,
and non-double-counting series/season/episode analytics aggregation.
"""

from __future__ import annotations

import json
import os
import re
import threading
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple

from app.services.catalog_store import DATA_DIR, STREAMS_DIR

SERIES_STORE_PATH = os.path.join(DATA_DIR, "series_store.json")
EPISODE_STREAMS_DIR = os.path.join(STREAMS_DIR, "episodes")
_STORE_LOCK = threading.RLock()
_STORE_CACHE: Optional[Dict[str, Any]] = None
_STORE_MTIME: float = 0.0

ALLOWED_VIDEO_EXTENSIONS = {".mp4", ".mov", ".mkv", ".webm", ".m3u8"}
ALLOWED_CONTENT_TYPES = {
    "video/mp4",
    "video/quicktime",
    "video/x-matroska",
    "video/webm",
    "application/x-mpegURL",
    "application/vnd.apple.mpegurl",
    "application/octet-stream",
}
MAX_EPISODE_SIZE_BYTES = 20 * 1024 * 1024 * 1024  # 20 GB


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _slugify(value: str) -> str:
    slug = re.sub(r"[^a-zA-Z0-9]+", "-", (value or "").strip().lower()).strip("-")
    return slug or f"item-{uuid.uuid4().hex[:8]}"


def _default_store() -> Dict[str, Any]:
    return {
        "counters": {"series": 1000, "season": 1000, "episode": 1000},
        "series": {},
        "seasons": {},
        "episodes": {},
        "video_sources": {},
        "upload_jobs": {},
        "upload_sessions": {},
        "progress": {},            # key: f"{user_id}:{episode_id}"
        "series_favorites": {},    # key: f"{user_id}:{series_id}"
        "series_watch_later": {},  # key: f"{user_id}:{series_id}"
        "episode_favorites": {},   # key: f"{user_id}:{episode_id}"
        "series_ratings": {},      # key: f"{user_id}:{series_id}"
        "episode_ratings": {},     # key: f"{user_id}:{episode_id}"
        "episode_subtitles": {},   # key: str(episode_id) -> List[Dict]
        "episode_audio_tracks": {},# key: str(episode_id) -> List[Dict]
        "analytics_events": [],    # list of {series_id, season_id, episode_id, user_id, event_type, watch_seconds, created_at}
        "tmdb_import_jobs": {},
        "tmdb_sync_logs": [],
    }


def _load_store() -> Dict[str, Any]:
    global _STORE_CACHE, _STORE_MTIME
    with _STORE_LOCK:
        os.makedirs(DATA_DIR, exist_ok=True)
        if not os.path.exists(SERIES_STORE_PATH):
            if _STORE_CACHE is None:
                _STORE_CACHE = _default_store()
            return _STORE_CACHE
        try:
            mtime = os.path.getmtime(SERIES_STORE_PATH)
            if _STORE_CACHE is not None and mtime == _STORE_MTIME:
                return _STORE_CACHE
            with open(SERIES_STORE_PATH, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            base = _default_store()
            for k, v in base.items():
                if k not in data:
                    data[k] = v
            _STORE_CACHE = data
            _STORE_MTIME = mtime
            return data
        except Exception:
            if _STORE_CACHE is not None:
                return _STORE_CACHE
            return _default_store()


def _save_store(data: Dict[str, Any]) -> None:
    global _STORE_CACHE, _STORE_MTIME
    with _STORE_LOCK:
        os.makedirs(DATA_DIR, exist_ok=True)
        tmp = f"{SERIES_STORE_PATH}.tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(data, fh, separators=(",", ":"), default=str)
        os.replace(tmp, SERIES_STORE_PATH)
        _STORE_CACHE = data
        try:
            _STORE_MTIME = os.path.getmtime(SERIES_STORE_PATH)
        except Exception:
            pass


def _next_id(store: Dict[str, Any], kind: str) -> int:
    val = int(store["counters"].get(kind, 1000)) + 1
    store["counters"][kind] = val
    return val


# ── Filename Episode Identification ───────────────────────────────────────────

_PATTERNS: List[Tuple[re.Pattern[str], str, bool]] = [
    # S01E02, s1e2, S01.E02, S01_E02, S01-E02
    (re.compile(r"[sS](\d{1,3})[\s._-]*[eE](\d{1,4})"), "high", True),
    # Season1_Episode1, Season 1 Episode 02, Season.01.Ep.03
    (re.compile(r"season[\s._-]*(\d{1,3})[\s._-]*(?:episode|ep)[\s._-]*(\d{1,4})", re.I), "high", True),
    # 1x02
    (re.compile(r"(?:^|[\s._-])(\d{1,2})x(\d{1,4})(?:$|[\s._-])", re.I), "high", True),
    # Episode_01, Episode 1, Ep01, Ep_01, E01
    (re.compile(r"(?:^|[\s._-])(?:episode|ep|e)[\s._-]*(\d{1,4})(?:$|[\s._-])", re.I), "medium", False),
    # Leading or standalone number e.g. 01_The_Beginning.mp4
    (re.compile(r"^(\d{1,3})(?:[\s._-]+|$)"), "low", False),
]


def parse_episode_filename(filename: str) -> Dict[str, Any]:
    """Extract season_number, episode_number, and a clean suggested title from a filename."""
    base = os.path.basename(filename or "")
    stem, ext = os.path.splitext(base)

    season_num: Optional[int] = None
    episode_num: Optional[int] = None
    confidence = "uncertain"
    matched_span: Optional[Tuple[int, int]] = None

    for pattern, conf, has_season in _PATTERNS:
        m = pattern.search(stem)
        if m:
            if has_season:
                season_num = int(m.group(1))
                episode_num = int(m.group(2))
            else:
                episode_num = int(m.group(1))
            confidence = conf
            matched_span = m.span()
            break

    # Clean up remaining stem to suggest a readable episode title
    cleaned = stem
    if matched_span:
        cleaned = (stem[: matched_span[0]] + " " + stem[matched_span[1] :]).strip()
    cleaned = re.sub(r"[._-]+", " ", cleaned)
    cleaned = re.sub(r"\b(1080p|720p|480p|2160p|4k|x264|x265|h264|hevc|webrip|bluray|aac)\b", "", cleaned, flags=re.I)
    cleaned = re.sub(r"\s+", " ", cleaned).strip()

    if not cleaned and episode_num is not None:
        cleaned = f"Episode {episode_num}"
    elif not cleaned:
        cleaned = stem or "Untitled Episode"

    return {
        "filename": base,
        "extension": ext.lower(),
        "season_number": season_num,
        "episode_number": episode_num,
        "suggested_title": cleaned,
        "confidence": confidence,
        "needs_review": episode_num is None or confidence in ("low", "uncertain"),
    }


def validate_video_file(filename: str, content_type: Optional[str], size_bytes: Optional[int]) -> Optional[str]:
    ext = os.path.splitext(filename or "")[1].lower()
    if ext and ext not in ALLOWED_VIDEO_EXTENSIONS:
        return f"Unsupported file extension '{ext}'. Allowed: {', '.join(sorted(ALLOWED_VIDEO_EXTENSIONS))}"
    if content_type and content_type not in ALLOWED_CONTENT_TYPES and not content_type.startswith("video/"):
        return f"Unsupported content type '{content_type}'"
    if size_bytes is not None and (size_bytes <= 0 or size_bytes > MAX_EPISODE_SIZE_BYTES):
        return "File size must be between 1 byte and 20 GB"
    return None


# ── Publication Gate ──────────────────────────────────────────────────────────

def can_publish_episode(episode: Dict[str, Any], sources: List[Dict[str, Any]]) -> Tuple[bool, List[str]]:
    """Verify media readiness, required metadata, and rights before publishing an episode."""
    reasons: List[str] = []
    if not (episode.get("title") or "").strip():
        reasons.append("Episode title is required")
    if not episode.get("episode_number") or int(episode["episode_number"]) < 1:
        reasons.append("Valid episode_number >= 1 is required")
    if not episode.get("rights_verified", False):
        reasons.append("Content rights check must be verified before publishing")

    ready_sources = [
        s for s in sources
        if s.get("status") == "ready"
        and (s.get("stream_url") or s.get("hls_url") or s.get("cloudflare_uid") or s.get("r2_object_key"))
    ]
    has_direct_ready = episode.get("upload_status") in ("ready", "published") and bool(episode.get("video_url"))
    if not ready_sources and not has_direct_ready:
        reasons.append("Media is not ready for playback yet")

    return (len(reasons) == 0, reasons)


# ── CRUD Operations ───────────────────────────────────────────────────────────

def list_series(search: Optional[str] = None, include_archived: bool = False, published_only: bool = False) -> List[Dict[str, Any]]:
    store = _load_store()
    items = list(store["series"].values())
    if not include_archived:
        items = [s for s in items if not s.get("is_archived", False)]
    if published_only:
        items = [s for s in items if s.get("is_published", False)]
    if search:
        q = search.strip().lower()
        items = [
            s for s in items
            if q in (s.get("title") or "").lower()
            or q in (s.get("description") or "").lower()
            or any(q in str(g).lower() for g in (s.get("genres") or []))
        ]

    # Single O(N) pass to group seasons and episodes by series_id
    seasons_by_series: Dict[int, int] = {}
    for sn in store["seasons"].values():
        if sn.get("is_archived", False):
            continue
        if published_only and not sn.get("is_published", False):
            continue
        sid = int(sn["tv_series_id"])
        seasons_by_series[sid] = seasons_by_series.get(sid, 0) + 1

    ready_source_ep_ids = {
        int(src["episode_id"])
        for src in store["video_sources"].values()
        if src.get("status") == "ready"
        and (src.get("stream_url") or src.get("hls_url") or src.get("cloudflare_uid") or src.get("r2_object_key"))
    }

    ep_total_by_series: Dict[int, int] = {}
    ep_pub_by_series: Dict[int, int] = {}
    ep_playable_by_series: Dict[int, int] = {}
    for ep in store["episodes"].values():
        if ep.get("is_archived", False):
            continue
        if published_only and not ep.get("is_published", False):
            continue
        sid = int(ep["series_id"])
        ep_total_by_series[sid] = ep_total_by_series.get(sid, 0) + 1
        is_pub = bool(ep.get("is_published", False))
        if is_pub:
            ep_pub_by_series[sid] = ep_pub_by_series.get(sid, 0) + 1
        up = str(ep.get("upload_status") or "draft").lower()
        has_ready = (int(ep["id"]) in ready_source_ep_ids) or (up in ("ready", "published") and bool(ep.get("video_url")))
        if has_ready and is_pub and bool(ep.get("rights_verified", True)):
            ep_playable_by_series[sid] = ep_playable_by_series.get(sid, 0) + 1

    enriched: List[Dict[str, Any]] = []
    for s in items:
        sid = int(s["id"])
        row = dict(s)
        row["season_count"] = seasons_by_series.get(sid, 0)
        row["episode_count"] = ep_total_by_series.get(sid, 0)
        row["published_episode_count"] = ep_pub_by_series.get(sid, 0)
        row["playable_episode_count"] = ep_playable_by_series.get(sid, 0)
        enriched.append(row)

    enriched.sort(key=lambda x: x.get("created_at") or "", reverse=True)
    return enriched


def derive_episode_availability_details(ep: Dict[str, Any], sources: List[Dict[str, Any]]) -> Dict[str, Any]:
    """Derive accurate episode availability state and honest user-facing label (Section 10)."""
    if ep.get("is_archived"):
        return {
            "availability_state": "archived",
            "is_playable": False,
            "availability_label": "Archived",
        }

    override = str(ep.get("availability_override") or "auto").lower()
    if override == "temporarily_unavailable":
        return {
            "availability_state": "temporarily_unavailable",
            "is_playable": False,
            "availability_label": "Temporarily Unavailable",
        }
    if override == "not_available":
        return {
            "availability_state": "metadata_only",
            "is_playable": False,
            "availability_label": "Not Yet Available",
        }
    if override == "coming_soon":
        return {
            "availability_state": "coming_soon",
            "is_playable": False,
            "availability_label": "Coming Soon",
        }

    ready_sources = [
        s for s in sources
        if s.get("status") == "ready"
        and (s.get("stream_url") or s.get("hls_url") or s.get("cloudflare_uid") or s.get("r2_object_key"))
    ]
    up = str(ep.get("upload_status") or "draft").lower()
    has_direct_ready = up in ("ready", "published") and bool(ep.get("video_url"))
    has_ready = bool(ready_sources) or has_direct_ready

    if has_ready and bool(ep.get("is_published", False)) and bool(ep.get("rights_verified", True)):
        primary = next((s for s in ready_sources if s.get("is_primary")), ready_sources[0] if ready_sources else None)
        quality = (primary.get("quality") if primary else None) or ep.get("streaming_quality") or "1080p"
        return {
            "availability_state": "published_playable",
            "is_playable": True,
            "availability_label": "Playable",
            "streaming_quality": quality,
        }

    if up in ("initiated", "uploading"):
        return {
            "availability_state": "uploading",
            "is_playable": False,
            "availability_label": "Uploading Media",
        }
    if up in ("uploaded", "processing"):
        return {
            "availability_state": "processing",
            "is_playable": False,
            "availability_label": "Processing Media",
        }

    today_iso = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    air_date = str(ep.get("air_date") or "").strip()
    if air_date and len(air_date) >= 10 and air_date[:10] > today_iso:
        return {
            "availability_state": "upcoming",
            "is_playable": False,
            "availability_label": f"Upcoming • {air_date[:10]}",
        }

    if ep.get("release_scheduled_at"):
        return {
            "availability_state": "coming_soon",
            "is_playable": False,
            "availability_label": "Coming Soon",
        }

    if has_ready:
        return {
            "availability_state": "ready_for_publication",
            "is_playable": False,
            "availability_label": "Ready (Unpublished)",
        }

    return {
        "availability_state": "metadata_only",
        "is_playable": False,
        "availability_label": "Not Yet Available",
    }


def build_episode_skip_markers(ep: Dict[str, Any]) -> Dict[str, Optional[int]]:
    return {
        "intro_start_sec": ep.get("intro_start_sec"),
        "intro_end_sec": ep.get("intro_end_sec"),
        "recap_start_sec": ep.get("recap_start_sec"),
        "recap_end_sec": ep.get("recap_end_sec"),
        "credits_start_sec": ep.get("credits_start_sec"),
    }


def get_series_detail(series_id: int, published_only: bool = False) -> Optional[Dict[str, Any]]:
    store = _load_store()
    s = store["series"].get(str(series_id))
    if not s:
        return None
    if published_only and (not s.get("is_published", False) or s.get("is_archived", False)):
        return None

    target_sid = int(series_id)
    seasons = [
        dict(sn)
        for sn in store["seasons"].values()
        if int(sn["tv_series_id"]) == target_sid and not sn.get("is_archived", False)
    ]
    if published_only:
        seasons = [sn for sn in seasons if sn.get("is_published", False)]
    # Sort regular seasons 1..N first, or keep season_number order with is_specials flag
    seasons.sort(key=lambda x: int(x.get("season_number", 0)))

    eps_by_season: Dict[int, List[Dict[str, Any]]] = {}
    for ep in store["episodes"].values():
        if int(ep["series_id"]) != target_sid or ep.get("is_archived", False):
            continue
        if published_only and not ep.get("is_published", False):
            continue
        sn_id = int(ep["season_id"])
        eps_by_season.setdefault(sn_id, []).append(dict(ep))

    sources_by_ep: Dict[int, List[Dict[str, Any]]] = {}
    for src in store["video_sources"].values():
        sources_by_ep.setdefault(int(src["episode_id"]), []).append(dict(src))

    subtitles_store = store.get("episode_subtitles") or {}
    audio_store = store.get("episode_audio_tracks") or {}

    total_eps = 0
    playable_eps = 0
    for sn in seasons:
        sn_id = int(sn["id"])
        sn["is_specials"] = int(sn.get("season_number", 0)) == 0
        eps = eps_by_season.get(sn_id, [])
        eps.sort(key=lambda x: (int(x.get("sort_order", 0)), int(x.get("episode_number", 0))))
        sn_playable = 0
        for ep in eps:
            ep_id = int(ep["id"])
            sources = sources_by_ep.get(ep_id, [])
            ep["video_sources"] = sources
            ep["subtitles"] = subtitles_store.get(str(ep_id)) or ep.get("subtitles") or []
            ep["audio_tracks"] = audio_store.get(str(ep_id)) or ep.get("audio_tracks") or [
                {"language_code": "en", "language_label": "Original Audio", "channel_layout": "2.0", "is_default": True}
            ]
            ep["skip_markers"] = build_episode_skip_markers(ep)
            can_pub, reasons = can_publish_episode(ep, sources)
            ep["can_publish"] = can_pub
            ep["publish_blockers"] = reasons
            av = derive_episode_availability_details(ep, sources)
            ep.update(av)
            total_eps += 1
            if av.get("is_playable"):
                playable_eps += 1
                sn_playable += 1
        sn["episodes"] = eps
        sn["episode_count"] = len(eps)
        sn["playable_episode_count"] = sn_playable

    detail = dict(s)
    if not detail.get("content_type"):
        from app.services import tmdb_service
        detail["content_type"] = tmdb_service.resolve_tv_content_type(detail, detail.get("content_type"))
    detail["media_type"] = "tv"
    detail["seasons"] = seasons
    detail["season_count"] = len([sn for sn in seasons if not sn.get("is_specials")]) or len(seasons)
    detail["episode_count"] = total_eps
    detail["playable_episode_count"] = playable_eps
    detail["published_episode_count"] = playable_eps
    return detail


def create_series(payload: Dict[str, Any]) -> Dict[str, Any]:
    from app.services import tmdb_service
    store = _load_store()
    sid = _next_id(store, "series")
    now = _now_iso()
    content_kind = payload.get("content_kind") or "series"
    resolved_ct = tmdb_service.resolve_tv_content_type(
        {**payload, "content_kind": content_kind},
        payload.get("content_type"),
    )
    record = {
        "id": sid,
        "tmdb_id": payload.get("tmdb_id"),
        "media_type": "tv",
        "content_type": resolved_ct,
        "title": payload["title"].strip(),
        "slug": payload.get("slug") or _slugify(payload["title"]),
        "tagline": payload.get("tagline") or "",
        "description": payload.get("description") or payload.get("overview") or "",
        "overview": payload.get("overview") or payload.get("description") or "",
        "status": payload.get("status") or payload.get("tmdb_status") or "Returning Series",
        "tmdb_status": payload.get("tmdb_status") or payload.get("status") or "Returning Series",
        "in_production": bool(payload.get("in_production", True)),
        "poster_url": payload.get("poster_url") or payload.get("poster_path") or "",
        "background_url": payload.get("background_url") or payload.get("backdrop_path") or payload.get("banner_url") or "",
        "banner_url": payload.get("banner_url") or payload.get("background_url") or "",
        "trailer_url": payload.get("trailer_url") or "",
        "videos": payload.get("videos") or [],
        "images": payload.get("images") or {},
        "genres": payload.get("genres") or [],
        "languages": payload.get("languages") or ([payload["language"]] if payload.get("language") else ["English"]),
        "language": payload.get("language") or "English",
        "country": payload.get("country") or "US",
        "origin_country": payload.get("origin_country") or [payload.get("country") or "US"],
        "release_year": payload.get("release_year"),
        "first_air_date": payload.get("first_air_date"),
        "last_air_date": payload.get("last_air_date"),
        "next_episode_to_air": payload.get("next_episode_to_air"),
        "episode_run_time": payload.get("episode_run_time") or [],
        "created_by": payload.get("created_by") or [],
        "networks": payload.get("networks") or [],
        "production_companies": payload.get("production_companies") or [],
        "external_ids": payload.get("external_ids") or {},
        "cast_crew": payload.get("cast_crew") or [],
        "content_rating": payload.get("content_rating") or "TV-14",
        "streaming_quality": payload.get("streaming_quality") or "HD",
        "content_kind": content_kind,
        "is_featured": bool(payload.get("is_featured", False)),
        "is_premium": bool(payload.get("is_premium", False)),
        "is_published": bool(payload.get("is_published", False)),
        "publication_status": "Published" if payload.get("is_published") else "Draft",
        "is_archived": False,
        "rights_verified": bool(payload.get("rights_verified", True)),
        "admin_locked_fields": payload.get("admin_locked_fields") or [],
        "created_at": now,
        "updated_at": now,
    }
    store["series"][str(sid)] = record
    _save_store(store)
    return record


def update_series(series_id: int, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    store = _load_store()
    key = str(series_id)
    if key not in store["series"]:
        return None
    rec = store["series"][key]
    for k, v in updates.items():
        if v is not None and k != "id":
            rec[k] = v
    if "is_published" in updates and updates["is_published"] is not None:
        rec["publication_status"] = "Published" if rec["is_published"] else "Draft"
    if rec.get("is_archived"):
        rec["is_published"] = False
        rec["publication_status"] = "Archived"
    rec["updated_at"] = _now_iso()
    _save_store(store)
    return rec


def delete_series(series_id: int) -> bool:
    store = _load_store()
    key = str(series_id)
    if key not in store["series"]:
        return False
    del store["series"][key]
    season_ids = [k for k, v in store["seasons"].items() if int(v["tv_series_id"]) == int(series_id)]
    for sk in season_ids:
        del store["seasons"][sk]
    ep_ids = [k for k, v in store["episodes"].items() if int(v["series_id"]) == int(series_id)]
    for ek in ep_ids:
        del store["episodes"][ek]
        src_ids = [sk for sk, sv in store["video_sources"].items() if str(sv["episode_id"]) == ek]
        for srk in src_ids:
            del store["video_sources"][srk]
    _save_store(store)
    return True


def create_season(series_id: int, payload: Dict[str, Any]) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    store = _load_store()
    if str(series_id) not in store["series"]:
        return None, "Series not found"
    season_num = int(payload["season_number"])
    for sn in store["seasons"].values():
        if int(sn["tv_series_id"]) == int(series_id) and int(sn["season_number"]) == season_num and not sn.get("is_archived", False):
            return None, f"Season {season_num} already exists for this series"

    sn_id = _next_id(store, "season")
    now = _now_iso()
    record = {
        "id": sn_id,
        "tv_series_id": int(series_id),
        "season_number": season_num,
        "is_specials": season_num == 0,
        "title": payload.get("title") or ("Specials" if season_num == 0 else f"Season {season_num}"),
        "description": payload.get("description") or "",
        "poster_url": payload.get("poster_url") or "",
        "air_date": payload.get("air_date"),
        "vote_average": payload.get("vote_average") or 0.0,
        "images": payload.get("images") or [],
        "tmdb_season_id": payload.get("tmdb_season_id"),
        "is_published": bool(payload.get("is_published", False)),
        "publication_status": "Published" if payload.get("is_published") else "Draft",
        "is_archived": False,
        "admin_locked_fields": payload.get("admin_locked_fields") or [],
        "created_at": now,
        "updated_at": now,
    }
    store["seasons"][str(sn_id)] = record
    _save_store(store)
    return record, None


def update_season(season_id: int, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    store = _load_store()
    key = str(season_id)
    if key not in store["seasons"]:
        return None
    rec = store["seasons"][key]
    for k, v in updates.items():
        if v is not None and k != "id":
            rec[k] = v
    if "is_published" in updates and updates["is_published"] is not None:
        rec["publication_status"] = "Published" if rec["is_published"] else "Draft"
    rec["updated_at"] = _now_iso()
    _save_store(store)
    return rec


def publish_season(season_id: int, publish: bool) -> Dict[str, Any]:
    store = _load_store()
    sn = store["seasons"].get(str(season_id))
    if not sn:
        return {"error": "Season not found"}

    eps = [ep for ep in store["episodes"].values() if int(ep["season_id"]) == int(season_id) and not ep.get("is_archived", False)]
    published_ids: List[int] = []
    skipped: List[Dict[str, Any]] = []

    for ep in eps:
        ep_id = int(ep["id"])
        if not publish:
            ep["is_published"] = False
            ep["publication_status"] = "Draft"
            if ep.get("upload_status") == "published":
                ep["upload_status"] = "ready"
            ep["updated_at"] = _now_iso()
            published_ids.append(ep_id)
        else:
            sources = [s for s in store["video_sources"].values() if int(s["episode_id"]) == ep_id]
            ok, reasons = can_publish_episode(ep, sources)
            if ok:
                ep["is_published"] = True
                ep["publication_status"] = "Published"
                ep["upload_status"] = "published"
                ep["updated_at"] = _now_iso()
                published_ids.append(ep_id)
            else:
                skipped.append({"episode_id": ep_id, "episode_number": ep.get("episode_number"), "reasons": reasons})

    sn["is_published"] = bool(publish and (len(published_ids) > 0 or len(eps) == 0))
    sn["publication_status"] = "Published" if sn["is_published"] else "Draft"
    sn["updated_at"] = _now_iso()
    _save_store(store)
    return {"season": sn, "updated_episode_ids": published_ids, "skipped_episodes": skipped}


def delete_season(season_id: int) -> bool:
    store = _load_store()
    key = str(season_id)
    if key not in store["seasons"]:
        return False
    del store["seasons"][key]
    ep_ids = [k for k, v in store["episodes"].items() if int(v["season_id"]) == int(season_id)]
    for ek in ep_ids:
        del store["episodes"][ek]
        src_ids = [sk for sk, sv in store["video_sources"].items() if str(sv["episode_id"]) == ek]
        for srk in src_ids:
            del store["video_sources"][srk]
    _save_store(store)
    return True


def _episode_has_media(ep: Dict[str, Any]) -> bool:
    return (
        ep.get("upload_status") in ("uploading", "uploaded", "processing", "ready", "published")
        or bool(ep.get("video_url"))
    )


def detect_duplicate_episodes(season_id: int, episode_numbers: List[int]) -> List[Dict[str, Any]]:
    store = _load_store()
    existing_by_num = {
        int(ep["episode_number"]): ep
        for ep in store["episodes"].values()
        if int(ep["season_id"]) == int(season_id)
        and not ep.get("is_archived", False)
        and _episode_has_media(ep)
    }
    conflicts: List[Dict[str, Any]] = []
    seen_in_batch: Dict[int, int] = {}
    for idx, num in enumerate(episode_numbers):
        if num in seen_in_batch:
            conflicts.append({
                "index": idx,
                "episode_number": num,
                "reason": f"Duplicate episode number {num} within the same batch (also at item {seen_in_batch[num] + 1})",
            })
        else:
            seen_in_batch[num] = idx
        if num in existing_by_num:
            conflicts.append({
                "index": idx,
                "episode_number": num,
                "existing_episode_id": existing_by_num[num]["id"],
                "existing_title": existing_by_num[num]["title"],
                "reason": f"Episode {num} already has uploaded media ({existing_by_num[num]['title']})",
            })
    return conflicts


def create_episode(series_id: int, season_id: int, payload: Dict[str, Any], allow_overwrite: bool = False) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    store = _load_store()
    if str(series_id) not in store["series"]:
        return None, "Series not found"
    sn = store["seasons"].get(str(season_id))
    if not sn or int(sn["tv_series_id"]) != int(series_id):
        return None, "Season not found for this series"

    ep_num = int(payload["episode_number"])
    existing = next(
        (
            ep for ep in store["episodes"].values()
            if int(ep["season_id"]) == int(season_id)
            and int(ep["episode_number"]) == ep_num
            and not ep.get("is_archived", False)
        ),
        None,
    )
    now = _now_iso()
    if existing and _episode_has_media(existing) and not allow_overwrite:
        return None, f"Episode {ep_num} already has uploaded media in this season"

    if existing:
        ep_id = int(existing["id"])
        rec = existing
        # Preserve existing TMDB metadata if incoming upload only has generic filename/empty fields
        if payload.get("title") and (not rec.get("title") or allow_overwrite):
            rec["title"] = payload["title"].strip()
        if payload.get("description"):
            rec["description"] = payload["description"]
        if payload.get("thumbnail_url"):
            rec["thumbnail_url"] = payload["thumbnail_url"]
        if payload.get("duration") is not None:
            rec["duration"] = payload["duration"]
        if payload.get("air_date"):
            rec["air_date"] = payload["air_date"]
        rec["rights_verified"] = bool(payload.get("rights_verified", rec.get("rights_verified", True)))
        rec["updated_at"] = now
    else:
        ep_id = _next_id(store, "episode")
        thumb = payload.get("thumbnail_url") or payload.get("still_url") or ""
        rec = {
            "id": ep_id,
            "series_id": int(series_id),
            "season_id": int(season_id),
            "season_number": int(sn["season_number"]),
            "episode_number": ep_num,
            "sort_order": int(payload.get("sort_order") if payload.get("sort_order") is not None else ep_num),
            "title": (payload.get("title") or f"Episode {ep_num}").strip(),
            "slug": payload.get("slug") or _slugify(f"{sn['season_number']}-{ep_num}-{payload.get('title', 'ep')}"),
            "description": payload.get("description") or "",
            "duration": payload.get("duration"),
            "thumbnail_url": thumb,
            "still_url": payload.get("still_url") or thumb,
            "video_url": payload.get("video_url") or "",
            "air_date": payload.get("air_date"),
            "production_code": payload.get("production_code") or "",
            "vote_average": payload.get("vote_average") or 0.0,
            "vote_count": payload.get("vote_count") or 0,
            "guest_stars": payload.get("guest_stars") or [],
            "crew": payload.get("crew") or [],
            "directors": payload.get("directors") or [],
            "writers": payload.get("writers") or [],
            "intro_start_sec": payload.get("intro_start_sec"),
            "intro_end_sec": payload.get("intro_end_sec"),
            "recap_start_sec": payload.get("recap_start_sec"),
            "recap_end_sec": payload.get("recap_end_sec"),
            "credits_start_sec": payload.get("credits_start_sec"),
            "availability_override": payload.get("availability_override") or "auto",
            "release_scheduled_at": payload.get("release_scheduled_at"),
            "tmdb_episode_id": payload.get("tmdb_episode_id"),
            "upload_status": payload.get("upload_status") or "draft",
            "publication_status": "Draft",
            "is_published": False,
            "is_archived": False,
            "rights_verified": bool(payload.get("rights_verified", True)),
            "is_premium": bool(payload.get("is_premium", False)),
            "admin_locked_fields": payload.get("admin_locked_fields") or [],
            "created_at": now,
            "updated_at": now,
        }
        store["episodes"][str(ep_id)] = rec

    _save_store(store)
    return rec, None


def update_episode(episode_id: int, updates: Dict[str, Any]) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    store = _load_store()
    key = str(episode_id)
    if key not in store["episodes"]:
        return None, "Episode not found"
    rec = store["episodes"][key]

    if "episode_number" in updates and updates["episode_number"] is not None:
        new_num = int(updates["episode_number"])
        conflict = next(
            (
                ep for ep in store["episodes"].values()
                if int(ep["season_id"]) == int(rec["season_id"])
                and int(ep["episode_number"]) == new_num
                and int(ep["id"]) != int(episode_id)
                and not ep.get("is_archived", False)
            ),
            None,
        )
        if conflict:
            return None, f"Episode number {new_num} already exists in this season"

    for k, v in updates.items():
        if v is not None and k not in ("id", "is_published", "publication_status"):
            rec[k] = v
    rec["updated_at"] = _now_iso()
    _save_store(store)
    return rec, None


def reorder_episodes(season_id: int, episode_ids: List[int], renumber: bool = False) -> List[Dict[str, Any]]:
    store = _load_store()
    updated: List[Dict[str, Any]] = []
    now = _now_iso()
    for idx, ep_id in enumerate(episode_ids, start=1):
        rec = store["episodes"].get(str(ep_id))
        if rec and int(rec["season_id"]) == int(season_id):
            rec["sort_order"] = idx
            if renumber:
                rec["episode_number"] = idx
            rec["updated_at"] = now
            updated.append(rec)
    _save_store(store)
    return updated


def publish_episode(episode_id: int, publish: bool) -> Tuple[Optional[Dict[str, Any]], List[str]]:
    store = _load_store()
    rec = store["episodes"].get(str(episode_id))
    if not rec:
        return None, ["Episode not found"]

    if not publish:
        rec["is_published"] = False
        rec["publication_status"] = "Draft"
        if rec.get("upload_status") == "published":
            rec["upload_status"] = "ready"
        rec["updated_at"] = _now_iso()
        _save_store(store)
        return rec, []

    sources = [s for s in store["video_sources"].values() if int(s["episode_id"]) == int(episode_id)]
    ok, reasons = can_publish_episode(rec, sources)
    if not ok:
        return None, reasons

    rec["is_published"] = True
    rec["publication_status"] = "Published"
    rec["upload_status"] = "published"
    rec["updated_at"] = _now_iso()
    _save_store(store)
    return rec, []


def delete_episode(episode_id: int) -> bool:
    store = _load_store()
    key = str(episode_id)
    if key not in store["episodes"]:
        return False
    del store["episodes"][key]
    for sk in [k for k, v in store["video_sources"].items() if int(v["episode_id"]) == int(episode_id)]:
        del store["video_sources"][sk]
    _save_store(store)
    return True


# ── Upload Jobs & Sessions ────────────────────────────────────────────────────

def create_upload_job(series_id: int, season_id: int, total_files: int, created_by: Optional[str]) -> Dict[str, Any]:
    store = _load_store()
    job_id = str(uuid.uuid4())
    now = _now_iso()
    job = {
        "id": job_id,
        "series_id": int(series_id),
        "season_id": int(season_id),
        "created_by": created_by,
        "total_files": total_files,
        "completed_files": 0,
        "failed_files": 0,
        "status": "created",
        "session_ids": [],
        "created_at": now,
        "updated_at": now,
    }
    store["upload_jobs"][job_id] = job
    _save_store(store)
    return job


def register_upload_session(
    *,
    job_id: str,
    episode_id: int,
    filename: str,
    content_type: str,
    size_bytes: Optional[int],
    provider: str,
    upload_url: str,
    cloudflare_uid: Optional[str] = None,
    r2_object_key: Optional[str] = None,
    stream_url: Optional[str] = None,
) -> Dict[str, Any]:
    store = _load_store()
    session_id = str(uuid.uuid4())
    source_id = str(uuid.uuid4())
    now = _now_iso()

    session = {
        "id": session_id,
        "upload_job_id": job_id,
        "episode_id": int(episode_id),
        "filename": os.path.basename(filename),
        "content_type": content_type,
        "size_bytes": size_bytes,
        "provider": provider,
        "upload_url": upload_url,
        "cloudflare_uid": cloudflare_uid,
        "r2_object_key": r2_object_key,
        "stream_url": stream_url,
        "status": "initiated",
        "error_message": None,
        "created_at": now,
        "updated_at": now,
    }
    store["upload_sessions"][session_id] = session

    source = {
        "id": source_id,
        "episode_id": int(episode_id),
        "source_type": provider,
        "cloudflare_uid": cloudflare_uid,
        "r2_object_key": r2_object_key,
        "stream_url": stream_url,
        "hls_url": stream_url if (stream_url and ".m3u8" in stream_url) else None,
        "quality": "1080p",
        "format": os.path.splitext(filename)[1].lstrip(".").lower() or "mp4",
        "size_bytes": size_bytes,
        "is_primary": True,
        "status": "initiated",
        "error_message": None,
        "created_at": now,
        "updated_at": now,
    }
    store["video_sources"][source_id] = source
    session["source_id"] = source_id

    ep = store["episodes"].get(str(episode_id))
    if ep:
        ep["upload_status"] = "initiated"
        ep["updated_at"] = now

    job = store["upload_jobs"].get(job_id)
    if job:
        job.setdefault("session_ids", []).append(session_id)
        job["status"] = "uploading"
        job["updated_at"] = now

    _save_store(store)
    return session


def update_upload_session_status(
    session_id: str,
    status: str,
    *,
    stream_url: Optional[str] = None,
    hls_url: Optional[str] = None,
    duration_seconds: Optional[int] = None,
    error_message: Optional[str] = None,
) -> Optional[Dict[str, Any]]:
    store = _load_store()
    session = store["upload_sessions"].get(session_id)
    if not session:
        return None
    now = _now_iso()
    session["status"] = status
    if stream_url:
        session["stream_url"] = stream_url
    if error_message is not None:
        session["error_message"] = error_message
    session["updated_at"] = now

    source_id = session.get("source_id")
    if source_id and source_id in store["video_sources"]:
        src = store["video_sources"][source_id]
        src["status"] = status
        if stream_url:
            src["stream_url"] = stream_url
        if hls_url:
            src["hls_url"] = hls_url
        if duration_seconds is not None:
            src["duration_seconds"] = duration_seconds
        if error_message is not None:
            src["error_message"] = error_message
        src["updated_at"] = now

    ep = store["episodes"].get(str(session["episode_id"]))
    if ep:
        ep["upload_status"] = status
        if stream_url:
            ep["video_url"] = stream_url
        if duration_seconds is not None:
            ep["duration"] = duration_seconds
        ep["updated_at"] = now

    job = store["upload_jobs"].get(session.get("upload_job_id", ""))
    if job:
        sessions = [store["upload_sessions"][sid] for sid in job.get("session_ids", []) if sid in store["upload_sessions"]]
        job["completed_files"] = sum(1 for s in sessions if s["status"] == "ready")
        job["failed_files"] = sum(1 for s in sessions if s["status"] == "failed")
        if job["completed_files"] == len(sessions) and sessions:
            job["status"] = "completed"
        elif job["failed_files"] > 0 and (job["completed_files"] + job["failed_files"] == len(sessions)):
            job["status"] = "partial_failure" if job["completed_files"] > 0 else "failed"
        elif any(s["status"] in ("uploaded", "processing") for s in sessions):
            job["status"] = "processing"
        job["updated_at"] = now

    _save_store(store)
    return session


def get_upload_job(job_id: str) -> Optional[Dict[str, Any]]:
    store = _load_store()
    job = store["upload_jobs"].get(job_id)
    if not job:
        return None
    sessions = [store["upload_sessions"][sid] for sid in job.get("session_ids", []) if sid in store["upload_sessions"]]
    out = dict(job)
    out["sessions"] = sessions
    return out


# ── Progress, Favorites, Playback & Analytics ─────────────────────────────────

def upsert_episode_progress(
    user_id: str,
    episode_id: int,
    progress_seconds: int,
    total_seconds: int,
    completed: bool,
    watch_delta_seconds: Optional[int] = None,
) -> Optional[Dict[str, Any]]:
    """Upsert episode playback progress with scrub-protected completion threshold (Section 25/28).
    Immediately scrubbing to 95% saves the resume point (`progress_seconds`),
    but only marks `completed = True` once `actual_watched_seconds` reaches the realistic
    watch threshold (or if explicitly marked watched / short clip <= 120s).
    """
    store = _load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep:
        return None
    now = _now_iso()
    key = f"{user_id}:{episode_id}"
    prev = store["progress"].get(key)
    prev_pos = int(prev.get("progress_seconds", 0)) if prev else 0
    prev_actual = int(prev.get("actual_watched_seconds", 0)) if prev else 0

    raw_delta = max(0, int(progress_seconds) - prev_pos)
    if watch_delta_seconds is not None and watch_delta_seconds >= 0:
        realistic_delta = min(int(watch_delta_seconds), 120)
    else:
        # Cap unverified jumps (> 90s in a single heartbeat) to a single 15s heartbeat credit
        realistic_delta = raw_delta if raw_delta <= 90 else 15

    actual_watched = prev_actual + realistic_delta
    tot = int(total_seconds or ep.get("duration") or 0)
    reached_end = tot > 0 and int(progress_seconds) >= int(tot * 0.9)
    min_watch_required = min(max(30, int(tot * 0.40)), 900) if tot > 120 else max(5, int(tot * 0.50))
    already_done = bool(prev and (prev.get("completed") or prev.get("marked_watched_manually")))
    genuine_complete = already_done or (
        (completed or reached_end)
        and (tot <= 120 or actual_watched >= min_watch_required or raw_delta <= max(120, int(tot * 0.5)))
    )

    rec = {
        "user_id": user_id,
        "series_id": int(ep["series_id"]),
        "season_id": int(ep["season_id"]),
        "episode_id": int(episode_id),
        "progress_seconds": int(progress_seconds),
        "total_seconds": tot,
        "actual_watched_seconds": actual_watched,
        "completed": bool(genuine_complete),
        "marked_watched_manually": bool(prev.get("marked_watched_manually", False)) if prev else False,
        "watched_at": now,
    }
    store["progress"][key] = rec

    store["analytics_events"].append({
        "series_id": int(ep["series_id"]),
        "season_id": int(ep["season_id"]),
        "episode_id": int(episode_id),
        "user_id": user_id,
        "event_type": "episode_complete" if rec["completed"] and not already_done else "episode_progress",
        "watch_seconds": min(realistic_delta, 3600),
        "created_at": now,
    })
    _save_store(store)
    return rec


def mark_episode_watched(user_id: str, episode_id: int, watched: bool = True) -> Optional[Dict[str, Any]]:
    store = _load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep:
        return None
    now = _now_iso()
    key = f"{user_id}:{episode_id}"
    tot = int(ep.get("duration") or 1800)
    if not watched:
        rec = {
            "user_id": user_id,
            "series_id": int(ep["series_id"]),
            "season_id": int(ep["season_id"]),
            "episode_id": int(episode_id),
            "progress_seconds": 0,
            "total_seconds": tot,
            "actual_watched_seconds": 0,
            "completed": False,
            "marked_watched_manually": False,
            "watched_at": now,
        }
    else:
        rec = {
            "user_id": user_id,
            "series_id": int(ep["series_id"]),
            "season_id": int(ep["season_id"]),
            "episode_id": int(episode_id),
            "progress_seconds": tot,
            "total_seconds": tot,
            "actual_watched_seconds": tot,
            "completed": True,
            "marked_watched_manually": True,
            "watched_at": now,
        }
    store["progress"][key] = rec
    _save_store(store)
    return rec


def mark_season_watched(user_id: str, season_id: int, watched: bool = True) -> List[Dict[str, Any]]:
    store = _load_store()
    eps = [ep for ep in store["episodes"].values() if int(ep["season_id"]) == int(season_id) and not ep.get("is_archived", False)]
    updated: List[Dict[str, Any]] = []
    for ep in eps:
        res = mark_episode_watched(user_id, int(ep["id"]), watched=watched)
        if res:
            updated.append(res)
    return updated


def record_series_analytics_event(
    *,
    series_id: int,
    season_id: Optional[int],
    episode_id: Optional[int],
    user_id: Optional[str],
    event_type: str,
    watch_seconds: int = 0,
) -> None:
    store = _load_store()
    store["analytics_events"].append({
        "series_id": int(series_id),
        "season_id": int(season_id) if season_id is not None else None,
        "episode_id": int(episode_id) if episode_id is not None else None,
        "user_id": user_id or "anonymous",
        "event_type": event_type,
        "watch_seconds": int(watch_seconds),
        "created_at": _now_iso(),
    })
    _save_store(store)


def toggle_series_favorite(user_id: str, series_id: int) -> bool:
    store = _load_store()
    key = f"{user_id}:{series_id}"
    if key in store["series_favorites"]:
        del store["series_favorites"][key]
        is_fav = False
    else:
        store["series_favorites"][key] = {"user_id": user_id, "series_id": int(series_id), "created_at": _now_iso()}
        is_fav = True
    _save_store(store)
    return is_fav


def toggle_series_watch_later(user_id: str, series_id: int) -> bool:
    store = _load_store()
    wl = store.setdefault("series_watch_later", {})
    key = f"{user_id}:{series_id}"
    if key in wl:
        del wl[key]
        active = False
    else:
        wl[key] = {"user_id": user_id, "series_id": int(series_id), "created_at": _now_iso()}
        active = True
    _save_store(store)
    return active


def toggle_episode_favorite(user_id: str, episode_id: int) -> bool:
    store = _load_store()
    key = f"{user_id}:{episode_id}"
    if key in store["episode_favorites"]:
        del store["episode_favorites"][key]
        is_fav = False
    else:
        store["episode_favorites"][key] = {"user_id": user_id, "episode_id": int(episode_id), "created_at": _now_iso()}
        is_fav = True
    _save_store(store)
    return is_fav


def rate_series(user_id: str, series_id: int, rating: int, review: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    ratings = store.setdefault("series_ratings", {})
    key = f"{user_id}:{series_id}"
    rec = {
        "user_id": user_id,
        "series_id": int(series_id),
        "rating": max(1, min(10, int(rating))),
        "review": review or "",
        "updated_at": _now_iso(),
    }
    ratings[key] = rec
    _save_store(store)
    return rec


def rate_episode(user_id: str, episode_id: int, rating: int, review: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    ratings = store.setdefault("episode_ratings", {})
    key = f"{user_id}:{episode_id}"
    rec = {
        "user_id": user_id,
        "episode_id": int(episode_id),
        "rating": max(1, min(10, int(rating))),
        "review": review or "",
        "updated_at": _now_iso(),
    }
    ratings[key] = rec
    _save_store(store)
    return rec


def upsert_episode_subtitles(episode_id: int, subtitles: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    store = _load_store()
    sub_store = store.setdefault("episode_subtitles", {})
    cleaned = [
        {
            "id": s.get("id") or str(uuid.uuid4()),
            "episode_id": int(episode_id),
            "language_code": (s.get("language_code") or "en").strip().lower(),
            "language_label": (s.get("language_label") or "English").strip(),
            "format": (s.get("format") or "vtt").strip().lower(),
            "subtitle_url": (s.get("subtitle_url") or "").strip(),
            "is_default": bool(s.get("is_default", idx == 0)),
        }
        for idx, s in enumerate(subtitles or [])
        if (s.get("subtitle_url") or "").strip()
    ]
    sub_store[str(episode_id)] = cleaned
    _save_store(store)
    return cleaned


def upsert_episode_audio_tracks(episode_id: int, audio_tracks: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    store = _load_store()
    aud_store = store.setdefault("episode_audio_tracks", {})
    cleaned = [
        {
            "id": a.get("id") or str(uuid.uuid4()),
            "episode_id": int(episode_id),
            "language_code": (a.get("language_code") or "en").strip().lower(),
            "language_label": (a.get("language_label") or "English").strip(),
            "channel_layout": (a.get("channel_layout") or "2.0").strip(),
            "codec": (a.get("codec") or "aac").strip(),
            "is_default": bool(a.get("is_default", idx == 0)),
        }
        for idx, a in enumerate(audio_tracks or [])
    ]
    aud_store[str(episode_id)] = cleaned
    _save_store(store)
    return cleaned


def get_ordered_series_episodes(series_id: int, published_only: bool = True, include_specials: bool = False) -> List[Dict[str, Any]]:
    detail = get_series_detail(series_id, published_only=published_only)
    if not detail:
        return []
    ordered: List[Dict[str, Any]] = []
    for sn in detail.get("seasons", []):
        if not include_specials and int(sn.get("season_number", 0)) == 0:
            continue
        for ep in sn.get("episodes", []):
            ordered.append(ep)
    return ordered


def get_adjacent_episodes(series_id: int, episode_id: int, published_only: bool = True) -> Dict[str, Optional[Dict[str, Any]]]:
    store = _load_store()
    curr = store["episodes"].get(str(episode_id))
    in_specials = bool(curr and int(curr.get("season_number", 1)) == 0)
    ordered = get_ordered_series_episodes(series_id, published_only=published_only, include_specials=in_specials)
    prev_ep = None
    next_ep = None
    for idx, item in enumerate(ordered):
        if int(item["id"]) == int(episode_id):
            if idx > 0:
                p = ordered[idx - 1]
                prev_ep = {
                    "id": p["id"],
                    "series_id": p["series_id"],
                    "season_id": p["season_id"],
                    "season_number": p["season_number"],
                    "episode_number": p["episode_number"],
                    "title": p["title"],
                    "thumbnail_url": p.get("thumbnail_url") or "",
                    "duration": p.get("duration"),
                    "is_playable": p.get("is_playable", True),
                }
            if idx + 1 < len(ordered):
                n = ordered[idx + 1]
                next_ep = {
                    "id": n["id"],
                    "series_id": n["series_id"],
                    "season_id": n["season_id"],
                    "season_number": n["season_number"],
                    "episode_number": n["episode_number"],
                    "title": n["title"],
                    "thumbnail_url": n.get("thumbnail_url") or "",
                    "duration": n.get("duration"),
                    "is_playable": n.get("is_playable", True),
                }
            break
    return {"previous_episode": prev_ep, "next_episode": next_ep}


def get_episode_detail(episode_id: int, user_id: Optional[str] = None, published_only: bool = False) -> Optional[Dict[str, Any]]:
    store = _load_store()
    ep = store["episodes"].get(str(episode_id))
    if not ep or ep.get("is_archived"):
        return None
    if published_only and not ep.get("is_published"):
        return None
    detail = get_series_detail(int(ep["series_id"]), published_only=published_only)
    if not detail:
        return None
    target_ep = None
    for sn in detail.get("seasons", []):
        for e in sn.get("episodes", []):
            if int(e["id"]) == int(episode_id):
                target_ep = dict(e)
                target_ep["season_title"] = sn.get("title")
                break
    if not target_ep:
        return None

    uid = user_id or "guest"
    prog = store["progress"].get(f"{uid}:{episode_id}")
    target_ep["progress_seconds"] = prog["progress_seconds"] if prog else 0
    target_ep["total_seconds"] = prog["total_seconds"] if prog else (target_ep.get("duration") or 0)
    target_ep["completed"] = prog["completed"] if prog else False
    target_ep["is_favorite"] = f"{uid}:{episode_id}" in store["episode_favorites"]
    rating_rec = (store.get("episode_ratings") or {}).get(f"{uid}:{episode_id}")
    target_ep["user_rating"] = rating_rec["rating"] if rating_rec else None
    adj = get_adjacent_episodes(int(ep["series_id"]), int(episode_id), published_only=published_only)
    target_ep["previous_episode"] = adj["previous_episode"]
    target_ep["next_episode"] = adj["next_episode"]
    target_ep["series_title"] = detail.get("title")
    return target_ep


def get_user_series_progress(user_id: str, series_id: int) -> Dict[str, Any]:
    """Compute overall series progress, per-season watched counts, and primary CTA target episode."""
    store = _load_store()
    detail = get_series_detail(series_id, published_only=False)
    if not detail:
        return {}

    ordered_all = get_ordered_series_episodes(series_id, published_only=False, include_specials=False)
    ordered_playable = [e for e in ordered_all if e.get("is_playable")]

    user_prog_by_ep: Dict[int, Dict[str, Any]] = {}
    for p in store["progress"].values():
        if p.get("user_id") == user_id and int(p.get("series_id", 0)) == int(series_id):
            user_prog_by_ep[int(p["episode_id"])] = p

    completed_ids = {eid for eid, p in user_prog_by_ep.items() if p.get("completed")}
    in_progress = [
        p for p in user_prog_by_ep.values()
        if not p.get("completed") and int(p.get("progress_seconds", 0)) > 0
    ]
    in_progress.sort(key=lambda x: x.get("watched_at") or "", reverse=True)

    target_ep: Optional[Dict[str, Any]] = None
    cta_mode = "start"  # 'continue' | 'up_next' | 'start' | 'rewatch'
    resume_sec = 0

    if in_progress:
        latest_ep_id = int(in_progress[0]["episode_id"])
        target_ep = next((e for e in ordered_all if int(e["id"]) == latest_ep_id), None)
        if target_ep:
            cta_mode = "continue"
            resume_sec = int(in_progress[0].get("progress_seconds", 0))

    if not target_ep and completed_ids:
        # Find the first uncompleted episode after the highest completed episode
        last_completed_idx = -1
        for idx, e in enumerate(ordered_all):
            if int(e["id"]) in completed_ids:
                last_completed_idx = idx
        if last_completed_idx >= 0 and last_completed_idx + 1 < len(ordered_all):
            target_ep = ordered_all[last_completed_idx + 1]
            cta_mode = "up_next"
        elif ordered_all and len(completed_ids) >= len(ordered_all):
            target_ep = ordered_all[0]
            cta_mode = "rewatch"

    if not target_ep and ordered_playable:
        target_ep = ordered_playable[0]
        cta_mode = "start"
    elif not target_ep and ordered_all:
        target_ep = ordered_all[0]
        cta_mode = "start"

    season_progress: List[Dict[str, Any]] = []
    for sn in detail.get("seasons", []):
        eps = sn.get("episodes", [])
        watched_cnt = sum(1 for e in eps if int(e["id"]) in completed_ids)
        season_progress.append({
            "season_id": sn["id"],
            "season_number": sn["season_number"],
            "total_episodes": len(eps),
            "watched_episodes": watched_cnt,
            "completed": len(eps) > 0 and watched_cnt >= len(eps),
        })

    return {
        "series_id": int(series_id),
        "total_episodes": len(ordered_all),
        "playable_episodes": len(ordered_playable),
        "watched_episodes": len(completed_ids),
        "completed": len(ordered_all) > 0 and len(completed_ids) >= len(ordered_all),
        "cta_mode": cta_mode,
        "resume_seconds": resume_sec,
        "target_episode": (
            {
                "id": target_ep["id"],
                "season_id": target_ep["season_id"],
                "season_number": target_ep["season_number"],
                "episode_number": target_ep["episode_number"],
                "title": target_ep["title"],
                "is_playable": target_ep.get("is_playable", False),
                "duration": target_ep.get("duration"),
                "thumbnail_url": target_ep.get("thumbnail_url") or "",
            }
            if target_ep
            else None
        ),
        "seasons": season_progress,
    }


def get_continue_watching(user_id: str, limit: int = 20) -> List[Dict[str, Any]]:
    """Return active Continue Watching items per series.
    - If an episode is partially watched, returns that episode with resume position.
    - If an episode was just completed, automatically advances to the next published
      episode (`S1 E(N+1)` or `S2 E1`) as 'Up Next' so binge viewing continues seamlessly.
    """
    store = _load_store()
    by_series: Dict[int, List[Dict[str, Any]]] = {}
    for p in store["progress"].values():
        if p.get("user_id") != user_id:
            continue
        by_series.setdefault(int(p["series_id"]), []).append(p)

    rows: List[Dict[str, Any]] = []
    for sid, p_list in by_series.items():
        sr = store["series"].get(str(sid))
        if not sr or not sr.get("is_published") or sr.get("is_archived"):
            continue
        p_list.sort(key=lambda x: x.get("watched_at") or "", reverse=True)
        latest = p_list[0]

        if not latest.get("completed") and int(latest.get("progress_seconds", 0)) > 0:
            ep = store["episodes"].get(str(latest["episode_id"]))
            sn = store["seasons"].get(str(latest["season_id"]))
            if ep and sn and sn.get("is_published") and ep.get("is_published"):
                rows.append({
                    "series_id": sr["id"],
                    "series_title": sr["title"],
                    "poster_url": sr.get("poster_url") or "",
                    "season_id": sn["id"],
                    "season_number": sn["season_number"],
                    "episode_id": ep["id"],
                    "episode_number": ep["episode_number"],
                    "episode_title": ep["title"],
                    "thumbnail_url": ep.get("thumbnail_url") or sr.get("background_url") or "",
                    "progress_seconds": latest["progress_seconds"],
                    "total_seconds": latest["total_seconds"],
                    "is_up_next": False,
                    "watched_at": latest["watched_at"],
                })
                continue

        # Latest episode was completed -> advance to next uncompleted published episode
        completed_ids = {int(x["episode_id"]) for x in p_list if x.get("completed")}
        ordered = get_ordered_series_episodes(sid, published_only=True, include_specials=False)
        next_unwatched = None
        last_completed_idx = -1
        for idx, e in enumerate(ordered):
            if int(e["id"]) in completed_ids:
                last_completed_idx = idx
        if last_completed_idx >= 0 and last_completed_idx + 1 < len(ordered):
            cand = ordered[last_completed_idx + 1]
            if cand.get("is_playable"):
                next_unwatched = cand

        if next_unwatched:
            rows.append({
                "series_id": sr["id"],
                "series_title": sr["title"],
                "poster_url": sr.get("poster_url") or "",
                "season_id": next_unwatched["season_id"],
                "season_number": next_unwatched["season_number"],
                "episode_id": next_unwatched["id"],
                "episode_number": next_unwatched["episode_number"],
                "episode_title": next_unwatched["title"],
                "thumbnail_url": next_unwatched.get("thumbnail_url") or sr.get("background_url") or "",
                "progress_seconds": 0,
                "total_seconds": next_unwatched.get("duration") or 0,
                "is_up_next": True,
                "watched_at": latest["watched_at"],
            })

    rows.sort(key=lambda x: x.get("watched_at") or "", reverse=True)
    return rows[:limit]


def get_series_analytics(series_id: int) -> Optional[Dict[str, Any]]:
    """Aggregate analytics at Episode -> Season -> Series levels without double-counting."""
    detail = get_series_detail(series_id, published_only=False)
    if not detail:
        return None
    store = _load_store()
    events = [ev for ev in store["analytics_events"] if int(ev.get("series_id", 0)) == int(series_id)]
    progress_rows = [p for p in store["progress"].values() if int(p.get("series_id", 0)) == int(series_id)]

    series_favorites_count = sum(1 for f in store["series_favorites"].values() if int(f["series_id"]) == int(series_id))
    series_likes = sum(1 for ev in events if ev.get("event_type") == "series_like")
    series_comments = sum(1 for ev in events if ev.get("event_type") == "episode_comment")

    season_analytics: List[Dict[str, Any]] = []
    all_episodes_flat: List[Dict[str, Any]] = []
    series_unique_viewers: set[str] = set()
    total_series_views = 0
    total_series_watch_seconds = 0
    total_series_failures = 0

    for sn in detail.get("seasons", []):
        sn_id = int(sn["id"])
        sn_unique_viewers: set[str] = set()
        sn_views = 0
        sn_watch_seconds = 0
        sn_failures = 0
        ep_analytics: List[Dict[str, Any]] = []

        prev_ep_views: Optional[int] = None
        for ep in sn.get("episodes", []):
            ep_id = int(ep["id"])
            ep_events = [ev for ev in events if ev.get("episode_id") == ep_id]
            ep_prog = [p for p in progress_rows if int(p["episode_id"]) == ep_id]

            ep_views = sum(1 for ev in ep_events if ev.get("event_type") == "episode_view")
            # Ensure progress viewers also count as viewers if explicit view wasn't logged
            viewers = {str(ev.get("user_id")) for ev in ep_events if ev.get("user_id")} | {str(p.get("user_id")) for p in ep_prog if p.get("user_id")}
            ep_views = max(ep_views, len(ep_prog))
            ep_watch_seconds = sum(int(ev.get("watch_seconds", 0)) for ev in ep_events)
            # Fallback to max progress if no delta events exist
            if ep_watch_seconds == 0 and ep_prog:
                ep_watch_seconds = sum(int(p.get("progress_seconds", 0)) for p in ep_prog)

            completed_count = sum(1 for p in ep_prog if p.get("completed"))
            completion_rate = round((completed_count / ep_views) * 100, 1) if ep_views > 0 else 0.0
            failures = sum(1 for ev in ep_events if ev.get("event_type") == "playback_failure")
            ep_favs = sum(1 for f in store["episode_favorites"].values() if int(f["episode_id"]) == ep_id)
            ep_comments = sum(1 for ev in ep_events if ev.get("event_type") == "episode_comment")

            drop_off_pct = 0.0
            if prev_ep_views is not None and prev_ep_views > 0:
                drop_off_pct = round(max(0.0, (prev_ep_views - ep_views) / prev_ep_views * 100), 1)
            prev_ep_views = ep_views

            sn_unique_viewers |= viewers
            sn_views += ep_views
            sn_watch_seconds += ep_watch_seconds
            sn_failures += failures

            ep_row = {
                "episode_id": ep_id,
                "season_number": sn["season_number"],
                "episode_number": ep["episode_number"],
                "title": ep["title"],
                "views": ep_views,
                "unique_viewers": len(viewers),
                "watching_hours": round(ep_watch_seconds / 3600, 2),
                "watch_seconds": ep_watch_seconds,
                "completion_rate": completion_rate,
                "drop_off_from_previous_pct": drop_off_pct,
                "favorites": ep_favs,
                "comments": ep_comments,
                "playback_failures": failures,
            }
            ep_analytics.append(ep_row)
            all_episodes_flat.append(ep_row)

        series_unique_viewers |= sn_unique_viewers
        total_series_views += sn_views
        total_series_watch_seconds += sn_watch_seconds
        total_series_failures += sn_failures

        season_analytics.append({
            "season_id": sn_id,
            "season_number": sn["season_number"],
            "title": sn["title"],
            "views": sn_views,
            "unique_viewers": len(sn_unique_viewers),
            "watching_hours": round(sn_watch_seconds / 3600, 2),
            "playback_failures": sn_failures,
            "episodes": ep_analytics,
        })

    most_watched = sorted(all_episodes_flat, key=lambda x: (x["views"], x["watch_seconds"]), reverse=True)[:5]

    return {
        "series_id": int(series_id),
        "title": detail["title"],
        "series_views": total_series_views,
        "unique_viewers": len(series_unique_viewers),
        "watching_hours": round(total_series_watch_seconds / 3600, 2),
        "series_favorites": series_favorites_count,
        "series_likes": series_likes,
        "total_comments": series_comments,
        "playback_failures": total_series_failures,
        "most_watched_episodes": most_watched,
        "seasons": season_analytics,
    }


# ── TMDB Complete-Series Import & Metadata Sync Helpers ───────────────────────

def find_series_by_tmdb_id(tmdb_id: int) -> Optional[Dict[str, Any]]:
    store = _load_store()
    for sr in store["series"].values():
        if sr.get("tmdb_id") is not None and int(sr["tmdb_id"]) == int(tmdb_id):
            return dict(sr)
    return None


def create_tmdb_import_job(tmdb_id: int, total_seasons: int, created_by: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    job_id = str(uuid.uuid4())
    now = _now_iso()
    job = {
        "id": job_id,
        "tmdb_id": int(tmdb_id),
        "series_id": None,
        "status": "running",
        "total_seasons": total_seasons,
        "completed_seasons": 0,
        "failed_seasons": [],
        "total_episodes": 0,
        "imported_episodes": 0,
        "cancelled": False,
        "error_message": None,
        "created_by": created_by,
        "created_at": now,
        "updated_at": now,
    }
    store["tmdb_import_jobs"][job_id] = job
    _save_store(store)
    return job


def update_tmdb_import_job(job_id: str, **updates: Any) -> Optional[Dict[str, Any]]:
    store = _load_store()
    job = store["tmdb_import_jobs"].get(job_id)
    if not job:
        return None
    for k, v in updates.items():
        job[k] = v
    job["updated_at"] = _now_iso()
    _save_store(store)
    return dict(job)


def get_tmdb_import_job(job_id: str) -> Optional[Dict[str, Any]]:
    store = _load_store()
    job = store["tmdb_import_jobs"].get(job_id)
    return dict(job) if job else None


def cancel_tmdb_import_job(job_id: str) -> Optional[Dict[str, Any]]:
    return update_tmdb_import_job(job_id, cancelled=True, status="cancelled")


def add_tmdb_sync_log(
    *,
    series_id: Optional[int],
    tmdb_id: int,
    sync_mode: str,
    status: str,
    seasons_added: int = 0,
    episodes_added: int = 0,
    episodes_updated: int = 0,
    details: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    store = _load_store()
    entry = {
        "id": str(uuid.uuid4()),
        "series_id": series_id,
        "tmdb_id": int(tmdb_id),
        "sync_mode": sync_mode,
        "status": status,
        "seasons_added": seasons_added,
        "episodes_added": episodes_added,
        "episodes_updated": episodes_updated,
        "details": details or {},
        "created_at": _now_iso(),
    }
    store["tmdb_sync_logs"].insert(0, entry)
    store["tmdb_sync_logs"] = store["tmdb_sync_logs"][:200]
    _save_store(store)
    return entry


def list_tmdb_sync_logs(series_id: Optional[int] = None, limit: int = 50) -> List[Dict[str, Any]]:
    store = _load_store()
    logs = store["tmdb_sync_logs"]
    if series_id is not None:
        logs = [l for l in logs if l.get("series_id") == int(series_id)]
    return logs[:limit]


def upsert_tmdb_series_and_seasons(
    *,
    tmdb_detail: Dict[str, Any],
    season_payloads: List[Dict[str, Any]],
    overwrite_admin_edits: bool = False,
) -> Dict[str, Any]:
    """Idempotently upsert series, seasons, and episodes from TMDB while preserving
    admin-locked fields and never overwriting existing Cloudflare/video sources.
    """
    store = _load_store()
    now = _now_iso()
    tmdb_id = int(tmdb_detail["tmdb_id"])

    existing_sr = next(
        (sr for sr in store["series"].values() if sr.get("tmdb_id") is not None and int(sr["tmdb_id"]) == tmdb_id),
        None,
    )

    from app.services import tmdb_service
    series_fields = {
        "tmdb_id": tmdb_id,
        "media_type": "tv",
        "content_type": tmdb_service.resolve_tv_content_type(tmdb_detail, tmdb_detail.get("content_type")),
        "title": tmdb_detail.get("title") or "Untitled Series",
        "tagline": tmdb_detail.get("tagline") or "",
        "description": tmdb_detail.get("description") or "",
        "overview": tmdb_detail.get("description") or "",
        "status": tmdb_detail.get("status") or "Returning Series",
        "tmdb_status": tmdb_detail.get("tmdb_status") or tmdb_detail.get("status") or "Returning Series",
        "in_production": bool(tmdb_detail.get("in_production", False)),
        "poster_url": tmdb_detail.get("poster_url") or "",
        "background_url": tmdb_detail.get("background_url") or "",
        "banner_url": tmdb_detail.get("background_url") or "",
        "trailer_url": tmdb_detail.get("trailer_url") or "",
        "videos": tmdb_detail.get("videos") or [],
        "images": tmdb_detail.get("images") or {},
        "genres": tmdb_detail.get("genres") or [],
        "languages": tmdb_detail.get("languages") or ["English"],
        "country": tmdb_detail.get("country") or "US",
        "origin_country": tmdb_detail.get("origin_country") or [tmdb_detail.get("country") or "US"],
        "release_year": tmdb_detail.get("release_year"),
        "first_air_date": tmdb_detail.get("first_air_date"),
        "last_air_date": tmdb_detail.get("last_air_date"),
        "next_episode_to_air": tmdb_detail.get("next_episode_to_air"),
        "episode_run_time": tmdb_detail.get("episode_run_time") or [],
        "created_by": tmdb_detail.get("created_by") or [],
        "networks": tmdb_detail.get("networks") or [],
        "production_companies": tmdb_detail.get("production_companies") or [],
        "external_ids": tmdb_detail.get("external_ids") or {},
        "vote_average": tmdb_detail.get("vote_average"),
        "cast_crew": tmdb_detail.get("cast_crew") or [],
        "content_rating": tmdb_detail.get("content_rating") or "TV-14",
        "recommendations": tmdb_detail.get("recommendations") or [],
        "similar": tmdb_detail.get("similar") or [],
    }

    if existing_sr:
        locked = set(existing_sr.get("admin_locked_fields") or [])
        for k, v in series_fields.items():
            if overwrite_admin_edits or k not in locked:
                existing_sr[k] = v
        existing_sr["sync_status"] = "synced"
        existing_sr["last_synced_at"] = now
        existing_sr["updated_at"] = now
        series_rec = existing_sr
    else:
        sid = _next_id(store, "series")
        series_rec = {
            "id": sid,
            **series_fields,
            "slug": _slugify(series_fields["title"]),
            "language": (series_fields["languages"] or ["English"])[0],
            "content_kind": "series",
            "is_featured": False,
            "is_premium": False,
            "is_published": False,
            "publication_status": "Draft",
            "is_archived": False,
            "rights_verified": True,
            "admin_locked_fields": [],
            "sync_status": "synced",
            "last_synced_at": now,
            "created_at": now,
            "updated_at": now,
        }
        store["series"][str(sid)] = series_rec

    series_id = int(series_rec["id"])
    seasons_added = 0
    episodes_added = 0
    episodes_updated = 0

    for sn_data in season_payloads:
        sn_num = int(sn_data["season_number"])
        existing_sn = next(
            (
                sn for sn in store["seasons"].values()
                if int(sn["tv_series_id"]) == series_id and int(sn["season_number"]) == sn_num and not sn.get("is_archived", False)
            ),
            None,
        )
        if existing_sn:
            locked_sn = set(existing_sn.get("admin_locked_fields") or [])
            for k in ("title", "description", "poster_url", "air_date", "tmdb_season_id", "vote_average", "images"):
                if sn_data.get(k) is not None and (overwrite_admin_edits or k not in locked_sn):
                    existing_sn[k] = sn_data[k]
            existing_sn["is_specials"] = sn_num == 0
            existing_sn["last_synced_at"] = now
            existing_sn["updated_at"] = now
            sn_rec = existing_sn
        else:
            sn_id = _next_id(store, "season")
            sn_rec = {
                "id": sn_id,
                "tv_series_id": series_id,
                "season_number": sn_num,
                "is_specials": sn_num == 0,
                "title": sn_data.get("title") or ("Specials" if sn_num == 0 else f"Season {sn_num}"),
                "description": sn_data.get("description") or "",
                "poster_url": sn_data.get("poster_url") or "",
                "air_date": sn_data.get("air_date"),
                "vote_average": sn_data.get("vote_average") or 0.0,
                "images": sn_data.get("images") or [],
                "tmdb_season_id": sn_data.get("tmdb_season_id"),
                "is_published": False,
                "publication_status": "Draft",
                "is_archived": False,
                "admin_locked_fields": [],
                "last_synced_at": now,
                "created_at": now,
                "updated_at": now,
            }
            store["seasons"][str(sn_id)] = sn_rec
            seasons_added += 1

        season_id = int(sn_rec["id"])
        for ep_data in sn_data.get("episodes") or []:
            ep_num = int(ep_data["episode_number"])
            existing_ep = next(
                (
                    ep for ep in store["episodes"].values()
                    if int(ep["season_id"]) == season_id and int(ep["episode_number"]) == ep_num and not ep.get("is_archived", False)
                ),
                None,
            )
            if existing_ep:
                locked_ep = set(existing_ep.get("admin_locked_fields") or [])
                for k in (
                    "title", "description", "thumbnail_url", "still_url", "air_date", "duration",
                    "tmdb_episode_id", "production_code", "vote_average", "vote_count",
                    "guest_stars", "crew", "directors", "writers",
                ):
                    if ep_data.get(k) is not None and (overwrite_admin_edits or k not in locked_ep):
                        existing_ep[k] = ep_data[k]
                # Never touch video_url, upload_status, or is_published during metadata sync!
                existing_ep["last_synced_at"] = now
                existing_ep["updated_at"] = now
                episodes_updated += 1
            else:
                ep_id = _next_id(store, "episode")
                ep_title = (ep_data.get("title") or f"Episode {ep_num}").strip()
                thumb = ep_data.get("thumbnail_url") or ep_data.get("still_url") or ""
                ep_rec = {
                    "id": ep_id,
                    "series_id": series_id,
                    "season_id": season_id,
                    "season_number": sn_num,
                    "episode_number": ep_num,
                    "sort_order": ep_num,
                    "title": ep_title,
                    "slug": _slugify(f"{sn_num}-{ep_num}-{ep_title}"),
                    "description": ep_data.get("description") or "",
                    "duration": ep_data.get("duration"),
                    "thumbnail_url": thumb,
                    "still_url": ep_data.get("still_url") or thumb,
                    "video_url": "",
                    "air_date": ep_data.get("air_date"),
                    "production_code": ep_data.get("production_code") or "",
                    "vote_average": ep_data.get("vote_average") or 0.0,
                    "vote_count": ep_data.get("vote_count") or 0,
                    "guest_stars": ep_data.get("guest_stars") or [],
                    "crew": ep_data.get("crew") or [],
                    "directors": ep_data.get("directors") or [],
                    "writers": ep_data.get("writers") or [],
                    "availability_override": "auto",
                    "tmdb_episode_id": ep_data.get("tmdb_episode_id"),
                    "upload_status": "draft",
                    "publication_status": "Draft",
                    "is_published": False,  # Never auto-publish metadata-only episodes
                    "is_archived": False,
                    "rights_verified": True,
                    "is_premium": False,
                    "admin_locked_fields": [],
                    "last_synced_at": now,
                    "created_at": now,
                    "updated_at": now,
                }
                store["episodes"][str(ep_id)] = ep_rec
                episodes_added += 1

    _save_store(store)
    return {
        "series": series_rec,
        "seasons_added": seasons_added,
        "episodes_added": episodes_added,
        "episodes_updated": episodes_updated,
    }
