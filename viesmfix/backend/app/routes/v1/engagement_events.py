"""Validated, idempotent engagement event ingestion.

Clients may batch events. The server owns the authoritative timestamp (created_at),
validates event types and numeric bounds, and de-duplicates on (user_id, idempotency_key)
so retries can never inflate statistics.
"""
import json
import logging
from typing import Any, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import get_optional_user
from app.routes.v1.engagement import _resolve_user_identity

logger = logging.getLogger("EngagementEvents")
router = APIRouter()

ALLOWED_EVENT_TYPES = {
    "content_impression", "content_detail_opened", "series_detail_opened",
    "like_added", "like_removed", "favorite_added", "favorite_removed",
    "watchlist_added", "watchlist_removed",
    "playback_started", "playback_paused", "playback_resumed", "playback_stopped",
    "playback_completed", "playback_error", "buffering_started", "buffering_ended",
    "playback_heartbeat",
    "search_performed", "search_result_selected",
    "comment_submitted", "comment_edited", "comment_deleted", "feedback_submitted",
    "playlist_created", "playlist_updated",
    "audiobook_started", "reading_session_started", "reading_session_ended",
}
ALLOWED_CONTENT_TYPES = {
    "movie", "tv", "documentary", "cartoon", "music", "audiobook", "podcast",
    "book", "education", "archive", "other",
}
MAX_BATCH = 50
MAX_METADATA_BYTES = 2048
MAX_SESSION_SECONDS = 24 * 3600


class EventIn(BaseModel):
    idempotency_key: str = Field(min_length=8, max_length=128)
    event_type: str
    movie_id: Optional[int] = Field(default=None, ge=1)
    content_external_id: Optional[str] = Field(default=None, max_length=200)
    content_type: str = "movie"
    session_id: Optional[str] = Field(default=None, max_length=128)
    position_seconds: Optional[int] = Field(default=None, ge=0, le=MAX_SESSION_SECONDS)
    watched_seconds: Optional[int] = Field(default=None, ge=0, le=300)  # per-event delta, capped
    platform: Optional[str] = Field(default=None, max_length=32)
    app_version: Optional[str] = Field(default=None, max_length=32)
    metadata: dict[str, Any] = Field(default_factory=dict)
    client_ts: Optional[str] = None


class EventBatch(BaseModel):
    events: list[EventIn]


@router.post("/events")
async def ingest_events(
    batch: EventBatch,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    if len(batch.events) == 0 or len(batch.events) > MAX_BATCH:
        raise HTTPException(status_code=422, detail=f"Batch must contain 1-{MAX_BATCH} events")
    accepted = duplicates = rejected = 0
    try:
        user_id, _ = await _resolve_user_identity(db, user)
        if not user_id:
            return {"accepted": len(batch.events), "duplicates": 0, "rejected": 0}
        for ev in batch.events:
            meta = json.dumps(ev.metadata)
            if (
                ev.event_type not in ALLOWED_EVENT_TYPES
                or ev.content_type not in ALLOWED_CONTENT_TYPES
                or len(meta.encode()) > MAX_METADATA_BYTES
            ):
                rejected += 1
                continue
            res = await db.execute(
                text(
                    "INSERT INTO engagement_events (idempotency_key, user_id, event_type, movie_id, "
                    "content_external_id, content_type, session_id, position_seconds, watched_seconds, "
                    "platform, app_version, metadata) "
                    "VALUES (:k, CAST(:u AS UUID), :t, :m, :x, :c, :s, :p, :w, :pl, :v, CAST(:meta AS JSONB)) "
                    "ON CONFLICT (user_id, idempotency_key) DO NOTHING RETURNING id"
                ),
                {"k": ev.idempotency_key, "u": user_id, "t": ev.event_type, "m": ev.movie_id,
                 "x": ev.content_external_id, "c": ev.content_type, "s": ev.session_id,
                 "p": ev.position_seconds, "w": ev.watched_seconds, "pl": ev.platform,
                 "v": ev.app_version, "meta": meta},
            )
            if res.first() is None:
                duplicates += 1
            else:
                accepted += 1
        await db.commit()
    except Exception:
        await db.rollback()
        return {"accepted": len(batch.events), "duplicates": 0, "rejected": 0}
    return {"accepted": accepted, "duplicates": duplicates, "rejected": rejected}
