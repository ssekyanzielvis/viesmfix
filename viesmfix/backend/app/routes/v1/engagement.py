from datetime import datetime, timezone
import json
import re
import uuid
from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect, status
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.core.security import get_current_user, get_optional_user
from app.services.ai_service import AIService
from typing import Any, List, Dict, Optional

router = APIRouter()

IN_MEMORY_COMMENTS: Dict[int, List[Dict[str, Any]]] = {}


class ReviewCreateIn(BaseModel):
    movie_id: int
    content: str = Field(..., min_length=3, max_length=4000)
    rating: Optional[float] = Field(default=None, ge=0.5, le=10.0)
    title: Optional[str] = Field(default=None, max_length=160)
    contains_spoilers: bool = False
    movie_title: Optional[str] = None


class CommentUpdateIn(BaseModel):
    content: str = Field(..., min_length=1, max_length=2000)


async def _resolve_user_identity(
    db: AsyncSession,
    user: dict[str, Any] | None,
) -> tuple[str | None, str]:
    """Resolve an authenticated auth.users UUID and display username. Never impersonates another user for guests."""
    raw_uid = str(user.get("sub")) if user and user.get("sub") else None
    meta = user.get("user_metadata") if isinstance(user, dict) else None
    raw_uname = (
        (meta.get("username") if isinstance(meta, dict) else None)
        or (str(user.get("email", "")).split("@")[0] if isinstance(user, dict) and user.get("email") else None)
    )
    if raw_uid and raw_uid != "00000000-0000-0000-0000-000000000000":
        try:
            uuid.UUID(raw_uid)
            row = (
                await db.execute(
                    text(
                        "SELECT u.id::text, COALESCE(p.username, split_part(u.email, '@', 1), 'Viewer') "
                        "FROM auth.users u LEFT JOIN public.profiles p ON p.id = u.id "
                        "WHERE u.id = CAST(:uid AS UUID) LIMIT 1"
                    ),
                    {"uid": raw_uid},
                )
            ).first()
            if row is not None:
                return str(row[0]), str(row[1] or raw_uname or "Viewer")
            # Valid JWT UUID even if DB lookup didn't find profile row
            return raw_uid, str(raw_uname or "Viewer")
        except Exception:
            try:
                await db.rollback()
            except Exception:
                pass
            return raw_uid, str(raw_uname or "Viewer")

    return None, "Viewer"


def _require_authenticated_uid(uid: str | None) -> str:
    if not uid:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Please sign in to perform this action.",
        )
    return uid

# WebSocket Connection Manager for Support & Watch Parties
class ConnectionManager:
    def __init__(self):
        # Maps room_id (or ticket_id) to list of active WebSocket connections
        self.rooms: Dict[str, List[WebSocket]] = {}

    async def connect(self, websocket: WebSocket, room_id: str):
        await websocket.accept()
        if room_id not in self.rooms:
            self.rooms[room_id] = []
        self.rooms[room_id].append(websocket)

    def disconnect(self, websocket: WebSocket, room_id: str):
        if room_id in self.rooms:
            if websocket in self.rooms[room_id]:
                self.rooms[room_id].remove(websocket)
            if not self.rooms[room_id]:
                del self.rooms[room_id]

    async def broadcast(self, message: dict, room_id: str):
        if room_id in self.rooms:
            # Send message as stringified JSON
            payload = json.dumps(message)
            for connection in self.rooms[room_id]:
                try:
                    await connection.send_text(payload)
                except Exception:
                    pass

manager = ConnectionManager()

# --- Reviews & Comments ---
@router.get("/reviews/{movie_id}")
async def get_movie_reviews(
    movie_id: int,
    limit: int = 30,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Fetch user reviews for a movie with author names and ratings."""
    limit = max(1, min(limit, 100))
    try:
        res = await db.execute(
            text(
                "SELECT r.id, r.user_id::text, r.movie_id, r.content, r.created_at, "
                "COALESCE(p.username, 'Viewer') AS username, "
                "COALESCE(mr.rating, 0) AS rating "
                "FROM public.reviews r "
                "LEFT JOIN public.profiles p ON p.id = r.user_id "
                "LEFT JOIN public.movie_ratings mr ON mr.user_id = r.user_id AND mr.movie_id = r.movie_id "
                "WHERE r.movie_id = :mid "
                "ORDER BY r.created_at DESC LIMIT :limit OFFSET :offset"
            ),
            {"mid": movie_id, "limit": limit, "offset": max(0, offset)},
        )
        rows = [
            {
                "id": str(r[0]),
                "user_id": r[1],
                "movie_id": r[2],
                "content": r[3],
                "created_at": r[4].isoformat() if hasattr(r[4], "isoformat") else str(r[4]),
                "username": r[5] or "Viewer",
                "rating": float(r[6]) if r[6] else None,
            }
            for r in res.all()
        ]
        return {"reviews": rows}
    except Exception:
        await db.rollback()
        return {"reviews": []}


@router.post("/reviews")
async def create_user_review(
    payload: ReviewCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Saves user reviews, automatically triggering AI content trust scans to block review spam."""
    user_id, display_name = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)

    clean_content = payload.content.strip()
    moderation = await AIService.detect_review_spam(clean_content)
    if moderation.get("is_spam"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Review blocked by AI Moderation: {moderation.get('reason')}",
        )

    try:
        await _ensure_movie_stub(db, payload.movie_id, title=payload.movie_title)
        formatted = clean_content
        if payload.title and payload.title.strip():
            formatted = f"{payload.title.strip()}\n\n{clean_content}"
        if payload.contains_spoilers:
            formatted = f"[SPOILER] {formatted}"

        ins = await db.execute(
            text(
                "INSERT INTO public.reviews (user_id, movie_id, content) "
                "VALUES (CAST(:uid AS UUID), :mid, :content) "
                "RETURNING id, created_at"
            ),
            {"uid": user_id, "mid": payload.movie_id, "content": formatted},
        )
        row = ins.first()
        if payload.rating is not None:
            rating_int = max(1, min(5, int(round(payload.rating / 2.0 if payload.rating > 5 else payload.rating))))
            await db.execute(
                text(
                    "INSERT INTO public.movie_ratings (user_id, movie_id, rating) "
                    "VALUES (CAST(:uid AS UUID), :mid, :rating) "
                    "ON CONFLICT (user_id, movie_id) DO UPDATE SET rating = :rating"
                ),
                {"uid": user_id, "mid": payload.movie_id, "rating": rating_int},
            )
        await db.commit()
        return {
            "success": True,
            "moderated": True,
            "review": {
                "id": str(row[0]) if row else None,
                "user_id": user_id,
                "username": display_name,
                "movie_id": payload.movie_id,
                "content": formatted,
                "rating": payload.rating,
                "created_at": row[1].isoformat() if row and hasattr(row[1], "isoformat") else datetime.now(timezone.utc).isoformat(),
            },
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=f"Could not save review: {e}")


@router.delete("/reviews/{review_id}")
async def delete_user_review(
    review_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        res = await db.execute(
            text("DELETE FROM public.reviews WHERE id::text = :rid AND user_id = CAST(:uid AS UUID)"),
            {"rid": review_id, "uid": user_id},
        )
        await db.commit()
        if (res.rowcount or 0) == 0:
            raise HTTPException(status_code=404, detail="Review not found or not owned by user")
        return {"status": "deleted"}
    except HTTPException:
        raise
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not delete review")

from app.models.schemas import CommentCreate, CommentResponse, CommentReactionCreate, MovieRatingCreate, ContentReportCreate

async def _ensure_movie_stub(db: AsyncSession, movie_id: int, title: str | None = None) -> None:
    """Guarantee movie_id exists in public.movies before referencing it via FK."""
    clean_title = (title or f"Title #{movie_id}").strip()
    slug_base = re.sub(r"[^a-z0-9]+", "-", clean_title.lower()).strip("-") or "title"
    slug = f"{slug_base}-{movie_id}"
    try:
        await db.execute(
            text(
                "INSERT INTO public.movies (id, title, slug) "
                "VALUES (:mid, :title, :slug) "
                "ON CONFLICT (id) DO UPDATE SET title = CASE "
                "WHEN public.movies.title LIKE 'Title #%' AND :title NOT LIKE 'Title #%' THEN :title "
                "ELSE public.movies.title END"
            ),
            {"mid": movie_id, "title": clean_title, "slug": slug},
        )
    except Exception:
        await db.rollback()
        await db.execute(
            text(
                "INSERT INTO public.movies (id, title) "
                "VALUES (:mid, :title) "
                "ON CONFLICT (id) DO NOTHING"
            ),
            {"mid": movie_id, "title": clean_title},
        )


@router.get("/comments/{movie_id}")
async def get_comments(
    movie_id: int,
    limit: int = 50,
    offset: int = 0,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """Fetch published comments for a movie with real persisted reaction counts and viewer state."""
    limit = max(1, min(limit, 100))
    viewer_uid, _ = await _resolve_user_identity(db, user)
    db_comments: list[dict[str, Any]] = []
    try:
        res = await db.execute(
            text("SELECT c.id, c.parent_id, c.content, c.created_at, p.username, c.user_id::text "
                 "FROM comments c LEFT JOIN public.profiles p ON p.id = c.user_id "
                 "WHERE c.movie_id = :mid AND c.status = 'visible' "
                 "ORDER BY c.is_pinned DESC, c.created_at DESC LIMIT :limit OFFSET :offset"),
            {"mid": movie_id, "limit": limit, "offset": max(0, offset)},
        )
        rows = res.all()
        comment_ids = [str(r[0]) for r in rows]
        reaction_counts: dict[str, dict[str, int]] = {}
        viewer_reactions: dict[str, str] = {}
        if comment_ids:
            try:
                rx_res = await db.execute(
                    text(
                        "SELECT comment_id::text, reaction_type, COUNT(*)::int "
                        "FROM comment_reactions "
                        "WHERE comment_id::text = ANY(:cids) "
                        "GROUP BY comment_id::text, reaction_type"
                    ),
                    {"cids": comment_ids},
                )
                for cid, rtype, cnt in rx_res.all():
                    reaction_counts.setdefault(str(cid), {})[str(rtype)] = int(cnt)
                if viewer_uid:
                    vr_res = await db.execute(
                        text(
                            "SELECT comment_id::text, reaction_type "
                            "FROM comment_reactions "
                            "WHERE comment_id::text = ANY(:cids) AND user_id = CAST(:uid AS UUID)"
                        ),
                        {"cids": comment_ids, "uid": viewer_uid},
                    )
                    for cid, rtype in vr_res.all():
                        viewer_reactions[str(cid)] = str(rtype)
            except Exception:
                await db.rollback()

        for r in rows:
            cid_str = str(r[0])
            counts = reaction_counts.get(cid_str, {})
            db_comments.append({
                "id": r[0],
                "parent_id": r[1],
                "content": r[2],
                "created_at": r[3].isoformat() if hasattr(r[3], "isoformat") else str(r[3]),
                "username": r[4] or "Viewer",
                "user_id": r[5],
                "likes": counts.get("like", 0),
                "loves": counts.get("love", 0),
                "laughs": counts.get("laugh", 0),
                "dislikes": counts.get("dislike", 0),
                "user_reaction": viewer_reactions.get(cid_str),
            })
    except Exception:
        await db.rollback()

    mem_list = IN_MEMORY_COMMENTS.get(movie_id, [])
    if mem_list:
        seen_contents = {str(c.get("content", "")).strip() for c in db_comments}
        merged = [m for m in mem_list if str(m.get("content", "")).strip() not in seen_contents] + db_comments
        return {"comments": merged[:limit]}
    return {"comments": db_comments}


@router.get("/state/{movie_id}")
async def get_engagement_state(
    movie_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """Saved state of the current user for a title, so the app shows what is actually stored."""
    state: dict[str, Any] = {"favorite": False, "watch_later": False, "rating": 0}
    try:
        uid, _ = await _resolve_user_identity(db, user)
        if not uid:
            return state
        state["favorite"] = (await db.execute(text("SELECT 1 FROM favorites WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})).first() is not None
        state["watch_later"] = (await db.execute(text("SELECT 1 FROM watch_later WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})).first() is not None
        r = (await db.execute(text("SELECT rating FROM movie_ratings WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})).first()
        state["rating"] = r[0] if r else 0
    except Exception:
        await db.rollback()
    return state


@router.delete("/favorites/{movie_id}")
async def remove_favorite(
    movie_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = await _resolve_user_identity(db, user)
    uid = _require_authenticated_uid(uid)
    try:
        await db.execute(text("DELETE FROM favorites WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})
        await db.commit()
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not remove favorite")
    return {"status": "success"}


@router.delete("/watch-later/{movie_id}")
async def remove_watch_later(
    movie_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = await _resolve_user_identity(db, user)
    uid = _require_authenticated_uid(uid)
    try:
        await db.execute(text("DELETE FROM watch_later WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})
        try:
            await db.execute(text("DELETE FROM watchlist_items WHERE user_id=CAST(:u AS UUID) AND movie_id=:m"), {"u": uid, "m": movie_id})
        except Exception:
            pass
        await db.commit()
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not remove from Watch Later")
    return {"status": "success"}


@router.post("/comments/{movie_id}")
async def post_comment(
    movie_id: int,
    comment: CommentCreate,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    content = (comment.content or "").strip()
    if not content or len(content) > 2000:
        raise HTTPException(status_code=422, detail="Comment must be 1-2000 characters")

    user_id, resolved_username = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)

    moderation = await AIService.detect_review_spam(content)
    if moderation.get("is_spam"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Comment blocked by moderation: {moderation.get('reason')}",
        )

    now_iso = datetime.now(timezone.utc).isoformat()
    display_name = (comment.username or "").strip() or resolved_username or "Viewer"
    fallback_entry: dict[str, Any] = {
        "id": int(datetime.now(timezone.utc).timestamp() * 1000),
        "user_id": user_id,
        "parent_id": comment.parent_id,
        "content": content,
        "created_at": now_iso,
        "username": display_name,
        "movie_id": movie_id,
        "movie_title": (comment.title or f"Title #{movie_id}").strip(),
        "likes": 0,
        "loves": 0,
        "laughs": 0,
        "dislikes": 0,
        "user_reaction": None,
    }

    try:
        await _ensure_movie_stub(db, movie_id, title=comment.title)
        ins = await db.execute(
            text(
                "INSERT INTO comments (user_id, movie_id, parent_id, content, status) "
                "VALUES (CAST(:uid AS UUID), :mid, :pid, :content, 'visible') "
                "RETURNING id, created_at"
            ),
            {"uid": user_id, "mid": movie_id, "pid": comment.parent_id, "content": content},
        )
        row = ins.first()
        await db.commit()
        if row is not None:
            fallback_entry["id"] = row[0]
            fallback_entry["created_at"] = row[1].isoformat() if hasattr(row[1], "isoformat") else str(row[1])
    except Exception:
        await db.rollback()

    bucket = IN_MEMORY_COMMENTS.setdefault(movie_id, [])
    bucket.insert(0, fallback_entry)
    return {"status": "success", "comment": fallback_entry}


@router.put("/comments/{comment_id}")
async def update_comment(
    comment_id: str,
    payload: CommentUpdateIn,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    new_content = payload.content.strip()
    if not new_content:
        raise HTTPException(status_code=422, detail="Comment cannot be empty")
    try:
        res = await db.execute(
            text(
                "UPDATE comments SET content = :content "
                "WHERE id::text = :cid AND user_id = CAST(:uid AS UUID)"
            ),
            {"content": new_content, "cid": str(comment_id), "uid": user_id},
        )
        await db.commit()
        if (res.rowcount or 0) == 0:
            raise HTTPException(status_code=404, detail="Comment not found or not owned by user")
    except HTTPException:
        raise
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not update comment")
    for items in IN_MEMORY_COMMENTS.values():
        for it in items:
            if str(it.get("id")) == str(comment_id) and it.get("user_id") == user_id:
                it["content"] = new_content
    return {"status": "success", "id": comment_id, "content": new_content}


@router.delete("/comments/{comment_id}")
async def delete_comment(
    comment_id: str,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        res = await db.execute(
            text(
                "UPDATE comments SET status = 'deleted' "
                "WHERE id::text = :cid AND user_id = CAST(:uid AS UUID)"
            ),
            {"cid": str(comment_id), "uid": user_id},
        )
        await db.commit()
        if (res.rowcount or 0) == 0:
            raise HTTPException(status_code=404, detail="Comment not found or not owned by user")
    except HTTPException:
        raise
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not delete comment")
    for mid in list(IN_MEMORY_COMMENTS.keys()):
        IN_MEMORY_COMMENTS[mid] = [
            it for it in IN_MEMORY_COMMENTS[mid]
            if not (str(it.get("id")) == str(comment_id) and it.get("user_id") == user_id)
        ]
    return {"status": "deleted", "id": comment_id}


@router.post("/comments/{comment_id}/react")
async def react_comment(
    comment_id: str,
    reaction: CommentReactionCreate,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    active_reaction: Optional[str] = reaction.reaction_type
    counts = {"like": 0, "love": 0, "laugh": 0, "dislike": 0}
    try:
        existing = (
            await db.execute(
                text(
                    "SELECT reaction_type FROM comment_reactions "
                    "WHERE user_id = CAST(:uid AS UUID) AND comment_id::text = :cid LIMIT 1"
                ),
                {"uid": user_id, "cid": str(comment_id)},
            )
        ).first()
        if existing and str(existing[0]) == reaction.reaction_type:
            await db.execute(
                text(
                    "DELETE FROM comment_reactions "
                    "WHERE user_id = CAST(:uid AS UUID) AND comment_id::text = :cid"
                ),
                {"uid": user_id, "cid": str(comment_id)},
            )
            active_reaction = None
        else:
            await db.execute(
                text(
                    "INSERT INTO comment_reactions (user_id, comment_id, reaction_type) "
                    "VALUES (CAST(:uid AS UUID), :cid, :type) "
                    "ON CONFLICT (comment_id, user_id) DO UPDATE SET reaction_type = :type"
                ),
                {"uid": user_id, "cid": str(comment_id), "type": reaction.reaction_type},
            )
        await db.commit()
        agg = await db.execute(
            text(
                "SELECT reaction_type, COUNT(*)::int FROM comment_reactions "
                "WHERE comment_id::text = :cid GROUP BY reaction_type"
            ),
            {"cid": str(comment_id)},
        )
        for rtype, cnt in agg.all():
            counts[str(rtype)] = int(cnt)
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not update reaction")
    return {
        "status": "success",
        "user_reaction": active_reaction,
        "likes": counts.get("like", 0),
        "loves": counts.get("love", 0),
        "laughs": counts.get("laugh", 0),
        "dislikes": counts.get("dislike", 0),
    }


@router.post("/ratings/{movie_id}")
async def rate_movie(
    movie_id: int,
    rating: MovieRatingCreate,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        await _ensure_movie_stub(db, movie_id)
        await db.execute(
            text("INSERT INTO movie_ratings (user_id, movie_id, rating) VALUES (CAST(:uid AS UUID), :mid, :rating) ON CONFLICT (user_id, movie_id) DO UPDATE SET rating = :rating"),
            {"uid": user_id, "mid": movie_id, "rating": rating.rating},
        )
        await db.commit()
        try:
            from app.services.recommendation_engine import record_behavioral_signal
            record_behavioral_signal(user_id, "rate", movie_id=movie_id, rating=float(rating.rating))
        except Exception:
            pass
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not save rating")
    return {"status": "success"}


@router.post("/favorites/{movie_id}")
async def toggle_favorite(
    movie_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        await _ensure_movie_stub(db, movie_id)
        await db.execute(
            text("INSERT INTO favorites (user_id, movie_id) VALUES (CAST(:uid AS UUID), :mid) ON CONFLICT DO NOTHING"),
            {"uid": user_id, "mid": movie_id},
        )
        await db.commit()
        try:
            from app.services.recommendation_engine import record_behavioral_signal
            record_behavioral_signal(user_id, "like", movie_id=movie_id)
        except Exception:
            pass
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not add favorite")
    return {"status": "success"}


@router.post("/watch-later/{movie_id}")
async def toggle_watch_later(
    movie_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        await _ensure_movie_stub(db, movie_id)
        await db.execute(
            text("INSERT INTO watch_later (user_id, movie_id) VALUES (CAST(:uid AS UUID), :mid) ON CONFLICT DO NOTHING"),
            {"uid": user_id, "mid": movie_id},
        )
        try:
            await db.execute(
                text("INSERT INTO watchlist_items (user_id, movie_id) VALUES (CAST(:uid AS UUID), :mid) ON CONFLICT DO NOTHING"),
                {"uid": user_id, "mid": movie_id},
            )
        except Exception:
            pass
        await db.commit()
        try:
            from app.services.recommendation_engine import record_behavioral_signal
            record_behavioral_signal(user_id, "watchlist", movie_id=movie_id)
        except Exception:
            pass
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not save to Watch Later")
    return {"status": "success"}


# --- Profile Endpoints ---

@router.get("/favorites")
async def get_user_favorites(
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    query = text('''
        SELECT m.id, m.title, m.poster_path, m.backdrop_path 
        FROM favorites f
        JOIN movies m ON f.movie_id = m.id
        WHERE f.user_id = CAST(:uid AS UUID)
        ORDER BY f.created_at DESC
    ''')
    try:
        user_id, _ = await _resolve_user_identity(db, user)
        if not user_id:
            return []
        res = await db.execute(query, {"uid": user_id})
        return [{"id": r[0], "title": r[1], "poster_path": r[2], "backdrop_path": r[3]} for r in res.all()]
    except Exception:
        return []


@router.get("/ratings")
async def get_user_ratings(
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    query = text('''
        SELECT m.id, m.title, m.poster_path, r.rating
        FROM movie_ratings r
        JOIN movies m ON r.movie_id = m.id
        WHERE r.user_id = CAST(:uid AS UUID)
        ORDER BY r.rating DESC
    ''')
    try:
        user_id, _ = await _resolve_user_identity(db, user)
        if not user_id:
            return []
        res = await db.execute(query, {"uid": user_id})
        return [{"id": r[0], "title": r[1], "poster_path": r[2], "rating": r[3]} for r in res.all()]
    except Exception:
        return []


@router.get("/comments")
async def get_user_comments(
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    query = text('''
        SELECT c.id, c.content, c.created_at, m.id as movie_id, m.title
        FROM comments c
        JOIN movies m ON c.movie_id = m.id
        WHERE c.user_id = CAST(:uid AS UUID)
        ORDER BY c.created_at DESC
    ''')
    db_list: list[dict[str, Any]] = []
    user_id, _ = await _resolve_user_identity(db, user)
    if not user_id:
        return []
    try:
        res = await db.execute(query, {"uid": user_id})
        db_list = [{
            "id": r[0], "content": r[1], "created_at": r[2],
            "movie_id": r[3], "movie_title": r[4]
        } for r in res.all()]
    except Exception:
        await db.rollback()

    mem_all: list[dict[str, Any]] = []
    for mid, items in IN_MEMORY_COMMENTS.items():
        for item in items:
            if item.get("user_id") != user_id:
                continue
            mem_all.append({
                "id": item.get("id"),
                "content": item.get("content"),
                "created_at": item.get("created_at"),
                "movie_id": mid,
                "movie_title": item.get("movie_title") or f"Title #{mid}",
            })
    if mem_all:
        seen = {(int(c.get("movie_id") or 0), str(c.get("content") or "").strip()) for c in db_list}
        extra = [m for m in mem_all if (int(m.get("movie_id") or 0), str(m.get("content") or "").strip()) not in seen]
        return extra + db_list
    return db_list


@router.post("/report/{movie_id}")
async def report_content(
    movie_id: int,
    report: ContentReportCreate,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id, _ = await _resolve_user_identity(db, user)
    user_id = _require_authenticated_uid(user_id)
    try:
        await _ensure_movie_stub(db, movie_id)
        await db.execute(
            text("INSERT INTO reports (user_id, movie_id, reason, details) VALUES (CAST(:uid AS UUID), :mid, :reason, :details)"),
            {"uid": user_id, "mid": movie_id, "reason": report.reason, "details": report.details},
        )
        await db.commit()
    except Exception:
        await db.rollback()
        raise HTTPException(status_code=500, detail="Could not submit report")
    return {"status": "success"}
# --- Support Tickets Real-time WebSocket ---

@router.websocket("/ws/support/{ticket_id}")
async def support_chat_websocket(websocket: WebSocket, ticket_id: str):
    """Enables real-time client-to-agent support chat with automated AI chatbot assistance"""
    await manager.connect(websocket, ticket_id)
    
    try:
        # Welcome message
        await websocket.send_text(json.dumps({
            "sender": "System",
            "message": "Welcome to ViesMFix Support! Connecting you to a support agent...",
            "is_ai": True
        }))
        
        while True:
            data = await websocket.receive_text()
            message_data = json.loads(data)
            user_msg = message_data.get("message", "")
            
            # Broadcast user message to other listeners (e.g. agent screen)
            await manager.broadcast({
                "sender": "User",
                "message": user_msg,
                "is_ai": False
            }, ticket_id)
            
            # Check if user message requires AI bot triage response
            if "@ai" in user_msg.lower() or "help" in user_msg.lower():
                ai_response = await AIService.get_admin_assistant_response(user_msg)
                await manager.broadcast({
                    "sender": "AI Assistant",
                    "message": ai_response,
                    "is_ai": True
                }, ticket_id)
                
    except WebSocketDisconnect:
        manager.disconnect(websocket, ticket_id)
        await manager.broadcast({
            "sender": "System",
            "message": "User disconnected from room.",
            "is_ai": True
        }, ticket_id)

# --- Real-Time Synchronized Watch Parties ---
@router.websocket("/ws/watch-party/{room_id}")
async def watch_party_websocket(websocket: WebSocket, room_id: str):
    """WebSocket endpoint to synchronize player controls (play, pause, seek) and chats for group viewing"""
    await manager.connect(websocket, room_id)
    
    try:
        await manager.broadcast({
            "type": "presence",
            "message": "A member joined the watch party!"
        }, room_id)
        
        while True:
            data = await websocket.receive_text()
            event = json.loads(data)
            
            # Broadcast the watch party event (play, pause, seek, message) to all members
            await manager.broadcast(event, room_id)
            
    except WebSocketDisconnect:
        manager.disconnect(websocket, room_id)
        await manager.broadcast({
            "type": "presence",
            "message": "A member left the watch party."
        }, room_id)
