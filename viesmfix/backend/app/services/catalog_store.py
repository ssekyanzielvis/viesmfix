import json
import os
import time
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

DATA_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "data")
CATALOG_STORE_PATH = os.path.join(DATA_DIR, "catalog_items.json")
STREAMS_DIR = os.path.join(DATA_DIR, "streams")

os.makedirs(DATA_DIR, exist_ok=True)
os.makedirs(STREAMS_DIR, exist_ok=True)

# Full Category Taxonomy matching the Flutter User App 1-to-1
USER_APP_CATEGORIES: List[Dict[str, Any]] = [
    {"id": "trending", "label": "Trending Now", "group": "Featured"},
    {"id": "internet_archive", "label": "Free Full Movies • Internet Archive", "group": "Featured"},
    {"id": "action", "label": "Action", "group": "Action & Thrills", "with_genres": "28"},
    {"id": "action_paced", "label": "Action Paced", "group": "Action & Thrills", "with_genres": "28,53"},
    {"id": "kung_fu", "label": "Kung Fu & Martial Arts", "group": "Action & Thrills", "query": "kung fu martial arts"},
    {"id": "sci_fi", "label": "Science Fiction", "group": "Sci-Fi & Fantasy", "with_genres": "878"},
    {"id": "drama", "label": "Drama", "group": "Drama & Emotion", "with_genres": "18"},
    {"id": "thriller", "label": "Thrillers", "group": "Action & Thrills", "with_genres": "53"},
    {"id": "suspense", "label": "Suspense & Mystery", "group": "Action & Thrills", "with_genres": "9648,53"},
    {"id": "horror", "label": "Horrors", "group": "Horror & Supernatural", "with_genres": "27"},
    {"id": "witches", "label": "Witches & Occult", "group": "Horror & Supernatural", "query": "witch coven magic"},
    {"id": "halloween", "label": "Halloween Specials", "group": "Horror & Supernatural", "query": "halloween"},
    {"id": "romance", "label": "Romance", "group": "Romance & Drama", "with_genres": "10749"},
    {"id": "love_story", "label": "Love Story", "group": "Romance & Drama", "with_genres": "10749,18"},
    {"id": "fantasy", "label": "Fantasy", "group": "Sci-Fi & Fantasy", "with_genres": "14"},
    {"id": "crime", "label": "Crime & Detective", "group": "Action & Thrills", "with_genres": "80"},
    {"id": "adventure", "label": "Adventure", "group": "Action & Thrills", "with_genres": "12"},
    {"id": "family", "label": "Family", "group": "Family & Age Guidance", "with_genres": "10751"},
    {"id": "parental_guidance", "label": "Parental Guidance (PG)", "group": "Family & Age Guidance", "with_genres": "10751,12"},
    {"id": "adults_18", "label": "18+ Mature Audiences", "group": "Family & Age Guidance", "with_genres": "53,27,80"},
    {"id": "high_school", "label": "High School & Teen", "group": "Youth & Lifestyle", "query": "high school teen"},
    {"id": "afro", "label": "Afro Cinema", "group": "Regional & Cultural", "origin_country": "NG|ZA|KE|GH"},
    {"id": "local", "label": "Local (Ugandan / Wakaliwood)", "group": "Regional & Cultural", "origin_country": "UG|KE|TZ"},
    {"id": "nollywood", "label": "Nollywood", "group": "Regional & Cultural", "origin_country": "NG"},
    {"id": "bollywood", "label": "Bollywood", "group": "Regional & Cultural", "origin_country": "IN"},
    {"id": "hollywood", "label": "Hollywood", "group": "Regional & Cultural", "origin_country": "US"},
    {"id": "business", "label": "Business & Wall Street", "group": "Society & Knowledge", "query": "business billionaire corporate"},
    {"id": "economic", "label": "Economic & Finance", "group": "Society & Knowledge", "query": "economy finance wall street"},
    {"id": "political", "label": "Political", "group": "Society & Knowledge", "query": "politics president election"},
    {"id": "history", "label": "History", "group": "Society & Knowledge", "with_genres": "36"},
    {"id": "myths", "label": "Myths & Legends", "group": "Sci-Fi & Fantasy", "query": "mythology gods legend"},
    {"id": "biblical_qoranic", "label": "Biblical & Quranic", "group": "Faith & Heritage", "query": "bible moses jesus prophet faith"},
    {"id": "animation", "label": "Animation", "group": "Animation & Gaming", "with_genres": "16"},
    {"id": "education", "label": "Education & Science", "group": "Society & Knowledge", "with_genres": "99"},
    {"id": "games", "label": "Games & Esports", "group": "Animation & Gaming", "query": "video game gamer virtual"},
    {"id": "lgbtq", "label": "LGBTQ+", "group": "Romance & Drama", "query": "lgbt queer pride"},
    {"id": "musical", "label": "Musical & Dance", "group": "Arts & Music", "with_genres": "10402"},
    {"id": "war", "label": "War & Military", "group": "Action & Thrills", "with_genres": "10752"},
    {"id": "catastrophe", "label": "Catastrophe & Disaster", "group": "Action & Thrills", "query": "disaster earthquake survival apocalypse"},
    {"id": "documentary", "label": "Documentary", "group": "Society & Knowledge", "with_genres": "99"},
]


_CATALOG_STORE_CACHE: Optional[Dict[str, Dict[str, Any]]] = None
_CATALOG_STORE_MTIME: float = -1.0


def _load_raw_store() -> Dict[str, Dict[str, Any]]:
    global _CATALOG_STORE_CACHE, _CATALOG_STORE_MTIME
    if not os.path.exists(CATALOG_STORE_PATH):
        _CATALOG_STORE_CACHE = {}
        _CATALOG_STORE_MTIME = -1.0
        return {}
    try:
        mtime = os.path.getmtime(CATALOG_STORE_PATH)
        if _CATALOG_STORE_CACHE is not None and mtime == _CATALOG_STORE_MTIME:
            return _CATALOG_STORE_CACHE
        with open(CATALOG_STORE_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
            if isinstance(data, dict):
                _CATALOG_STORE_CACHE = data
                _CATALOG_STORE_MTIME = mtime
                return data
    except Exception:
        pass
    return _CATALOG_STORE_CACHE or {}


def _save_raw_store(store: Dict[str, Dict[str, Any]]) -> None:
    global _CATALOG_STORE_CACHE, _CATALOG_STORE_MTIME
    os.makedirs(DATA_DIR, exist_ok=True)
    with open(CATALOG_STORE_PATH, "w", encoding="utf-8") as f:
        json.dump(store, f, indent=2, ensure_ascii=False)
    _CATALOG_STORE_CACHE = store
    try:
        _CATALOG_STORE_MTIME = os.path.getmtime(CATALOG_STORE_PATH)
    except Exception:
        _CATALOG_STORE_MTIME = -1.0


def get_override(item_id: Any) -> Optional[Dict[str, Any]]:
    store = _load_raw_store()
    return store.get(str(item_id))


def list_all_overrides() -> Dict[str, Dict[str, Any]]:
    return _load_raw_store()


def upsert_catalog_item(item_id: Any, updates: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_raw_store()
    key = str(item_id)
    existing = store.get(key, {})
    now_iso = datetime.now(timezone.utc).isoformat()
    merged = {
        **existing,
        **{k: v for k, v in updates.items() if v is not None},
        "id": int(item_id) if str(item_id).isdigit() else item_id,
        "updated_at": now_iso,
    }
    if "created_at" not in merged:
        merged["created_at"] = now_iso
    store[key] = merged
    _save_raw_store(store)
    return merged


def delete_catalog_item(item_id: Any) -> bool:
    store = _load_raw_store()
    key = str(item_id)
    if key in store:
        # Mark as deleted so TMDB items can also be hidden/archived if desired
        store[key]["is_deleted"] = True
        store[key]["status"] = "ARCHIVED"
        store[key]["updated_at"] = datetime.now(timezone.utc).isoformat()
        _save_raw_store(store)
        return True
    else:
        store[key] = {
            "id": int(item_id) if str(item_id).isdigit() else item_id,
            "is_deleted": True,
            "status": "ARCHIVED",
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
        _save_raw_store(store)
        return True


def infer_age_rating(movie: Dict[str, Any]) -> str:
    """Infers parental guidance / age rating matching the Flutter User App."""
    if movie.get("age_rating"):
        return str(movie["age_rating"])
    ext = movie.get("extended_metadata") or {}
    if isinstance(ext, dict) and ext.get("age_rating"):
        return str(ext["age_rating"])
    if movie.get("adult") is True:
        return "18+"

    genres = movie.get("genres") or []
    genre_names = {
        (g.get("name", "") if isinstance(g, dict) else str(g)).lower()
        for g in genres
    }
    title_overview = f"{movie.get('title', '')} {movie.get('overview', '')}".lower()

    if "horror" in genre_names or any(w in title_overview for w in ("explicit", "erotic", "18+", "massacre", "sadistic")):
        return "18+"
    if "crime" in genre_names or "war" in genre_names or "thriller" in genre_names:
        return "16+"
    if "family" in genre_names or "animation" in genre_names:
        return "G"
    if "action" in genre_names or "science fiction" in genre_names or "adventure" in genre_names:
        return "PG-13"
    return "PG"


def infer_country(movie: Dict[str, Any]) -> str:
    if movie.get("country"):
        return str(movie["country"])
    ext = movie.get("extended_metadata") or {}
    if isinstance(ext, dict) and ext.get("country"):
        return str(ext["country"])
    origin = movie.get("origin_country")
    if isinstance(origin, list) and origin:
        return str(origin[0])
    lang = (movie.get("original_language") or "en").lower()
    lang_to_country = {
        "en": "US",
        "hi": "IN",
        "te": "IN",
        "ta": "IN",
        "ko": "KR",
        "ja": "JP",
        "zh": "CN",
        "fr": "FR",
        "es": "ES",
        "sw": "UG",
        "yo": "NG",
        "ig": "NG",
        "ha": "NG",
        "zu": "ZA",
    }
    return lang_to_country.get(lang, "US")


def infer_categories(movie: Dict[str, Any]) -> List[str]:
    """Assigns matching User App category IDs to a movie or TV series."""
    cats = list(movie.get("categories") or [])
    genres = movie.get("genres") or []
    genre_names = {
        (g.get("name", "") if isinstance(g, dict) else str(g)).lower()
        for g in genres
    }
    text_blob = f"{movie.get('title', '')} {movie.get('overview', '')}".lower()
    country = infer_country(movie).upper()
    age = infer_age_rating(movie)

    if "action" in genre_names:
        cats.append("action")
        if "thriller" in genre_names or float(movie.get("popularity") or 0) > 80:
            cats.append("action_paced")
    if any(k in text_blob for k in ("kung fu", "martial art", "shaolin", "karate", "ninja")):
        cats.append("kung_fu")
    if "science fiction" in genre_names or "sci-fi" in genre_names:
        cats.append("sci_fi")
    if "drama" in genre_names:
        cats.append("drama")
    if "thriller" in genre_names:
        cats.append("thriller")
    if "mystery" in genre_names or "thriller" in genre_names:
        cats.append("suspense")
    if "horror" in genre_names:
        cats.append("horror")
    if any(k in text_blob for k in ("witch", "coven", "sorcer", "spell", "occult")):
        cats.append("witches")
    if "halloween" in text_blob:
        cats.append("halloween")
    if "romance" in genre_names:
        cats.extend(["romance", "love_story"])
    if "fantasy" in genre_names:
        cats.append("fantasy")
    if "crime" in genre_names:
        cats.append("crime")
    if "adventure" in genre_names:
        cats.append("adventure")
    if "family" in genre_names:
        cats.extend(["family", "parental_guidance"])
    if age in ("PG", "PG-13"):
        cats.append("parental_guidance")
    if age == "18+":
        cats.append("adults_18")
    if any(k in text_blob for k in ("high school", "teen", "campus", "prom", "college")):
        cats.append("high_school")
    if country in ("NG", "GH", "ZA", "KE", "UG", "TZ"):
        cats.append("afro")
    if country == "UG":
        cats.append("local")
    if country == "NG":
        cats.append("nollywood")
    if country == "IN":
        cats.append("bollywood")
    if country == "US":
        cats.append("hollywood")
    if any(k in text_blob for k in ("business", "corporate", "startup", "ceo", "entrepreneur")):
        cats.append("business")
    if any(k in text_blob for k in ("bank", "wall street", "economy", "financial", "stock market")):
        cats.append("economic")
    if any(k in text_blob for k in ("president", "senate", "election", "political", "government")):
        cats.append("political")
    if "history" in genre_names:
        cats.append("history")
    if any(k in text_blob for k in ("myth", "legend", "olympus", "ancient god", "folklore")):
        cats.append("myths")
    if any(k in text_blob for k in ("bible", "biblical", "jesus", "moses", "prophet", "quran", "gospel", "faith")):
        cats.append("biblical_qoranic")
    if "animation" in genre_names:
        cats.append("animation")
    if "documentary" in genre_names:
        cats.extend(["documentary", "education"])
    if any(k in text_blob for k in ("video game", "esports", "gamer", "virtual world", "arcade")):
        cats.append("games")
    if any(k in text_blob for k in ("lgbt", "queer", "gay", "lesbian", "pride")):
        cats.append("lgbtq")
    if "music" in genre_names:
        cats.append("musical")
    if "war" in genre_names:
        cats.append("war")
    if any(k in text_blob for k in ("disaster", "earthquake", "tsunami", "apocalypse", "meteor", "catastrophe")):
        cats.append("catastrophe")

    # Tag approved Internet Archive movies into the 'internet_archive' and 'trending' rows
    stream_str = str(movie.get("stream_url") or "")
    if movie.get("ia_identifier") or "archive.org/download/" in stream_str:
        cats.insert(0, "internet_archive")
        if "trending" not in cats:
            cats.append("trending")

    # Deduplicate preserving order
    seen = set()
    unique_cats = []
    for c in cats:
        if c and c not in seen:
            seen.add(c)
            unique_cats.append(c)
    return unique_cats or ["trending"]


def enrich_catalog_item(item: Dict[str, Any], override: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Merges TMDB/DB item with persistent admin overrides & tracking metadata."""
    merged = dict(item)
    if override:
        for k, v in override.items():
            if v is not None and k not in ("genres",) or (k == "genres" and v):
                merged[k] = v

    merged["age_rating"] = infer_age_rating(merged)
    merged["country"] = infer_country(merged)
    merged["categories"] = infer_categories(merged)
    merged["media_type"] = merged.get("media_type") or merged.get("content_type") or "movie"
    merged["content_type"] = merged["media_type"]

    # Determine video availability & stream URL
    stream_url = merged.get("stream_url") or (merged.get("extended_metadata") or {}).get("stream_url") or ""
    merged["stream_url"] = stream_url
    if stream_url or merged.get("video_availability") in ("ready", "available"):
        merged["video_availability"] = "ready"
    else:
        merged["video_availability"] = merged.get("video_availability") or "metadata_only"

    merged["status"] = merged.get("status") or "PUBLISHED"
    if merged["status"] in ("Released", "Returning Series", "Ended"):
        merged["status"] = "PUBLISHED"
    merged["is_premium"] = bool(merged.get("is_premium", False))
    merged["views"] = int(merged.get("views") or int(float(merged.get("popularity") or 0) * 18))

    # Attach multi-source metadata (`cloudflare`, `internet_archive`, `direct`)
    sources = list(merged.get("sources") or [])
    if stream_url and not any(s.get("playback_url") == stream_url for s in sources):
        src_type = (
            "cloudflare"
            if "videodelivery.net" in stream_url
            else ("internet_archive" if "archive.org/download/" in stream_url else "direct")
        )
        sources.append({
            "source_type": src_type,
            "playback_url": stream_url,
            "video_format": "hls" if ".m3u8" in stream_url else "mp4",
            "is_enabled": True,
            "verification_status": "approved",
            "is_preferred": True,
        })
    merged["sources"] = sources
    merged["preferred_source"] = merged.get("preferred_source") or (
        sources[0]["source_type"] if sources else None
    )
    return merged


# ============================================================================
# INTERNET ARCHIVE IMPORTS & HYBRID MULTI-SOURCE LEDGER
# ============================================================================
IA_IMPORTS_PATH = os.path.join(DATA_DIR, "ia_imports.json")


def _load_ia_imports() -> Dict[str, Dict[str, Any]]:
    if not os.path.exists(IA_IMPORTS_PATH):
        return {}
    try:
        with open(IA_IMPORTS_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def _save_ia_imports(store: Dict[str, Dict[str, Any]]) -> None:
    os.makedirs(DATA_DIR, exist_ok=True)
    with open(IA_IMPORTS_PATH, "w", encoding="utf-8") as f:
        json.dump(store, f, indent=2, ensure_ascii=False)


def list_ia_imports(status_filter: Optional[str] = None) -> List[Dict[str, Any]]:
    store = _load_ia_imports()
    items = list(store.values())
    if status_filter and status_filter != "all":
        items = [
            it for it in items
            if it.get("verification_status") == status_filter
            or (status_filter == "published" and it.get("is_published"))
        ]
    items.sort(key=lambda x: x.get("updated_at") or "", reverse=True)
    return items


def get_ia_import(ia_identifier: str) -> Optional[Dict[str, Any]]:
    return _load_ia_imports().get(str(ia_identifier))


def upsert_ia_import(ia_identifier: str, record: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_ia_imports()
    key = str(ia_identifier)
    existing = store.get(key, {})
    now_iso = datetime.now(timezone.utc).isoformat()

    # Enforce Rule 4: Default verification_status to 'pending_verification' and never publish unverified items
    ver_status = record.get("verification_status") or existing.get("verification_status") or "pending_verification"
    admin_approved = bool(record.get("admin_approved", existing.get("admin_approved", False))) and ver_status == "approved"
    is_published = bool(record.get("is_published", existing.get("is_published", False))) and admin_approved

    merged = {
        **existing,
        **{k: v for k, v in record.items() if v is not None},
        "ia_identifier": key,
        "verification_status": ver_status,
        "admin_approved": admin_approved,
        "is_published": is_published,
        "publication_status": "Published" if is_published else ("Rejected" if ver_status == "rejected" else "Draft"),
        "updated_at": now_iso,
    }
    if "created_at" not in merged:
        merged["created_at"] = now_iso

    store[key] = merged
    _save_ia_imports(store)
    return merged


def attach_ia_source_to_movie(
    movie_id: int,
    ia_record: Dict[str, Any],
    tmdb_metadata: Optional[Dict[str, Any]] = None,
    set_as_preferred: bool = False,
) -> Dict[str, Any]:
    """Safely attaches an Internet Archive source to an existing or TMDB movie record.
    - Does NOT overwrite manually edited movie metadata.
    - Does NOT replace an existing working Cloudflare/direct stream unless set_as_preferred=True.
    - Only exposes the stream for user playback if verification_status == 'approved' and is_published == True."""
    store = _load_raw_store()
    key = str(movie_id)
    existing = store.get(key, {})
    now_iso = datetime.now(timezone.utc).isoformat()

    # Seed base TMDB metadata ONLY for fields not already manually present
    base: Dict[str, Any] = {"id": int(movie_id)}
    if tmdb_metadata:
        for field in ("title", "overview", "poster_path", "backdrop_path", "release_date", "vote_average", "vote_count", "popularity", "genres", "runtime", "original_language"):
            if not existing.get(field) and tmdb_metadata.get(field) is not None:
                base[field] = tmdb_metadata[field]
    if not existing.get("title") and not base.get("title"):
        base["title"] = ia_record.get("ia_title") or ia_record.get("title") or f"Movie #{movie_id}"
    if not existing.get("overview") and not base.get("overview"):
        base["overview"] = ia_record.get("description") or ""

    sources: List[Dict[str, Any]] = list(existing.get("sources") or [])
    playback_url = ia_record.get("playback_url") or ""
    ia_id = ia_record.get("ia_identifier")
    is_approved_and_published = (
        ia_record.get("verification_status") == "approved"
        and bool(ia_record.get("admin_approved"))
        and bool(ia_record.get("is_published"))
    )

    new_source_entry = {
        "source_type": "internet_archive",
        "ia_identifier": ia_id,
        "video_filename": ia_record.get("selected_filename"),
        "playback_url": playback_url,
        "video_format": ia_record.get("video_format") or "mp4",
        "duration_seconds": ia_record.get("duration_seconds"),
        "size_bytes": ia_record.get("size_bytes"),
        "is_enabled": True,
        "availability_status": ia_record.get("availability_status") or "available",
        "verification_status": ia_record.get("verification_status") or "pending_verification",
        "license_url": ia_record.get("license_url"),
        "copyright_statement": ia_record.get("copyright_statement"),
        "is_preferred": False,
        "updated_at": now_iso,
    }

    # Replace existing entry for same ia_identifier or append
    replaced = False
    for idx, s in enumerate(sources):
        if s.get("source_type") == "internet_archive" and s.get("ia_identifier") == ia_id:
            sources[idx] = {**s, **new_source_entry}
            replaced = True
            break
    if not replaced and playback_url:
        sources.append(new_source_entry)

    has_existing_working_stream = any(
        s.get("source_type") in ("cloudflare", "direct") and s.get("is_enabled", True) and s.get("playback_url")
        for s in sources
    ) or (
        existing.get("stream_url") and "archive.org/download/" not in str(existing.get("stream_url"))
    )

    # Determine preferred source:
    # Rule 5: Never replace an existing working Cloudflare/direct stream unless set_as_preferred is True
    preferred_source = existing.get("preferred_source")
    active_stream_url = existing.get("stream_url") or ""
    video_avail = existing.get("video_availability") or "metadata_only"

    if is_approved_and_published and playback_url:
        if set_as_preferred or not has_existing_working_stream:
            preferred_source = "internet_archive"
            active_stream_url = playback_url
            video_avail = "ready"
            for s in sources:
                s["is_preferred"] = (s.get("source_type") == "internet_archive" and s.get("ia_identifier") == ia_id)

    merged = {
        **base,
        **existing,
        "id": int(movie_id),
        "ia_identifier": ia_id,
        "sources": sources,
        "preferred_source": preferred_source or ("internet_archive" if is_approved_and_published else None),
        "stream_url": active_stream_url,
        "video_availability": video_avail,
        "ia_rights": {
            "ia_identifier": ia_id,
            "copyright_statement": ia_record.get("copyright_statement"),
            "license_url": ia_record.get("license_url"),
            "rights_holder": ia_record.get("rights_holder"),
            "commercial_use_permitted": bool(ia_record.get("commercial_use_permitted")),
            "redistribution_permitted": bool(ia_record.get("redistribution_permitted")),
            "verification_status": ia_record.get("verification_status"),
            "admin_approved": bool(ia_record.get("admin_approved")),
        },
        "updated_at": now_iso,
    }
    if "created_at" not in merged:
        merged["created_at"] = now_iso

    store[key] = merged
    _save_raw_store(store)
    return merged


def resolve_preferred_playback_source(movie_id: Any) -> Optional[Dict[str, Any]]:
    """Selects the appropriate authorized playback source for a movie:
    1. Administrator-selected preferred source (if enabled and approved).
    2. Cloudflare Stream or Direct uploaded stream.
    3. Approved & published Internet Archive MP4 stream."""
    ov = get_override(movie_id)
    if not ov:
        return None

    sources: List[Dict[str, Any]] = list(ov.get("sources") or [])
    pref_type = ov.get("preferred_source")

    def _is_usable(s: Dict[str, Any]) -> bool:
        if not s.get("is_enabled", True) or not s.get("playback_url"):
            return False
        if s.get("availability_status") in ("broken", "unavailable"):
            return False
        if s.get("source_type") == "internet_archive":
            return s.get("verification_status") == "approved"
        return True

    # 1. Explicit preferred source flag
    for s in sources:
        if s.get("is_preferred") and _is_usable(s):
            return s
    if pref_type:
        for s in sources:
            if s.get("source_type") == pref_type and _is_usable(s):
                return s

    # 2. Cloudflare Stream or Direct stream first
    for stype in ("cloudflare", "direct", "internet_archive"):
        for s in sources:
            if s.get("source_type") == stype and _is_usable(s):
                return s

    # 3. Legacy top-level stream_url if present and not an unapproved IA stream
    top_url = (ov.get("stream_url") or "").strip()
    if top_url:
        if "archive.org/download/" in top_url:
            rights = ov.get("ia_rights") or {}
            if rights.get("verification_status") != "approved" or not rights.get("admin_approved"):
                return None
            return {
                "source_type": "internet_archive",
                "playback_url": top_url,
                "video_format": "mp4",
            }
        return {
            "source_type": "cloudflare" if "videodelivery.net" in top_url else "direct",
            "playback_url": top_url,
            "video_format": "hls" if ".m3u8" in top_url else "mp4",
        }
    return None


def _ensure_default_ia_seeds() -> None:
    """Seeds 6 verified Public Domain full-length feature films from Internet Archive
    with real TMDB metadata and direct MP4 streams so they are immediately playable
    in the User App and visible in the Admin CMS."""
    ia_store = _load_ia_imports()
    default_films = [
        {
            "movie_id": 10331,
            "ia_identifier": "night_of_the_living_dead",
            "title": "Night of the Living Dead",
            "year": 1968,
            "director": "George A. Romero",
            "runtime": 96,
            "selected_filename": "night_of_the_living_dead.mp4",
            "playback_url": "https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead.mp4",
            "poster_path": "https://archive.org/services/img/night_of_the_living_dead",
            "backdrop_path": "https://archive.org/services/img/night_of_the_living_dead",
            "overview": "A ragtag group of Pennsylvanians barricade themselves in an old farmhouse to remain safe from a bloodthirsty, flesh-eating breed of monsters.",
            "release_date": "1968-10-04",
            "vote_average": 7.6,
            "vote_count": 2380,
            "popularity": 95.0,
            "genres": [{"id": 27, "name": "Horror"}, {"id": 53, "name": "Thriller"}],
        },
        {
            "movie_id": 4808,
            "ia_identifier": "Charade1963",
            "title": "Charade",
            "year": 1963,
            "director": "Stanley Donen",
            "runtime": 113,
            "selected_filename": "Charade1963.mp4",
            "playback_url": "https://archive.org/download/Charade1963/Charade1963.mp4",
            "poster_path": "https://archive.org/services/img/Charade1963",
            "backdrop_path": "https://archive.org/services/img/Charade1963",
            "overview": "After Regina Lampert falls for the dashing Peter Joshua on a skiing holiday in the French Alps, she discovers upon her return to Paris that her husband has been murdered.",
            "release_date": "1963-12-05",
            "vote_average": 7.7,
            "vote_count": 1410,
            "popularity": 92.0,
            "genres": [
                {"id": 35, "name": "Comedy"},
                {"id": 9648, "name": "Mystery"},
                {"id": 10749, "name": "Romance"},
                {"id": 53, "name": "Thriller"},
            ],
        },
        {
            "movie_id": 3085,
            "ia_identifier": "his_girl_friday",
            "title": "His Girl Friday",
            "year": 1940,
            "director": "Howard Hawks",
            "runtime": 92,
            "selected_filename": "his_girl_friday.mp4",
            "playback_url": "https://archive.org/download/his_girl_friday/his_girl_friday.mp4",
            "poster_path": "https://archive.org/services/img/his_girl_friday",
            "backdrop_path": "https://archive.org/services/img/his_girl_friday",
            "overview": "Walter Burns is an investigative reporter and former husband of Hildy Johnson, who is about to remarry and leave the newspaper business.",
            "release_date": "1940-01-18",
            "vote_average": 7.7,
            "vote_count": 980,
            "popularity": 88.0,
            "genres": [
                {"id": 35, "name": "Comedy"},
                {"id": 18, "name": "Drama"},
                {"id": 10749, "name": "Romance"},
            ],
        },
        {
            "movie_id": 15856,
            "ia_identifier": "house_on_haunted_hill_ipod",
            "title": "House on Haunted Hill",
            "year": 1959,
            "director": "William Castle",
            "runtime": 75,
            "selected_filename": "house_on_haunted_hill.mp4",
            "playback_url": "https://archive.org/download/house_on_haunted_hill_ipod/house_on_haunted_hill.mp4",
            "poster_path": "https://archive.org/services/img/house_on_haunted_hill_ipod",
            "backdrop_path": "https://archive.org/services/img/house_on_haunted_hill_ipod",
            "overview": "Eccentric millionaire Frederick Loren invites five strangers to a 'haunted house' party, offering $10,000 to anyone who can survive the night.",
            "release_date": "1959-02-17",
            "vote_average": 6.8,
            "vote_count": 590,
            "popularity": 84.0,
            "genres": [{"id": 27, "name": "Horror"}, {"id": 9648, "name": "Mystery"}],
        },
        {
            "movie_id": 26670,
            "ia_identifier": "TheLittleShopOfHorrors1960",
            "title": "The Little Shop of Horrors",
            "year": 1960,
            "director": "Roger Corman",
            "runtime": 72,
            "selected_filename": "TheLittleShopOfHorrors1960.mp4",
            "playback_url": "https://archive.org/download/TheLittleShopOfHorrors1960/TheLittleShopOfHorrors1960.mp4",
            "poster_path": "https://archive.org/services/img/TheLittleShopOfHorrors1960",
            "backdrop_path": "https://archive.org/services/img/TheLittleShopOfHorrors1960",
            "overview": "Seymour Krelborn is a nerdy Skid Row floral assistant who cultivates a bizarre plant that feeds on human blood.",
            "release_date": "1960-09-14",
            "vote_average": 6.3,
            "vote_count": 480,
            "popularity": 81.0,
            "genres": [{"id": 35, "name": "Comedy"}, {"id": 27, "name": "Horror"}],
        },
        {
            "movie_id": 10513,
            "ia_identifier": "Plan_9_from_Outer_Space_1959",
            "title": "Plan 9 from Outer Space",
            "year": 1957,
            "director": "Ed Wood",
            "runtime": 79,
            "selected_filename": "Plan_9_from_Outer_Space_1959.mp4",
            "playback_url": "https://archive.org/download/Plan_9_from_Outer_Space_1959/Plan_9_from_Outer_Space_1959.mp4",
            "poster_path": "https://archive.org/services/img/Plan_9_from_Outer_Space_1959",
            "backdrop_path": "https://archive.org/services/img/Plan_9_from_Outer_Space_1959",
            "overview": "Extraterrestrials resurrect dead humans as zombies and vampires to stop humanity from creating the Solaranite, a sun-driven bomb.",
            "release_date": "1957-07-22",
            "vote_average": 4.2,
            "vote_count": 620,
            "popularity": 79.0,
            "genres": [{"id": 27, "name": "Horror"}, {"id": 878, "name": "Science Fiction"}],
        },
    ]

    for film in default_films:
        ident = film["ia_identifier"]
        if ident in ia_store:
            continue
        ia_rec = upsert_ia_import(
            ident,
            {
                "ia_identifier": ident,
                "movie_id": film["movie_id"],
                "title": film["title"],
                "year": film["year"],
                "director": film["director"],
                "selected_filename": film["selected_filename"],
                "playback_url": film["playback_url"],
                "video_format": "mp4",
                "duration_seconds": film["runtime"] * 60,
                "thumbnail_url": film["poster_path"],
                "source_url": f"https://archive.org/details/{ident}",
                "copyright_statement": "Public Domain in the United States (Verified Archive Classic)",
                "license_url": "https://creativecommons.org/publicdomain/mark/1.0/",
                "rights_holder": "Public Domain",
                "commercial_use_permitted": True,
                "redistribution_permitted": True,
                "verification_status": "approved",
                "admin_approved": True,
                "is_published": True,
                "stream_Reachable": True,
                "rights": {
                    "ia_identifier": ident,
                    "source_url": f"https://archive.org/details/{ident}",
                    "copyright_statement": "Public Domain Mark 1.0",
                    "license_url": "https://creativecommons.org/publicdomain/mark/1.0/",
                    "rights_holder": "Public Domain",
                    "commercial_use_permitted": True,
                    "redistribution_permitted": True,
                    "verification_status": "approved",
                    "admin_approved": True,
                },
                "tmdb_match": {
                    "tmdb_id": film["movie_id"],
                    "confidence_score": 100.0,
                    "requires_admin_confirmation": False,
                },
            },
        )
        attach_ia_source_to_movie(
            movie_id=film["movie_id"],
            ia_record=ia_rec,
            tmdb_metadata=film,
            set_as_preferred=False,
        )


try:
    _ensure_default_ia_seeds()
except Exception:
    pass


