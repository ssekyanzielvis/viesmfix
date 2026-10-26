from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from typing import List, Optional

router = APIRouter()

# ---------------------------------------------------------------------------
# The catalog API serves data exclusively from the platform's own database.
# TMDB is NOT called here. TMDB is only proxied via /admin/catalog/tmdb-*
# endpoints for the admin Import Metadata tool.
# ---------------------------------------------------------------------------

@router.get("/movies", response_model=List[dict])
async def list_movies(
    search: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
    db: AsyncSession = Depends(get_db)
):
    """Returns the full paginated movie catalog from the platform's own database."""
    try:
        if search:
            result = await db.execute(
                text(
                    "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                    "vote_average, vote_count, popularity, genres, runtime "
                    "FROM movies WHERE title ILIKE :q OR overview ILIKE :q "
                    "ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off"
                ),
                {"q": f"%{search}%", "lim": limit, "off": offset}
            )
        else:
            result = await db.execute(
                text(
                    "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                    "vote_average, vote_count, popularity, genres, runtime "
                    "FROM movies ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off"
                ),
                {"lim": limit, "off": offset}
            )
        rows = result.all()
        return [_row_to_movie(r) for r in rows]
    except Exception:
        return []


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
            "FROM movies WHERE 1=1"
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

        result = await db.execute(text(base_query), params)
        rows = result.all()
        return [_row_to_movie(r) for r in rows]
    except Exception as e:
        return []


@router.get("/trending", response_model=List[dict])
async def get_trending_movies(
    time_window: str = "week",
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns trending movies ordered by popularity from the platform's own database."""
    offset = (page - 1) * limit
    try:
        result = await db.execute(
            text(
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies ORDER BY popularity DESC NULLS LAST LIMIT :lim OFFSET :off"
            ),
            {"lim": limit, "off": offset}
        )
        rows = result.all()
        if rows:
            return [_row_to_movie(r) for r in rows]
    except Exception:
        pass

    # Return empty list — do NOT call TMDB here. The admin must add content first.
    return []


@router.get("/popular", response_model=List[dict])
async def get_popular_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns popular movies from the platform's own database."""
    offset = (page - 1) * limit
    try:
        result = await db.execute(
            text(
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies ORDER BY vote_average DESC NULLS LAST LIMIT :lim OFFSET :off"
            ),
            {"lim": limit, "off": offset}
        )
        rows = result.all()
        return [_row_to_movie(r) for r in rows]
    except Exception:
        return []


@router.get("/upcoming", response_model=List[dict])
async def get_upcoming_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns upcoming movies (release_date in the future) from the platform's own database."""
    offset = (page - 1) * limit
    try:
        from datetime import date
        result = await db.execute(
            text(
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies WHERE release_date > :today "
                "ORDER BY release_date ASC LIMIT :lim OFFSET :off"
            ),
            {"today": date.today().isoformat(), "lim": limit, "off": offset}
        )
        rows = result.all()
        return [_row_to_movie(r) for r in rows]
    except Exception:
        return []


@router.get("/now-playing", response_model=List[dict])
async def get_now_playing_movies(
    page: int = 1,
    limit: int = 20,
    db: AsyncSession = Depends(get_db)
):
    """Returns recently released movies from the platform's own database."""
    offset = (page - 1) * limit
    try:
        from datetime import date, timedelta
        cutoff = (date.today() - timedelta(days=90)).isoformat()
        result = await db.execute(
            text(
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime "
                "FROM movies WHERE release_date >= :cutoff AND release_date <= :today "
                "ORDER BY release_date DESC LIMIT :lim OFFSET :off"
            ),
            {"cutoff": cutoff, "today": date.today().isoformat(), "lim": limit, "off": offset}
        )
        rows = result.all()
        return [_row_to_movie(r) for r in rows]
    except Exception:
        return []


@router.get("/genres", response_model=List[dict])
async def get_genres(db: AsyncSession = Depends(get_db)):
    """Returns all distinct genres found in the platform's movie catalog."""
    try:
        result = await db.execute(text("SELECT DISTINCT jsonb_array_elements(genres::jsonb) FROM movies WHERE genres IS NOT NULL"))
        rows = result.all()
        seen = {}
        for (g,) in rows:
            gid = g.get("id")
            if gid and gid not in seen:
                seen[gid] = g.get("name", "")
        return [{"id": k, "name": v} for k, v in seen.items()]
    except Exception:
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
    """Fetches comprehensive movie details from the platform's own database."""
    import json
    try:
        query = await db.execute(
            text(
                "SELECT id, title, overview, poster_path, backdrop_path, release_date, "
                "vote_average, vote_count, popularity, genres, runtime, extended_metadata FROM movies WHERE id = :id"
            ),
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
                cat_result = await db.execute(
                    text("SELECT category_id FROM content_categories WHERE content_type = 'movie' AND content_id = :mid"),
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
            return res
    except Exception:
        pass

    # Return 404-style empty — do NOT silently fall back to TMDB.
    from fastapi import HTTPException
    raise HTTPException(status_code=404, detail=f"Movie {movie_id} not found in catalog. Add it via the admin CMS.")


@router.get("/tv-series", response_model=List[dict])
async def list_tv_series(db: AsyncSession = Depends(get_db)):
    """Fetches TV series catalog from the backend data tables."""
    try:
        result = await db.execute(text(
            "SELECT id, title, description, poster_url, "
            "(SELECT count(id) FROM seasons WHERE tv_series_id = tv_series.id) as seasons_count "
            "FROM tv_series LIMIT 50"
        ))
        rows = result.all()
        if rows:
            return [{"id": r[0], "title": r[1], "overview": r[2], "backdrop_path": r[3], "seasons_count": r[4]} for r in rows]
    except Exception:
        pass
    return []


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
async def list_actors(db: AsyncSession = Depends(get_db)):
    try:
        result = await db.execute(text("SELECT id, name, bio, photo_url FROM actors LIMIT 50"))
        rows = result.all()
        return [{"id": r[0], "name": r[1], "bio": r[2], "photo_url": r[3]} for r in rows]
    except Exception:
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

from app.core.security import get_current_user

@router.get("/home-feed")
async def get_home_feed(
    db: AsyncSession = Depends(get_db),
    user: dict = Depends(get_current_user)
):
    """Returns the comprehensive home feed payload with distinct categorized rows."""
    user_id = user.get("sub") if user else None
    
    categories = []
    
    async def fetch_category(title, sql_query, params=None):
        try:
            res = await db.execute(text(sql_query), params or {})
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
            res = await db.execute(text(
                "SELECT m.id, m.title, m.overview, m.poster_path, m.backdrop_path, m.release_date, "
                "m.vote_average, m.vote_count, m.popularity, m.genres, m.runtime, 'movie' as content_type "
                "FROM watch_history wh "
                "JOIN movies m ON wh.movie_id = m.id "
                "WHERE wh.user_id = :uid AND wh.is_finished = false "
                "ORDER BY wh.updated_at DESC LIMIT 10"
            ), {"uid": user_id})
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
        cat_res = await db.execute(text(
            "SELECT id, name, type, criteria FROM categories WHERE is_active = true ORDER BY sort_order ASC"
        ))
        active_cats = cat_res.all()
        
        for cat in active_cats:
            cat_id, cat_name, cat_type, criteria = cat
            
            if cat_type == 'static':
                # Fetch manually mapped content from both movies and tv_series
                sql_query = """
                    SELECT m.id::text, m.title, m.overview, m.poster_path, m.backdrop_path, m.release_date, 
                    m.vote_average::float, m.vote_count::int, m.popularity::float, m.genres::text, m.runtime::int, 'movie' as content_type
                    FROM movies m 
                    JOIN content_categories cc ON m.id::text = cc.content_id 
                    WHERE cc.category_id = :cid AND cc.content_type = 'movie'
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
                    "FROM movies WHERE 1=1"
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
        await fetch_category("Trending in Uganda", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies ORDER BY popularity DESC NULLS LAST LIMIT 15")
        await fetch_category("Popular Today", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies ORDER BY vote_count DESC NULLS LAST LIMIT 15")
        await fetch_category("Recently Added", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies ORDER BY id DESC LIMIT 15")
        await fetch_category("Top Rated", "SELECT id, title, overview, poster_path, backdrop_path, release_date, vote_average, vote_count, popularity, genres, runtime FROM movies WHERE vote_count > 100 ORDER BY vote_average DESC NULLS LAST LIMIT 15")

    return {"categories": categories}
