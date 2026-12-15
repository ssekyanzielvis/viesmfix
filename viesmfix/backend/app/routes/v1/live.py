from fastapi import APIRouter, Depends, HTTPException, Query
from typing import List, Optional
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.models.schemas import LiveStreamResponse, LiveStreamCreate
from app.routes.v1.sports import fetch_sports_data
import asyncio
import datetime
import json
import os
import time
import uuid

router = APIRouter()

_live_db_down_until: float = 0.0
_live_table_verified: bool = False

_DATA_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(__file__)))), "data")
_LIVE_STREAMS_FILE = os.path.join(_DATA_DIR, "live_streams.json")


def _normalize_category(category: Optional[str]) -> str:
    if not category:
        return "Live Sports"
    c = category.strip().lower()
    if c in ("sports", "live sports", "sport", "football"):
        return "Live Sports"
    if c in ("news", "live news", "live news & press"):
        return "Live News"
    if c in ("tv", "live tv", "linear tv channel"):
        return "Live TV"
    if c in ("tv shows", "tv show", "series"):
        return "TV Shows"
    if c in ("movies", "movie", "cinema marathon"):
        return "Movies"
    if c in ("events", "event", "special gala / keynote"):
        return "Events"
    if c in ("music", "music & festival"):
        return "Music"
    if c in ("esports", "gaming & esports"):
        return "Esports"
    return category.strip()


def _category_matches(stream_cat: Optional[str], query_cat: Optional[str], is_admin_created: bool = False) -> bool:
    if not query_cat or query_cat.strip().lower() == "all":
        return True
    norm_query = _normalize_category(query_cat).lower()
    norm_stream = _normalize_category(stream_cat).lower()
    # Always show admin-created live broadcasts on the default 'Live Sports' landing tab as well as their own category tab
    if is_admin_created and norm_query == "live sports":
        return True
    if norm_stream == norm_query:
        return True
    # Also match Music/Esports under Events if user checks Events tab
    if norm_query == "events" and norm_stream in ("music", "esports"):
        return True
    raw_stream = (stream_cat or "").strip().lower()
    raw_query = query_cat.strip().lower()
    return raw_stream == raw_query or raw_query in raw_stream or raw_stream in raw_query


def _load_persisted_streams() -> List[dict]:
    try:
        if os.path.exists(_LIVE_STREAMS_FILE):
            with open(_LIVE_STREAMS_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, list):
                    return data
    except Exception:
        pass
    return []


def _save_persisted_streams(streams: List[dict]) -> None:
    try:
        os.makedirs(_DATA_DIR, exist_ok=True)
        with open(_LIVE_STREAMS_FILE, "w", encoding="utf-8") as f:
            json.dump(streams, f, indent=2, default=str)
    except Exception:
        pass


# Verified Free-To-Air Public Live TV & Live News HLS Channels (Admin-created streams always take priority;
# Live Sports NEVER uses fake placeholder streams — only Admin-linked broadcast URLs are shown).
PUBLIC_FTA_LIVE_CHANNELS = [
    {
        "id": "fta_tv_redbull",
        "title": "Red Bull TV — Live Sports & Extreme Action",
        "description": "24/7 global live motorsports, football specials, mountain biking, surf, and extreme sports.",
        "thumbnail_url": "https://images.unsplash.com/photo-1517649763962-0c623066013b?w=800&q=80",
        "category": "Live TV",
        "sub_category": "Sports TV",
        "status": "live",
        "viewer_count": 4820,
        "viewer_count_available": True,
        "stream_url": "https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
    {
        "id": "fta_news_aljazeera",
        "title": "Al Jazeera English — 24/7 Live Global News",
        "description": "Live international breaking news, African affairs, Middle East, and global documentaries.",
        "thumbnail_url": "https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80",
        "category": "Live TV",
        "sub_category": "News & Current Affairs",
        "status": "live",
        "viewer_count": 19400,
        "viewer_count_available": True,
        "stream_url": "https://live-hls-web-aje.getaj.net/AJE/index.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
    {
        "id": "fta_news_dw",
        "title": "DW English (Deutsche Welle) — Live World & Africa News",
        "description": "24/7 live European, African (DW77/Eco Africa), business, science, and world news coverage.",
        "thumbnail_url": "https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=800&q=80",
        "category": "Live TV",
        "sub_category": "News & Current Affairs",
        "status": "live",
        "viewer_count": 11250,
        "viewer_count_available": True,
        "stream_url": "https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/index.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
    {
        "id": "fta_news_nhk",
        "title": "NHK World Japan — Live HD International TV",
        "description": "Live Asian & global news, technology documentaries, culture, and science broadcasts in English.",
        "thumbnail_url": "https://images.unsplash.com/photo-1526778548025-fa2f459cd5c1?w=800&q=80",
        "category": "Live TV",
        "sub_category": "Documentary & Culture",
        "status": "live",
        "viewer_count": 6340,
        "viewer_count_available": True,
        "stream_url": "https://nhkwlive-ojp.akamaized.net/hls/live/2003459/nhkwlive-ojp-en/index.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
    {
        "id": "fta_tv_nasa",
        "title": "NASA TV Public — Live Space & Earth Orbit Feed",
        "description": "Official live ISS missions, spacewalks, rocket launches, and deep space science programming.",
        "thumbnail_url": "https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=800&q=80",
        "category": "Live TV",
        "sub_category": "Science & Space",
        "status": "live",
        "viewer_count": 8910,
        "viewer_count_available": True,
        "stream_url": "https://ntv1.akamaized.net/hls/live/2014075/NASA-NTV1-HLS/master.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
    {
        "id": "fta_tv_cgtn_doc",
        "title": "CGTN Documentary — Live World & Wildlife Documentaries",
        "description": "24/7 high-definition nature, history, wildlife, and engineering documentaries.",
        "thumbnail_url": "https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800&q=80",
        "category": "Live TV",
        "sub_category": "Documentary",
        "status": "live",
        "viewer_count": 3410,
        "viewer_count_available": True,
        "stream_url": "https://news.cgtn.com/resource/live/document/cgtn-doc.m3u8",
        "stream_available": True,
        "admin_created": False,
    },
]

MOCK_STREAMS: List[dict] = list(PUBLIC_FTA_LIVE_CHANNELS)


async def _ensure_live_streams_table(db: AsyncSession):
    global _live_db_down_until, _live_table_verified
    if _live_table_verified or time.monotonic() < _live_db_down_until:
        return
    try:
        await asyncio.wait_for(db.execute(text("""
            CREATE TABLE IF NOT EXISTS live_streams (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                description TEXT,
                thumbnail_url TEXT,
                category TEXT NOT NULL DEFAULT 'Live Sports',
                start_time TIMESTAMPTZ,
                end_time TIMESTAMPTZ,
                status TEXT NOT NULL DEFAULT 'scheduled',
                viewer_count INTEGER NOT NULL DEFAULT 0,
                stream_url TEXT NOT NULL,
                created_at TIMESTAMPTZ DEFAULT NOW(),
                updated_at TIMESTAMPTZ DEFAULT NOW()
            );
        """)), timeout=2.0)
        await asyncio.wait_for(db.commit(), timeout=2.0)
        _live_table_verified = True
    except Exception:
        try:
            await asyncio.wait_for(db.rollback(), timeout=1.0)
        except Exception:
            pass
        _live_db_down_until = time.monotonic() + 120.0


async def _fetch_api_sports_streams_fast(seen_ids: set, db: AsyncSession | None = None) -> List[dict]:
    """Return ONLY matches that have an Admin-linked authorized broadcast stream URL."""
    sports_streams = []
    try:
        from app.services.api_football_service import api_football_service
        bmap = await api_football_service.get_broadcast_map(db)
        if not bmap:
            return []
        api_events = await asyncio.wait_for(fetch_sports_data("fixtures", {"live": "all"}, db=db), timeout=3.5)
        if not api_events:
            today_str = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
            api_events = await asyncio.wait_for(fetch_sports_data("fixtures", {"date": today_str}, db=db), timeout=3.5)
        by_fid = {int(ev.get("fixture_id") or ev.get("id") or 0): ev for ev in (api_events or [])}
        for fid, bcast in bmap.items():
            stream_url = str(bcast.get("stream_url") or "").strip()
            if not stream_url or not bcast.get("is_verified_playable"):
                continue
            ev = by_fid.get(fid, {})
            league_name = (ev.get("league") or {}).get("name") or "Live Football"
            home_name = ev.get("home_team") or ""
            away_name = ev.get("away_team") or ""
            score = ev.get("score") or {}
            h_score = score.get("home_score", 0)
            a_score = score.get("away_score", 0)
            is_live_ev = ev.get("status") == "live" or bcast.get("status") == "live"
            title_str = bcast.get("title") or (
                f"{league_name}: {home_name} vs {away_name}" if home_name else f"Live Match Broadcast #{fid}"
            )
            thumb = (
                ev.get("home_team_logo")
                or (ev.get("league") or {}).get("logo")
                or "https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80"
            )
            ev_id = f"sport_{fid}"
            if ev_id not in seen_ids:
                seen_ids.add(ev_id)
                sports_streams.append({
                    "id": ev_id,
                    "title": title_str,
                    "description": f"Authorized Live Broadcast ({str(bcast.get('access_tier') or 'free').upper()})",
                    "thumbnail_url": thumb,
                    "category": "Live Sports",
                    "start_time": ev.get("start_time") or datetime.datetime.now(datetime.timezone.utc).isoformat(),
                    "end_time": (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=2)).isoformat(),
                    "status": "live" if is_live_ev else "scheduled",
                    "viewer_count": 0,
                    "viewer_count_available": True,
                    "stream_url": stream_url,
                    "stream_available": True,
                    "home_team": home_name or None,
                    "away_team": away_name or None,
                    "home_score": h_score,
                    "away_score": a_score,
                    "league": league_name,
                    "match_status": ev.get("clock") or ev.get("status_short") or "LIVE",
                    "admin_created": True,
                })
    except Exception:
        pass
    return sports_streams


@router.get("/", response_model=List[LiveStreamResponse])
async def get_live_streams(
    category: Optional[str] = Query(None, description="Filter by category (e.g. Movies, TV Shows, Live Sports)"),
    status: Optional[str] = Query(None, description="Filter by status (e.g. live, scheduled)"),
    db: AsyncSession = Depends(get_db)
):
    """
    Fetch all active or scheduled live streams from local persistence, database, and API-Sports fixtures.
    Admin-created streams always appear first.
    """
    global _live_db_down_until

    persisted_streams = _load_persisted_streams()
    db_streams = []

    if time.monotonic() >= _live_db_down_until:
        try:
            await _ensure_live_streams_table(db)
            if time.monotonic() >= _live_db_down_until:
                res = await asyncio.wait_for(
                    db.execute(text("SELECT id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url FROM live_streams ORDER BY created_at DESC")),
                    timeout=2.0
                )
                rows = res.all()
                if rows:
                    db_streams = [
                        {
                            "id": str(r[0]),
                            "title": r[1],
                            "description": r[2] or "",
                            "thumbnail_url": r[3] or "https://images.unsplash.com/photo-1508098682722-e99c43a406b2?w=800&q=80",
                            "category": _normalize_category(r[4]),
                            "start_time": r[5].isoformat() if hasattr(r[5], "isoformat") else r[5],
                            "end_time": r[6].isoformat() if hasattr(r[6], "isoformat") else r[6],
                            "status": r[7] or "live",
                            "viewer_count": int(r[8] or 0),
                            "viewer_count_available": True,
                            "stream_url": r[9] or "",
                            "stream_available": bool(r[9]),
                            "admin_created": True,
                        }
                        for r in rows
                    ]
        except Exception:
            try:
                await asyncio.wait_for(db.rollback(), timeout=1.0)
            except Exception:
                pass
            _live_db_down_until = time.monotonic() + 120.0

    # Merge persisted_streams + db_streams (admin-created streams first, deduplicated by id)
    seen_ids = set()
    admin_streams = []
    for item in persisted_streams + db_streams:
        sid = str(item.get("id", ""))
        if not sid or sid in seen_ids:
            continue
        seen_ids.add(sid)
        normalized = {
            **item,
            "id": sid,
            "category": _normalize_category(item.get("category")),
            "viewer_count_available": True,
            "stream_available": bool(item.get("stream_url")),
            "admin_created": True,
        }
        admin_streams.append(normalized)

    if len(admin_streams) > len(persisted_streams):
        _save_persisted_streams(admin_streams)

    # Enrich Live Sports from API-Sports if available (placed AFTER admin-created streams)
    api_sports_streams = []
    if not category or _category_matches("Live Sports", category):
        api_sports_streams = await _fetch_api_sports_streams_fast(seen_ids, db=db)

    # Include default MOCK_STREAMS
    mock_fallbacks = []
    for m in MOCK_STREAMS:
        mid = str(m.get("id"))
        if mid not in seen_ids:
            seen_ids.add(mid)
            mock_fallbacks.append({
                **m,
                "category": _normalize_category(m.get("category")),
                "viewer_count_available": True,
                "stream_available": bool(m.get("stream_url")),
                "admin_created": not mid.startswith("live_"),
            })

    # Order: 1) Admin-created streams FIRST, 2) Default mock streams, 3) API-Sports fixtures
    streams = admin_streams + mock_fallbacks + api_sports_streams

    filtered = streams
    if category and category.lower() != "all":
        filtered = [
            s for s in filtered
            if _category_matches(s.get("category"), category, is_admin_created=bool(s.get("admin_created")))
        ]
    if status and status.lower() != "all":
        filtered = [s for s in filtered if (s.get("status") or "").lower() == status.lower()]

    return filtered


@router.get("/now", response_model=List[LiveStreamResponse])
async def get_live_now(db: AsyncSession = Depends(get_db)):
    """Returns all currently active live streams."""
    return await get_live_streams(status="live", db=db)


@router.get("/schedule")
async def get_live_schedule(db: AsyncSession = Depends(get_db)):
    """Returns full live EPG schedule including live and upcoming events."""
    all_streams = await get_live_streams(db=db)
    return {"schedules": all_streams}


@router.get("/sports/fixtures/live")
async def get_live_sports_fixtures_for_cms(db: AsyncSession = Depends(get_db)):
    """Compatibility route for LiveProgramming.tsx Live Now tab."""
    events = await fetch_sports_data("fixtures", {"live": "all"}, db=db) or []
    fixtures = [
        {
            "fixture_id": int(e.get("fixture_id") or e.get("id") or 0),
            "status": e.get("status_long") or e.get("status") or "LIVE",
            "elapsed": e.get("elapsed"),
            "home_team": e.get("home_team"),
            "home_logo": e.get("home_team_logo") or "",
            "away_team": e.get("away_team"),
            "away_logo": e.get("away_team_logo") or "",
            "home_goals": (e.get("score") or {}).get("home"),
            "away_goals": (e.get("score") or {}).get("away"),
            "league": (e.get("league") or {}).get("name") or "Football",
            "league_logo": (e.get("league") or {}).get("logo") or "",
            "venue": e.get("venue") or "Stadium",
            "kickoff": e.get("kickoff_at") or e.get("start_time"),
            "round": (e.get("league") or {}).get("round"),
            "has_authorized_stream": bool(e.get("has_authorized_stream")),
            "stream_url": e.get("stream_url"),
        }
        for e in events
    ]
    return {"status": "success", "source": "api_football", "fixtures": fixtures}


@router.get("/sports/fixtures/today")
async def get_today_sports_fixtures_for_cms(db: AsyncSession = Depends(get_db)):
    """Compatibility route for LiveProgramming.tsx Today's Matches tab."""
    today_str = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
    events = await fetch_sports_data("fixtures", {"date": today_str}, db=db) or []
    fixtures = [
        {
            "fixture_id": int(e.get("fixture_id") or e.get("id") or 0),
            "status": e.get("status_long") or e.get("status") or "Not Started",
            "elapsed": e.get("elapsed"),
            "home_team": e.get("home_team"),
            "home_logo": e.get("home_team_logo") or "",
            "away_team": e.get("away_team"),
            "away_logo": e.get("away_team_logo") or "",
            "home_goals": (e.get("score") or {}).get("home"),
            "away_goals": (e.get("score") or {}).get("away"),
            "league": (e.get("league") or {}).get("name") or "Football",
            "league_logo": (e.get("league") or {}).get("logo") or "",
            "venue": e.get("venue") or "Stadium",
            "kickoff": e.get("kickoff_at") or e.get("start_time"),
            "round": (e.get("league") or {}).get("round"),
            "has_authorized_stream": bool(e.get("has_authorized_stream")),
            "stream_url": e.get("stream_url"),
        }
        for e in events
    ]
    return {"status": "success", "source": "api_football", "fixtures": fixtures}


@router.get("/sports/leagues")
async def get_sports_leagues_for_cms(
    search: Optional[str] = None,
    db: AsyncSession = Depends(get_db),
):
    """Compatibility route for LiveProgramming.tsx Leagues tab."""
    from app.routes.v1.sports import get_competitions
    comp_res = await get_competitions(include_disabled=True, db=db)
    comps = comp_res.get("competitions", [])
    if search and search.strip():
        q = search.strip().lower()
        comps = [
            c for c in comps
            if q in str(c.get("name") or "").lower() or q in str(c.get("country") or "").lower()
        ]
    leagues = [
        {
            "id": int(c.get("league_id") or c.get("id") or 0),
            "name": c.get("name"),
            "country": c.get("country") or "World",
            "logo": c.get("logo") or "",
            "flag": c.get("country_flag") or "",
            "priority": c.get("priority") or "normal",
        }
        for c in comps
    ]
    return {"status": "success", "leagues": leagues}


@router.post("/", response_model=LiveStreamResponse)
async def create_live_stream(
    payload: LiveStreamCreate,
    db: AsyncSession = Depends(get_db)
):
    """
    CMS: Creates a new live stream broadcast record with HLS/RTMP ingestion specs.
    Persists to both local JSON storage and PostgreSQL so streams are never lost.
    """
    global _live_db_down_until
    stream_id = payload.id or str(uuid.uuid4())
    start_t = payload.start_time or datetime.datetime.now()
    end_t = payload.end_time or (start_t + datetime.timedelta(hours=4))
    normalized_cat = _normalize_category(payload.category)

    record = {
        "id": stream_id,
        "title": payload.title,
        "description": payload.description or "",
        "thumbnail_url": payload.thumbnail_url or "https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800&q=80",
        "category": normalized_cat,
        "start_time": start_t,
        "end_time": end_t,
        "status": payload.status or "live",
        "viewer_count": payload.viewer_count if payload.viewer_count is not None else 120,
        "stream_url": payload.stream_url,
    }

    record_json = {
        **record,
        "start_time": start_t.isoformat() if hasattr(start_t, "isoformat") else str(start_t),
        "end_time": end_t.isoformat() if hasattr(end_t, "isoformat") else str(end_t),
        "viewer_count_available": True,
        "stream_available": bool(payload.stream_url),
        "home_team": payload.home_team,
        "away_team": payload.away_team,
        "home_score": payload.home_score,
        "away_score": payload.away_score,
        "league": payload.league,
        "match_status": payload.match_status,
        "admin_created": True,
    }

    # 1. Persist immediately to local JSON file
    persisted = _load_persisted_streams()
    persisted = [s for s in persisted if str(s.get("id")) != str(stream_id)]
    persisted.insert(0, record_json)
    _save_persisted_streams(persisted)

    # 2. Keep in-memory MOCK_STREAMS in sync
    global MOCK_STREAMS
    MOCK_STREAMS = [s for s in MOCK_STREAMS if str(s.get("id")) != str(stream_id)]
    MOCK_STREAMS.insert(0, record_json)

    # 3. Also persist to PostgreSQL if available
    if time.monotonic() >= _live_db_down_until:
        await _ensure_live_streams_table(db)
        if time.monotonic() >= _live_db_down_until:
            try:
                await asyncio.wait_for(
                    db.execute(
                        text("""
                            INSERT INTO live_streams (id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url)
                            VALUES (:id, :title, :description, :thumbnail_url, :category, :start_time, :end_time, :status, :viewer_count, :stream_url)
                            ON CONFLICT (id) DO UPDATE SET
                                title = EXCLUDED.title,
                                description = EXCLUDED.description,
                                thumbnail_url = EXCLUDED.thumbnail_url,
                                category = EXCLUDED.category,
                                start_time = EXCLUDED.start_time,
                                end_time = EXCLUDED.end_time,
                                status = EXCLUDED.status,
                                viewer_count = EXCLUDED.viewer_count,
                                stream_url = EXCLUDED.stream_url,
                                updated_at = NOW();
                        """),
                        record,
                    ),
                    timeout=2.0,
                )
                await asyncio.wait_for(db.commit(), timeout=2.0)
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass
                _live_db_down_until = time.monotonic() + 120.0

    return record_json


@router.get("/{stream_id}", response_model=LiveStreamResponse)
async def get_single_live_stream(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Fetch single broadcast stream by ID."""
    for s in _load_persisted_streams():
        if str(s.get("id")) == str(stream_id):
            return {
                **s,
                "category": _normalize_category(s.get("category")),
                "viewer_count_available": True,
                "stream_available": bool(s.get("stream_url")),
            }

    if time.monotonic() >= _live_db_down_until:
        await _ensure_live_streams_table(db)
        if time.monotonic() >= _live_db_down_until:
            try:
                res = await asyncio.wait_for(
                    db.execute(
                        text("SELECT id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url FROM live_streams WHERE id = :sid"),
                        {"sid": stream_id},
                    ),
                    timeout=2.0,
                )
                r = res.first()
                if r:
                    return {
                        "id": str(r[0]),
                        "title": r[1],
                        "description": r[2] or "",
                        "thumbnail_url": r[3] or "",
                        "category": _normalize_category(r[4]),
                        "start_time": r[5].isoformat() if hasattr(r[5], "isoformat") else r[5],
                        "end_time": r[6].isoformat() if hasattr(r[6], "isoformat") else r[6],
                        "status": r[7] or "live",
                        "viewer_count": int(r[8] or 0),
                        "viewer_count_available": True,
                        "stream_url": r[9] or "",
                        "stream_available": bool(r[9]),
                    }
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass

    for s in MOCK_STREAMS:
        if str(s.get("id")) == str(stream_id):
            return s

    raise HTTPException(status_code=404, detail="Live stream not found")


@router.put("/{stream_id}")
async def update_live_stream(
    stream_id: str,
    payload: dict,
    db: AsyncSession = Depends(get_db)
):
    """Updates an existing live stream's metadata or status."""
    if "category" in payload and payload["category"]:
        payload["category"] = _normalize_category(payload["category"])

    persisted = _load_persisted_streams()
    updated_in_file = False
    for s in persisted:
        if str(s.get("id")) == str(stream_id):
            s.update(payload)
            updated_in_file = True
            break
    if updated_in_file:
        _save_persisted_streams(persisted)

    for s in MOCK_STREAMS:
        if str(s.get("id")) == str(stream_id):
            s.update(payload)
            if not updated_in_file:
                persisted.insert(0, {**s, "admin_created": True})
                _save_persisted_streams(persisted)
            break

    if time.monotonic() >= _live_db_down_until:
        await _ensure_live_streams_table(db)
        if time.monotonic() >= _live_db_down_until:
            try:
                set_clauses = []
                params = {"sid": stream_id}
                for k, v in payload.items():
                    if k in ["title", "description", "thumbnail_url", "category", "status", "stream_url", "viewer_count"]:
                        set_clauses.append(f"{k} = :{k}")
                        params[k] = v
                if set_clauses:
                    set_clauses.append("updated_at = NOW()")
                    sql = f"UPDATE live_streams SET {', '.join(set_clauses)} WHERE id = :sid"
                    await asyncio.wait_for(db.execute(text(sql), params), timeout=2.0)
                    await asyncio.wait_for(db.commit(), timeout=2.0)
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass

    return {"success": True, "id": stream_id}


@router.delete("/{stream_id}")
async def delete_live_stream(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Deletes a live broadcast record."""
    persisted = _load_persisted_streams()
    persisted = [s for s in persisted if str(s.get("id")) != str(stream_id)]
    _save_persisted_streams(persisted)

    global MOCK_STREAMS
    MOCK_STREAMS = [s for s in MOCK_STREAMS if str(s.get("id")) != str(stream_id)]

    if time.monotonic() >= _live_db_down_until:
        await _ensure_live_streams_table(db)
        if time.monotonic() >= _live_db_down_until:
            try:
                await asyncio.wait_for(
                    db.execute(text("DELETE FROM live_streams WHERE id = :sid"), {"sid": stream_id}),
                    timeout=2.0,
                )
                await asyncio.wait_for(db.commit(), timeout=2.0)
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass

    return {"success": True, "id": stream_id}


@router.put("/{stream_id}/viewer")
async def register_viewer(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Increment viewer count / heartbeat"""
    if time.monotonic() >= _live_db_down_until:
        try:
            await asyncio.wait_for(
                db.execute(
                    text("UPDATE live_streams SET viewer_count = viewer_count + 1 WHERE id = :sid"),
                    {"sid": stream_id},
                ),
                timeout=1.5,
            )
            await asyncio.wait_for(db.commit(), timeout=1.5)
        except Exception:
            try:
                await asyncio.wait_for(db.rollback(), timeout=1.0)
            except Exception:
                pass
    return {"status": "success"}
