from fastapi import APIRouter, Depends, HTTPException, Query
from typing import List, Optional
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.models.schemas import LiveStreamResponse
import datetime
import uuid

router = APIRouter()

# In a real app, this would query a 'live_streams' table.
# For this prototype, we'll mock the data based on the requested categories.
MOCK_STREAMS = [
    {
        "id": str(uuid.uuid4()),
        "title": "Global News Network - Live 24/7",
        "description": "Continuous coverage of breaking news around the world.",
        "thumbnail_url": "https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80",
        "category": "Live News",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=24)).isoformat(),
        "status": "live",
        "viewer_count": 14532,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": str(uuid.uuid4()),
        "title": "EPL: Arsenal vs Manchester City",
        "description": "Crucial title decider match live from the Emirates.",
        "thumbnail_url": "https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80",
        "category": "Live Sports",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=2)).isoformat(),
        "status": "live",
        "viewer_count": 250410,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": str(uuid.uuid4()),
        "title": "Action Movie Marathon",
        "description": "Back to back classic 90s action movies.",
        "thumbnail_url": "https://images.unsplash.com/photo-1626814026160-2237a95fc5a0?w=800&q=80",
        "category": "Movies",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=6)).isoformat(),
        "status": "live",
        "viewer_count": 5230,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": str(uuid.uuid4()),
        "title": "Tech Keynote 2026",
        "description": "Live unveiling of the new Antigravity devices.",
        "thumbnail_url": "https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800&q=80",
        "category": "Events",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=1)).isoformat(),
        "status": "live",
        "viewer_count": 89000,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": str(uuid.uuid4()),
        "title": "Comedy Central Live Stream",
        "description": "Standup specials playing 24/7.",
        "thumbnail_url": "https://images.unsplash.com/photo-1585699324551-f6c309eedeca?w=800&q=80",
        "category": "Live TV",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=24)).isoformat(),
        "status": "live",
        "viewer_count": 1205,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": str(uuid.uuid4()),
        "title": "Game of Thrones Binge",
        "description": "Season 1 episode marathon.",
        "thumbnail_url": "https://images.unsplash.com/photo-1579007421255-08e1c667a4e6?w=800&q=80",
        "category": "TV Shows",
        "start_time": datetime.datetime.now().isoformat(),
        "end_time": (datetime.datetime.now() + datetime.timedelta(hours=10)).isoformat(),
        "status": "scheduled",
        "viewer_count": 0,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    }
]

async def _ensure_live_streams_table(db: AsyncSession):
    try:
        await db.execute(text("""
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
        """))
        await db.commit()
    except Exception:
        await db.rollback()

@router.get("/", response_model=List[LiveStreamResponse])
async def get_live_streams(
    category: Optional[str] = Query(None, description="Filter by category (e.g. Movies, TV Shows, Live Sports)"),
    status: Optional[str] = Query(None, description="Filter by status (e.g. live, scheduled)"),
    db: AsyncSession = Depends(get_db)
):
    """
    Fetch all active or scheduled live streams from database or cache.
    """
    await _ensure_live_streams_table(db)
    try:
        res = await db.execute(text("SELECT id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url FROM live_streams ORDER BY created_at DESC"))
        rows = res.all()
        if rows:
            streams = [
                {
                    "id": str(r[0]), "title": r[1], "description": r[2] or "", "thumbnail_url": r[3] or "",
                    "category": r[4] or "Live Sports", 
                    "start_time": r[5].isoformat() if hasattr(r[5], 'isoformat') else r[5],
                    "end_time": r[6].isoformat() if hasattr(r[6], 'isoformat') else r[6],
                    "status": r[7] or "scheduled", "viewer_count": int(r[8] or 0), "stream_url": r[9] or ""
                }
                for r in rows
            ]
        else:
            streams = MOCK_STREAMS
    except Exception:
        streams = MOCK_STREAMS

    filtered = streams
    if category and category.lower() != 'all':
        filtered = [s for s in filtered if s["category"].lower() == category.lower()]
    if status and status.lower() != 'all':
        filtered = [s for s in filtered if s["status"].lower() == status.lower()]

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

@router.post("/", response_model=LiveStreamResponse)
async def create_live_stream(
    payload: LiveStreamCreate,
    db: AsyncSession = Depends(get_db)
):
    """
    CMS: Creates a new live stream broadcast record with HLS/RTMP ingestion specs.
    """
    await _ensure_live_streams_table(db)
    stream_id = payload.id or str(uuid.uuid4())
    start_t = payload.start_time or datetime.datetime.now()
    end_t = payload.end_time or (start_t + datetime.timedelta(hours=4))

    record = {
        "id": stream_id,
        "title": payload.title,
        "description": payload.description or "",
        "thumbnail_url": payload.thumbnail_url or "https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800&q=80",
        "category": payload.category or "Live Sports",
        "start_time": start_t,
        "end_time": end_t,
        "status": payload.status or "scheduled",
        "viewer_count": payload.viewer_count or 0,
        "stream_url": payload.stream_url
    }

    try:
        await db.execute(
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
                    stream_url = EXCLUDED.stream_url,
                    updated_at = NOW();
            """),
            record
        )
        await db.commit()
    except Exception as e:
        await db.rollback()
        # Ensure memory fallback keeps the item
        pass

    # Keep in-memory mock in sync
    record_json = {**record, "start_time": start_t.isoformat(), "end_time": end_t.isoformat()}
    MOCK_STREAMS.insert(0, record_json)
    return record_json

@router.get("/{stream_id}", response_model=LiveStreamResponse)
async def get_single_live_stream(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Fetch single broadcast stream by ID."""
    await _ensure_live_streams_table(db)
    try:
        res = await db.execute(
            text("SELECT id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url FROM live_streams WHERE id = :sid"),
            {"sid": stream_id}
        )
        r = res.first()
        if r:
            return {
                "id": str(r[0]), "title": r[1], "description": r[2] or "", "thumbnail_url": r[3] or "",
                "category": r[4] or "Live Sports",
                "start_time": r[5].isoformat() if hasattr(r[5], 'isoformat') else r[5],
                "end_time": r[6].isoformat() if hasattr(r[6], 'isoformat') else r[6],
                "status": r[7] or "scheduled", "viewer_count": int(r[8] or 0), "stream_url": r[9] or ""
            }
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
    await _ensure_live_streams_table(db)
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
            await db.execute(text(sql), params)
            await db.commit()

        # Update in-memory
        for s in MOCK_STREAMS:
            if s.get("id") == stream_id:
                s.update(payload)
                break
        return {"success": True, "id": stream_id}
    except Exception as e:
        await db.rollback()
        return {"success": False, "message": str(e)}

@router.delete("/{stream_id}")
async def delete_live_stream(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Deletes a live broadcast record."""
    await _ensure_live_streams_table(db)
    try:
        await db.execute(text("DELETE FROM live_streams WHERE id = :sid"), {"sid": stream_id})
        await db.commit()
    except Exception:
        await db.rollback()

    global MOCK_STREAMS
    MOCK_STREAMS = [s for s in MOCK_STREAMS if s.get("id") != stream_id]
    return {"success": True, "id": stream_id}

@router.put("/{stream_id}/viewer")
async def register_viewer(stream_id: str, db: AsyncSession = Depends(get_db)):
    """Increment viewer count / heartbeat"""
    try:
        await db.execute(
            text("UPDATE live_streams SET viewer_count = viewer_count + 1 WHERE id = :sid"),
            {"sid": stream_id}
        )
        await db.commit()
    except Exception:
        await db.rollback()
    return {"status": "success"}
