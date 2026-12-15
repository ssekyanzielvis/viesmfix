from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.core.config import settings
from app.services.catalog_store import (
    USER_APP_CATEGORIES,
    enrich_catalog_item,
    get_override,
    list_all_overrides,
)
from typing import List, Optional
import asyncio
import time
import httpx

router = APIRouter()

_TMDB_BASE = "https://api.themoviedb.org/3"
_GENRE_MAP = {
    28: "Action", 12: "Adventure", 16: "Animation", 35: "Comedy",
    80: "Crime", 99: "Documentary", 18: "Drama", 10751: "Family",
    14: "Fantasy", 36: "History", 27: "Horror", 10402: "Music",
    9648: "Mystery", 10749: "Romance", 878: "Science Fiction",
    10770: "TV Movie", 53: "Thriller", 10752: "War", 37: "Western",
}

# Circuit breaker for unreachable DB & TTL cache for TMDB responses
_db_down_until: float = 0.0
_tmdb_cache: dict = {}
_TMDB_CACHE_TTL = 300.0  # 5 minutes


async def _safe_db_execute(db: AsyncSession, sql: str, params: Optional[dict] = None):
    """Executes a SQL query with a fast timeout and 60s circuit breaker if DB is unreachable."""
    global _db_down_until
    if time.monotonic() < _db_down_until:
        raise RuntimeError("DB circuit breaker open")
    try:
        return await asyncio.wait_for(db.execute(text(sql), params or {}), timeout=2.0)
    except Exception as exc:
        _db_down_until = time.monotonic() + 60.0
        raise exc


def _map_tmdb_movie(m: dict, default_type: str = "movie") -> dict:
    genres = m.get("genres")
    if not genres and m.get("genre_ids"):
        genres = [{"id": gid, "name": _GENRE_MAP.get(gid, "Movie")} for gid in m.get("genre_ids", [])]
    media_type = m.get("media_type") or ("tv" if ("first_air_date" in m and "release_date" not in m) else default_type)
    base = {
        "id": m.get("id"),
        "title": m.get("title") or m.get("name") or "",
        "overview": m.get("overview") or "",
        "poster_path": m.get("poster_path") or "",
        "backdrop_path": m.get("backdrop_path") or "",
        "release_date": m.get("release_date") or m.get("first_air_date"),
        "vote_average": float(m.get("vote_average") or 0.0),
        "vote_count": int(m.get("vote_count") or 0),
        "popularity": float(m.get("popularity") or 0.0),
        "genres": genres or [],
        "runtime": m.get("runtime"),
        "original_language": m.get("original_language", "en"),
        "origin_country": m.get("origin_country", []),
        "adult": bool(m.get("adult", False)),
        "tagline": m.get("tagline", ""),
        "status": m.get("status", "PUBLISHED"),
        "content_type": media_type,
        "media_type": media_type,
    }
    return enrich_catalog_item(base)


async def _tmdb_fetch_list(endpoint: str, params: Optional[dict] = None, default_type: str = "movie") -> List[dict]:
    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if not key or key in ("mock", "your-tmdb-api-key"):
        return []
    req_params = dict(params or {})
    cache_key = f"list:{endpoint}:{default_type}:{sorted(req_params.items())}"
    now = time.monotonic()
    cached = _tmdb_cache.get(cache_key)
    if cached and now - cached[0] < _TMDB_CACHE_TTL:
        overrides = list_all_overrides()
        return [
            enrich_catalog_item(item, overrides.get(str(item.get("id"))))
            for item in cached[1]
            if not (overrides.get(str(item.get("id"))) or {}).get("is_deleted")
        ]

    headers = {"Content-Type": "application/json"}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        req_params["api_key"] = key
    try:
        async with httpx.AsyncClient(timeout=4.5) as client:
            resp = await client.get(f"{_TMDB_BASE}{endpoint}", headers=headers, params=req_params)
            if resp.status_code == 200:
                results = resp.json().get("results", [])
                mapped = [_map_tmdb_movie(m, default_type=default_type) for m in results]
                if mapped:
                    _tmdb_cache[cache_key] = (now, mapped)
                overrides = list_all_overrides()
                return [
                    enrich_catalog_item(item, overrides.get(str(item.get("id"))))
                    for item in mapped
                    if not (overrides.get(str(item.get("id"))) or {}).get("is_deleted")
                ]
    except Exception:
        pass
    return []


async def _fetch_tmdb_category_items(
    category: str = "all",
    country: Optional[str] = None,
    page: int = 1,
    pages_count: int = 1,
    media_type: str = "movie",
) -> List[dict]:
    """Fetches items for any of the 39 User App categories or aggregates multi-page catalog."""
    cat_def = next((c for c in USER_APP_CATEGORIES if c["id"] == category), None)
    tasks = []
    base_endpoint = "/discover/tv" if media_type == "tv" else "/discover/movie"
    search_endpoint = "/search/tv" if media_type == "tv" else "/search/movie"

    if category and category != "all" and cat_def:
        for p in range(page, page + max(1, pages_count)):
            if category == "trending":
                ep = "/trending/tv/week" if media_type == "tv" else "/trending/movie/week"
                tasks.append(_tmdb_fetch_list(ep, {"page": p}, default_type=media_type))
            elif "query" in cat_def:
                tasks.append(_tmdb_fetch_list(search_endpoint, {"query": cat_def["query"], "page": p}, default_type=media_type))
            else:
                params = {"page": p, "sort_by": "popularity.desc"}
                if "with_genres" in cat_def:
                    params["with_genres"] = cat_def["with_genres"]
                if "origin_country" in cat_def:
                    params["with_origin_country"] = cat_def["origin_country"]
                if country and country != "all":
                    params["with_origin_country"] = country
                tasks.append(_tmdb_fetch_list(base_endpoint, params, default_type=media_type))
    elif country and country != "all":
        for p in range(page, page + max(2, pages_count)):
            tasks.append(
                _tmdb_fetch_list(
                    base_endpoint,
                    {"with_origin_country": country, "page": p, "sort_by": "popularity.desc"},
                    default_type=media_type,
                )
            )
    else:
        start_p = max(1, page)
        if media_type == "tv":
            tasks.extend([
                _tmdb_fetch_list("/trending/tv/week", {"page": start_p}, default_type="tv"),
                _tmdb_fetch_list("/tv/popular", {"page": start_p}, default_type="tv"),
                _tmdb_fetch_list("/tv/popular", {"page": start_p + 1}, default_type="tv"),
                _tmdb_fetch_list("/tv/top_rated", {"page": start_p}, default_type="tv"),
                _tmdb_fetch_list("/tv/on_the_air", {"page": start_p}, default_type="tv"),
                _tmdb_fetch_list("/discover/tv", {"with_origin_country": "NG|ZA|KE|UG", "page": start_p}, default_type="tv"),
                _tmdb_fetch_list("/discover/tv", {"with_origin_country": "KR|IN", "page": start_p}, default_type="tv"),
            ])
        else:
            tasks.extend([
                _tmdb_fetch_list("/trending/movie/week", {"page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/trending/movie/week", {"page": start_p + 1}, default_type="movie"),
                _tmdb_fetch_list("/movie/popular", {"page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/movie/popular", {"page": start_p + 1}, default_type="movie"),
                _tmdb_fetch_list("/movie/popular", {"page": start_p + 2}, default_type="movie"),
                _tmdb_fetch_list("/movie/top_rated", {"page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/movie/now_playing", {"page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/movie/upcoming", {"page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/discover/movie", {"with_origin_country": "NG", "page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/discover/movie", {"with_origin_country": "IN", "page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/discover/movie", {"with_origin_country": "UG|KE|ZA|GH", "page": start_p}, default_type="movie"),
                _tmdb_fetch_list("/discover/movie", {"with_genres": "28,878,27", "page": start_p + 1}, default_type="movie"),
            ])

    batches = await asyncio.gather(*tasks, return_exceptions=True)
    combined: List[dict] = []
    for b in batches:
        if isinstance(b, list):
            combined.extend(b)
    return combined


async def _tmdb_fetch_detail(movie_id: int) -> Optional[dict]:
    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if not key or key in ("mock", "your-tmdb-api-key"):
        return None
    cache_key = f"detail:{movie_id}"
    now = time.monotonic()
    cached = _tmdb_cache.get(cache_key)
    if cached and now - cached[0] < _TMDB_CACHE_TTL:
        return cached[1]

    req_params = {"append_to_response": "credits,videos,similar"}
    headers = {"Content-Type": "application/json"}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        req_params["api_key"] = key
    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.get(f"{_TMDB_BASE}/movie/{movie_id}", headers=headers, params=req_params)
            if resp.status_code != 200:
                resp = await client.get(f"{_TMDB_BASE}/tv/{movie_id}", headers=headers, params=req_params)
            if resp.status_code == 200:
                data = resp.json()
                mapped = _map_tmdb_movie(data)
                if "first_air_date" in data and "release_date" not in data:
                    mapped["content_type"] = "tv"
                    mapped["media_type"] = "tv"
                mapped["credits"] = data.get("credits")
                mapped["videos"] = data.get("videos")
                mapped["similar"] = data.get("similar")
                _tmdb_cache[cache_key] = (now, mapped)
                return mapped
    except Exception:
        pass
    return None


@router.get("/categories-taxonomy", response_model=List[dict])
async def get_categories_taxonomy():
    """Returns the full 39-category taxonomy matching the User App."""
    return USER_APP_CATEGORIES


@router.get("/movies", response_model=List[dict])
async def list_movies(
    search: Optional[str] = None,
    category: Optional[str] = "all",
    country: Optional[str] = "all",
    age_rating: Optional[str] = "all",
    video_status: Optional[str] = "all",
    page: int = 1,
    pages: int = 2,
    limit: int = 250,
    offset: int = 0,
    db: AsyncSession = Depends(get_db)
):
    """Returns the full movie catalog across all 39 categories, countries, age ratings, and persistent admin overrides."""
    overrides = list_all_overrides()
    items_by_id: dict = {}

    # 1. Include custom/admin-created or modified movies from persistent store first
    for key, ov in overrides.items():
        if ov.get("is_deleted"):
            continue
        if (ov.get("media_type") or ov.get("content_type") or "movie") == "tv":
            continue
        if ov.get("title"):
            enriched = enrich_catalog_item(ov, ov)
            items_by_id[str(enriched["id"])] = enriched

    # 2. Include DB records if database is reachable
    try:
        if search:
            result = await _safe_db_execute(
                db,
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies WHERE (title ILIKE :q OR overview ILIKE :q) "
                "ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off",
                {"q": f"%{search}%", "lim": limit, "off": offset}
            )
        else:
            result = await _safe_db_execute(
                db,
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off",
                {"lim": limit, "off": offset}
            )
        for r in result.all():
            row_dict = _row_to_movie(r)
            rid = str(row_dict["id"])
            if (overrides.get(rid) or {}).get("is_deleted"):
                continue
            items_by_id[rid] = enrich_catalog_item(row_dict, overrides.get(rid))
    except Exception:
        pass

    # 3. Fetch full multi-page TMDB catalog matching the User App's categories & discovery feeds
    effective_page = max(1, page if page > 1 else (offset // max(1, limit)) + 1)
    if search:
        p1, p2 = await asyncio.gather(
            _tmdb_fetch_list("/search/movie", {"query": search, "page": 1}),
            _tmdb_fetch_list("/search/movie", {"query": search, "page": 2}),
        )
        tmdb_items = p1 + p2
    else:
        tmdb_items = await _fetch_tmdb_category_items(
            category=category or "all",
            country=country if country and country != "all" else None,
            page=effective_page,
            pages_count=max(1, pages),
            media_type="movie",
        )

    for m in tmdb_items:
        mid = str(m.get("id"))
        if not mid or (overrides.get(mid) or {}).get("is_deleted"):
            continue
        if mid in items_by_id:
            # Merge TMDB poster/backdrop/genres with existing override
            merged = enrich_catalog_item({**m, **items_by_id[mid]}, overrides.get(mid))
            items_by_id[mid] = merged
        else:
            items_by_id[mid] = enrich_catalog_item(m, overrides.get(mid))

    results = list(items_by_id.values())

    # 4. Apply fine-grained filters (search, category, country, age_rating, video_status)
    if search:
        q_low = search.lower()
        results = [
            x for x in results
            if q_low in (x.get("title") or "").lower()
            or q_low in (x.get("overview") or "").lower()
        ]
    if category and category != "all":
        results = [
            x for x in results
            if category in (x.get("categories") or []) or category == "trending"
        ]
    if country and country != "all":
        c_up = country.upper()
        results = [x for x in results if (x.get("country") or "").upper() == c_up]
    if age_rating and age_rating != "all":
        if age_rating == "PG_ALL":
            results = [x for x in results if x.get("age_rating") in ("PG", "PG-13")]
        else:
            results = [x for x in results if x.get("age_rating") == age_rating]
    if video_status and video_status != "all":
        if video_status == "ready":
            results = [x for x in results if x.get("video_availability") in ("ready", "available") or bool(x.get("stream_url"))]
        elif video_status == "metadata_only":
            results = [x for x in results if x.get("video_availability") not in ("ready", "available") and not x.get("stream_url")]

    # Sort items with uploaded videos or admin modifications first, then by popularity
    results.sort(
        key=lambda x: (
            1 if (x.get("video_availability") in ("ready", "available") or x.get("stream_url")) else 0,
            1 if str(x.get("id")) in overrides else 0,
            float(x.get("popularity") or 0.0),
        ),
        reverse=True,
    )
    return results[: max(limit, 50)]


@router.get("/search", response_model=List[dict])
async def search_movies(
    q: Optional[str] = None,
    actor: Optional[str] = None,
    director: Optional[str] = None,
    genre: Optional[str] = None,
    country: Optional[str] = None,
    language: Optional[str] = None,
    release_year: Optional[int] = None,
    min_rating: Optional[float] = None,
    duration_min: Optional[int] = None,
    duration_max: Optional[int] = None,
    subtitle: Optional[str] = None,
    studio: Optional[str] = None,
    series: Optional[str] = None,
    season: Optional[int] = None,
    episode: Optional[int] = None,
    tags: Optional[str] = None,
    age_rating: Optional[str] = None,
    subscription_type: Optional[str] = None,
    sort_by: Optional[str] = "popularity",
    limit: int = 20,
    db: AsyncSession = Depends(get_db),
    **kwargs
):
    """Advanced search with dynamic SQL filtering and sorting"""
    try:
        base_query = (
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime "
            "FROM movies WHERE is_published = TRUE"
        )
        conditions = []
        params = {"lim": limit}

        if q:
            conditions.append("(title ILIKE :q OR overview ILIKE :q)")
            params["q"] = f"%{q}%"
        if actor:
            conditions.append("extended_metadata->>'actors' ILIKE :actor")
            params["actor"] = f"%{actor}%"
        if director:
            conditions.append("extended_metadata->>'director' ILIKE :director")
            params["director"] = f"%{director}%"
        if genre:
            conditions.append("genres::text ILIKE :genre")
            params["genre"] = f"%{genre}%"
        if country:
            conditions.append("extended_metadata->>'country' ILIKE :country")
            params["country"] = f"%{country}%"
        if language:
            conditions.append("extended_metadata->>'language' ILIKE :lang OR extended_metadata->>'audio_languages' ILIKE :lang")
            params["lang"] = f"%{language}%"
        if release_year:
            conditions.append("EXTRACT(YEAR FROM release_date) = :year")
            params["year"] = release_year
        if min_rating:
            conditions.append("vote_average >= :min_rating")
            params["min_rating"] = min_rating
        if duration_min is not None:
            conditions.append("runtime >= :d_min")
            params["d_min"] = duration_min
        if duration_max is not None:
            conditions.append("runtime <= :d_max")
            params["d_max"] = duration_max
        if subtitle:
            conditions.append("extended_metadata->>'subtitle_languages' ILIKE :sub")
            params["sub"] = f"%{subtitle}%"
        if studio:
            conditions.append("extended_metadata->>'studio' ILIKE :studio")
            params["studio"] = f"%{studio}%"
        if series:
            conditions.append("extended_metadata->>'series_name' ILIKE :series")
            params["series"] = f"%{series}%"
        if season is not None:
            conditions.append("(extended_metadata->>'season')::int = :season")
            params["season"] = season
        if episode is not None:
            conditions.append("(extended_metadata->>'episode')::int = :episode")
            params["episode"] = episode
        if tags:
            conditions.append("extended_metadata->>'tags' ILIKE :tags")
            params["tags"] = f"%{tags}%"
        if age_rating:
            conditions.append("extended_metadata->>'age_rating' = :age")
            params["age"] = age_rating
        if subscription_type:
            conditions.append("extended_metadata->>'subscription_type' = :sub_type")
            params["sub_type"] = subscription_type
        
        # New apply-all dynamic filters for Phase 5 discovery engine
        streaming_quality = kwargs.get("streaming_quality")
        if streaming_quality:
            conditions.append("extended_metadata->>'streaming_quality' = :quality")
            params["quality"] = streaming_quality
        
        watch_status = kwargs.get("watch_status")
        if watch_status:
            conditions.append("extended_metadata->>'watch_status' = :w_status")
            params["w_status"] = watch_status
        
        category_id = kwargs.get("category_id")
        if category_id:
            # Requires join or subquery, using subquery for simplicity
            conditions.append("id IN (SELECT (content_id)::uuid FROM content_categories WHERE category_id = :cat_id AND content_type = 'movie')")
            params["cat_id"] = category_id
            
        country = kwargs.get("country")
        if country:
            conditions.append("extended_metadata->>'country' ILIKE :country")
            params["country"] = f"%{country}%"

        if conditions:
            base_query += " AND " + " AND ".join(conditions)

        # Dynamic Sorting
        sort_clauses = {
            "popularity": "popularity DESC NULLS LAST",
            "trending": "popularity DESC NULLS LAST",  # Proxy for trending if no separate field
            "latest": "release_date DESC NULLS LAST",
            "highest_rated": "vote_average DESC NULLS LAST",
            "most_viewed": "vote_count DESC NULLS LAST", # Proxy for views
            "recently_added": "id DESC"
        }
        
        order_clause = sort_clauses.get(sort_by, sort_clauses["popularity"])
        base_query += f" ORDER BY {order_clause} LIMIT :lim"

        result = await _safe_db_execute(db, base_query, params)
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception as e:
        pass

    if q:
        return await _tmdb_fetch_list("/search/movie", {"query": q, "page": 1})
    return await _tmdb_fetch_list("/discover/movie", {"page": 1})


@router.get("/trending", response_model=List[dict])
async def get_trending_movies(
    time_window: str = "week",
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns trending movies ordered by popularity from the platform's own database, falling back to TMDB."""
    offset = (page - 1) * limit
    try:
        result = await _safe_db_execute(
            db,
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime "
            "FROM movies WHERE is_published = TRUE ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off",
            {"lim": limit, "off": offset}
        )
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception:
        pass

    return await _tmdb_fetch_list(f"/trending/movie/{time_window}", {"page": page})


@router.get("/popular", response_model=List[dict])
async def get_popular_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns popular movies from the platform's own database, falling back to TMDB."""
    offset = (page - 1) * limit
    try:
        result = await _safe_db_execute(
            db,
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime "
            "FROM movies WHERE is_published = TRUE ORDER BY vote_average DESC NULLS LAST LIMIT :lim OFFSET :off",
            {"lim": limit, "off": offset}
        )
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception:
        pass

    return await _tmdb_fetch_list("/movie/popular", {"page": page})


@router.get("/upcoming", response_model=List[dict])
async def get_upcoming_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns upcoming movies (release_date in the future) from the platform's own database, falling back to TMDB."""
    offset = (page - 1) * limit
    try:
        from datetime import date
        result = await _safe_db_execute(
            db,
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime "
            "FROM movies WHERE is_published = TRUE AND release_date > :today "
            "ORDER BY release_date ASC LIMIT :lim OFFSET :off",
            {"today": date.today().isoformat(), "lim": limit, "off": offset}
        )
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception:
        pass

    return await _tmdb_fetch_list("/movie/upcoming", {"page": page})


@router.get("/now-playing", response_model=List[dict])
async def get_now_playing_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns recently released movies from the platform's own database, falling back to TMDB."""
    offset = (page - 1) * limit
    try:
        from datetime import date, timedelta
        cutoff = (date.today() - timedelta(days=90)).isoformat()
        result = await _safe_db_execute(
            db,
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime "
            "FROM movies WHERE is_published = TRUE AND release_date >= :cutoff AND release_date <= :today "
            "ORDER BY release_date DESC LIMIT :lim OFFSET :off",
            {"cutoff": cutoff, "today": date.today().isoformat(), "lim": limit, "off": offset}
        )
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception:
        pass

    return await _tmdb_fetch_list("/movie/now_playing", {"page": page})


@router.get("/genres", response_model=List[dict])
async def get_genres(db: AsyncSession = Depends(get_db)):
    """Returns all distinct genres found in the platform's movie catalog."""
    try:
        result = await _safe_db_execute(db, "SELECT DISTINCT jsonb_array_elements(genres::jsonb) FROM movies WHERE is_published = TRUE AND genres IS NOT NULL")
        rows = result.all()
        seen = {}
        for (g,) in rows:
            gid = g.get("id")
            if gid and gid not in seen:
                seen[gid] = g.get("name", "")
        if seen:
            return [{"id": k, "name": v} for k, v in seen.items()]
    except Exception:
        pass
    # Fallback: common genre list
    return [
        {"id": 28, "name": "Action"}, {"id": 35, "name": "Comedy"},
        {"id": 18, "name": "Drama"}, {"id": 27, "name": "Horror"},
        {"id": 878, "name": "Science Fiction"}, {"id": 10749, "name": "Romance"},
        {"id": 12, "name": "Adventure"}, {"id": 16, "name": "Animation"},
        {"id": 99, "name": "Documentary"}, {"id": 53, "name": "Thriller"},
    ]


@router.get("/movies/{movie_id}", response_model=dict)
@router.get("/movie/{movie_id}", response_model=dict)
async def get_movie_detail(movie_id: int, db: AsyncSession = Depends(get_db)):
    """Fetches comprehensive movie details from the platform's own database, overrides store, or TMDB."""
    import json
    override = get_override(movie_id)
    try:
        query = await _safe_db_execute(
            db,
            "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
            "vote_average, vote_count, popularity, genres, runtime, extended_metadata FROM movies WHERE id = :id",
            {"id": movie_id}
        )
        movie = query.first()
        if movie:
            res = _row_to_movie(movie)
            ext_meta = movie[11] if len(movie) > 11 else None
            if isinstance(ext_meta, str):
                try:
                    ext_meta = json.loads(ext_meta)
                except Exception:
                    ext_meta = {}
            elif not isinstance(ext_meta, dict):
                ext_meta = {}
            res["extended_metadata"] = ext_meta
            
            # Fetch assigned category IDs
            try:
                cat_result = await _safe_db_execute(
                    db,
                    "SELECT category_id FROM content_categories WHERE content_type = 'movie' AND content_id = :mid",
                    {"mid": str(movie_id)}
                )
                res["category_ids"] = [str(r[0]) for r in cat_result.all()]
            except Exception:
                res["category_ids"] = []

            res["country"] = ext_meta.get("country", "")
            res["original_language"] = ext_meta.get("language") or ext_meta.get("original_language", "en")
            res["tagline"] = ext_meta.get("tagline", "")
            res["trailer_url"] = ext_meta.get("trailer_url", "")
            res["stream_url"] = ext_meta.get("stream_url", "")
            return enrich_catalog_item(res, override)
    except Exception:
        pass

    tmdb_detail = await _tmdb_fetch_detail(movie_id)
    if tmdb_detail:
        return enrich_catalog_item(tmdb_detail, override)

    if override and override.get("title"):
        return enrich_catalog_item(override, override)

    from fastapi import HTTPException
    raise HTTPException(status_code=404, detail=f"Movie {movie_id} not found in catalog.")


@router.get("/tv-series", response_model=List[dict])
async def list_tv_series(
    search: Optional[str] = None,
    category: Optional[str] = "all",
    country: Optional[str] = "all",
    age_rating: Optional[str] = "all",
    page: int = 1,
    limit: int = 120,
    db: AsyncSession = Depends(get_db)
):
    """Fetches TV series catalog from DB, persistent overrides, and multi-page TMDB TV series."""
    overrides = list_all_overrides()
    series_by_id: dict = {}

    for key, ov in overrides.items():
        if ov.get("is_deleted"):
            continue
        if (ov.get("media_type") or ov.get("content_type")) in ("tv", "tv_series") and ov.get("title"):
            enriched = enrich_catalog_item(ov, ov)
            series_by_id[str(enriched["id"])] = enriched

    try:
        result = await _safe_db_execute(
            db,
            "SELECT id, title, description, poster_url, "
            "(SELECT count(id) FROM seasons WHERE tv_series_id = tv_series.id) as seasons_count "
            "FROM tv_series LIMIT :lim",
            {"lim": limit}
        )
        rows = result.all()
        for r in rows:
            sid = str(r[0])
            if (overrides.get(sid) or {}).get("is_deleted"):
                continue
            item = {
                "id": r[0],
                "title": r[1],
                "overview": r[2],
                "poster_path": r[3] or "",
                "backdrop_path": r[3] or "",
                "seasons_count": r[4] or 1,
                "media_type": "tv",
                "content_type": "tv",
            }
            series_by_id[sid] = enrich_catalog_item(item, overrides.get(sid))
    except Exception:
        pass

    if search:
        tmdb_tv = await _tmdb_fetch_list("/search/tv", {"query": search, "page": page}, default_type="tv")
    else:
        tmdb_tv = await _fetch_tmdb_category_items(
            category=category or "all",
            country=country if country and country != "all" else None,
            page=page,
            pages_count=2,
            media_type="tv",
        )

    for s in tmdb_tv:
        sid = str(s.get("id"))
        if not sid or (overrides.get(sid) or {}).get("is_deleted"):
            continue
        s["media_type"] = "tv"
        s["content_type"] = "tv"
        if sid in series_by_id:
            series_by_id[sid] = enrich_catalog_item({**s, **series_by_id[sid]}, overrides.get(sid))
        else:
            series_by_id[sid] = enrich_catalog_item(s, overrides.get(sid))

    results = list(series_by_id.values())
    if search:
        q_low = search.lower()
        results = [x for x in results if q_low in (x.get("title") or "").lower() or q_low in (x.get("overview") or "").lower()]
    if category and category != "all":
        results = [x for x in results if category in (x.get("categories") or []) or category == "trending"]
    if country and country != "all":
        c_up = country.upper()
        results = [x for x in results if (x.get("country") or "").upper() == c_up]
    if age_rating and age_rating != "all":
        results = [x for x in results if x.get("age_rating") == age_rating]

    results.sort(
        key=lambda x: (
            1 if (x.get("video_availability") in ("ready", "available") or x.get("stream_url")) else 0,
            float(x.get("popularity") or 0.0),
        ),
        reverse=True,
    )
    return results[: max(limit, 50)]


@router.get("/tv-series/{series_id}/seasons", response_model=List[dict])
async def list_seasons(series_id: str, db: AsyncSession = Depends(get_db)):
    """Lists seasons for a TV show."""
    try:
        result = await db.execute(
            text("SELECT id, season_number, title, (SELECT count(id) FROM episodes WHERE season_id = seasons.id) as eps_count FROM seasons WHERE tv_series_id = :sid"),
            {"sid": series_id}
        )
        rows = result.all()
        if rows:
            return [{"id": r[0], "season_number": r[1], "title": r[2], "episodes_count": r[3]} for r in rows]
    except Exception:
        pass
    return []


@router.get("/tv-season/{season_id}/episodes", response_model=List[dict])
async def list_episodes(season_id: str, db: AsyncSession = Depends(get_db)):
    """Lists episodes for a specific season."""
    try:
        result = await db.execute(
            text("SELECT id, episode_number, title, duration, video_url FROM episodes WHERE season_id = :sid"),
            {"sid": season_id}
        )
        rows = result.all()
        if rows:
            return [{"id": r[0], "episode_number": r[1], "title": r[2], "runtime": r[3], "stream_url": r[4] or f"/api/v1/streaming/stream/tv/{r[0]}"} for r in rows]
    except Exception:
        pass
    return []


@router.get("/actors", response_model=List[dict])
async def list_actors(
    search: Optional[str] = None,
    page: int = 1,
    limit: int = 50,
    db: AsyncSession = Depends(get_db),
):
    try:
        sql = (
            "SELECT id, name, bio, photo_url FROM actors WHERE name ILIKE :q LIMIT :lim"
            if search
            else "SELECT id, name, bio, photo_url FROM actors LIMIT :lim"
        )
        params = {"lim": limit}
        if search:
            params["q"] = f"%{search}%"
        result = await _safe_db_execute(db, sql, params)
        rows = result.all()
        if rows:
            return [{"id": r[0], "name": r[1], "bio": r[2], "photo_url": r[3]} for r in rows]
    except Exception:
        pass

    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if not key or key in ("mock", "your-tmdb-api-key"):
        return []
    endpoint = "/search/person" if search else "/person/popular"
    req_params: dict = {"page": max(1, page)}
    if search:
        req_params["query"] = search
    headers = {"Content-Type": "application/json"}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        req_params["api_key"] = key
    try:
        async with httpx.AsyncClient(timeout=4.5) as client:
            resp = await client.get(f"{_TMDB_BASE}{endpoint}", headers=headers, params=req_params)
            if resp.status_code == 200:
                results = resp.json().get("results", [])[:limit]
                return [
                    {
                        "id": p.get("id"),
                        "name": p.get("name") or "",
                        "photo_url": p.get("profile_path") or "",
                        "poster_path": p.get("profile_path") or "",
                        "popularity": float(p.get("popularity") or 0.0),
                        "vote_average": round(min(10.0, 6.0 + float(p.get("popularity") or 0.0) / 50.0), 1),
                        "bio": (
                            "Known for: " + ", ".join(k.get("title") or k.get("name") for k in p.get("known_for", []) if k.get("title") or k.get("name"))
                            if isinstance(p.get("known_for"), list)
                            else (p.get("known_for_department") or "Actor")
                        ),
                    }
                    for p in results
                ]
    except Exception:
        pass
    return []


@router.get("/users", response_model=List[dict])
async def catalog_list_users(search: Optional[str] = None, limit: int = 50, db: AsyncSession = Depends(get_db)):
    """Public catalog: Lists registered users with optional search filter."""
    try:
        if search:
            result = await db.execute(
                text("SELECT id, username, role, created_at FROM profiles WHERE username ILIKE :q ORDER BY created_at DESC LIMIT :lim"),
                {"q": f"%{search}%", "lim": limit}
            )
        else:
            result = await db.execute(
                text("SELECT id, username, role, created_at FROM profiles ORDER BY created_at DESC LIMIT :lim"),
                {"lim": limit}
            )
        rows = result.all()
        return [{"id": str(r[0]), "username": r[1], "email": r[1], "full_name": r[1], "role": r[2], "created_at": r[3].isoformat() if r[3] else None} for r in rows]
    except Exception:
        return []


# ---------------------------------------------------------------------------
# Internal helper
# ---------------------------------------------------------------------------

def _row_to_movie(r) -> dict:
    """Maps a DB row tuple to a movie dict."""
    import json
    genres = r[9]
    if isinstance(genres, str):
        try:
            genres = json.loads(genres)
        except json.JSONDecodeError:
            genres = []
    return {
        "id": r[0],
        "title": r[1],
        "overview": r[2],
        "poster_path": r[3] or "",
        "backdrop_path": r[4] or "",
        "release_date": str(r[5]) if r[5] else None,
        "vote_average": float(r[6]) if r[6] else 0.0,
        "vote_count": r[7] or 0,
        "popularity": float(r[8]) if r[8] else 0.0,
        "genres": genres if isinstance(genres, list) else [],
        "runtime": r[10],
        "content_type": r[11] if len(r) > 11 else "movie"
    }

from app.core.security import get_optional_user

@router.get("/home-feed")
async def get_home_feed(
    db: AsyncSession = Depends(get_db),
    user: Optional[dict] = Depends(get_optional_user)
):
    """Returns the comprehensive home feed payload with distinct categorized rows."""
    user_id = user.get("sub") if user else None
    
    categories = []
    
    async def fetch_category(title, sql_query, params=None):
        try:
            res = await _safe_db_execute(db, sql_query, params or {})
            rows = res.all()
            if rows:
                categories.append({
                    "title": title,
                    "movies": [_row_to_movie(r) for r in rows]
                })
        except Exception:
            pass

    # First, handle Continue Watching if user is logged in
    if user_id:
        try:
            res = await _safe_db_execute(
                db,
                "SELECT m.id, m.title, m.overview, m.poster_path, m.backdrop_path, m.release_date, "
                "m.vote_average, m.vote_count, m.popularity, m.genres, m.runtime, 'movie' as content_type "
                "FROM watch_history wh "
                "JOIN movies m ON wh.movie_id = m.id "
                "WHERE wh.user_id = CAST(:uid AS uuid) AND COALESCE(wh.completed, false) = false "
                "ORDER BY wh.watched_at DESC LIMIT 10",
                {"uid": user_id}
            )
            rows = res.all()
            if rows:
                categories.append({
                    "title": "Continue Watching",
                    "movies": [_row_to_movie(r) for r in rows]
                })
        except Exception:
            pass

    # Then dynamically fetch active categories from the database
    try:
        cat_res = await _safe_db_execute(
            db,
            "SELECT id, name, type, criteria FROM categories WHERE is_active = true ORDER BY sort_order ASC"
        )
        active_cats = cat_res.all()
        
        for cat in active_cats:
            cat_id, cat_name, cat_type, criteria = cat
            
            if cat_type == 'static':
                # Fetch manually mapped content from both movies and tv_series
                sql_query = """
                    SELECT m.id::text, m.title, m.overview, m.poster_path, m.backdrop_path, m.release_date, 
                    m.vote_average::float, m.vote_count::int, m.popularity::float, m.genres::text, m.runtime::int, 'movie' as content_type
                    FROM movies m
                    JOIN video_assets va ON va.movie_id = m.id AND va.status = 'ready'
                    JOIN content_categories cc ON m.id::text = cc.content_id 
                    WHERE m.is_published = TRUE AND cc.category_id = :cid AND cc.content_type = 'movie'
                    UNION ALL
                    SELECT ts.id::text, ts.title, ts.description, ts.poster_url, ts.background_url, ts.release_date, 
                    0.0::float, 0::int, 0.0::float, '[]'::text, 0::int, 'tv_series' as content_type
                    FROM tv_series ts 
                    JOIN content_categories cc ON ts.id::text = cc.content_id 
                    WHERE cc.category_id = :cid AND cc.content_type = 'tv_series'
                    LIMIT 15
                """
                await fetch_category(cat_name, sql_query, {"cid": cat_id})
            
            elif cat_type == 'dynamic':
                # Parse JSONB criteria and build a query dynamically for both movies and tv_series
                movie_sql = (
                    "SELECT id::text, title, overview, poster_path, backdrop_path, release_date, "
                    "vote_average::float, vote_count::int, popularity::float, genres::text, runtime::int, 'movie' as content_type "
                    "FROM movies WHERE is_published = TRUE"
                )
                tv_sql = (
                    "SELECT id::text, title, description, poster_url, background_url, release_date, "
                    "0.0::float as vote_average, 0::int as vote_count, 0.0::float as popularity, '[]'::text as genres, 0::int as runtime, 'tv_series' as content_type "
                    "FROM tv_series WHERE 1=1"
                )
                
                if criteria and isinstance(criteria, dict):
                    if 'genre' in criteria:
                        movie_sql += f" AND genres::text ILIKE '%{criteria['genre']}%'"
                        tv_sql += f" AND extended_metadata->>'tags' ILIKE '%{criteria['genre']}%'"
                    if 'min_rating' in criteria:
                        movie_sql += f" AND vote_average >= {criteria['min_rating']}"
                    if 'country' in criteria:
                        movie_sql += f" AND extended_metadata->>'country' ILIKE '%{criteria['country']}%'"
                        tv_sql += f" AND country ILIKE '%{criteria['country']}%'"
                        
                base_sql = f"({movie_sql}) UNION ALL ({tv_sql}) ORDER BY popularity DESC NULLS LAST LIMIT 15"
                await fetch_category(cat_name, base_sql)
                
    except Exception as e:
        # Fallback to defaults if categories table doesn't exist yet or fails
        await fetch_category("Trending in Uganda", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies WHERE is_published = TRUE ORDER BY popularity DESC NULLS LAST LIMIT 15")
        await fetch_category("Popular Today", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies WHERE is_published = TRUE ORDER BY vote_count DESC NULLS LAST LIMIT 15")
        await fetch_category("Recently Added", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies WHERE is_published = TRUE ORDER BY id DESC LIMIT 15")
        await fetch_category("Top Rated", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies WHERE is_published = TRUE AND vote_count > 100 ORDER BY vote_average DESC NULLS LAST LIMIT 15")

    if not categories:
        trending, popular, upcoming, top_rated = await asyncio.gather(
            _tmdb_fetch_list("/trending/movie/week", {"page": 1}),
            _tmdb_fetch_list("/movie/popular", {"page": 1}),
            _tmdb_fetch_list("/movie/upcoming", {"page": 1}),
            _tmdb_fetch_list("/movie/top_rated", {"page": 1}),
        )
        if trending:
            categories.append({"title": "Trending Now", "movies": trending[:15]})
        if popular:
            categories.append({"title": "Popular Movies", "movies": popular[:15]})
        if upcoming:
            categories.append({"title": "Coming Soon", "movies": upcoming[:15]})
        if top_rated:
            categories.append({"title": "Top Rated", "movies": top_rated[:15]})

    return {"categories": categories}


_GENRE_NAME_TO_MOVIE_ID = {v.lower(): k for k, v in _GENRE_MAP.items()}
_GENRE_NAME_TO_TV_ID = {
    "action": 10759,
    "adventure": 10759,
    "animation": 16,
    "comedy": 35,
    "crime": 80,
    "documentary": 99,
    "drama": 18,
    "family": 10751,
    "fantasy": 10765,
    "sci-fi": 10765,
    "science fiction": 10765,
    "mystery": 9648,
    "romance": 10749,
    "war": 10768,
    "western": 37,
    "kids": 10762,
    "reality": 10764,
}


async def _resolve_tmdb_person_id(name: str) -> Optional[int]:
    clean = (name or "").strip()
    if not clean:
        return None
    cache_key = f"person:{clean.lower()}"
    now = time.monotonic()
    cached = _tmdb_cache.get(cache_key)
    if cached and now - cached[0] < _TMDB_CACHE_TTL:
        return cached[1]
    key = (getattr(settings, "TMDB_API_KEY", "") or "").strip()
    if not key or key in ("mock", "your-tmdb-api-key"):
        return None
    headers = {"Content-Type": "application/json"}
    params = {"query": clean, "page": 1}
    if key.startswith("eyJ") or "." in key:
        headers["Authorization"] = f"Bearer {key}"
    else:
        params["api_key"] = key
    try:
        async with httpx.AsyncClient(timeout=4.0) as client:
            resp = await client.get(f"{_TMDB_BASE}/search/person", headers=headers, params=params)
            if resp.status_code == 200:
                results = resp.json().get("results", [])
                if results:
                    pid = int(results[0]["id"])
                    _tmdb_cache[cache_key] = (now, pid)
                    return pid
    except Exception:
        pass
    return None


@router.get("/explore")
async def explore_catalog(
    genres: Optional[str] = None,
    year_from: Optional[int] = None,
    year_to: Optional[int] = None,
    country: Optional[str] = None,
    language: Optional[str] = None,
    min_rating: Optional[float] = None,
    sort_by: str = "popularity.desc",
    min_duration: Optional[int] = None,
    max_duration: Optional[int] = None,
    content_type: str = "all",  # all, movie, tv, documentary, animation
    actor: Optional[str] = None,
    director: Optional[str] = None,
    query: Optional[str] = None,
    page: int = 1,
):
    """Multi-filter Explore discovery supporting combinable Genre, Year Range, Country,
    Language, IMDb/TMDB Rating, Popularity, Duration, Content Type, Actor & Director filters."""
    page = max(1, min(page, 20))
    ct = (content_type or "all").strip().lower()
    is_tv = ct in ("tv", "tv_series", "series")
    include_both = ct == "all" and not actor and not director and not min_duration and not max_duration

    genre_tokens = [g.strip() for g in (genres or "").split(",") if g.strip()]
    if ct == "documentary" and "documentary" not in [g.lower() for g in genre_tokens]:
        genre_tokens.append("Documentary")
    if ct == "animation" and "animation" not in [g.lower() for g in genre_tokens]:
        genre_tokens.append("Animation")

    actor_id, director_id = await asyncio.gather(
        _resolve_tmdb_person_id(actor or ""),
        _resolve_tmdb_person_id(director or ""),
    )

    def _build_params(for_tv: bool) -> dict:
        p: dict = {"page": page, "include_adult": "false"}
        # Sort mapping
        if sort_by == "vote_average.desc":
            p["sort_by"] = "vote_average.desc"
            p["vote_count.gte"] = 50
        elif sort_by == "release_date.desc":
            p["sort_by"] = "first_air_date.desc" if for_tv else "primary_release_date.desc"
        elif sort_by == "vote_count.desc":
            p["sort_by"] = "vote_count.desc"
        else:
            p["sort_by"] = "popularity.desc"

        if genre_tokens:
            mapped_ids = []
            lookup = _GENRE_NAME_TO_TV_ID if for_tv else _GENRE_NAME_TO_MOVIE_ID
            for tok in genre_tokens:
                if tok.isdigit():
                    mapped_ids.append(tok)
                else:
                    gid = lookup.get(tok.lower())
                    if gid is not None:
                        mapped_ids.append(str(gid))
            if mapped_ids:
                p["with_genres"] = ",".join(dict.fromkeys(mapped_ids))

        if year_from is not None:
            key_gte = "first_air_date.gte" if for_tv else "primary_release_date.gte"
            p[key_gte] = f"{year_from}-01-01"
        if year_to is not None:
            key_lte = "first_air_date.lte" if for_tv else "primary_release_date.lte"
            p[key_lte] = f"{year_to}-12-31"
        if country and country.upper() != "ALL":
            p["with_origin_country"] = country.upper()
        if language and language.lower() != "all":
            p["with_original_language"] = language.lower()
        if min_rating is not None and min_rating > 0:
            p["vote_average.gte"] = min_rating
            p.setdefault("vote_count.gte", 20)
        if min_duration is not None and min_duration > 0:
            p["with_runtime.gte"] = min_duration
        if max_duration is not None and max_duration > 0:
            p["with_runtime.lte"] = max_duration
        if not for_tv:
            if actor_id:
                p["with_cast"] = str(actor_id)
            if director_id:
                p["with_crew"] = str(director_id)
        return p

    if query and query.strip() and not any([genre_tokens, year_from, year_to, country, language, min_rating, min_duration, max_duration, actor, director]):
        ep = "/search/tv" if is_tv else "/search/movie"
        items = await _tmdb_fetch_list(ep, {"query": query.strip(), "page": page}, default_type="tv" if is_tv else "movie")
    elif include_both:
        m_items, tv_items = await asyncio.gather(
            _tmdb_fetch_list("/discover/movie", _build_params(False), default_type="movie"),
            _tmdb_fetch_list("/discover/tv", _build_params(True), default_type="tv"),
        )
        items = []
        for idx in range(max(len(m_items), len(tv_items))):
            if idx < len(m_items):
                items.append(m_items[idx])
            if idx < len(tv_items):
                items.append(tv_items[idx])
    elif is_tv:
        items = await _tmdb_fetch_list("/discover/tv", _build_params(True), default_type="tv")
    else:
        items = await _tmdb_fetch_list("/discover/movie", _build_params(False), default_type="movie")

    if query and query.strip():
        q_low = query.strip().lower()
        filtered = [it for it in items if q_low in (it.get("title") or "").lower() or q_low in (it.get("overview") or "").lower()]
        if filtered:
            items = filtered

    return {
        "page": page,
        "total_results": len(items),
        "filters_applied": {
            "genres": genre_tokens,
            "year_from": year_from,
            "year_to": year_to,
            "country": country,
            "language": language,
            "min_rating": min_rating,
            "sort_by": sort_by,
            "min_duration": min_duration,
            "max_duration": max_duration,
            "content_type": ct,
            "actor": actor,
            "director": director,
            "query": query,
        },
        "results": items,
    }
