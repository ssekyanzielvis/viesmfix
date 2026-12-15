"""Unit and integration tests for engagement events, moderation, and admin analytics."""
import asyncio
import os
import sys
from typing import Any, List, Optional

import pytest
from fastapi import HTTPException

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.routes.v1.engagement_events import (
    ALLOWED_EVENT_TYPES,
    EventBatch,
    EventIn,
    ingest_events,
)
from app.routes.v1.admin_analytics import (
    CommentStatusUpdate,
    analytics_dashboard,
    moderate_comment,
)
from app.routes.v1.engagement import get_engagement_state, post_comment
from app.models.schemas import CommentCreate


class FakeResult:
    def __init__(self, first_val: Any = None, scalar_val: Any = None, rows: Optional[List[Any]] = None):
        self._first = first_val
        self._scalar = scalar_val
        self._rows = rows or []

    def first(self):
        return self._first

    def scalar(self):
        return self._scalar

    def all(self):
        return self._rows


class FakeEventDB:
    """In-memory mock of AsyncSession tracking idempotency keys and comment moderation."""

    def __init__(self):
        self.seen_keys: set[tuple[str, str]] = set()
        self.events: list[dict] = []
        self.comments: dict[int, str] = {1: "pending", 2: "visible"}
        self.audit_log: list[dict] = []
        self.committed = False

    async def execute(self, stmt, params: Optional[dict] = None):
        sql = str(stmt)
        params = params or {}
        if "INSERT INTO engagement_events" in sql:
            key = (str(params["u"]), str(params["k"]))
            if key in self.seen_keys:
                return FakeResult(first_val=None)
            self.seen_keys.add(key)
            self.events.append(params)
            return FakeResult(first_val=(len(self.events),))
        if "SELECT status FROM comments WHERE id" in sql:
            cid = int(params["id"])
            if cid not in self.comments:
                return FakeResult(first_val=None)
            return FakeResult(first_val=(self.comments[cid],))
        if "UPDATE comments SET status" in sql:
            cid = int(params["id"])
            self.comments[cid] = params["s"]
            return FakeResult(first_val=(cid,))
        if "INSERT INTO comment_moderation_log" in sql:
            self.audit_log.append(params)
            return FakeResult(first_val=(len(self.audit_log),))
        if "SELECT COUNT(*)" in sql or "SELECT COALESCE" in sql or "SELECT ROUND" in sql:
            return FakeResult(scalar_val=7)
        if "SELECT 1 FROM favorites" in sql:
            return FakeResult(first_val=(1,))
        if "SELECT 1 FROM watch_later" in sql:
            return FakeResult(first_val=None)
        if "SELECT rating FROM movie_ratings" in sql:
            return FakeResult(first_val=(4,))
        if "INSERT INTO comments" in sql:
            return FakeResult(first_val=(99,))
        return FakeResult()

    async def commit(self):
        self.committed = True

    async def rollback(self):
        pass


def test_event_ingestion_idempotency_and_validation():
    db = FakeEventDB()
    user = {"sub": "00000000-0000-0000-0000-000000000001"}
    batch = EventBatch(
        events=[
            EventIn(
                idempotency_key="evt-unique-0001",
                event_type="playback_started",
                movie_id=42,
                session_id="sess-1",
                position_seconds=0,
            ),
            # Duplicate idempotency key in same batch must be deduplicated
            EventIn(
                idempotency_key="evt-unique-0001",
                event_type="playback_started",
                movie_id=42,
                session_id="sess-1",
                position_seconds=0,
            ),
            # Unknown event_type must be rejected without failing the batch
            EventIn(
                idempotency_key="evt-unique-0002",
                event_type="invalid_unregistered_event",
                movie_id=42,
            ),
        ]
    )
    res = asyncio.run(ingest_events(batch=batch, user=user, db=db))
    assert res == {"accepted": 1, "duplicates": 1, "rejected": 1}
    assert len(db.events) == 1
    assert db.committed is True


def test_comment_moderation_writes_audit_log():
    db = FakeEventDB()
    admin = {"sub": "admin-uuid-1"}
    res = asyncio.run(
        moderate_comment(
            comment_id=1,
            payload=CommentStatusUpdate(status="visible"),
            db=db,
            admin=admin,
        )
    )
    assert res["new_status"] == "visible"
    assert db.comments[1] == "visible"
    assert len(db.audit_log) == 1
    assert db.audit_log[0]["prev"] == "pending"
    assert db.audit_log[0]["new"] == "visible"
    assert db.audit_log[0]["admin"] == "admin-uuid-1"


def test_comment_moderation_rejects_invalid_status():
    db = FakeEventDB()
    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            moderate_comment(
                comment_id=1,
                payload=CommentStatusUpdate(status="fabricated"),
                db=db,
                admin={"sub": "admin-uuid-1"},
            )
        )
    assert exc.value.status_code == 422


def test_comment_validation_blocks_empty_text():
    db = FakeEventDB()
    with pytest.raises(HTTPException) as exc:
        asyncio.run(
            post_comment(
                movie_id=10,
                comment=CommentCreate(content="   "),
                user={"sub": "user-1"},
                db=db,
            )
        )
    assert exc.value.status_code == 422


def test_engagement_state_returns_saved_flags():
    db = FakeEventDB()
    state = asyncio.run(get_engagement_state(movie_id=10, user={"sub": "user-1"}, db=db))
    assert state == {"favorite": True, "watch_later": False, "rating": 4}


def test_analytics_dashboard_returns_live_structure():
    db = FakeEventDB()
    data = asyncio.run(analytics_dashboard(db=db))
    assert data["favorites"]["total"] == {"value": 7, "available": True}
    assert data["playback"]["validated_watch_seconds"] == {"value": 7, "available": True}
    assert data["events"]["total_events"] == {"value": 7, "available": True}
    assert "playback_started" in ALLOWED_EVENT_TYPES
    assert "playback_heartbeat" in ALLOWED_EVENT_TYPES


if __name__ == "__main__":
    test_event_ingestion_idempotency_and_validation()
    test_comment_moderation_writes_audit_log()
    test_comment_moderation_rejects_invalid_status()
    test_comment_validation_blocks_empty_text()
    test_engagement_state_returns_saved_flags()
    test_analytics_dashboard_returns_live_structure()
    print("ALL 6 ENGAGEMENT & ANALYTICS TESTS PASSED")
