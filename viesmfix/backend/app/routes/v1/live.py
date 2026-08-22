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

@router.get("/", response_model=List[LiveStreamResponse])
async def get_live_streams(
    category: Optional[str] = Query(None, description="Filter by category (e.g. Movies, TV Shows, Live Sports)"),
    status: Optional[str] = Query(None, description="Filter by status (e.g. live, scheduled)"),
    db: AsyncSession = Depends(get_db)
):
    """
    Fetch all active or scheduled live streams.
    In production, this queries the database. Here we use rich mock data.
    """
    try:
        # Check if table exists, if not use mock data
        res = await db.execute(text("SELECT id, title, description, thumbnail_url, category, start_time, end_time, status, viewer_count, stream_url FROM live_streams"))
        rows = res.all()
        streams = [
            {
                "id": r[0], "title": r[1], "description": r[2], "thumbnail_url": r[3],
                "category": r[4], "start_time": r[5], "end_time": r[6],
                "status": r[7], "viewer_count": r[8], "stream_url": r[9]
            }
            for r in rows
        ]
    except Exception:
        streams = MOCK_STREAMS

    filtered = streams
    if category:
        filtered = [s for s in filtered if s["category"].lower() == category.lower()]
    if status:
        filtered = [s for s in filtered if s["status"].lower() == status.lower()]

    return filtered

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
