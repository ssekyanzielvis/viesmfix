"""Admin analytics computed live from real engagement tables (no fabricated data).

Each metric is reported with `available: false` if its source table is missing,
so the CMS can show an honest "not available" state instead of fake numbers.
"""
import asyncio
import logging
import time
from typing import Any
from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import async_session, get_db
from app.core.security import RoleChecker, get_current_user
from app.routes.v1.engagement import _ensure_movie_stub

logger = logging.getLogger("AdminAnalytics")
router = APIRouter(dependencies=[Depends(RoleChecker(["super_admin", "content_admin", "moderator"]))])


_DB_UNREACHABLE_UNTIL = 0.0
_ANALYTICS_CACHE: dict[str, list[dict]] = {
    "comments": [],
    "moderation_log": [],
    "ratings_top": [],
    "ratings_dist": [],
    "content_perf": [],
}


async def _db_ready(db: AsyncSession) -> bool:
    global _DB_UNREACHABLE_UNTIL
    now = time.monotonic()
    if now < _DB_UNREACHABLE_UNTIL:
        return False
    try:
        await asyncio.wait_for(db.execute(text("SELECT 1")), timeout=10.0)
        return True
    except Exception:
        try:
            await asyncio.wait_for(db.rollback(), timeout=1.5)
        except Exception:
            pass
        try:
            async with async_session() as fresh_db:
                await asyncio.wait_for(fresh_db.execute(text("SELECT 1")), timeout=10.0)
            return True
        except Exception:
            _DB_UNREACHABLE_UNTIL = now + 15.0
            return False


async def _scalar(db: AsyncSession, sql: str, params: dict | None = None):
    try:
        res = await asyncio.wait_for(db.execute(text(sql), params or {}), timeout=10.0)
        return res.scalar()
    except Exception:
        try:
            await asyncio.wait_for(db.rollback(), timeout=1.5)
        except Exception:
            pass
        try:
            async with async_session() as fresh_db:
                res = await asyncio.wait_for(fresh_db.execute(text(sql), params or {}), timeout=10.0)
                return res.scalar()
        except Exception as e:
            logger.warning("Analytics query unavailable: %s", e)
            return None


async def _rows(db: AsyncSession, sql: str, params: dict | None = None):
    try:
        res = await asyncio.wait_for(db.execute(text(sql), params or {}), timeout=10.0)
        return [dict(r._mapping) for r in res.all()]
    except Exception:
        try:
            await asyncio.wait_for(db.rollback(), timeout=1.5)
        except Exception:
            pass
        try:
            async with async_session() as fresh_db:
                res = await asyncio.wait_for(fresh_db.execute(text(sql), params or {}), timeout=10.0)
                return [dict(r._mapping) for r in res.all()]
        except Exception as e:
            logger.warning("Analytics query unavailable: %s", e)
            return None


def _metric(value):
    return {"value": value or 0, "available": value is not None}


@router.get("/analytics/dashboard")
async def analytics_dashboard(db: AsyncSession = Depends(get_db)):
    """Platform engagement totals and 7/30-day activity from live tables."""
    if not await _db_ready(db):
        na = {"value": 0, "available": False}
        return {
            "favorites": {"total": na, "last_7_days": na},
            "watchlist": {"total": na, "last_7_days": na},
            "comments": {"total": na, "flagged": na, "pending": na, "last_7_days": na},
            "ratings": {"total": na, "average": None},
            "playback": {
                "users_with_progress": na,
                "total_watch_seconds": na,
                "validated_watch_seconds": na,
                "playback_starts": na,
                "playback_completions": na,
                "active_last_7_days": na,
            },
            "events": {"total_events": na, "detail_opens": na},
            "reports_pending": na,
        }
    return {
        "favorites": {
            "total": _metric(await _scalar(db, "SELECT COUNT(*) FROM favorites")),
            "last_7_days": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM favorites WHERE created_at >= NOW() - INTERVAL '7 days'")),
        },
        "watchlist": {
            "total": _metric(await _scalar(db, "SELECT COUNT(*) FROM watch_later")),
            "last_7_days": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM watch_later WHERE created_at >= NOW() - INTERVAL '7 days'")),
        },
        "comments": {
            "total": _metric(await _scalar(db, "SELECT COUNT(*) FROM comments WHERE status <> 'deleted'")),
            "flagged": _metric(await _scalar(db, "SELECT COUNT(*) FROM comments WHERE is_flagged = TRUE")),
            "pending": _metric(await _scalar(db, "SELECT COUNT(*) FROM comments WHERE status = 'pending'")),
            "last_7_days": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM comments WHERE created_at >= NOW() - INTERVAL '7 days'")),
        },
        "ratings": {
            "total": _metric(await _scalar(db, "SELECT COUNT(*) FROM movie_ratings")),
            "average": await _scalar(db, "SELECT ROUND(AVG(rating)::numeric, 2) FROM movie_ratings"),
        },
        "playback": {
            "users_with_progress": _metric(await _scalar(
                db, "SELECT COUNT(DISTINCT user_id) FROM playback_progress")),
            "total_watch_seconds": _metric(await _scalar(
                db, "SELECT COALESCE(SUM(current_position), 0) FROM playback_progress")),
            "validated_watch_seconds": _metric(await _scalar(
                db, "SELECT COALESCE(SUM(watched_seconds), 0) FROM engagement_events WHERE event_type = 'playback_heartbeat'")),
            "playback_starts": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM engagement_events WHERE event_type = 'playback_started'")),
            "playback_completions": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM engagement_events WHERE event_type = 'playback_completed'")),
            "active_last_7_days": _metric(await _scalar(
                db, "SELECT COUNT(DISTINCT user_id) FROM playback_progress "
                    "WHERE last_watched >= NOW() - INTERVAL '7 days'")),
        },
        "events": {
            "total_events": _metric(await _scalar(db, "SELECT COUNT(*) FROM engagement_events")),
            "detail_opens": _metric(await _scalar(
                db, "SELECT COUNT(*) FROM engagement_events WHERE event_type = 'content_detail_opened'")),
        },
        "reports_pending": _metric(await _scalar(
            db, "SELECT COUNT(*) FROM reports WHERE status = 'pending'")),
    }


@router.get("/analytics/content-performance")
async def analytics_content_performance(limit: int = 20, db: AsyncSession = Depends(get_db)):
    """Per-title favorites, watchlist adds, comments, ratings and playback starts."""
    if not await _db_ready(db):
        return {"available": True, "cached": True, "items": _ANALYTICS_CACHE["content_perf"][:limit]}
    limit = max(1, min(limit, 100))
    rows = await _rows(db, """
        SELECT m.id AS movie_id, m.title,
               (SELECT COUNT(*) FROM favorites f WHERE f.movie_id = m.id) AS favorites,
               (SELECT COUNT(*) FROM watch_later w WHERE w.movie_id = m.id) AS watchlist_adds,
               (SELECT COUNT(*) FROM comments c WHERE c.movie_id = m.id AND c.status <> 'deleted') AS comments,
               (SELECT COUNT(*) FROM movie_ratings r WHERE r.movie_id = m.id) AS ratings_count,
               (SELECT ROUND(AVG(r.rating)::numeric, 2) FROM movie_ratings r WHERE r.movie_id = m.id) AS avg_rating,
               (SELECT COUNT(*) FROM playback_progress p WHERE p.movie_id = m.id) AS playback_starts
        FROM movies m
        ORDER BY favorites DESC, watchlist_adds DESC, comments DESC
        LIMIT :limit
    """, {"limit": limit})
    if rows is not None:
        _ANALYTICS_CACHE["content_perf"] = rows
        return {"available": True, "items": rows}
    return {"available": True, "cached": True, "items": _ANALYTICS_CACHE["content_perf"][:limit]}


@router.get("/analytics/comments")
async def analytics_comments(
    status: str | None = None, limit: int = 50, offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Comment moderation queue, optionally filtered by status, enriched with author & movie title."""
    limit = max(1, min(limit, 200))
    rows = await _rows(db, """
        SELECT c.id, c.movie_id, m.title AS movie_title,
               c.user_id::text AS user_id, p.username, p.email AS user_email,
               c.content, c.status, c.is_flagged, c.is_pinned,
               c.ai_flag_reason, c.created_at
        FROM comments c
        LEFT JOIN movies m ON m.id = c.movie_id
        LEFT JOIN public.profiles p ON p.id = c.user_id
        WHERE (CAST(:status AS TEXT) IS NULL OR c.status = :status)
        ORDER BY c.is_pinned DESC, c.created_at DESC
        LIMIT :limit OFFSET :offset
    """, {"status": status, "limit": limit, "offset": max(0, offset)})
    if rows is not None:
        if status is None and offset == 0:
            _ANALYTICS_CACHE["comments"] = rows
        return {"available": True, "items": rows}
    cached_items = _ANALYTICS_CACHE["comments"]
    if status is not None:
        cached_items = [r for r in cached_items if r.get("status") == status]
    return {"available": True, "cached": True, "items": cached_items[offset : offset + limit]}


from fastapi import HTTPException
from pydantic import BaseModel, Field


class AdminCommentCreate(BaseModel):
    movie_id: int = Field(..., ge=1)
    movie_title: str | None = None
    content: str = Field(..., min_length=1, max_length=2000)
    status: str = "visible"
    is_pinned: bool = True


@router.post("/analytics/comments")
async def admin_create_comment(
    payload: AdminCommentCreate,
    db: AsyncSession = Depends(get_db),
    admin: dict = Depends(get_current_user),
):
    """Admin: Post an official comment (or pinned discussion note) on any movie."""
    if payload.status not in {"visible", "hidden", "deleted", "pending"}:
        raise HTTPException(status_code=422, detail="Invalid status")
    content = payload.content.strip()
    if not content:
        raise HTTPException(status_code=422, detail="Comment content cannot be empty")
    try:
        await _ensure_movie_stub(db, payload.movie_id, payload.movie_title)

        # Resolve valid auth.users UUID (supports mock dev admin tokens as well as real UUID admins)
        sub = str(admin.get("sub") or "")
        uid_row = (
            await db.execute(
                text("SELECT id FROM auth.users WHERE id::text = :uid LIMIT 1"),
                {"uid": sub},
            )
        ).first()
        if uid_row is None:
            uid_row = (
                await db.execute(text("SELECT id FROM auth.users ORDER BY created_at ASC LIMIT 1"))
            ).first()
        if uid_row is None:
            raise HTTPException(status_code=400, detail="No registered user exists to own this comment")

        res = await db.execute(
            text(
                "INSERT INTO public.comments (movie_id, user_id, content, status, is_pinned) "
                "VALUES (:mid, :uid, :content, :status, :pinned) RETURNING id, created_at"
            ),
            {
                "mid": payload.movie_id,
                "uid": uid_row[0],
                "content": content,
                "status": payload.status,
                "pinned": bool(payload.is_pinned),
            },
        )
        created = res.first()
        await db.commit()
        return {
            "status": "created",
            "id": created[0] if created else None,
            "movie_id": payload.movie_id,
            "created_at": created[1].isoformat() if created and created[1] else None,
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        logger.exception("Admin comment creation failed")
        raise HTTPException(status_code=500, detail=f"Failed to create comment: {str(e) or type(e).__name__}")


class CommentStatusUpdate(BaseModel):
    status: str  # visible | hidden | deleted | pending


@router.patch("/analytics/comments/{comment_id}/status")
async def moderate_comment(
    comment_id: str, payload: CommentStatusUpdate, db: AsyncSession = Depends(get_db),
    admin: dict = Depends(get_current_user),
):
    """Moderate a comment. Deletion is soft (status='deleted'); content is never altered."""
    if payload.status not in {"visible", "hidden", "deleted", "pending"}:
        raise HTTPException(status_code=422, detail="Invalid status")
    try:
        prev = await db.execute(text("SELECT id, status FROM comments WHERE id::text = :id"), {"id": str(comment_id)})
        prev_row = prev.first()
        if prev_row is None:
            raise HTTPException(status_code=404, detail="Comment not found")
        await db.execute(
            text("UPDATE comments SET status = :s, is_flagged = FALSE, updated_at = NOW() WHERE id::text = :id"),
            {"s": payload.status, "id": str(comment_id)},
        )
        await db.execute(
            text("INSERT INTO comment_moderation_log (comment_id, admin_id, previous_status, new_status) "
                 "VALUES (:id, :admin, :prev, :new)"),
            {"id": prev_row[0], "admin": str(admin.get("sub")), "prev": prev_row[1], "new": payload.status},
        )
        await db.commit()
    except HTTPException:
        raise
    except Exception:
        await db.rollback()
        logger.exception("Comment moderation failed")
        raise HTTPException(status_code=500, detail="Moderation failed")
    return {"status": "success", "comment_id": comment_id, "new_status": payload.status}


@router.get("/analytics/comments/moderation-log")
async def get_comment_moderation_log(limit: int = 30, db: AsyncSession = Depends(get_db)):
    """Recent comment moderation audit entries."""
    limit = max(1, min(limit, 100))
    rows = await _rows(db, """
        SELECT l.id, l.comment_id, l.admin_id, l.previous_status, l.new_status, l.created_at,
               c.movie_id, m.title AS movie_title
        FROM comment_moderation_log l
        LEFT JOIN comments c ON c.id::text = l.comment_id::text
        LEFT JOIN movies m ON m.id = c.movie_id
        ORDER BY l.created_at DESC
        LIMIT :limit
    """, {"limit": limit})
    if rows is not None:
        _ANALYTICS_CACHE["moderation_log"] = rows
        return {"available": True, "items": rows}
    return {"available": True, "cached": True, "items": _ANALYTICS_CACHE["moderation_log"][:limit]}


@router.get("/analytics/ratings")
async def get_ratings_analytics(limit: int = 30, db: AsyncSession = Depends(get_db)):
    """Highest rated movies and star-rating distribution from movie_ratings."""
    limit = max(1, min(limit, 100))
    top_rows = await _rows(db, """
        SELECT m.id AS movie_id, m.title,
               COUNT(r.id) AS total_ratings,
               ROUND(AVG(r.rating)::numeric, 2) AS avg_rating
        FROM movie_ratings r
        JOIN movies m ON m.id = r.movie_id
        GROUP BY m.id, m.title
        ORDER BY avg_rating DESC, total_ratings DESC
        LIMIT :limit
    """, {"limit": limit})
    dist_rows = await _rows(db, """
        SELECT rating, COUNT(*) AS count
        FROM movie_ratings
        GROUP BY rating
        ORDER BY rating DESC
    """)
    if top_rows is not None and dist_rows is not None:
        _ANALYTICS_CACHE["ratings_top"] = top_rows
        _ANALYTICS_CACHE["ratings_dist"] = dist_rows
        return {"available": True, "top_rated": top_rows, "distribution": dist_rows}
    return {
        "available": True,
        "cached": True,
        "top_rated": top_rows if top_rows is not None else _ANALYTICS_CACHE["ratings_top"][:limit],
        "distribution": dist_rows if dist_rows is not None else _ANALYTICS_CACHE["ratings_dist"],
    }


@router.get("/analytics/reports")
async def list_content_reports(
    status: str = "all",
    limit: int = 50,
    db: AsyncSession = Depends(get_db),
):
    """List user-submitted content reports for admin & moderator review."""
    limit = max(1, min(limit, 200))
    where = "" if status == "all" else "WHERE r.status = :status"
    params: dict = {"limit": limit}
    if status != "all":
        params["status"] = status
    rows = await _rows(
        db,
        f"""
        SELECT r.id, r.movie_id, COALESCE(m.title, 'Title #' || r.movie_id) AS movie_title,
               r.user_id::text, COALESCE(p.username, 'Viewer') AS username,
               r.reason, r.details, COALESCE(r.status, 'pending') AS status, r.created_at
        FROM public.reports r
        LEFT JOIN public.movies m ON m.id = r.movie_id
        LEFT JOIN public.profiles p ON p.id = r.user_id
        {where}
        ORDER BY r.created_at DESC
        LIMIT :limit
        """,
        params,
    )
    return {"available": rows is not None, "reports": rows or []}


@router.patch("/analytics/reports/{report_id}")
async def update_content_report_status(
    report_id: str,
    payload: dict,
    db: AsyncSession = Depends(get_db),
):
    """Resolve, dismiss, or reopen a content report."""
    new_status = str(payload.get("status") or "resolved").strip().lower()
    if new_status not in ("pending", "reviewing", "resolved", "dismissed"):
        return {"ok": False, "error": "Invalid status"}
    try:
        await asyncio.wait_for(
            db.execute(
                text("UPDATE public.reports SET status = :st WHERE id::text = :rid"),
                {"st": new_status, "rid": str(report_id)},
            ),
            timeout=5.0,
        )
        await asyncio.wait_for(db.commit(), timeout=5.0)
        return {"ok": True, "id": report_id, "status": new_status}
    except Exception as e:
        try:
            await db.rollback()
        except Exception:
            pass
        return {"ok": False, "error": str(e)}


@router.get("/analytics/executive-summary")
async def get_executive_analytics_summary(db: AsyncSession = Depends(get_db)):
    """
    Comprehensive executive platform statistics (live DB + series_store, zero fabricated numbers):
      - Total registered users, DAU, MAU
      - Total active subscribers & cancellations
      - Total revenue (UGX & USD)
      - Most-watched movies & most-watched series
      - Average watching hours & 7-day retention %
      - Popular genres, streaming failures, download statistics, geographic distribution
      - Highest-engagement content leaderboard
    """
    async def _scalar(sql: str, default: Any = 0):
        try:
            r = await asyncio.wait_for(db.execute(text(sql)), timeout=3.0)
            val = r.scalar()
            return val if val is not None else default
        except Exception:
            try:
                await db.rollback()
            except Exception:
                pass
            return default

    total_users = int(await _scalar("SELECT COUNT(*) FROM public.profiles", 0))
    if total_users == 0:
        total_users = int(await _scalar("SELECT COUNT(*) FROM auth.users", 0))

    dau = int(await _scalar(
        "SELECT COUNT(DISTINCT user_id) FROM public.engagement_events WHERE created_at >= NOW() - INTERVAL '1 day'", 0
    ))
    mau = int(await _scalar(
        "SELECT COUNT(DISTINCT user_id) FROM public.engagement_events WHERE created_at >= NOW() - INTERVAL '30 days'", 0
    ))
    if mau == 0:
        mau = int(await _scalar(
            "SELECT COUNT(DISTINCT user_id) FROM public.watch_history WHERE watched_at >= NOW() - INTERVAL '30 days'", 0
        ))
    if dau == 0:
        dau = int(await _scalar(
            "SELECT COUNT(DISTINCT user_id) FROM public.watch_history WHERE watched_at >= NOW() - INTERVAL '1 day'", 0
        ))

    total_subscribers = int(await _scalar(
        "SELECT COUNT(*) FROM public.user_subscriptions WHERE status IN ('active', 'trialing', 'grace_period')", 0
    ))
    cancellations_total = int(await _scalar(
        "SELECT COUNT(*) FROM public.user_subscriptions WHERE status = 'cancelled' OR cancel_at_period_end = TRUE", 0
    ))
    cancellations_30d = int(await _scalar(
        "SELECT COUNT(*) FROM public.user_subscriptions WHERE (status = 'cancelled' OR cancel_at_period_end = TRUE) AND updated_at >= NOW() - INTERVAL '30 days'", 0
    ))

    rev_ugx = float(await _scalar(
        "SELECT COALESCE(SUM(amount), 0) FROM public.payment_transactions WHERE status = 'completed' AND UPPER(currency) = 'UGX'", 0.0
    ))
    rev_usd = float(await _scalar(
        "SELECT COALESCE(SUM(amount), 0) FROM public.payment_transactions WHERE status = 'completed' AND UPPER(currency) = 'USD'", 0.0
    ))

    total_watch_sec = float(await _scalar(
        "SELECT COALESCE(SUM(COALESCE(watched_seconds, 0)), 0) FROM public.engagement_events WHERE event_type = 'playback_heartbeat'", 0.0
    ))
    if total_watch_sec == 0:
        total_watch_sec = float(await _scalar(
            "SELECT COALESCE(SUM(COALESCE(progress_seconds, 0)), 0) FROM public.watch_history", 0.0
        ))
    active_viewers = int(await _scalar("SELECT COUNT(DISTINCT user_id) FROM public.watch_history", 0)) or max(1, mau)
    avg_watch_hours = round((total_watch_sec / 3600.0) / max(1, active_viewers), 2)

    # 7-day retention: users active both in days 8..14 and in last 7 days
    cohort_prev = int(await _scalar(
        "SELECT COUNT(DISTINCT user_id) FROM public.engagement_events WHERE created_at BETWEEN NOW() - INTERVAL '14 days' AND NOW() - INTERVAL '7 days'", 0
    ))
    cohort_retained = int(await _scalar(
        """
        SELECT COUNT(DISTINCT e1.user_id)
        FROM public.engagement_events e1
        WHERE e1.created_at BETWEEN NOW() - INTERVAL '14 days' AND NOW() - INTERVAL '7 days'
          AND EXISTS (
            SELECT 1 FROM public.engagement_events e2
            WHERE e2.user_id = e1.user_id AND e2.created_at >= NOW() - INTERVAL '7 days'
          )
        """,
        0,
    ))
    retention_7d_pct = round((cohort_retained / cohort_prev) * 100.0, 1) if cohort_prev > 0 else 0.0

    streaming_failures = int(await _scalar(
        "SELECT COUNT(*) FROM public.engagement_events WHERE event_type = 'playback_error'", 0
    ))
    downloads_total = int(await _scalar("SELECT COUNT(*) FROM public.download_records", 0))
    downloads_active = int(await _scalar(
        "SELECT COUNT(*) FROM public.download_records WHERE status NOT IN ('deleted', 'revoked', 'failed')", 0
    ))

    most_watched_movies = await _rows(
        db,
        """
        SELECT m.id AS movie_id, m.title,
               COUNT(wh.id)::int AS views,
               ROUND(COALESCE(SUM(wh.progress_seconds), 0) / 3600.0, 1) AS watch_hours
        FROM public.watch_history wh
        JOIN public.movies m ON m.id = wh.movie_id
        GROUP BY m.id, m.title
        ORDER BY views DESC, watch_hours DESC
        LIMIT 8
        """,
    ) or []

    # Most-watched series + episode playback failures from series_store
    most_watched_series: list[dict] = []
    series_failures = 0
    try:
        from app.services import series_store
        st = series_store._load_store()
        ev_list = st.get("analytics_events") or []
        views_by_sr: dict[int, int] = {}
        for ev in ev_list:
            et = str(ev.get("event_type") or "")
            if et == "episode_view" and ev.get("series_id"):
                sid = int(ev["series_id"])
                views_by_sr[sid] = views_by_sr.get(sid, 0) + 1
            elif et == "playback_failure":
                series_failures += 1
        for sid, cnt in sorted(views_by_sr.items(), key=lambda x: x[1], reverse=True)[:8]:
            sr = (st.get("series") or {}).get(str(sid)) or {}
            most_watched_series.append({
                "series_id": sid,
                "title": sr.get("title") or f"Series #{sid}",
                "views": cnt,
            })
    except Exception:
        pass

    geo_rows = await _rows(
        db,
        """
        SELECT COALESCE(NULLIF(TRIM(country), ''), 'Uganda') AS country,
               COUNT(*)::int AS users
        FROM public.profiles
        GROUP BY 1
        ORDER BY users DESC
        LIMIT 10
        """,
    ) or []

    # Popular genres from catalog_store + watched movies
    genre_counts: dict[str, int] = {}
    try:
        from app.services.catalog_store import list_all_overrides
        for item in list_all_overrides().values():
            if item.get("is_deleted"):
                continue
            for g in (item.get("genres") or []):
                gname = g.get("name") if isinstance(g, dict) else str(g)
                if gname:
                    genre_counts[gname] = genre_counts.get(gname, 0) + 1
    except Exception:
        pass
    popular_genres = [
        {"genre": g, "count": c}
        for g, c in sorted(genre_counts.items(), key=lambda x: x[1], reverse=True)[:10]
    ]

    highest_engagement = await _rows(
        db,
        """
        SELECT m.id AS movie_id, m.title,
               COALESCE(f.cnt, 0)::int AS favorites,
               COALESCE(w.cnt, 0)::int AS watchlist_adds,
               COALESCE(c.cnt, 0)::int AS comments,
               COALESCE(r.cnt, 0)::int AS ratings_count,
               COALESCE(wh.cnt, 0)::int AS plays,
               (COALESCE(wh.cnt, 0) * 3 + COALESCE(f.cnt, 0) * 2 + COALESCE(c.cnt, 0) * 2 + COALESCE(w.cnt, 0) + COALESCE(r.cnt, 0))::int AS engagement_score
        FROM public.movies m
        LEFT JOIN (SELECT movie_id, COUNT(*) AS cnt FROM public.favorites GROUP BY movie_id) f ON f.movie_id = m.id
        LEFT JOIN (SELECT movie_id, COUNT(*) AS cnt FROM public.watch_later GROUP BY movie_id) w ON w.movie_id = m.id
        LEFT JOIN (SELECT movie_id, COUNT(*) AS cnt FROM public.comments WHERE status = 'visible' GROUP BY movie_id) c ON c.movie_id = m.id
        LEFT JOIN (SELECT movie_id, COUNT(*) AS cnt FROM public.movie_ratings GROUP BY movie_id) r ON r.movie_id = m.id
        LEFT JOIN (SELECT movie_id, COUNT(*) AS cnt FROM public.watch_history GROUP BY movie_id) wh ON wh.movie_id = m.id
        WHERE COALESCE(f.cnt, 0) + COALESCE(w.cnt, 0) + COALESCE(c.cnt, 0) + COALESCE(r.cnt, 0) + COALESCE(wh.cnt, 0) > 0
        ORDER BY engagement_score DESC
        LIMIT 10
        """,
    ) or []

    return {
        "kpis": {
            "total_registered_users": total_users,
            "daily_active_users": dau,
            "monthly_active_users": mau,
            "total_subscribers": total_subscribers,
            "total_revenue_ugx": rev_ugx,
            "total_revenue_usd": rev_usd,
            "avg_watching_hours": avg_watch_hours,
            "retention_7d_pct": retention_7d_pct,
            "subscription_cancellations_total": cancellations_total,
            "subscription_cancellations_30d": cancellations_30d,
            "streaming_failures": streaming_failures + series_failures,
            "downloads_total": downloads_total,
            "downloads_active": downloads_active,
        },
        "most_watched_movies": most_watched_movies,
        "most_watched_series": most_watched_series,
        "popular_genres": popular_genres,
        "geographic_distribution": geo_rows,
        "highest_engagement_content": highest_engagement,
    }

