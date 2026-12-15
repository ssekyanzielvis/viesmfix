"""Unified TMDB API client for TV Series discovery, metadata, seasons, episodes,
trailers, credits, recommendations, and unified movie/TV search.

Reuses `settings.TMDB_API_KEY` (supports both v3 API key and v4 Bearer JWT),
provides TTL caching, 429 rate-limit backoff, and bounded retries.
"""

from __future__ import annotations

import asyncio
import time
from typing import Any, Dict, List, Optional, Tuple

import httpx

from app.core.config import settings

TMDB_BASE = "https://api.themoviedb.org/3"
TMDB_IMG = "https://image.tmdb.org/t/p"

# Official TMDB TV Genre IDs -> discovery filters
TV_CATEGORY_FILTERS: Dict[str, Dict[str, Any]] = {
    "popular": {"endpoint": "/tv/popular"},
    "trending": {"endpoint": "/trending/tv/week"},
    "trending_day": {"endpoint": "/trending/tv/day"},
    "latest": {"endpoint": "/discover/tv", "params": {"sort_by": "first_air_date.desc", "vote_count.gte": 10}},
    "top_rated": {"endpoint": "/tv/top_rated"},
    "on_the_air": {"endpoint": "/tv/on_the_air"},
    "airing_today": {"endpoint": "/tv/airing_today"},
    "recently_released": {"endpoint": "/discover/tv", "params": {"sort_by": "first_air_date.desc", "vote_count.gte": 5}},
    "action_adventure": {"endpoint": "/discover/tv", "params": {"with_genres": "10759", "sort_by": "popularity.desc"}},
    "drama": {"endpoint": "/discover/tv", "params": {"with_genres": "18", "sort_by": "popularity.desc"}},
    "comedy": {"endpoint": "/discover/tv", "params": {"with_genres": "35", "sort_by": "popularity.desc"}},
    "crime": {"endpoint": "/discover/tv", "params": {"with_genres": "80", "sort_by": "popularity.desc"}},
    "sci_fi": {"endpoint": "/discover/tv", "params": {"with_genres": "10765", "sort_by": "popularity.desc"}},
    "mystery": {"endpoint": "/discover/tv", "params": {"with_genres": "9648", "sort_by": "popularity.desc"}},
    "animation": {"endpoint": "/discover/tv", "params": {"with_genres": "16", "sort_by": "popularity.desc"}},
    "korean": {"endpoint": "/discover/tv", "params": {"with_origin_country": "KR", "sort_by": "popularity.desc"}},
    "indian": {"endpoint": "/discover/tv", "params": {"with_origin_country": "IN", "sort_by": "popularity.desc"}},
    "turkish": {"endpoint": "/discover/tv", "params": {"with_origin_country": "TR", "sort_by": "popularity.desc"}},
    "american": {"endpoint": "/discover/tv", "params": {"with_origin_country": "US", "sort_by": "popularity.desc"}},
    "african": {"endpoint": "/discover/tv", "params": {"with_origin_country": "NG|ZA|KE|GH|EG", "sort_by": "popularity.desc"}},
}

_CACHE: Dict[str, Tuple[float, Any]] = {}
_LIST_TTL_SECONDS = 300.0
_DETAIL_TTL_SECONDS = 600.0
_HTTP_CLIENT: Optional[httpx.AsyncClient] = None


def _client() -> httpx.AsyncClient:
    global _HTTP_CLIENT
    if _HTTP_CLIENT is None or _HTTP_CLIENT.is_closed:
        _HTTP_CLIENT = httpx.AsyncClient(
            timeout=httpx.Timeout(15.0, connect=8.0),
            limits=httpx.Limits(max_keepalive_connections=10, max_connections=20),
        )
    return _HTTP_CLIENT


def _tmdb_key() -> str:
    return (getattr(settings, "TMDB_API_KEY", "") or "").strip()


def is_configured() -> bool:
    key = _tmdb_key()
    return bool(key) and key not in ("mock", "your-tmdb-api-key")


def _auth_headers_and_params(params: Optional[Dict[str, Any]] = None) -> Tuple[Dict[str, str], Dict[str, Any]]:
    key = _tmdb_key()
    headers = {"Content-Type": "application/json;charset=utf-8"}
    req_params = {k: v for k, v in (params or {}).items() if v is not None and v != ""}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        req_params["api_key"] = key
    return headers, req_params


async def _get_json(endpoint: str, params: Optional[Dict[str, Any]] = None, ttl: float = _LIST_TTL_SECONDS) -> Dict[str, Any]:
    if not is_configured():
        raise RuntimeError("TMDB_API_KEY is not configured")

    cache_key = f"{endpoint}:{sorted((params or {}).items())}"
    now = time.monotonic()
    cached = _CACHE.get(cache_key)
    if cached and (now - cached[0]) < ttl:
        return cached[1]

    headers, req_params = _auth_headers_and_params(params)
    last_error: Optional[Exception] = None
    client = _client()

    for attempt in range(3):
        try:
            resp = await client.get(f"{TMDB_BASE}{endpoint}", headers=headers, params=req_params)
            if resp.status_code == 429:
                retry_after = float(resp.headers.get("Retry-After", "1.5"))
                await asyncio.sleep(min(retry_after, 5.0))
                continue
            if resp.status_code >= 500:
                await asyncio.sleep(0.4 * (attempt + 1))
                continue
            resp.raise_for_status()
            data = resp.json()
            _CACHE[cache_key] = (now, data)
            return data
        except (httpx.TimeoutException, httpx.TransportError) as exc:
            last_error = exc
            await asyncio.sleep(0.3 * (attempt + 1))
        except httpx.HTTPStatusError as exc:
            last_error = exc
            break

    raise RuntimeError(f"TMDB request failed for {endpoint}: {last_error}")


def _img(path: Optional[str], size: str = "w500") -> str:
    if not path:
        return ""
    if path.startswith("http://") or path.startswith("https://"):
        return path
    return f"{TMDB_IMG}/{size}{path}"


def resolve_tv_content_type(
    item: Dict[str, Any],
    explicit_type: Optional[str] = None,
) -> str:
    """Resolve canonical TV content_type without false genre-only heuristics."""
    valid_tv_types = {
        "tv_series",
        "miniseries",
        "animated_series",
        "anime_series",
        "documentary_series",
        "multipart_content",
        "tv_special",
    }
    if explicit_type and explicit_type.strip().lower() in valid_tv_types:
        return explicit_type.strip().lower()
    if item.get("content_kind") == "multipart_movie":
        return "multipart_content"

    tmdb_type = str(item.get("type") or "").strip().lower()
    if tmdb_type == "miniseries":
        return "miniseries"

    genre_ids = set(item.get("genre_ids") or [])
    genre_names = {
        (g.get("name") if isinstance(g, dict) else str(g)).strip().lower()
        for g in (item.get("genres") or [])
    }
    for g in (item.get("genres") or []):
        if isinstance(g, dict) and g.get("id"):
            genre_ids.add(int(g["id"]))

    is_anim = 16 in genre_ids or "animation" in genre_names
    is_doc = 99 in genre_ids or "documentary" in genre_names
    origins = [str(c).upper() for c in (item.get("origin_country") or [])]
    if item.get("country"):
        origins.append(str(item["country"]).upper())
    orig_lang = str(item.get("original_language") or "").lower()
    is_jp = orig_lang == "ja" or "JP" in origins

    if is_anim and is_jp:
        return "anime_series"
    if is_anim:
        return "animated_series"
    if is_doc:
        return "documentary_series"
    return "tv_series"


def map_tv_summary(item: Dict[str, Any]) -> Dict[str, Any]:
    first_air = item.get("first_air_date") or ""
    return {
        "tmdb_id": item.get("id"),
        "media_type": "tv",
        "content_type": resolve_tv_content_type(item, item.get("content_type")),
        "title": item.get("name") or item.get("original_name") or "Untitled Series",
        "original_title": item.get("original_name") or "",
        "description": item.get("overview") or "",
        "poster_url": _img(item.get("poster_path"), "w500"),
        "background_url": _img(item.get("backdrop_path"), "w1280"),
        "first_air_date": first_air or None,
        "release_year": int(first_air[:4]) if len(first_air) >= 4 and first_air[:4].isdigit() else None,
        "vote_average": item.get("vote_average") or 0.0,
        "vote_count": item.get("vote_count") or 0,
        "popularity": item.get("popularity") or 0.0,
        "origin_country": item.get("origin_country") or [],
        "original_language": item.get("original_language") or "",
        "genre_ids": item.get("genre_ids") or [],
    }


def _extract_trailer_url(videos_obj: Optional[Dict[str, Any]]) -> str:
    results = (videos_obj or {}).get("results") or []
    for v in results:
        if v.get("site") == "YouTube" and v.get("type") in ("Trailer", "Teaser") and v.get("key"):
            return f"https://www.youtube.com/watch?v={v['key']}"
    return ""


# ── Required 14 TMDB TV Endpoints ─────────────────────────────────────────────

async def search_tv(
    query: str,
    page: int = 1,
    language: str = "en-US",
    first_air_date_year: Optional[int] = None,
) -> Dict[str, Any]:
    data = await _get_json(
        "/search/tv",
        {
            "query": query,
            "page": page,
            "language": language,
            "first_air_date_year": first_air_date_year,
        },
    )
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "total_results": data.get("total_results", 0),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def discover_tv(
    *,
    page: int = 1,
    with_genres: Optional[str] = None,
    first_air_date_year: Optional[int] = None,
    language: str = "en-US",
    sort_by: str = "popularity.desc",
    vote_average_gte: Optional[float] = None,
    with_origin_country: Optional[str] = None,
    with_original_language: Optional[str] = None,
) -> Dict[str, Any]:
    data = await _get_json(
        "/discover/tv",
        {
            "page": page,
            "with_genres": with_genres,
            "first_air_date_year": first_air_date_year,
            "language": language,
            "sort_by": sort_by,
            "vote_average.gte": vote_average_gte,
            "with_origin_country": with_origin_country,
            "with_original_language": with_original_language,
        },
    )
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "total_results": data.get("total_results", 0),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_popular_tv(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/tv/popular", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_top_rated_tv(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/tv/top_rated", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_on_the_air_tv(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/tv/on_the_air", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_airing_today_tv(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/tv/airing_today", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_trending_tv(time_window: str = "week", page: int = 1) -> Dict[str, Any]:
    tw = "day" if time_window == "day" else "week"
    data = await _get_json(f"/trending/tv/{tw}", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


def _map_person_list(items: List[Dict[str, Any]], default_role: str = "Cast", limit: int = 20) -> List[Dict[str, Any]]:
    mapped: List[Dict[str, Any]] = []
    for p in (items or [])[:limit]:
        role = p.get("character") or p.get("job") or p.get("department")
        if not role and isinstance(p.get("roles"), list) and p["roles"]:
            role = ", ".join(r.get("character") for r in p["roles"][:2] if r.get("character"))
        if not role and isinstance(p.get("jobs"), list) and p["jobs"]:
            role = ", ".join(j.get("job") for j in p["jobs"][:2] if j.get("job"))
        mapped.append({
            "id": p.get("id"),
            "name": p.get("name") or "",
            "role": role or default_role,
            "department": p.get("known_for_department") or p.get("department") or default_role,
            "episode_count": p.get("total_episode_count"),
            "profile_url": _img(p.get("profile_path"), "w185"),
        })
    return mapped


async def get_tv_details(series_id: int) -> Dict[str, Any]:
    d = await _get_json(
        f"/tv/{series_id}",
        {"append_to_response": "credits,aggregate_credits,videos,images,content_ratings,external_ids,recommendations,similar"},
        ttl=_DETAIL_TTL_SECONDS,
    )
    agg_cast = (d.get("aggregate_credits") or {}).get("cast") or (d.get("credits") or {}).get("cast") or []
    agg_crew = (d.get("aggregate_credits") or {}).get("crew") or (d.get("credits") or {}).get("crew") or []
    cast = _map_person_list(agg_cast, "Cast", 24)
    crew = _map_person_list(agg_crew, "Crew", 15)

    ratings_list = (d.get("content_ratings") or {}).get("results") or []
    us_rating = next(
        (r.get("rating") for r in ratings_list if r.get("iso_3166_1") == "US" and r.get("rating")),
        next((r.get("rating") for r in ratings_list if r.get("rating")), "TV-14"),
    )
    content_ratings_by_country = {
        r.get("iso_3166_1"): r.get("rating")
        for r in ratings_list
        if r.get("iso_3166_1") and r.get("rating")
    }

    first_air = d.get("first_air_date") or ""
    last_air = d.get("last_air_date") or ""
    seasons = [
        {
            "season_number": s.get("season_number"),
            "title": s.get("name") or ("Specials" if s.get("season_number") == 0 else f"Season {s.get('season_number')}"),
            "description": s.get("overview") or "",
            "episode_count": s.get("episode_count", 0),
            "air_date": s.get("air_date"),
            "poster_url": _img(s.get("poster_path"), "w500"),
            "vote_average": s.get("vote_average") or 0.0,
            "is_specials": int(s.get("season_number") or 0) == 0,
            "tmdb_season_id": s.get("id"),
        }
        for s in (d.get("seasons") or [])
        if (s.get("season_number") or 0) >= 0
    ]

    videos = [
        {
            "id": v.get("id"),
            "key": v.get("key"),
            "name": v.get("name") or "Video",
            "site": v.get("site") or "YouTube",
            "type": v.get("type") or "Clip",
            "official": bool(v.get("official", False)),
            "published_at": v.get("published_at"),
            "url": f"https://www.youtube.com/watch?v={v['key']}" if v.get("site") == "YouTube" and v.get("key") else "",
        }
        for v in ((d.get("videos") or {}).get("results") or [])
        if v.get("key")
    ]

    img_obj = d.get("images") or {}
    images = {
        "backdrops": [_img(b.get("file_path"), "w1280") for b in (img_obj.get("backdrops") or [])[:12] if b.get("file_path")],
        "posters": [_img(p.get("file_path"), "w500") for p in (img_obj.get("posters") or [])[:12] if p.get("file_path")],
        "logos": [_img(l.get("file_path"), "w500") for l in (img_obj.get("logos") or [])[:6] if l.get("file_path")],
    }

    created_by = [
        {
            "id": c.get("id"),
            "name": c.get("name") or "",
            "profile_url": _img(c.get("profile_path"), "w185"),
        }
        for c in (d.get("created_by") or [])
        if c.get("name")
    ]
    networks = [
        {
            "id": n.get("id"),
            "name": n.get("name") or "",
            "logo_url": _img(n.get("logo_path"), "w300"),
            "origin_country": n.get("origin_country") or "",
        }
        for n in (d.get("networks") or [])
        if n.get("name")
    ]
    production_companies = [
        {
            "id": p.get("id"),
            "name": p.get("name") or "",
            "logo_url": _img(p.get("logo_path"), "w300"),
            "origin_country": p.get("origin_country") or "",
        }
        for p in (d.get("production_companies") or [])
        if p.get("name")
    ]

    next_ep_raw = d.get("next_episode_to_air")
    next_ep = (
        {
            "tmdb_episode_id": next_ep_raw.get("id"),
            "season_number": next_ep_raw.get("season_number"),
            "episode_number": next_ep_raw.get("episode_number"),
            "title": next_ep_raw.get("name") or "",
            "description": next_ep_raw.get("overview") or "",
            "air_date": next_ep_raw.get("air_date"),
            "thumbnail_url": _img(next_ep_raw.get("still_path"), "w500"),
        }
        if isinstance(next_ep_raw, dict)
        else None
    )

    return {
        "tmdb_id": d.get("id"),
        "media_type": "tv",
        "content_type": resolve_tv_content_type(d),
        "title": d.get("name") or d.get("original_name") or "Untitled Series",
        "original_title": d.get("original_name") or "",
        "tagline": d.get("tagline") or "",
        "description": d.get("overview") or "",
        "status": d.get("status") or "Returning Series",
        "tmdb_status": d.get("status") or "Returning Series",
        "in_production": bool(d.get("in_production", False)),
        "type": d.get("type") or "Scripted",
        "poster_url": _img(d.get("poster_path"), "w500"),
        "background_url": _img(d.get("backdrop_path"), "w1280"),
        "trailer_url": _extract_trailer_url(d.get("videos")),
        "videos": videos,
        "images": images,
        "genres": [g.get("name") for g in (d.get("genres") or []) if g.get("name")],
        "languages": [l.get("english_name") or l.get("name") for l in (d.get("spoken_languages") or []) if l.get("english_name") or l.get("name")],
        "original_language": d.get("original_language") or "en",
        "origin_country": d.get("origin_country") or ["US"],
        "country": (d.get("origin_country") or ["US"])[0] if d.get("origin_country") else "US",
        "release_year": int(first_air[:4]) if len(first_air) >= 4 and first_air[:4].isdigit() else None,
        "first_air_date": first_air or None,
        "last_air_date": last_air or None,
        "next_episode_to_air": next_ep,
        "episode_run_time": [int(x) for x in (d.get("episode_run_time") or []) if isinstance(x, (int, float))],
        "vote_average": d.get("vote_average") or 0.0,
        "vote_count": d.get("vote_count") or 0,
        "popularity": d.get("popularity") or 0.0,
        "number_of_seasons": d.get("number_of_seasons") or len([s for s in seasons if not s.get("is_specials")]),
        "number_of_episodes": d.get("number_of_episodes") or 0,
        "content_rating": us_rating,
        "content_ratings_by_country": content_ratings_by_country,
        "created_by": created_by,
        "networks": networks,
        "production_companies": production_companies,
        "external_ids": d.get("external_ids") or {},
        "cast": cast,
        "crew": crew,
        "cast_crew": cast + crew,
        "seasons": seasons,
        "recommendations": [map_tv_summary(r) for r in (d.get("recommendations", {}).get("results") or [])[:12]],
        "similar": [map_tv_summary(s) for s in (d.get("similar", {}).get("results") or [])[:12]],
    }


def _map_tmdb_episode(ep: Dict[str, Any], default_season: Optional[int] = None) -> Dict[str, Any]:
    guest_stars = _map_person_list(ep.get("guest_stars") or [], "Guest Star", 15)
    crew = _map_person_list(ep.get("crew") or [], "Crew", 15)
    directors = [c["name"] for c in (ep.get("crew") or []) if c.get("job") == "Director" and c.get("name")]
    writers = [c["name"] for c in (ep.get("crew") or []) if c.get("job") in ("Writer", "Story", "Teleplay", "Screenplay") and c.get("name")]
    still = _img(ep.get("still_path"), "w500")
    return {
        "tmdb_episode_id": ep.get("id"),
        "season_number": ep.get("season_number", default_season),
        "episode_number": ep.get("episode_number"),
        "title": ep.get("name") or f"Episode {ep.get('episode_number')}",
        "description": ep.get("overview") or "",
        "air_date": ep.get("air_date"),
        "duration": (int(ep["runtime"]) * 60) if ep.get("runtime") else None,
        "runtime_minutes": int(ep["runtime"]) if ep.get("runtime") else None,
        "thumbnail_url": still,
        "still_url": still,
        "production_code": ep.get("production_code") or "",
        "vote_average": ep.get("vote_average") or 0.0,
        "vote_count": ep.get("vote_count") or 0,
        "guest_stars": guest_stars,
        "crew": crew,
        "directors": directors,
        "writers": writers,
    }


async def get_tv_season(series_id: int, season_number: int) -> Dict[str, Any]:
    s = await _get_json(
        f"/tv/{series_id}/season/{season_number}",
        {"append_to_response": "images,videos,credits"},
        ttl=_DETAIL_TTL_SECONDS,
    )
    episodes = [_map_tmdb_episode(ep, season_number) for ep in (s.get("episodes") or [])]
    posters = [_img(p.get("file_path"), "w500") for p in ((s.get("images") or {}).get("posters") or [])[:8] if p.get("file_path")]
    return {
        "tmdb_season_id": s.get("id"),
        "season_number": s.get("season_number", season_number),
        "title": s.get("name") or ("Specials" if season_number == 0 else f"Season {season_number}"),
        "description": s.get("overview") or "",
        "air_date": s.get("air_date"),
        "poster_url": _img(s.get("poster_path"), "w500"),
        "vote_average": s.get("vote_average") or 0.0,
        "is_specials": int(s.get("season_number", season_number)) == 0,
        "episode_count": len(episodes),
        "images": posters,
        "episodes": episodes,
    }


async def get_tv_episode(series_id: int, season_number: int, episode_number: int) -> Dict[str, Any]:
    ep = await _get_json(
        f"/tv/{series_id}/season/{season_number}/episode/{episode_number}",
        {"append_to_response": "credits,images,videos"},
        ttl=_DETAIL_TTL_SECONDS,
    )
    mapped = _map_tmdb_episode(ep, season_number)
    stills = [_img(st.get("file_path"), "w780") for st in ((ep.get("images") or {}).get("stills") or [])[:10] if st.get("file_path")]
    mapped["images"] = stills
    return mapped


async def get_tv_credits(series_id: int) -> Dict[str, Any]:
    return await _get_json(f"/tv/{series_id}/credits", ttl=_DETAIL_TTL_SECONDS)


async def get_tv_aggregate_credits(series_id: int) -> Dict[str, Any]:
    data = await _get_json(f"/tv/{series_id}/aggregate_credits", ttl=_DETAIL_TTL_SECONDS)
    return {
        "id": data.get("id", series_id),
        "cast": _map_person_list(data.get("cast") or [], "Cast", 40),
        "crew": _map_person_list(data.get("crew") or [], "Crew", 25),
    }


async def get_tv_images(series_id: int) -> Dict[str, Any]:
    data = await _get_json(f"/tv/{series_id}/images", ttl=_DETAIL_TTL_SECONDS)
    return {
        "id": data.get("id", series_id),
        "backdrops": [_img(b.get("file_path"), "w1280") for b in (data.get("backdrops") or [])[:15] if b.get("file_path")],
        "posters": [_img(p.get("file_path"), "w500") for p in (data.get("posters") or [])[:15] if p.get("file_path")],
        "logos": [_img(l.get("file_path"), "w500") for l in (data.get("logos") or [])[:8] if l.get("file_path")],
    }


async def get_tv_external_ids(series_id: int) -> Dict[str, Any]:
    return await _get_json(f"/tv/{series_id}/external_ids", ttl=_DETAIL_TTL_SECONDS)


async def get_tv_content_ratings(series_id: int) -> Dict[str, Any]:
    return await _get_json(f"/tv/{series_id}/content_ratings", ttl=_DETAIL_TTL_SECONDS)


async def get_tv_season_images(series_id: int, season_number: int) -> Dict[str, Any]:
    data = await _get_json(f"/tv/{series_id}/season/{season_number}/images", ttl=_DETAIL_TTL_SECONDS)
    return {
        "id": data.get("id"),
        "posters": [_img(p.get("file_path"), "w500") for p in (data.get("posters") or [])[:12] if p.get("file_path")],
    }


async def get_tv_episode_credits(series_id: int, season_number: int, episode_number: int) -> Dict[str, Any]:
    data = await _get_json(
        f"/tv/{series_id}/season/{season_number}/episode/{episode_number}/credits",
        ttl=_DETAIL_TTL_SECONDS,
    )
    return {
        "id": data.get("id"),
        "cast": _map_person_list(data.get("cast") or [], "Cast", 20),
        "guest_stars": _map_person_list(data.get("guest_stars") or [], "Guest Star", 20),
        "crew": _map_person_list(data.get("crew") or [], "Crew", 20),
    }


async def get_tv_episode_images(series_id: int, season_number: int, episode_number: int) -> Dict[str, Any]:
    data = await _get_json(
        f"/tv/{series_id}/season/{season_number}/episode/{episode_number}/images",
        ttl=_DETAIL_TTL_SECONDS,
    )
    return {
        "id": data.get("id"),
        "stills": [_img(s.get("file_path"), "w780") for s in (data.get("stills") or [])[:12] if s.get("file_path")],
    }


async def get_tv_videos(series_id: int) -> Dict[str, Any]:
    return await _get_json(f"/tv/{series_id}/videos", ttl=_DETAIL_TTL_SECONDS)


async def get_tv_recommendations(series_id: int, page: int = 1) -> Dict[str, Any]:
    data = await _get_json(f"/tv/{series_id}/recommendations", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def get_tv_similar(series_id: int, page: int = 1) -> Dict[str, Any]:
    data = await _get_json(f"/tv/{series_id}/similar", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_tv_summary(x) for x in (data.get("results") or [])],
    }


async def discover_by_category(category: str = "popular", page: int = 1) -> Dict[str, Any]:
    cfg = TV_CATEGORY_FILTERS.get(category, TV_CATEGORY_FILTERS["popular"])
    params = dict(cfg.get("params") or {})
    params["page"] = page
    data = await _get_json(cfg["endpoint"], params)
    seen: set[int] = set()
    results = []
    for item in data.get("results") or []:
        tid = item.get("id")
        if tid and tid not in seen:
            seen.add(tid)
            results.append(map_tv_summary(item))
    return {
        "category": category,
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": results,
    }


async def search_multi(query: str, media_type: str = "all", page: int = 1) -> Dict[str, Any]:
    if media_type == "tv":
        return await search_tv(query, page=page)
    if media_type == "movie":
        data = await _get_json("/search/movie", {"query": query, "page": page})
        return {
            "page": data.get("page", page),
            "total_pages": data.get("total_pages", 1),
            "results": [
                {
                    "tmdb_id": m.get("id"),
                    "media_type": "movie",
                    "title": m.get("title") or m.get("original_title") or "Untitled Movie",
                    "description": m.get("overview") or "",
                    "poster_url": _img(m.get("poster_path"), "w500"),
                    "background_url": _img(m.get("backdrop_path"), "w1280"),
                    "release_year": int(m["release_date"][:4]) if m.get("release_date") else None,
                    "vote_average": m.get("vote_average") or 0.0,
                }
                for m in (data.get("results") or [])
            ],
        }

    data = await _get_json("/search/multi", {"query": query, "page": page})
    results = []
    for item in data.get("results") or []:
        mt = item.get("media_type")
        if mt == "tv":
            results.append(map_tv_summary(item))
        elif mt == "movie":
            results.append({
                "tmdb_id": item.get("id"),
                "media_type": "movie",
                "title": item.get("title") or item.get("original_title") or "Untitled Movie",
                "description": item.get("overview") or "",
                "poster_url": _img(item.get("poster_path"), "w500"),
                "background_url": _img(item.get("backdrop_path"), "w1280"),
                "release_year": int(item["release_date"][:4]) if item.get("release_date") else None,
                "vote_average": item.get("vote_average") or 0.0,
            })
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": results,
    }


# ── TMDB Movie Endpoints (Unified Discovery & Details) ────────────────────────

def map_movie_summary(item: Dict[str, Any]) -> Dict[str, Any]:
    rel = item.get("release_date") or ""
    return {
        "tmdb_id": item.get("id"),
        "media_type": "movie",
        "title": item.get("title") or item.get("original_title") or "Untitled Movie",
        "original_title": item.get("original_title") or "",
        "description": item.get("overview") or "",
        "poster_url": _img(item.get("poster_path"), "w500"),
        "background_url": _img(item.get("backdrop_path"), "w1280"),
        "release_date": rel or None,
        "release_year": int(rel[:4]) if len(rel) >= 4 and rel[:4].isdigit() else None,
        "vote_average": item.get("vote_average") or 0.0,
        "vote_count": item.get("vote_count") or 0,
        "popularity": item.get("popularity") or 0.0,
        "original_language": item.get("original_language") or "",
        "genre_ids": item.get("genre_ids") or [],
    }


async def search_movie(
    query: str,
    page: int = 1,
    language: str = "en-US",
    year: Optional[int] = None,
) -> Dict[str, Any]:
    data = await _get_json(
        "/search/movie",
        {"query": query, "page": page, "language": language, "primary_release_year": year},
    )
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "total_results": data.get("total_results", 0),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def discover_movie(
    *,
    page: int = 1,
    with_genres: Optional[str] = None,
    year: Optional[int] = None,
    language: str = "en-US",
    sort_by: str = "popularity.desc",
    vote_average_gte: Optional[float] = None,
    with_origin_country: Optional[str] = None,
    with_original_language: Optional[str] = None,
) -> Dict[str, Any]:
    data = await _get_json(
        "/discover/movie",
        {
            "page": page,
            "with_genres": with_genres,
            "primary_release_year": year,
            "language": language,
            "sort_by": sort_by,
            "vote_average.gte": vote_average_gte,
            "with_origin_country": with_origin_country,
            "with_original_language": with_original_language,
        },
    )
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "total_results": data.get("total_results", 0),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_trending_movies(time_window: str = "day", page: int = 1) -> Dict[str, Any]:
    tw = "day" if time_window == "day" else "week"
    data = await _get_json(f"/trending/movie/{tw}", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_popular_movies(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/movie/popular", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_top_rated_movies(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/movie/top_rated", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_now_playing_movies(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/movie/now_playing", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_upcoming_movies(page: int = 1, language: str = "en-US") -> Dict[str, Any]:
    data = await _get_json("/movie/upcoming", {"page": page, "language": language})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_movie_details(movie_id: int) -> Dict[str, Any]:
    d = await _get_json(
        f"/movie/{movie_id}",
        {"append_to_response": "credits,videos"},
        ttl=_DETAIL_TTL_SECONDS,
    )
    cast = [
        {
            "name": c.get("name"),
            "role": c.get("character") or "Cast",
            "profile_url": _img(c.get("profile_path"), "w185"),
        }
        for c in (d.get("credits", {}).get("cast") or [])[:15]
    ]
    directors = [
        c.get("name")
        for c in (d.get("credits", {}).get("crew") or [])
        if c.get("job") == "Director" and c.get("name")
    ]
    rel = d.get("release_date") or ""
    return {
        "tmdb_id": d.get("id"),
        "media_type": "movie",
        "title": d.get("title") or d.get("original_title") or "Untitled Movie",
        "description": d.get("overview") or "",
        "poster_url": _img(d.get("poster_path"), "w500"),
        "background_url": _img(d.get("backdrop_path"), "w1280"),
        "trailer_url": _extract_trailer_url(d.get("videos")),
        "genres": [g.get("name") for g in (d.get("genres") or []) if g.get("name")],
        "languages": [l.get("english_name") or l.get("name") for l in (d.get("spoken_languages") or []) if l.get("english_name") or l.get("name")],
        "country": (d.get("production_countries") or [{}])[0].get("iso_3166_1", "US") if d.get("production_countries") else "US",
        "release_date": rel or None,
        "release_year": int(rel[:4]) if len(rel) >= 4 and rel[:4].isdigit() else None,
        "runtime": d.get("runtime"),
        "vote_average": d.get("vote_average") or 0.0,
        "cast_crew": cast,
        "director": directors[0] if directors else "",
    }


async def get_movie_recommendations(movie_id: int, page: int = 1) -> Dict[str, Any]:
    data = await _get_json(f"/movie/{movie_id}/recommendations", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }


async def get_movie_similar(movie_id: int, page: int = 1) -> Dict[str, Any]:
    data = await _get_json(f"/movie/{movie_id}/similar", {"page": page})
    return {
        "page": data.get("page", page),
        "total_pages": data.get("total_pages", 1),
        "results": [map_movie_summary(x) for x in (data.get("results") or [])],
    }
