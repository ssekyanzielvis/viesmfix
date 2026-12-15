"""
ViesMFlix Open-Source Hybrid Intelligent Recommendation Engine
==============================================================
Combines:
  1. Multi-signal behavioral profiling across ALL 9 user signals:
       - Movies watched (watch_history + playback sessions)
       - Genres frequently watched (frequency + recency half-life decay)
       - Movies liked (favorites + explicit likes / more_like_this)
       - Watchlist (watch_later + watchlist_items)
       - Search history (NLP extraction of genres, countries, languages, themes)
       - Completion percentage (>=80% strong boost, <=15% soft skip penalty)
       - Viewing frequency & (country, language, genre) behavioral cluster detection
       - User ratings (4-5★ boost, 1-2★ penalty)
       - Movies skipped (explicit skip / not_interested / early abandonment)
  2. Open-source Content-Based TF-IDF + Cosine Similarity (pure-Python L2 vectors)
  3. Open-source Item-Item Collaborative Filtering (normalized co-occurrence matrix)
  4. Maximal Marginal Relevance (MMR) diversity re-ranking
  5. All 7 AI Discovery Capabilities:
       - Smart Recommendations
       - Mood-Based Discovery
       - Natural Language Search
       - Similar Movie Discovery
       - Smart Collections (auto-organized personalized collections)
       - Personalized Summaries (tailored to the user's behavioral profile)
       - Conversational AI Movie Assistant integration
"""

from __future__ import annotations

import asyncio
import json
import math
import os
import re
import threading
from collections import Counter, defaultdict
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Set, Tuple

import httpx
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.services.catalog_store import DATA_DIR, list_all_overrides

_REC_STORE_PATH = os.path.join(DATA_DIR, "recommendation_signals_store.json")
_STORE_LOCK = threading.RLock()

_TMDB_BASE = "https://api.themoviedb.org/3"

_GENRE_ID_TO_NAME: Dict[int, str] = {
    28: "Action",
    12: "Adventure",
    16: "Animation",
    35: "Comedy",
    80: "Crime",
    99: "Documentary",
    18: "Drama",
    10751: "Family",
    14: "Fantasy",
    36: "History",
    27: "Horror",
    10402: "Music",
    9648: "Mystery",
    10749: "Romance",
    878: "Science Fiction",
    53: "Thriller",
    10752: "War",
    37: "Western",
    10759: "Action",
    10765: "Science Fiction",
}
_GENRE_NAME_TO_ID: Dict[str, int] = {
    "action": 28,
    "adventure": 12,
    "animation": 16,
    "anime": 16,
    "comedy": 35,
    "crime": 80,
    "documentary": 99,
    "documentaries": 99,
    "drama": 18,
    "family": 10751,
    "fantasy": 14,
    "history": 36,
    "historical": 36,
    "horror": 27,
    "music": 10402,
    "musical": 10402,
    "mystery": 9648,
    "romance": 10749,
    "romantic": 10749,
    "sci-fi": 878,
    "scifi": 878,
    "science fiction": 878,
    "thriller": 53,
    "war": 10752,
    "western": 37,
}

_COUNTRY_KEYWORDS: Dict[str, Tuple[str, str]] = {
    "korean": ("KR", "ko"),
    "korea": ("KR", "ko"),
    "kdrama": ("KR", "ko"),
    "k-drama": ("KR", "ko"),
    "ugandan": ("UG", "lg"),
    "uganda": ("UG", "lg"),
    "luganda": ("UG", "lg"),
    "nigerian": ("NG", "en"),
    "nigeria": ("NG", "en"),
    "nollywood": ("NG", "en"),
    "african": ("NG", "en"),
    "africa": ("ZA", "en"),
    "kenyan": ("KE", "sw"),
    "kenya": ("KE", "sw"),
    "swahili": ("KE", "sw"),
    "japanese": ("JP", "ja"),
    "japan": ("JP", "ja"),
    "indian": ("IN", "hi"),
    "bollywood": ("IN", "hi"),
    "hindi": ("IN", "hi"),
    "french": ("FR", "fr"),
    "france": ("FR", "fr"),
    "spanish": ("ES", "es"),
    "spain": ("ES", "es"),
    "british": ("GB", "en"),
    "uk": ("GB", "en"),
    "american": ("US", "en"),
    "hollywood": ("US", "en"),
}

_COUNTRY_DISPLAY: Dict[str, str] = {
    "KR": "Korean",
    "UG": "Ugandan",
    "NG": "Nigerian",
    "ZA": "South African",
    "KE": "Kenyan",
    "JP": "Japanese",
    "IN": "Indian",
    "FR": "French",
    "ES": "Spanish",
    "GB": "British",
    "US": "American",
}

_MOOD_PROFILES: Dict[str, Dict[str, Any]] = {
    "mind-bending": {"genres": ["Science Fiction", "Mystery", "Thriller"], "keywords": ["twist", "mind", "dream", "time", "paradox", "reality"]},
    "intense": {"genres": ["Action", "Thriller", "Crime", "War"], "keywords": ["revenge", "survival", "mission", "fight", "chase", "espionage"]},
    "adrenaline": {"genres": ["Action", "Adventure", "Thriller"], "keywords": ["fast", "heist", "combat", "martial", "stunt"]},
    "relaxing": {"genres": ["Comedy", "Animation", "Family", "Romance"], "keywords": ["cozy", "gentle", "heartwarming", "slice", "friendship"]},
    "happy": {"genres": ["Comedy", "Family", "Animation", "Music"], "keywords": ["fun", "uplifting", "joy", "laugh", "adventure"]},
    "emotional": {"genres": ["Drama", "Romance", "History"], "keywords": ["love", "loss", "family", "journey", "redemption"]},
    "inspiring": {"genres": ["Documentary", "Drama", "History"], "keywords": ["true", "triumph", "dream", "courage", "hero"]},
    "dark": {"genres": ["Horror", "Crime", "Thriller", "Mystery"], "keywords": ["murder", "detective", "shadow", "sinister", "haunted"]},
    "family": {"genres": ["Family", "Animation", "Adventure", "Comedy"], "keywords": ["kids", "magic", "animal", "friendship"]},
    "curious": {"genres": ["Documentary", "History", "Science Fiction"], "keywords": ["science", "nature", "space", "discovery", "world"]},
    "romantic": {"genres": ["Romance", "Drama", "Comedy"], "keywords": ["love", "couple", "wedding", "heart"]},
    "weekend binge": {"genres": ["Action", "Drama", "Thriller", "Science Fiction"], "keywords": ["epic", "saga", "series", "mystery"]},
}

_STOPWORDS: Set[str] = {
    "the", "and", "for", "with", "that", "this", "from", "about", "into", "their",
    "have", "will", "what", "when", "where", "which", "would", "there", "been",
    "movie", "movies", "film", "films", "watch", "want", "show", "find", "give",
    "something", "good", "best", "like", "very", "really", "some", "more", "than",
}


# ---------------------------------------------------------------------------
# Persistent Local Signal Store (progressive learning across all 9 signals)
# ---------------------------------------------------------------------------

def _load_signal_store() -> Dict[str, Any]:
    with _STORE_LOCK:
        if os.path.exists(_REC_STORE_PATH):
            try:
                with open(_REC_STORE_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    if isinstance(data, dict):
                        data.setdefault("users", {})
                        data.setdefault("item_catalog", {})
                        return data
            except Exception:
                pass
        return {"users": {}, "item_catalog": {}}


def _save_signal_store(store: Dict[str, Any]) -> None:
    with _STORE_LOCK:
        os.makedirs(DATA_DIR, exist_ok=True)
        tmp = f"{_REC_STORE_PATH}.tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(store, f, indent=2, ensure_ascii=False)
        os.replace(tmp, _REC_STORE_PATH)


def _ensure_user_bucket(store: Dict[str, Any], user_id: str) -> Dict[str, Any]:
    users = store.setdefault("users", {})
    bucket = users.setdefault(
        str(user_id),
        {
            "watched": [],       # [{movie_id, title, genres, country, language, completion_pct, watch_count, timestamp}]
            "liked": [],         # [{movie_id, title, genres, country, language, timestamp}]
            "watchlist": [],     # [{movie_id, title, genres, country, language, timestamp}]
            "searches": [],      # [{query, timestamp}]
            "ratings": {},       # {str(movie_id): {rating: 1..5, genres, country, language, timestamp}}
            "skipped": [],       # [{movie_id, title, genres, country, language, reason, timestamp}]
        },
    )
    return bucket


def _normalize_genres(raw: Any) -> List[str]:
    if not raw:
        return []
    out: List[str] = []
    if isinstance(raw, list):
        for g in raw:
            if isinstance(g, int):
                name = _GENRE_ID_TO_NAME.get(g)
                if name:
                    out.append(name)
            elif isinstance(g, dict):
                name = str(g.get("name") or _GENRE_ID_TO_NAME.get(int(g.get("id", 0)), "")).strip()
                if name:
                    out.append(name)
            elif isinstance(g, str) and g.strip():
                out.append(g.strip())
    elif isinstance(raw, str):
        for part in raw.split(","):
            if part.strip():
                out.append(part.strip())
    return list(dict.fromkeys(out))


def _normalize_country(item: Dict[str, Any]) -> str:
    oc = item.get("origin_country") or item.get("country") or ""
    if isinstance(oc, list) and oc:
        return str(oc[0]).upper()
    if isinstance(oc, str) and oc.strip():
        return oc.strip().upper()[:2]
    lang = str(item.get("original_language") or item.get("language") or "").lower()
    lang_to_country = {
        "ko": "KR", "ja": "JP", "hi": "IN", "fr": "FR", "es": "ES",
        "lg": "UG", "sw": "KE", "yo": "NG", "ig": "NG", "ha": "NG",
    }
    return lang_to_country.get(lang, "US")


def _days_since(iso_ts: Optional[str]) -> float:
    if not iso_ts:
        return 7.0
    try:
        dt = datetime.fromisoformat(str(iso_ts).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        delta = (datetime.now(timezone.utc) - dt).total_seconds() / 86400.0
        return max(0.0, delta)
    except Exception:
        return 7.0


def _recency_decay(iso_ts: Optional[str], half_life_days: float = 30.0) -> float:
    days = _days_since(iso_ts)
    return math.exp(-math.log(2.0) * (days / max(1.0, half_life_days)))


def record_behavioral_signal(
    user_id: str,
    signal_type: str,
    *,
    movie_id: Optional[int] = None,
    title: Optional[str] = None,
    genres: Optional[List[Any]] = None,
    country: Optional[str] = None,
    language: Optional[str] = None,
    completion_pct: Optional[float] = None,
    rating: Optional[float] = None,
    query: Optional[str] = None,
    reason: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Records any of the 9 behavioral signals so the recommendation engine progressively
    learns from real viewing data:
      signal_type in {'watch', 'like', 'watchlist', 'search', 'rate', 'skip'}
    """
    store = _load_signal_store()
    bucket = _ensure_user_bucket(store, user_id)
    now_iso = datetime.now(timezone.utc).isoformat()
    norm_genres = _normalize_genres(genres)
    norm_country = (country or "").strip().upper()[:2] if country else ""
    norm_lang = (language or "").strip().lower()[:2] if language else ""
    st = (signal_type or "").strip().lower()

    if movie_id is not None:
        item_cache = store.setdefault("item_catalog", {})
        existing_meta = item_cache.get(str(movie_id), {})
        item_cache[str(movie_id)] = {
            "id": int(movie_id),
            "title": title or existing_meta.get("title") or f"Title #{movie_id}",
            "genres": norm_genres or existing_meta.get("genres") or [],
            "country": norm_country or existing_meta.get("country") or "",
            "language": norm_lang or existing_meta.get("language") or "",
        }
        norm_genres = norm_genres or item_cache[str(movie_id)]["genres"]
        norm_country = norm_country or item_cache[str(movie_id)]["country"]
        norm_lang = norm_lang or item_cache[str(movie_id)]["language"]

    entry = {
        "movie_id": int(movie_id) if movie_id is not None else None,
        "title": title or (f"Title #{movie_id}" if movie_id is not None else ""),
        "genres": norm_genres,
        "country": norm_country,
        "language": norm_lang,
        "timestamp": now_iso,
    }

    if st in ("watch", "complete", "playback"):
        pct = float(completion_pct if completion_pct is not None else 0.75)
        if pct > 1.0:
            pct = min(1.0, pct / 100.0)
        # Update existing watched record or append
        found = next((w for w in bucket["watched"] if w.get("movie_id") == entry["movie_id"]), None)
        if found:
            found["watch_count"] = int(found.get("watch_count", 1)) + 1
            found["completion_pct"] = max(float(found.get("completion_pct", 0.0)), pct)
            found["timestamp"] = now_iso
            if norm_genres:
                found["genres"] = norm_genres
            if norm_country:
                found["country"] = norm_country
            if norm_lang:
                found["language"] = norm_lang
        else:
            bucket["watched"].insert(0, {**entry, "completion_pct": pct, "watch_count": 1})
        bucket["watched"] = bucket["watched"][:200]
        # Low completion (<=15%) also registers as a soft skip signal
        if pct <= 0.15 and entry["movie_id"] is not None:
            bucket["skipped"].insert(0, {**entry, "reason": "abandoned_early"})
            bucket["skipped"] = bucket["skipped"][:150]

    elif st in ("like", "favorite", "more_like_this"):
        bucket["liked"] = [x for x in bucket["liked"] if x.get("movie_id") != entry["movie_id"]]
        bucket["liked"].insert(0, entry)
        bucket["liked"] = bucket["liked"][:150]

    elif st in ("watchlist", "watch_later"):
        bucket["watchlist"] = [x for x in bucket["watchlist"] if x.get("movie_id") != entry["movie_id"]]
        bucket["watchlist"].insert(0, entry)
        bucket["watchlist"] = bucket["watchlist"][:150]

    elif st == "search" and query and query.strip():
        bucket["searches"].insert(0, {"query": query.strip(), "timestamp": now_iso})
        bucket["searches"] = bucket["searches"][:100]

    elif st in ("rate", "rating") and movie_id is not None and rating is not None:
        r_val = float(rating)
        # Normalize 1..10 scale to 1..5 scale if needed
        if r_val > 5.0:
            r_val = round(r_val / 2.0, 1)
        bucket["ratings"][str(movie_id)] = {
            **entry,
            "rating": max(0.5, min(5.0, r_val)),
        }

    elif st in ("skip", "not_interested", "dislike"):
        bucket["skipped"] = [x for x in bucket["skipped"] if x.get("movie_id") != entry["movie_id"]]
        bucket["skipped"].insert(0, {**entry, "reason": reason or "user_skipped"})
        bucket["skipped"] = bucket["skipped"][:150]

    _save_signal_store(store)
    return {"ok": True, "signal_type": st, "user_id": user_id}


# ---------------------------------------------------------------------------
# Multi-Signal Behavioral Profile Builder (All 9 Signals)
# ---------------------------------------------------------------------------

async def _collect_all_9_signals(
    user_id: str,
    db: Optional[AsyncSession] = None,
) -> Dict[str, Any]:
    """Merges local progressive signal store + Supabase PostgreSQL tables across all 9 signals."""
    store = _load_signal_store()
    local = _ensure_user_bucket(store, user_id)

    merged: Dict[str, Any] = {
        "watched": list(local.get("watched", [])),
        "liked": list(local.get("liked", [])),
        "watchlist": list(local.get("watchlist", [])),
        "searches": list(local.get("searches", [])),
        "ratings": dict(local.get("ratings", {})),
        "skipped": list(local.get("skipped", [])),
    }

    if db is not None and user_id not in ("", "guest", "guest_explorer", "anonymous"):
        # 1. Watch history (movies watched + completion % + viewing frequency)
        try:
            wh_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT wh.movie_id, wh.progress_seconds, wh.total_seconds, wh.completed, wh.watched_at, "
                        "m.title, m.genres, m.original_language "
                        "FROM public.watch_history wh "
                        "LEFT JOIN public.movies m ON m.id = wh.movie_id "
                        "WHERE wh.user_id = CAST(:uid AS uuid) "
                        "ORDER BY wh.watched_at DESC LIMIT 100"
                    ),
                    {"uid": user_id},
                ),
                timeout=2.0,
            )
            seen_w = {w.get("movie_id") for w in merged["watched"]}
            for r in wh_res.mappings().all():
                mid = int(r["movie_id"])
                tot = float(r.get("total_seconds") or 100.0)
                prog = float(r.get("progress_seconds") or 0.0)
                comp = 1.0 if r.get("completed") else min(1.0, prog / max(1.0, tot))
                if mid not in seen_w:
                    merged["watched"].append(
                        {
                            "movie_id": mid,
                            "title": r.get("title") or f"Title #{mid}",
                            "genres": _normalize_genres(r.get("genres")),
                            "country": _normalize_country({"original_language": r.get("original_language")}),
                            "language": str(r.get("original_language") or "en").lower(),
                            "completion_pct": comp,
                            "watch_count": 1,
                            "timestamp": str(r.get("watched_at") or ""),
                        }
                    )
                    if comp <= 0.15:
                        merged["skipped"].append(
                            {
                                "movie_id": mid,
                                "title": r.get("title") or f"Title #{mid}",
                                "genres": _normalize_genres(r.get("genres")),
                                "country": _normalize_country({"original_language": r.get("original_language")}),
                                "language": str(r.get("original_language") or "en").lower(),
                                "reason": "low_completion",
                                "timestamp": str(r.get("watched_at") or ""),
                            }
                        )
        except Exception:
            pass

        # 2. Favorites (movies liked)
        try:
            fav_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT f.movie_id, f.created_at, m.title, m.genres, m.original_language "
                        "FROM public.favorites f LEFT JOIN public.movies m ON m.id = f.movie_id "
                        "WHERE f.user_id = CAST(:uid AS uuid) ORDER BY f.created_at DESC LIMIT 80"
                    ),
                    {"uid": user_id},
                ),
                timeout=1.5,
            )
            seen_l = {x.get("movie_id") for x in merged["liked"]}
            for r in fav_res.mappings().all():
                mid = int(r["movie_id"])
                if mid not in seen_l:
                    merged["liked"].append(
                        {
                            "movie_id": mid,
                            "title": r.get("title") or f"Title #{mid}",
                            "genres": _normalize_genres(r.get("genres")),
                            "country": _normalize_country({"original_language": r.get("original_language")}),
                            "language": str(r.get("original_language") or "en").lower(),
                            "timestamp": str(r.get("created_at") or ""),
                        }
                    )
        except Exception:
            pass

        # 3. Watchlist / Watch Later
        try:
            wl_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT wl.movie_id, wl.created_at, m.title, m.genres, m.original_language "
                        "FROM public.watch_later wl LEFT JOIN public.movies m ON m.id = wl.movie_id "
                        "WHERE wl.user_id = CAST(:uid AS uuid) ORDER BY wl.created_at DESC LIMIT 80"
                    ),
                    {"uid": user_id},
                ),
                timeout=1.5,
            )
            seen_wl = {x.get("movie_id") for x in merged["watchlist"]}
            for r in wl_res.mappings().all():
                mid = int(r["movie_id"])
                if mid not in seen_wl:
                    merged["watchlist"].append(
                        {
                            "movie_id": mid,
                            "title": r.get("title") or f"Title #{mid}",
                            "genres": _normalize_genres(r.get("genres")),
                            "country": _normalize_country({"original_language": r.get("original_language")}),
                            "language": str(r.get("original_language") or "en").lower(),
                            "timestamp": str(r.get("created_at") or ""),
                        }
                    )
        except Exception:
            pass

        # 4. User Ratings
        try:
            rat_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT r.movie_id, r.rating, m.title, m.genres, m.original_language "
                        "FROM public.movie_ratings r LEFT JOIN public.movies m ON m.id = r.movie_id "
                        "WHERE r.user_id = CAST(:uid AS uuid) LIMIT 100"
                    ),
                    {"uid": user_id},
                ),
                timeout=1.5,
            )
            for r in rat_res.mappings().all():
                mid_s = str(r["movie_id"])
                if mid_s not in merged["ratings"]:
                    merged["ratings"][mid_s] = {
                        "movie_id": int(r["movie_id"]),
                        "title": r.get("title") or f"Title #{mid_s}",
                        "rating": float(r["rating"]),
                        "genres": _normalize_genres(r.get("genres")),
                        "country": _normalize_country({"original_language": r.get("original_language")}),
                        "language": str(r.get("original_language") or "en").lower(),
                    }
        except Exception:
            pass

        # 5. Search History from engagement_events
        try:
            sh_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT metadata->>'query' AS q, created_at "
                        "FROM public.engagement_events "
                        "WHERE user_id = CAST(:uid AS uuid) AND event_type = 'search_performed' "
                        "AND metadata->>'query' IS NOT NULL "
                        "ORDER BY created_at DESC LIMIT 40"
                    ),
                    {"uid": user_id},
                ),
                timeout=1.5,
            )
            for r in sh_res.mappings().all():
                if r.get("q"):
                    merged["searches"].append({"query": str(r["q"]), "timestamp": str(r.get("created_at") or "")})
        except Exception:
            pass

    return merged


def build_user_taste_profile(signals: Dict[str, Any]) -> Dict[str, Any]:
    """
    Computes a rich multi-dimensional behavioral taste profile across all 9 signals:
      - genre_weights: {genre: score}
      - country_weights: {country_code: score}
      - language_weights: {lang_code: score}
      - cluster_weights: {"KR|Action": {score, count, avg_completion, country, language, genre}}
      - positive_movie_ids, excluded_movie_ids (skipped or already fully completed)
      - search_keywords: Counter of meaningful terms
      - signal_summary: transparent counts of all 9 signals
    """
    genre_weights: Dict[str, float] = defaultdict(float)
    country_weights: Dict[str, float] = defaultdict(float)
    language_weights: Dict[str, float] = defaultdict(float)
    cluster_stats: Dict[str, Dict[str, Any]] = {}
    search_keywords: Counter = Counter()

    positive_ids: Set[int] = set()
    watched_completed_ids: Set[int] = set()
    skipped_ids: Set[int] = set()
    completion_values: List[float] = []
    total_watches = 0

    def _add_affinity(
        genres: List[str],
        country: str,
        language: str,
        weight: float,
        completion: Optional[float] = None,
        count_as_watch: bool = False,
    ) -> None:
        for g in genres:
            genre_weights[g] += weight
        if country:
            country_weights[country] += weight * 0.9
        if language:
            language_weights[language] += weight * 0.85
        # Track combined (country, genre) behavioral clusters e.g. "KR|Action"
        if country and genres and weight > 0:
            for g in genres[:2]:
                ckey = f"{country}|{g}"
                c = cluster_stats.setdefault(
                    ckey,
                    {
                        "country": country,
                        "language": language or "",
                        "genre": g,
                        "score": 0.0,
                        "watch_count": 0,
                        "completions": [],
                    },
                )
                c["score"] += weight
                if count_as_watch:
                    c["watch_count"] += 1
                if completion is not None:
                    c["completions"].append(completion)

    # Signal 1, 2, 6, 7: Movies watched + Genres frequently watched + Completion % + Viewing frequency
    for w in signals.get("watched", []):
        mid = w.get("movie_id")
        comp = float(w.get("completion_pct", 0.65))
        freq = max(1, int(w.get("watch_count", 1)))
        decay = _recency_decay(w.get("timestamp"))
        completion_values.append(comp)
        total_watches += freq

        if comp >= 0.80:
            comp_mult = 1.9
            if mid is not None:
                watched_completed_ids.add(int(mid))
                positive_ids.add(int(mid))
        elif comp >= 0.40:
            comp_mult = 1.0
            if mid is not None:
                positive_ids.add(int(mid))
        elif comp <= 0.15:
            comp_mult = -0.85  # Early abandonment / soft skip
            if mid is not None:
                skipped_ids.add(int(mid))
        else:
            comp_mult = 0.45

        freq_mult = 1.0 + 0.45 * math.log1p(freq)
        weight = 2.2 * comp_mult * freq_mult * decay
        _add_affinity(
            _normalize_genres(w.get("genres")),
            str(w.get("country") or "").upper(),
            str(w.get("language") or "").lower(),
            weight,
            completion=comp,
            count_as_watch=True,
        )

    # Signal 3: Movies liked / favorited
    for lk in signals.get("liked", []):
        mid = lk.get("movie_id")
        if mid is not None:
            positive_ids.add(int(mid))
        weight = 3.0 * _recency_decay(lk.get("timestamp"), half_life_days=60.0)
        _add_affinity(
            _normalize_genres(lk.get("genres")),
            str(lk.get("country") or "").upper(),
            str(lk.get("language") or "").lower(),
            weight,
        )

    # Signal 4: Watchlist / Watch Later (explicit high future intent)
    for wl in signals.get("watchlist", []):
        mid = wl.get("movie_id")
        if mid is not None:
            positive_ids.add(int(mid))
        weight = 1.8 * _recency_decay(wl.get("timestamp"), half_life_days=45.0)
        _add_affinity(
            _normalize_genres(wl.get("genres")),
            str(wl.get("country") or "").upper(),
            str(wl.get("language") or "").lower(),
            weight,
        )

    # Signal 5: Search history NLP intent extraction
    for sh in signals.get("searches", []):
        q = str(sh.get("query") or "").lower()
        decay = _recency_decay(sh.get("timestamp"), half_life_days=21.0)
        tokens = re.findall(r"[a-z0-9\-]+", q)
        for tok in tokens:
            if len(tok) >= 3 and tok not in _STOPWORDS:
                search_keywords[tok] += 1
            if tok in _GENRE_NAME_TO_ID:
                gname = _GENRE_ID_TO_NAME.get(_GENRE_NAME_TO_ID[tok])
                if gname:
                    genre_weights[gname] += 1.4 * decay
            if tok in _COUNTRY_KEYWORDS:
                cc, lc = _COUNTRY_KEYWORDS[tok]
                country_weights[cc] += 1.5 * decay
                language_weights[lc] += 1.3 * decay

    # Signal 8: User ratings (high ratings boost strongly, low ratings penalize)
    for mid_s, r_obj in (signals.get("ratings") or {}).items():
        r_val = float(r_obj.get("rating", 3.0))
        if r_val >= 4.5:
            rw = 3.6
            positive_ids.add(int(mid_s))
        elif r_val >= 3.8:
            rw = 2.0
            positive_ids.add(int(mid_s))
        elif r_val <= 2.0:
            rw = -2.6
            skipped_ids.add(int(mid_s))
        else:
            rw = 0.3
        _add_affinity(
            _normalize_genres(r_obj.get("genres")),
            str(r_obj.get("country") or "").upper(),
            str(r_obj.get("language") or "").lower(),
            rw,
        )

    # Signal 9: Movies skipped / Not Interested (active down-ranking)
    for sk in signals.get("skipped", []):
        mid = sk.get("movie_id")
        if mid is not None:
            skipped_ids.add(int(mid))
        decay = _recency_decay(sk.get("timestamp"), half_life_days=45.0)
        _add_affinity(
            _normalize_genres(sk.get("genres")),
            str(sk.get("country") or "").upper(),
            str(sk.get("language") or "").lower(),
            -1.4 * decay,
        )

    # Rank dominant clusters (e.g. "Korean Action")
    ranked_clusters: List[Dict[str, Any]] = []
    for ckey, st in cluster_stats.items():
        comps = st.pop("completions", [])
        avg_c = sum(comps) / len(comps) if comps else 0.0
        st["avg_completion"] = round(avg_c, 2)
        st["cluster_key"] = ckey
        country_name = _COUNTRY_DISPLAY.get(st["country"], st["country"])
        st["label"] = f"{country_name} {st['genre']}" if st["country"] != "US" else st["genre"]
        if st["score"] > 0:
            ranked_clusters.append(st)
    ranked_clusters.sort(key=lambda x: x["score"], reverse=True)

    top_genres = [g for g, w in sorted(genre_weights.items(), key=lambda kv: kv[1], reverse=True) if w > 0][:5]
    top_countries = [c for c, w in sorted(country_weights.items(), key=lambda kv: kv[1], reverse=True) if w > 0][:3]
    top_languages = [l for l, w in sorted(language_weights.items(), key=lambda kv: kv[1], reverse=True) if w > 0][:3]

    return {
        "genre_weights": dict(genre_weights),
        "country_weights": dict(country_weights),
        "language_weights": dict(language_weights),
        "top_genres": top_genres,
        "top_countries": top_countries,
        "top_languages": top_languages,
        "dominant_clusters": ranked_clusters[:5],
        "positive_movie_ids": positive_ids,
        "watched_completed_ids": watched_completed_ids,
        "skipped_movie_ids": skipped_ids,
        "search_keywords": dict(search_keywords.most_common(15)),
        "avg_completion_pct": round(
            (sum(completion_values) / len(completion_values)) if completion_values else 0.0, 2
        ),
        "signal_summary": {
            "movies_watched": len(signals.get("watched", [])),
            "total_watch_sessions": total_watches,
            "movies_liked": len(signals.get("liked", [])),
            "watchlist_count": len(signals.get("watchlist", [])),
            "searches_count": len(signals.get("searches", [])),
            "ratings_count": len(signals.get("ratings", {})),
            "movies_skipped": len(signals.get("skipped", [])),
        },
    }


# ---------------------------------------------------------------------------
# Open-Source TF-IDF + Cosine Similarity Content Model & Collaborative Filter
# ---------------------------------------------------------------------------

def _tokenize_item(item: Dict[str, Any]) -> List[str]:
    tokens: List[str] = []
    # Emphasize genres, country, language (domain-weighted content features)
    for g in _normalize_genres(item.get("genres") or item.get("genre_ids")):
        slug = re.sub(r"[^a-z0-9]+", "_", g.lower()).strip("_")
        if slug:
            tokens.extend([f"genre:{slug}"] * 3)
    country = _normalize_country(item)
    if country:
        tokens.extend([f"country:{country.lower()}"] * 3)
    lang = str(item.get("original_language") or item.get("language") or "").lower()
    if lang:
        tokens.extend([f"lang:{lang}"] * 2)

    text_blob = f"{item.get('title') or ''} {item.get('overview') or ''} {' '.join(item.get('keywords') or [])}".lower()
    for word in re.findall(r"[a-z0-9]{3,}", text_blob):
        if word not in _STOPWORDS:
            tokens.append(word)
    return tokens


def _build_tfidf_vectors(items: List[Dict[str, Any]]) -> Dict[int, Dict[str, float]]:
    """Pure-Python open-source TF-IDF vectorizer with L2 normalization."""
    doc_tokens: Dict[int, Counter] = {}
    df: Counter = Counter()
    for it in items:
        mid = int(it["id"])
        toks = _tokenize_item(it)
        tf = Counter(toks)
        doc_tokens[mid] = tf
        for term in tf.keys():
            df[term] += 1

    n_docs = max(1, len(doc_tokens))
    vectors: Dict[int, Dict[str, float]] = {}
    for mid, tf in doc_tokens.items():
        vec: Dict[str, float] = {}
        norm_sq = 0.0
        for term, cnt in tf.items():
            idf = math.log((1.0 + n_docs) / (1.0 + df[term])) + 1.0
            val = (1.0 + math.log(cnt)) * idf
            vec[term] = val
            norm_sq += val * val
        norm = math.sqrt(norm_sq) or 1.0
        vectors[mid] = {t: v / norm for t, v in vec.items()}
    return vectors


def _cosine_sim(v1: Dict[str, float], v2: Dict[str, float]) -> float:
    if not v1 or not v2:
        return 0.0
    if len(v1) > len(v2):
        v1, v2 = v2, v1
    return sum(val * v2.get(term, 0.0) for term, val in v1.items())


def _build_collaborative_scores(
    user_id: str,
    positive_ids: Set[int],
) -> Dict[int, float]:
    """
    Open-source Item-Item Collaborative Filtering using cosine co-occurrence
    across all users in the signal store. Improves automatically as viewing data grows.
    """
    if not positive_ids:
        return {}
    store = _load_signal_store()
    users = store.get("users") or {}
    item_users: Dict[int, Set[str]] = defaultdict(set)
    for uid, udata in users.items():
        for w in udata.get("watched", []):
            if w.get("movie_id") is not None and float(w.get("completion_pct", 0.5)) >= 0.5:
                item_users[int(w["movie_id"])].add(uid)
        for lk in udata.get("liked", []):
            if lk.get("movie_id") is not None:
                item_users[int(lk["movie_id"])].add(uid)
        for mid_s, robj in (udata.get("ratings") or {}).items():
            if float(robj.get("rating", 0)) >= 4.0:
                item_users[int(mid_s)].add(uid)

    collab_scores: Dict[int, float] = defaultdict(float)
    for seed_id in positive_ids:
        seed_users = item_users.get(seed_id, set()) - {user_id}
        if not seed_users:
            continue
        for cand_id, cand_users in item_users.items():
            if cand_id in positive_ids:
                continue
            overlap = len(seed_users & cand_users)
            if overlap > 0:
                denom = math.sqrt(len(seed_users) * len(cand_users)) or 1.0
                collab_scores[cand_id] += overlap / denom
    return dict(collab_scores)


# ---------------------------------------------------------------------------
# Dynamic Candidate Pool Builder (Local Catalog + Targeted Behavioral Discovery)
# ---------------------------------------------------------------------------

async def _tmdb_discover_candidates(params: Dict[str, Any], media_type: str = "movie") -> List[Dict[str, Any]]:
    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if not key or key in ("mock", "your-tmdb-api-key"):
        return []
    headers = {"Content-Type": "application/json"}
    req = {"page": 1, "include_adult": "false", **params}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        req["api_key"] = key
    endpoint = "/discover/tv" if media_type == "tv" else "/discover/movie"
    try:
        async with httpx.AsyncClient(timeout=4.0) as client:
            resp = await client.get(f"{_TMDB_BASE}{endpoint}", headers=headers, params=req)
            if resp.status_code == 200:
                out = []
                for m in resp.json().get("results", []):
                    if not m.get("id"):
                        continue
                    out.append(
                        {
                            "id": int(m["id"]),
                            "title": m.get("title") or m.get("name") or "",
                            "overview": m.get("overview") or "",
                            "poster_path": m.get("poster_path") or "",
                            "backdrop_path": m.get("backdrop_path") or "",
                            "release_date": m.get("release_date") or m.get("first_air_date") or "",
                            "release_year": str(m.get("release_date") or m.get("first_air_date") or "")[:4],
                            "vote_average": float(m.get("vote_average") or 0.0),
                            "vote_count": int(m.get("vote_count") or 0),
                            "popularity": float(m.get("popularity") or 0.0),
                            "genres": _normalize_genres(m.get("genre_ids") or m.get("genres")),
                            "original_language": str(m.get("original_language") or "en").lower(),
                            "origin_country": _normalize_country(m),
                            "media_type": media_type,
                            "content_type": "tv_series" if media_type == "tv" else "movie",
                            "is_playable": False,
                            "availability_badge": "Discover",
                        }
                    )
                return out
    except Exception:
        pass
    return []


async def _assemble_candidate_pool(
    profile: Dict[str, Any],
    extra_candidates: Optional[List[Dict[str, Any]]] = None,
    allow_tmdb_expansion: bool = True,
) -> List[Dict[str, Any]]:
    by_id: Dict[int, Dict[str, Any]] = {}

    # 1. Local playable ViesMFlix catalog items (highest availability priority)
    for raw in list_all_overrides().values():
        if raw.get("is_deleted"):
            continue
        mid = raw.get("id")
        if mid is None:
            continue
        try:
            mid_int = int(mid)
        except Exception:
            continue
        has_video = bool(raw.get("stream_url") or raw.get("playback_url") or raw.get("ia_identifier"))
        by_id[mid_int] = {
            "id": mid_int,
            "title": raw.get("title") or f"Title #{mid_int}",
            "overview": raw.get("overview") or "",
            "poster_path": raw.get("poster_path") or "",
            "backdrop_path": raw.get("backdrop_path") or "",
            "release_date": raw.get("release_date") or "",
            "release_year": str(raw.get("release_date") or "")[:4],
            "vote_average": float(raw.get("vote_average") or 7.2),
            "vote_count": int(raw.get("vote_count") or 100),
            "popularity": float(raw.get("popularity") or 50.0),
            "runtime_minutes": int(raw.get("runtime") or 110),
            "genres": _normalize_genres(raw.get("genres") or raw.get("genre_ids")),
            "original_language": str(raw.get("original_language") or "en").lower(),
            "origin_country": _normalize_country(raw),
            "media_type": raw.get("media_type") or "movie",
            "content_type": raw.get("content_type") or "movie",
            "is_playable": has_video,
            "availability_badge": "Watch Now" if has_video else "Catalog",
        }

    # 2. Extra explicitly provided candidates (e.g. from unit tests or search)
    for it in extra_candidates or []:
        if it.get("id") is not None:
            mid_int = int(it["id"])
            by_id[mid_int] = {
                **it,
                "id": mid_int,
                "genres": _normalize_genres(it.get("genres") or it.get("genre_ids")),
                "origin_country": _normalize_country(it),
                "original_language": str(it.get("original_language") or it.get("language") or "en").lower(),
            }

    # 3. Targeted Behavioral Cluster Expansion (e.g., if user watches Korean Action, fetch Korean Action!)
    if allow_tmdb_expansion:
        tasks = []
        clusters = profile.get("dominant_clusters") or []
        for cl in clusters[:2]:
            gid = _GENRE_NAME_TO_ID.get(str(cl.get("genre", "")).lower())
            p: Dict[str, Any] = {"sort_by": "vote_average.desc", "vote_count.gte": 30}
            if gid:
                p["with_genres"] = str(gid)
            if cl.get("country") and cl["country"] != "US":
                p["with_origin_country"] = cl["country"]
            if cl.get("language") and cl["language"] != "en":
                p["with_original_language"] = cl["language"]
            tasks.append(_tmdb_discover_candidates(p))

        if not tasks:
            # Cold-start diverse pool across top global + African + Korean cinema
            tasks.append(_tmdb_discover_candidates({"sort_by": "vote_average.desc", "vote_count.gte": 300}))
            tasks.append(_tmdb_discover_candidates({"with_origin_country": "KR", "with_genres": "28,53", "sort_by": "popularity.desc"}))
            tasks.append(_tmdb_discover_candidates({"with_origin_country": "NG|ZA|KE|UG", "sort_by": "popularity.desc"}))

        batches = await asyncio.gather(*tasks, return_exceptions=True)
        for batch in batches:
            if isinstance(batch, list):
                for item in batch:
                    by_id.setdefault(item["id"], item)

    return list(by_id.values())


# ---------------------------------------------------------------------------
# Core Hybrid Scoring + MMR Diversity Re-Ranker
# ---------------------------------------------------------------------------

def score_and_rank_candidates(
    candidates: List[Dict[str, Any]],
    profile: Dict[str, Any],
    *,
    user_id: str = "guest",
    limit: int = 16,
    mood_filter: Optional[str] = None,
    max_duration_minutes: Optional[int] = None,
    nl_query: Optional[str] = None,
    exclude_seen: bool = True,
) -> List[Dict[str, Any]]:
    """
    Hybrid scorer combining:
      - 9-signal behavioral affinity (genre + country + language + cluster synergy)
      - TF-IDF content similarity to user's positive items & search query
      - Collaborative item-item similarity
      - Mood / Natural Language intent alignment
      - Quality & playability bonus (NOT raw TMDB popularity!)
      - MMR diversity re-ranking
    """
    if not candidates:
        return []

    tfidf_vecs = _build_tfidf_vectors(candidates)
    collab_map = _build_collaborative_scores(user_id, profile["positive_movie_ids"])

    # Build user TF-IDF centroid from positive items + search keywords
    user_vec: Dict[str, float] = defaultdict(float)
    for pid in profile["positive_movie_ids"]:
        if pid in tfidf_vecs:
            for term, val in tfidf_vecs[pid].items():
                user_vec[term] += val
    for kw, cnt in (profile.get("search_keywords") or {}).items():
        user_vec[kw] += 0.35 * cnt
    if nl_query:
        for tok in re.findall(r"[a-z0-9]{3,}", nl_query.lower()):
            if tok not in _STOPWORDS:
                user_vec[tok] += 1.2
    # Normalize user vector
    u_norm = math.sqrt(sum(v * v for v in user_vec.values())) or 1.0
    user_centroid = {t: v / u_norm for t, v in user_vec.items()}

    mood_cfg = _MOOD_PROFILES.get((mood_filter or "").strip().lower())
    genre_weights = profile["genre_weights"]
    country_weights = profile["country_weights"]
    language_weights = profile["language_weights"]
    max_gw = max((abs(v) for v in genre_weights.values()), default=1.0) or 1.0
    max_cw = max((abs(v) for v in country_weights.values()), default=1.0) or 1.0
    max_lw = max((abs(v) for v in language_weights.values()), default=1.0) or 1.0
    top_clusters = {c["cluster_key"]: c for c in (profile.get("dominant_clusters") or [])}

    scored: List[Tuple[float, Dict[str, Any]]] = []
    excluded_ids = set(profile["skipped_movie_ids"])
    if exclude_seen:
        excluded_ids |= set(profile["watched_completed_ids"])

    for item in candidates:
        mid = int(item["id"])
        if mid in excluded_ids:
            continue

        runtime = int(item.get("runtime_minutes") or item.get("runtime") or 105)
        if max_duration_minutes and runtime > max_duration_minutes + 15:
            continue

        item_genres = _normalize_genres(item.get("genres") or item.get("genre_ids"))
        item_country = _normalize_country(item)
        item_lang = str(item.get("original_language") or item.get("language") or "en").lower()

        # 1. Behavioral Genre Score (-1.0 to +1.0)
        g_raw = sum(genre_weights.get(g, 0.0) for g in item_genres) / max(1, len(item_genres))
        g_score = max(-1.0, min(1.0, g_raw / max_gw))

        # 2. Behavioral Country & Language Score (-1.0 to +1.0)
        c_score = max(-1.0, min(1.0, country_weights.get(item_country, 0.0) / max_cw))
        l_score = max(-1.0, min(1.0, language_weights.get(item_lang, 0.0) / max_lw))

        # 3. Multi-trait Cluster Synergy Bonus (e.g., Korean + Action completed frequently!)
        cluster_bonus = 0.0
        matched_cluster: Optional[Dict[str, Any]] = None
        for g in item_genres:
            ckey = f"{item_country}|{g}"
            if ckey in top_clusters:
                cl = top_clusters[ckey]
                comp_boost = 0.25 if cl.get("avg_completion", 0) >= 0.75 else 0.12
                cluster_bonus = max(cluster_bonus, comp_boost + min(0.25, 0.05 * cl.get("watch_count", 0)))
                matched_cluster = cl

        # 4. Content-Based TF-IDF Cosine Similarity
        tfidf_score = _cosine_sim(user_centroid, tfidf_vecs.get(mid, {}))

        # 5. Collaborative Filtering Score
        collab_score = min(1.0, collab_map.get(mid, 0.0))

        # 6. Mood Alignment
        mood_score = 0.0
        if mood_cfg:
            mg_hits = sum(1 for g in item_genres if g in mood_cfg["genres"])
            blob = f"{item.get('title', '')} {item.get('overview', '')}".lower()
            mk_hits = sum(1 for kw in mood_cfg["keywords"] if kw in blob)
            mood_score = min(1.0, 0.45 * mg_hits + 0.2 * mk_hits)

        # 7. Quality & Playability Signal (decoupled from raw TMDB popularity)
        rating_quality = min(1.0, float(item.get("vote_average") or 6.5) / 10.0)
        playable_bonus = 0.12 if item.get("is_playable") else 0.0

        final_score = (
            0.34 * g_score
            + 0.18 * c_score
            + 0.12 * l_score
            + 0.22 * tfidf_score
            + 0.14 * collab_score
            + cluster_bonus
            + (0.35 * mood_score if mood_cfg else 0.0)
            + 0.15 * rating_quality
            + playable_bonus
        )

        # Build human-readable grounded explanation
        reasons: List[str] = []
        if matched_cluster and matched_cluster.get("watch_count", 0) >= 2:
            pct = int(round(matched_cluster.get("avg_completion", 0.85) * 100))
            reasons.append(
                f"You watched {matched_cluster['watch_count']} {matched_cluster['label']} titles ({pct}% avg completion)"
            )
        elif matched_cluster:
            reasons.append(f"Strong match for your {matched_cluster['label']} taste")
        else:
            top_hit_genres = [g for g in item_genres if genre_weights.get(g, 0) > 0]
            if top_hit_genres:
                reasons.append(f"Matches your favorite genres ({', '.join(top_hit_genres[:2])})")
        if mood_filter and mood_score > 0.2:
            reasons.append(f"Fits your {mood_filter} mood")
        if collab_score > 0.15:
            reasons.append("Loved by viewers with similar taste")
        if not reasons:
            reasons.append(
                f"Highly rated ({float(item.get('vote_average') or 7.0):.1f}/10) discovery pick"
            )

        match_pct = int(max(62, min(99, round(68 + final_score * 32))))
        enriched = {
            **item,
            "recommendation_score": round(final_score, 4),
            "match_percentage": match_pct,
            "explanation": " • ".join(reasons[:2]),
            "matched_signals": {
                "genre_affinity": round(g_score, 3),
                "country_language_affinity": round((c_score + l_score) / 2.0, 3),
                "tfidf_similarity": round(tfidf_score, 3),
                "collaborative_score": round(collab_score, 3),
                "cluster_bonus": round(cluster_bonus, 3),
            },
        }
        scored.append((final_score, enriched))

    scored.sort(key=lambda pair: pair[0], reverse=True)

    # MMR Diversity Re-Ranking (lambda = 0.78 relevance, 0.22 novelty)
    selected: List[Dict[str, Any]] = []
    pool = list(scored[: max(limit * 3, 40)])
    lam = 0.78
    while pool and len(selected) < limit:
        if not selected:
            selected.append(pool.pop(0)[1])
            continue
        best_idx = 0
        best_mmr = -1e9
        for i, (rel, cand) in enumerate(pool):
            cvec = tfidf_vecs.get(int(cand["id"]), {})
            max_sim = max(
                (_cosine_sim(cvec, tfidf_vecs.get(int(s["id"]), {})) for s in selected),
                default=0.0,
            )
            mmr = lam * rel - (1.0 - lam) * max_sim
            if mmr > best_mmr:
                best_mmr = mmr
                best_idx = i
        selected.append(pool.pop(best_idx)[1])

    return selected


# ---------------------------------------------------------------------------
# High-Level Public API Functions for All 7 AI Features
# ---------------------------------------------------------------------------

async def get_smart_recommendations(
    user_id: str,
    *,
    db: Optional[AsyncSession] = None,
    limit: int = 16,
    mood: Optional[str] = None,
    max_duration_minutes: Optional[int] = None,
    extra_candidates: Optional[List[Dict[str, Any]]] = None,
    allow_tmdb_expansion: bool = True,
) -> Dict[str, Any]:
    signals = await _collect_all_9_signals(user_id, db=db)
    profile = build_user_taste_profile(signals)
    candidates = await _assemble_candidate_pool(
        profile,
        extra_candidates=extra_candidates,
        allow_tmdb_expansion=allow_tmdb_expansion,
    )
    ranked = score_and_rank_candidates(
        candidates,
        profile,
        user_id=user_id,
        limit=limit,
        mood_filter=mood,
        max_duration_minutes=max_duration_minutes,
    )
    return {
        "user_id": user_id,
        "engine": "viesmflix_hybrid_tfidf_collab_9signal_v1",
        "dominant_clusters": profile["dominant_clusters"],
        "top_genres": profile["top_genres"],
        "top_countries": profile["top_countries"],
        "avg_completion_pct": profile["avg_completion_pct"],
        "signal_summary": profile["signal_summary"],
        "recommendations": ranked,
    }


async def natural_language_search(
    user_id: str,
    sentence: str,
    *,
    db: Optional[AsyncSession] = None,
    limit: int = 15,
) -> Dict[str, Any]:
    """Parses ordinary natural language sentences into structured discovery + personalized TF-IDF ranking."""
    q_clean = (sentence or "").strip()
    q_low = q_clean.lower()

    # Record search signal automatically so future recommendations learn from searches!
    if q_clean:
        record_behavioral_signal(user_id, "search", query=q_clean)

    extracted_genres: List[str] = []
    extracted_country: Optional[str] = None
    extracted_lang: Optional[str] = None
    extracted_mood: Optional[str] = None
    max_runtime: Optional[int] = None
    year_from: Optional[int] = None
    year_to: Optional[int] = None
    min_rating: Optional[float] = None

    for gkw, gid in _GENRE_NAME_TO_ID.items():
        if re.search(rf"\b{re.escape(gkw)}\b", q_low):
            gname = _GENRE_ID_TO_NAME.get(gid)
            if gname and gname not in extracted_genres:
                extracted_genres.append(gname)

    for ckw, (cc, lc) in _COUNTRY_KEYWORDS.items():
        if re.search(rf"\b{re.escape(ckw)}\b", q_low):
            extracted_country = cc
            extracted_lang = lc
            break

    for mkey in _MOOD_PROFILES.keys():
        if mkey in q_low:
            extracted_mood = mkey
            break

    # Runtime hints ("under 90 minutes", "under 2 hours", "short movie")
    m_min = re.search(r"under\s+(\d+)\s*(?:min|minute)", q_low)
    m_hr = re.search(r"under\s+(\d+)\s*(?:hr|hour)", q_low)
    if m_min:
        max_runtime = int(m_min.group(1))
    elif m_hr:
        max_runtime = int(m_hr.group(1)) * 60
    elif "short" in q_low:
        max_runtime = 95

    # Year range or after year ("2024-2026", "after 2020")
    m_range = re.search(r"(19\d\d|20\d\d)\s*[-–to]+\s*(19\d\d|20\d\d)", q_low)
    m_after = re.search(r"(?:after|since|from)\s+(19\d\d|20\d\d)", q_low)
    if m_range:
        year_from, year_to = int(m_range.group(1)), int(m_range.group(2))
    elif m_after:
        year_from = int(m_after.group(1))

    m_rat = re.search(r"(?:rating|rated|imdb)\s*(?:above|over|>|>=)?\s*(\d(?:\.\d)?)", q_low)
    if m_rat:
        min_rating = float(m_rat.group(1))

    # Build targeted TMDB discover query for extracted NL filters
    tmdb_params: Dict[str, Any] = {"sort_by": "vote_average.desc", "vote_count.gte": 25}
    if extracted_genres:
        gids = [str(_GENRE_NAME_TO_ID[g.lower()]) for g in extracted_genres if g.lower() in _GENRE_NAME_TO_ID]
        if gids:
            tmdb_params["with_genres"] = ",".join(gids)
    if extracted_country:
        tmdb_params["with_origin_country"] = extracted_country
    if extracted_lang:
        tmdb_params["with_original_language"] = extracted_lang
    if max_runtime:
        tmdb_params["with_runtime.lte"] = max_runtime
    if year_from:
        tmdb_params["primary_release_date.gte"] = f"{year_from}-01-01"
    if year_to:
        tmdb_params["primary_release_date.lte"] = f"{year_to}-12-31"
    if min_rating:
        tmdb_params["vote_average.gte"] = min_rating

    signals = await _collect_all_9_signals(user_id, db=db)
    profile = build_user_taste_profile(signals)
    nl_candidates = await _tmdb_discover_candidates(tmdb_params)
    pool = await _assemble_candidate_pool(profile, extra_candidates=nl_candidates, allow_tmdb_expansion=not bool(nl_candidates))
    ranked = score_and_rank_candidates(
        pool,
        profile,
        user_id=user_id,
        limit=limit,
        mood_filter=extracted_mood,
        max_duration_minutes=max_runtime,
        nl_query=q_clean,
        exclude_seen=False,
    )

    return {
        "query": q_clean,
        "parsed_intent": {
            "genres": extracted_genres,
            "country": extracted_country,
            "language": extracted_lang,
            "mood": extracted_mood,
            "max_duration_minutes": max_runtime,
            "year_from": year_from,
            "year_to": year_to,
            "min_rating": min_rating,
        },
        "total_matches": len(ranked),
        "results": ranked,
    }


async def discover_similar_movies(
    movie_id: int,
    *,
    user_id: str = "guest",
    db: Optional[AsyncSession] = None,
    limit: int = 12,
) -> Dict[str, Any]:
    """Open-source TF-IDF content similarity + collaborative similarity + user taste re-ranking."""
    signals = await _collect_all_9_signals(user_id, db=db)
    profile = build_user_taste_profile(signals)

    # Fetch seed metadata & TMDB similar/recommendations as candidate enrichment
    seed_item: Optional[Dict[str, Any]] = None
    extra: List[Dict[str, Any]] = []
    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if key and key not in ("mock", "your-tmdb-api-key"):
        headers = {"Content-Type": "application/json"}
        params: Dict[str, Any] = {"append_to_response": "similar,recommendations"}
        if key.startswith("eyJ") or "." in key:
            headers["Authorization"] = f"Bearer {key}"
        else:
            params["api_key"] = key
        try:
            async with httpx.AsyncClient(timeout=4.5) as client:
                resp = await client.get(f"{_TMDB_BASE}/movie/{movie_id}", headers=headers, params=params)
                if resp.status_code == 200:
                    d = resp.json()
                    seed_item = {
                        "id": int(d["id"]),
                        "title": d.get("title") or "",
                        "overview": d.get("overview") or "",
                        "genres": _normalize_genres(d.get("genres")),
                        "original_language": str(d.get("original_language") or "en").lower(),
                        "origin_country": _normalize_country(d),
                        "vote_average": float(d.get("vote_average") or 7.0),
                    }
                    for bucket_key in ("recommendations", "similar"):
                        for m in ((d.get(bucket_key) or {}).get("results") or []):
                            if m.get("id"):
                                extra.append(
                                    {
                                        "id": int(m["id"]),
                                        "title": m.get("title") or "",
                                        "overview": m.get("overview") or "",
                                        "poster_path": m.get("poster_path") or "",
                                        "backdrop_path": m.get("backdrop_path") or "",
                                        "release_date": m.get("release_date") or "",
                                        "vote_average": float(m.get("vote_average") or 0.0),
                                        "genres": _normalize_genres(m.get("genre_ids") or m.get("genres")),
                                        "original_language": str(m.get("original_language") or "en").lower(),
                                        "origin_country": _normalize_country(m),
                                        "media_type": "movie",
                                    }
                                )
        except Exception:
            pass

    pool = await _assemble_candidate_pool(
        profile,
        extra_candidates=([seed_item] if seed_item else []) + extra,
        allow_tmdb_expansion=not bool(extra),
    )
    vecs = _build_tfidf_vectors(pool)
    seed_vec = vecs.get(int(movie_id), {})
    collab = _build_collaborative_scores(user_id, {int(movie_id)})

    scored = []
    for item in pool:
        cid = int(item["id"])
        if cid == int(movie_id) or cid in profile["skipped_movie_ids"]:
            continue
        content_sim = _cosine_sim(seed_vec, vecs.get(cid, {}))
        co_sim = min(1.0, collab.get(cid, 0.0))
        same_country = 0.15 if (seed_item and _normalize_country(item) == _normalize_country(seed_item)) else 0.0
        g_affinity = sum(profile["genre_weights"].get(g, 0.0) for g in _normalize_genres(item.get("genres"))) * 0.02
        total = 0.62 * content_sim + 0.22 * co_sim + same_country + max(-0.1, min(0.15, g_affinity))
        scored.append(
            (
                total,
                {
                    **item,
                    "similarity_percentage": int(max(60, min(99, round(65 + total * 35)))),
                    "explanation": (
                        f"Shares themes & style with {seed_item['title']}"
                        if seed_item
                        else "High content & viewer similarity"
                    ),
                },
            )
        )
    scored.sort(key=lambda x: x[0], reverse=True)
    return {
        "seed_movie_id": movie_id,
        "seed_title": seed_item["title"] if seed_item else None,
        "similar_movies": [item for _, item in scored[:limit]],
    }


async def generate_smart_collections(
    user_id: str,
    *,
    db: Optional[AsyncSession] = None,
) -> Dict[str, Any]:
    """Automatically organizes movies into personalized Smart Collections based on user signals."""
    signals = await _collect_all_9_signals(user_id, db=db)
    profile = build_user_taste_profile(signals)
    collections: List[Dict[str, Any]] = []

    # Collection 1: Dominant Behavioral Cluster (e.g. "Korean Action Mastery")
    if profile["dominant_clusters"]:
        top_cl = profile["dominant_clusters"][0]
        gid = _GENRE_NAME_TO_ID.get(top_cl["genre"].lower())
        p: Dict[str, Any] = {"sort_by": "vote_average.desc", "vote_count.gte": 30}
        if gid:
            p["with_genres"] = str(gid)
        if top_cl["country"] != "US":
            p["with_origin_country"] = top_cl["country"]
        items = await _tmdb_discover_candidates(p)
        if items:
            collections.append(
                {
                    "id": f"cluster_{top_cl['cluster_key'].lower()}",
                    "title": f"{top_cl['label']} Picks For You",
                    "subtitle": f"Auto-curated from your {top_cl['watch_count'] or 'recent'} {top_cl['label']} sessions",
                    "badge": "PERSONALIZED",
                    "items": items[:10],
                }
            )

    # Collection 2: Quick Gems Under 100 Minutes
    quick_items = await _tmdb_discover_candidates(
        {"with_runtime.lte": 100, "vote_average.gte": 7.0, "vote_count.gte": 100, "sort_by": "vote_average.desc"}
    )
    if quick_items:
        collections.append(
            {
                "id": "quick_gems_under_100m",
                "title": "Tight & Gripping (Under 100 Min)",
                "subtitle": "Critically acclaimed stories you can finish tonight",
                "badge": "UNDER 100M",
                "items": quick_items[:10],
            }
        )

    # Collection 3: African & Global Cinema Spotlight
    afro_items = await _tmdb_discover_candidates(
        {"with_origin_country": "NG|ZA|KE|UG", "sort_by": "popularity.desc"}
    )
    if afro_items:
        collections.append(
            {
                "id": "african_cinema_spotlight",
                "title": "African Cinema Spotlight",
                "subtitle": "Handpicked stories from Uganda, Nigeria, Kenya & South Africa",
                "badge": "AFRICA",
                "items": afro_items[:10],
            }
        )

    # Collection 4: High-Rated Mind-Benders
    mind_items = await _tmdb_discover_candidates(
        {"with_genres": "878,9648", "vote_average.gte": 7.3, "vote_count.gte": 200, "sort_by": "vote_average.desc"}
    )
    if mind_items:
        collections.append(
            {
                "id": "cerebral_mind_benders",
                "title": "Smart Twists & Mind-Benders",
                "subtitle": "Sci-Fi mysteries and cerebral thrillers rated 7.3+",
                "badge": "SMART COLLECTION",
                "items": mind_items[:10],
            }
        )

    return {
        "user_id": user_id,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "collections": collections,
    }


async def generate_personalized_summary(
    user_id: str,
    *,
    title: str,
    overview: str = "",
    genres: Optional[List[Any]] = None,
    release_year: Optional[str] = None,
    runtime_minutes: Optional[int] = None,
    original_language: Optional[str] = None,
    db: Optional[AsyncSession] = None,
) -> Dict[str, Any]:
    """
    Generates a concise, spoiler-safe, personalized pitch tailored to the user's
    behavioral taste profile (highlighting the exact aspects they enjoy most).
    """
    signals = await _collect_all_9_signals(user_id, db=db)
    profile = build_user_taste_profile(signals)
    norm_genres = _normalize_genres(genres)
    top_user_genres = set(profile.get("top_genres") or [])
    matching_genres = [g for g in norm_genres if g in top_user_genres]

    # Craft a crisp, spoiler-free 2-sentence personalized summary
    first_sentence = ""
    if overview.strip():
        parts = re.split(r"(?<=[.!?])\s+", overview.strip())
        first_sentence = parts[0]
        if len(first_sentence) > 210:
            first_sentence = first_sentence[:207].rstrip() + "..."
    else:
        g_text = "/".join(norm_genres[:2]) if norm_genres else "cinematic"
        first_sentence = f"{title} is a {g_text.lower()} story built around gripping stakes and memorable characters."

    if matching_genres:
        angle = f"Tailored for you: leans directly into your love for {' & '.join(matching_genres[:2])}"
    elif profile["dominant_clusters"]:
        angle = f"Tailored for you: complements your {profile['dominant_clusters'][0]['label']} streak"
    else:
        angle = "Spoiler-free quick take curated by Vies AI"

    extras = []
    if runtime_minutes and runtime_minutes > 0:
        extras.append(f"{runtime_minutes} min")
    if release_year:
        extras.append(str(release_year)[:4])
    if original_language:
        extras.append(original_language.upper())
    meta_tail = f" ({' • '.join(extras)})" if extras else ""

    summary = f"{first_sentence} {angle}{meta_tail}."
    return {
        "title": title,
        "personalized_summary": summary,
        "matched_taste_hooks": matching_genres or profile["top_genres"][:2],
        "spoiler_safe": True,
    }
