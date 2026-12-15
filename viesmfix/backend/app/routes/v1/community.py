"""
ViesMFlix Entertainment Community & Moderation Router.
Mounted at /api/v1/community

Provides:
  - Public user profiles & follow graph
  - Public curated movie & series collections (Best African Movies, Top 20 Psychological Thrillers, etc.)
  - Threaded movie & series discussions (with spoiler protection)
  - Peer-to-peer community recommendations & upvotes
  - Likes & rich emoji reactions across movies, reviews, collections, discussions
  - User reporting, blocking, proactive spam/harassment filtering & Admin CMS moderation queue
"""

from __future__ import annotations

import json
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import RoleChecker, get_current_user, get_optional_user
from app.services.community_moderation import check_user_can_post, evaluate_community_text

router = APIRouter()

ADMIN_MOD_ROLES = ["super_admin", "admin", "moderator", "support_admin", "content_admin"]

# Starter featured collections served gracefully if DB migration hasn't been executed yet
_STARTER_COLLECTIONS: List[Dict[str, Any]] = [
    {
        "id": "starter-african-movies",
        "user_id": None,
        "curator_name": "ViesMFlix Editorial",
        "title": "Best African Movies",
        "description": "Celebrated cinema from Uganda, Nigeria, Kenya, South Africa, and across the continent.",
        "category": "african_cinema",
        "cover_poster_url": None,
        "is_public": True,
        "is_featured": True,
        "likes_count": 42,
        "items_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": "starter-psych-thrillers",
        "user_id": None,
        "curator_name": "ViesMFlix Editorial",
        "title": "Top 20 Psychological Thrillers",
        "description": "Mind-bending suspense, unreliable narrators, and unforgettable plot twists.",
        "category": "thriller",
        "cover_poster_url": None,
        "is_public": True,
        "is_featured": True,
        "likes_count": 38,
        "items_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": "starter-historical-movies",
        "user_id": None,
        "curator_name": "ViesMFlix Editorial",
        "title": "Best Historical Movies",
        "description": "True stories, empires, and turning points that shaped human history.",
        "category": "history",
        "cover_poster_url": None,
        "is_public": True,
        "is_featured": True,
        "likes_count": 31,
        "items_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": "starter-football-docs",
        "user_id": None,
        "curator_name": "ViesMFlix Editorial",
        "title": "Greatest Football Documentaries",
        "description": "Iconic clubs, legendary managers, and unforgettable matches on and off the pitch.",
        "category": "sports",
        "cover_poster_url": None,
        "is_public": True,
        "is_featured": True,
        "likes_count": 27,
        "items_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
]


# ── Helpers ──────────────────────────────────────────────────────────────────


def _uid_and_name(user: Optional[dict]) -> tuple[Optional[str], str]:
    if not user or not user.get("sub"):
        return None, "Viewer"
    uid = str(user["sub"])
    meta = user.get("user_metadata") if isinstance(user.get("user_metadata"), dict) else {}
    name = (
        meta.get("username")
        or meta.get("full_name")
        or user.get("name")
        or (str(user.get("email", "")).split("@")[0] if user.get("email") else None)
        or "Viewer"
    )
    return uid, str(name)


def _require_uid(user: Optional[dict]) -> tuple[str, str]:
    uid, name = _uid_and_name(user)
    if not uid or uid == "00000000-0000-0000-0000-000000000000":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Sign in required for community actions.")
    return uid, name


async def _get_blocked_user_ids(db: AsyncSession, viewer_id: Optional[str]) -> List[str]:
    if not viewer_id:
        return []
    try:
        res = await db.execute(
            text("SELECT blocked_id::text FROM public.user_blocks WHERE blocker_id = CAST(:uid AS uuid)"),
            {"uid": viewer_id},
        )
        return [str(r[0]) for r in res.fetchall()]
    except Exception:
        await db.rollback()
        return []


async def _log_auto_flag_report(
    db: AsyncSession,
    reporter_id: str,
    target_type: str,
    target_id: str,
    reason: str,
) -> None:
    try:
        await db.execute(
            text(
                """
                INSERT INTO public.community_reports (
                    reporter_user_id, target_type, target_id, target_user_id,
                    category, details, auto_flagged, status
                )
                VALUES (
                    CAST(:uid AS uuid), :ttype, :tid, CAST(:uid AS uuid),
                    'spam', :reason, TRUE, 'open'
                )
                """
            ),
            {"uid": reporter_id, "ttype": target_type, "tid": target_id, "reason": reason},
        )
    except Exception:
        pass


# ── Pydantic Schemas ─────────────────────────────────────────────────────────


class ProfileUpdateIn(BaseModel):
    bio: Optional[str] = Field(default=None, max_length=400)
    is_public: Optional[bool] = None
    favorite_genres: Optional[List[str]] = None


class CollectionCreateIn(BaseModel):
    title: str = Field(..., min_length=3, max_length=120)
    description: str = Field(default="", max_length=800)
    category: str = Field(default="curated", max_length=40)
    cover_poster_url: Optional[str] = None
    is_public: bool = True


class CollectionItemAddIn(BaseModel):
    content_id: int
    content_type: str = Field(default="movie", pattern="^(movie|series)$")
    title: str = Field(..., min_length=1, max_length=200)
    poster_path: Optional[str] = None
    release_year: Optional[str] = None
    curator_note: str = Field(default="", max_length=300)


class DiscussionCreateIn(BaseModel):
    title: str = Field(..., min_length=4, max_length=180)
    body: str = Field(..., min_length=8, max_length=4000)
    content_id: Optional[int] = None
    content_type: str = Field(default="movie", pattern="^(movie|series|general)$")
    content_title: Optional[str] = Field(default=None, max_length=180)
    tags: List[str] = Field(default_factory=list)
    contains_spoilers: bool = False


class DiscussionReplyCreateIn(BaseModel):
    body: str = Field(..., min_length=2, max_length=2500)
    parent_reply_id: Optional[str] = None
    contains_spoilers: bool = False


class CommunityRecommendationCreateIn(BaseModel):
    source_content_id: Optional[int] = None
    source_title: Optional[str] = Field(default=None, max_length=180)
    recommended_content_id: int
    recommended_content_type: str = Field(default="movie", pattern="^(movie|series)$")
    recommended_title: str = Field(..., min_length=1, max_length=180)
    recommended_poster: Optional[str] = None
    reason: str = Field(..., min_length=8, max_length=1000)
    mood_tag: str = Field(default="must_watch", max_length=40)


class ReactionToggleIn(BaseModel):
    target_type: str = Field(..., pattern="^(movie|series|review|collection|discussion|reply|recommendation)$")
    target_id: str = Field(..., min_length=1, max_length=120)
    reaction_type: str = Field(default="like", pattern="^(like|love|fire|mind_blown|applause|funny|upvote)$")


class CommunityReportCreateIn(BaseModel):
    target_type: str = Field(..., pattern="^(collection|discussion|reply|recommendation|review|comment|user)$")
    target_id: str = Field(..., min_length=1, max_length=120)
    target_user_id: Optional[str] = None
    category: str = Field(..., pattern="^(spam|harassment|hate_speech|spoilers|explicit|impersonation|other)$")
    details: str = Field(default="", max_length=1000)


class ModerationResolveIn(BaseModel):
    action: str = Field(..., pattern="^(approve|hide|remove|dismiss)$")
    resolution_notes: Optional[str] = Field(default="", max_length=500)


# ── 1. Public User Profiles & Follow System ──────────────────────────────────


@router.get("/members")
async def discover_community_members(
    search: Optional[str] = Query(default=None),
    limit: int = Query(default=24, ge=1, le=60),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """Discover public community curators, reviewers, and active viewers to follow."""
    viewer_id, _ = _uid_and_name(user)
    try:
        res = await db.execute(
            text(
                """
                SELECT p.id::text, COALESCE(p.username, split_part(p.email, '@', 1), 'Viewer') AS username,
                       p.avatar_url, COALESCE(p.bio, '') AS bio,
                       COALESCE(p.community_badge, 'Member') AS badge,
                       (SELECT COUNT(*) FROM public.user_follows f WHERE f.following_id = p.id) AS followers_count,
                       (SELECT COUNT(*) FROM public.community_collections c WHERE c.user_id = p.id AND c.is_public = TRUE AND c.status = 'visible') AS collections_count,
                       (SELECT COUNT(*) FROM public.reviews r WHERE r.user_id = p.id) AS reviews_count
                FROM public.profiles p
                WHERE COALESCE(p.is_public, TRUE) = TRUE
                  AND (:q IS NULL OR COALESCE(p.username, '') ILIKE :q OR COALESCE(p.bio, '') ILIKE :q)
                ORDER BY followers_count DESC, collections_count DESC, reviews_count DESC
                LIMIT :lim
                """
            ),
            {"q": f"%{search.strip()}%" if search and search.strip() else None, "lim": limit},
        )
        following_set = set()
        if viewer_id:
            f_res = await db.execute(
                text("SELECT following_id::text FROM public.user_follows WHERE follower_id = CAST(:uid AS uuid)"),
                {"uid": viewer_id},
            )
            following_set = {str(r[0]) for r in f_res.fetchall()}

        members = [
            {
                "user_id": r[0],
                "username": r[1],
                "avatar_url": r[2],
                "bio": r[3],
                "badge": r[4],
                "followers_count": int(r[5] or 0),
                "collections_count": int(r[6] or 0),
                "reviews_count": int(r[7] or 0),
                "is_following": r[0] in following_set,
                "is_self": viewer_id == r[0],
            }
            for r in res.fetchall()
        ]
        return {"members": members}
    except Exception:
        await db.rollback()
        return {"members": []}


@router.get("/profiles/{target_user_id}")
async def get_public_user_profile(
    target_user_id: str,
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """Returns a user's public profile: bio, stats, follower counts, public collections, and recent reviews."""
    viewer_id, _ = _uid_and_name(user)
    try:
        p_res = await db.execute(
            text(
                """
                SELECT id::text, COALESCE(username, split_part(email, '@', 1), 'Viewer') AS username,
                       avatar_url, COALESCE(bio, '') AS bio,
                       COALESCE(is_public, TRUE) AS is_public,
                       COALESCE(favorite_genres, '[]'::jsonb) AS favorite_genres,
                       COALESCE(community_badge, 'Member') AS badge,
                       created_at
                FROM public.profiles
                WHERE id = CAST(:uid AS uuid)
                LIMIT 1
                """
            ),
            {"uid": target_user_id},
        )
        p = p_res.first()
        if not p:
            raise HTTPException(status_code=404, detail="User profile not found")
        if not bool(p[4]) and viewer_id != target_user_id:
            raise HTTPException(status_code=403, detail="This user profile is private.")

        followers = int(
            (await db.execute(text("SELECT COUNT(*) FROM public.user_follows WHERE following_id = CAST(:uid AS uuid)"), {"uid": target_user_id})).scalar() or 0
        )
        following = int(
            (await db.execute(text("SELECT COUNT(*) FROM public.user_follows WHERE follower_id = CAST(:uid AS uuid)"), {"uid": target_user_id})).scalar() or 0
        )
        is_following = False
        if viewer_id and viewer_id != target_user_id:
            chk = await db.execute(
                text("SELECT 1 FROM public.user_follows WHERE follower_id = CAST(:me AS uuid) AND following_id = CAST(:tgt AS uuid)"),
                {"me": viewer_id, "tgt": target_user_id},
            )
            is_following = chk.first() is not None

        cols_res = await db.execute(
            text(
                """
                SELECT id::text, title, description, category, cover_poster_url, likes_count, items_count, created_at
                FROM public.community_collections
                WHERE user_id = CAST(:uid AS uuid) AND is_public = TRUE AND status = 'visible'
                ORDER BY likes_count DESC, created_at DESC
                LIMIT 12
                """
            ),
            {"uid": target_user_id},
        )
        collections = [
            {
                "id": r[0],
                "title": r[1],
                "description": r[2],
                "category": r[3],
                "cover_poster_url": r[4],
                "likes_count": int(r[5] or 0),
                "items_count": int(r[6] or 0),
                "created_at": r[7].isoformat() if hasattr(r[7], "isoformat") else str(r[7]),
            }
            for r in cols_res.fetchall()
        ]

        rev_res = await db.execute(
            text(
                """
                SELECT r.id::text, r.movie_id, COALESCE(m.title, 'Title #' || r.movie_id) AS movie_title,
                       r.content, COALESCE(mr.rating, 0) AS rating, r.created_at
                FROM public.reviews r
                LEFT JOIN public.movies m ON m.id = r.movie_id
                LEFT JOIN public.movie_ratings mr ON mr.user_id = r.user_id AND mr.movie_id = r.movie_id
                WHERE r.user_id = CAST(:uid AS uuid)
                ORDER BY r.created_at DESC
                LIMIT 12
                """
            ),
            {"uid": target_user_id},
        )
        reviews = [
            {
                "id": r[0],
                "movie_id": int(r[1]),
                "movie_title": r[2],
                "content": r[3],
                "rating": float(r[4]) if r[4] else None,
                "created_at": r[5].isoformat() if hasattr(r[5], "isoformat") else str(r[5]),
            }
            for r in rev_res.fetchall()
        ]

        return {
            "profile": {
                "user_id": p[0],
                "username": p[1],
                "avatar_url": p[2],
                "bio": p[3],
                "is_public": bool(p[4]),
                "favorite_genres": p[5] if isinstance(p[5], list) else [],
                "badge": p[6],
                "joined_at": p[7].isoformat() if hasattr(p[7], "isoformat") else None,
                "followers_count": followers,
                "following_count": following,
                "is_following": is_following,
                "is_self": viewer_id == target_user_id,
            },
            "collections": collections,
            "recent_reviews": reviews,
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=f"Could not load public profile: {e}")


@router.put("/profiles/me")
async def update_my_public_profile(
    payload: ProfileUpdateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    if payload.bio is not None and payload.bio.strip():
        verdict = evaluate_community_text(payload.bio, uid, enforce_rate_limit=False)
        if verdict.action == "block":
            raise HTTPException(status_code=400, detail=verdict.reason)
    try:
        await db.execute(
            text(
                """
                UPDATE public.profiles
                SET bio = COALESCE(:bio, bio),
                    is_public = COALESCE(:pub, is_public),
                    favorite_genres = COALESCE(CAST(:genres AS jsonb), favorite_genres)
                WHERE id = CAST(:uid AS uuid)
                """
            ),
            {
                "bio": payload.bio.strip() if payload.bio is not None else None,
                "pub": payload.is_public,
                "genres": json.dumps(payload.favorite_genres) if payload.favorite_genres is not None else None,
                "uid": uid,
            },
        )
        await db.commit()
        return {"ok": True}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/follow/{target_user_id}")
async def follow_user(
    target_user_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    if uid == target_user_id:
        raise HTTPException(status_code=400, detail="You cannot follow yourself.")
    try:
        await db.execute(
            text(
                "INSERT INTO public.user_follows (follower_id, following_id) "
                "VALUES (CAST(:me AS uuid), CAST(:tgt AS uuid)) ON CONFLICT DO NOTHING"
            ),
            {"me": uid, "tgt": target_user_id},
        )
        await db.commit()
        return {"ok": True, "following": True, "target_user_id": target_user_id}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.delete("/follow/{target_user_id}")
async def unfollow_user(
    target_user_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    try:
        await db.execute(
            text("DELETE FROM public.user_follows WHERE follower_id = CAST(:me AS uuid) AND following_id = CAST(:tgt AS uuid)"),
            {"me": uid, "tgt": target_user_id},
        )
        await db.commit()
        return {"ok": True, "following": False, "target_user_id": target_user_id}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/following")
async def get_my_following(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    try:
        res = await db.execute(
            text(
                """
                SELECT f.following_id::text, COALESCE(p.username, 'Viewer') AS username,
                       p.avatar_url, COALESCE(p.bio, '') AS bio, f.created_at
                FROM public.user_follows f
                LEFT JOIN public.profiles p ON p.id = f.following_id
                WHERE f.follower_id = CAST(:uid AS uuid)
                ORDER BY f.created_at DESC
                """
            ),
            {"uid": uid},
        )
        return {
            "following": [
                {
                    "user_id": r[0],
                    "username": r[1],
                    "avatar_url": r[2],
                    "bio": r[3],
                    "followed_at": r[4].isoformat() if hasattr(r[4], "isoformat") else None,
                }
                for r in res.fetchall()
            ]
        }
    except Exception:
        await db.rollback()
        return {"following": []}


# ── 2. Public Movie & Series Collections ─────────────────────────────────────


@router.get("/collections")
async def list_public_collections(
    category: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None),
    sort: str = Query(default="popular", pattern="^(popular|recent|featured)$"),
    limit: int = Query(default=30, ge=1, le=80),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """Lists public community movie & series collections (Best African Movies, Top 20 Psychological Thrillers, etc.)."""
    viewer_id, _ = _uid_and_name(user)
    blocked = set(await _get_blocked_user_ids(db, viewer_id))
    order_sql = {
        "popular": "is_featured DESC, likes_count DESC, created_at DESC",
        "recent": "created_at DESC",
        "featured": "is_featured DESC, items_count DESC, likes_count DESC",
    }[sort]

    try:
        res = await db.execute(
            text(
                f"""
                SELECT id::text, user_id::text, curator_name, title, description, category,
                       cover_poster_url, is_public, is_featured, likes_count, items_count, created_at
                FROM public.community_collections
                WHERE is_public = TRUE AND status = 'visible'
                  AND (:cat IS NULL OR LOWER(category) = LOWER(:cat))
                  AND (:q IS NULL OR title ILIKE :q OR description ILIKE :q OR curator_name ILIKE :q)
                ORDER BY {order_sql}
                LIMIT :lim
                """
            ),
            {
                "cat": category.strip() if category and category.strip() and category != "all" else None,
                "q": f"%{search.strip()}%" if search and search.strip() else None,
                "lim": limit,
            },
        )
        rows = [
            {
                "id": r[0],
                "user_id": r[1],
                "curator_name": r[2],
                "title": r[3],
                "description": r[4],
                "category": r[5],
                "cover_poster_url": r[6],
                "is_public": bool(r[7]),
                "is_featured": bool(r[8]),
                "likes_count": int(r[9] or 0),
                "items_count": int(r[10] or 0),
                "created_at": r[11].isoformat() if hasattr(r[11], "isoformat") else str(r[11]),
            }
            for r in res.fetchall()
            if not r[1] or r[1] not in blocked
        ]
        if rows:
            return {"collections": rows}
    except Exception:
        await db.rollback()

    # Graceful starter fallback before migration is applied
    filtered = _STARTER_COLLECTIONS
    if category and category != "all":
        filtered = [c for c in filtered if c["category"] == category.lower()]
    if search and search.strip():
        q = search.strip().lower()
        filtered = [c for c in filtered if q in c["title"].lower() or q in c["description"].lower()]
    return {"collections": filtered}


@router.post("/collections")
async def create_public_collection(
    payload: CollectionCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, name = _require_uid(user)
    allowed, block_reason = await check_user_can_post(db, uid)
    if not allowed:
        raise HTTPException(status_code=403, detail=block_reason)

    verdict = evaluate_community_text(f"{payload.title}\n{payload.description}", uid)
    if verdict.action == "block":
        raise HTTPException(status_code=400, detail=verdict.reason)

    try:
        ins = await db.execute(
            text(
                """
                INSERT INTO public.community_collections (
                    user_id, curator_name, title, description, category,
                    cover_poster_url, is_public, status, moderation_reason
                )
                VALUES (
                    CAST(:uid AS uuid), :cname, :title, :descr, :cat,
                    :cover, :pub, :st, :mreason
                )
                RETURNING id::text, created_at
                """
            ),
            {
                "uid": uid,
                "cname": name,
                "title": payload.title.strip(),
                "descr": payload.description.strip(),
                "cat": payload.category.strip().lower(),
                "cover": payload.cover_poster_url,
                "pub": payload.is_public,
                "st": verdict.status,
                "mreason": verdict.reason,
            },
        )
        row = ins.first()
        col_id = row[0] if row else str(uuid.uuid4())
        if verdict.action == "flag" and verdict.reason:
            await _log_auto_flag_report(db, uid, "collection", col_id, verdict.reason)
        await db.commit()
        return {
            "ok": True,
            "id": col_id,
            "status": verdict.status,
            "moderation_notice": verdict.reason,
            "created_at": row[1].isoformat() if row and hasattr(row[1], "isoformat") else None,
        }
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=f"Could not create collection: {e}")


@router.get("/collections/{collection_id}")
async def get_collection_detail(
    collection_id: str,
    db: AsyncSession = Depends(get_db),
):
    for starter in _STARTER_COLLECTIONS:
        if starter["id"] == collection_id:
            return {"collection": starter, "items": []}
    try:
        c_res = await db.execute(
            text(
                """
                SELECT id::text, user_id::text, curator_name, title, description, category,
                       cover_poster_url, is_public, is_featured, likes_count, items_count, created_at
                FROM public.community_collections
                WHERE id = CAST(:cid AS uuid) AND status = 'visible'
                LIMIT 1
                """
            ),
            {"cid": collection_id},
        )
        c = c_res.first()
        if not c:
            raise HTTPException(status_code=404, detail="Collection not found")
        i_res = await db.execute(
            text(
                """
                SELECT content_id, content_type, title, poster_path, release_year, curator_note, position, added_at
                FROM public.community_collection_items
                WHERE collection_id = CAST(:cid AS uuid)
                ORDER BY position ASC, added_at DESC
                """
            ),
            {"cid": collection_id},
        )
        items = [
            {
                "content_id": int(r[0]),
                "content_type": r[1],
                "title": r[2],
                "poster_path": r[3],
                "release_year": r[4],
                "curator_note": r[5],
                "position": int(r[6] or 0),
                "added_at": r[7].isoformat() if hasattr(r[7], "isoformat") else None,
            }
            for r in i_res.fetchall()
        ]
        return {
            "collection": {
                "id": c[0],
                "user_id": c[1],
                "curator_name": c[2],
                "title": c[3],
                "description": c[4],
                "category": c[5],
                "cover_poster_url": c[6],
                "is_public": bool(c[7]),
                "is_featured": bool(c[8]),
                "likes_count": int(c[9] or 0),
                "items_count": len(items),
                "created_at": c[11].isoformat() if hasattr(c[11], "isoformat") else None,
            },
            "items": items,
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/collections/{collection_id}/items")
async def add_item_to_collection(
    collection_id: str,
    payload: CollectionItemAddIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    if payload.curator_note.strip():
        verdict = evaluate_community_text(payload.curator_note, uid, enforce_rate_limit=False)
        if verdict.action == "block":
            raise HTTPException(status_code=400, detail=verdict.reason)
    try:
        owner = (
            await db.execute(
                text("SELECT user_id::text FROM public.community_collections WHERE id = CAST(:cid AS uuid)"),
                {"cid": collection_id},
            )
        ).first()
        if not owner or owner[0] != uid:
            raise HTTPException(status_code=403, detail="Only the collection owner can add titles.")

        await db.execute(
            text(
                """
                INSERT INTO public.community_collection_items (
                    collection_id, content_id, content_type, title, poster_path, release_year, curator_note
                )
                VALUES (
                    CAST(:cid AS uuid), :mid, :ctype, :title, :poster, :yr, :note
                )
                ON CONFLICT (collection_id, content_id, content_type)
                DO UPDATE SET curator_note = EXCLUDED.curator_note
                """
            ),
            {
                "cid": collection_id,
                "mid": payload.content_id,
                "ctype": payload.content_type,
                "title": payload.title.strip(),
                "poster": payload.poster_path,
                "yr": payload.release_year,
                "note": payload.curator_note.strip(),
            },
        )
        await db.execute(
            text(
                """
                UPDATE public.community_collections
                SET items_count = (SELECT COUNT(*) FROM public.community_collection_items WHERE collection_id = CAST(:cid AS uuid)),
                    cover_poster_url = COALESCE(cover_poster_url, :poster),
                    updated_at = NOW()
                WHERE id = CAST(:cid AS uuid)
                """
            ),
            {"cid": collection_id, "poster": payload.poster_path},
        )
        await db.commit()
        return {"ok": True, "collection_id": collection_id, "content_id": payload.content_id}
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.delete("/collections/{collection_id}/items/{content_id}")
async def remove_item_from_collection(
    collection_id: str,
    content_id: int,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    try:
        owner = (
            await db.execute(
                text("SELECT user_id::text FROM public.community_collections WHERE id = CAST(:cid AS uuid)"),
                {"cid": collection_id},
            )
        ).first()
        if not owner or owner[0] != uid:
            raise HTTPException(status_code=403, detail="Only the collection owner can remove titles.")
        await db.execute(
            text("DELETE FROM public.community_collection_items WHERE collection_id = CAST(:cid AS uuid) AND content_id = :mid"),
            {"cid": collection_id, "mid": content_id},
        )
        await db.execute(
            text(
                "UPDATE public.community_collections "
                "SET items_count = (SELECT COUNT(*) FROM public.community_collection_items WHERE collection_id = CAST(:cid AS uuid)), updated_at = NOW() "
                "WHERE id = CAST(:cid AS uuid)"
            ),
            {"cid": collection_id},
        )
        await db.commit()
        return {"ok": True}
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


# ── 3. Threaded Discussions around Movies & Series ───────────────────────────


@router.get("/discussions")
async def list_discussions(
    content_id: Optional[int] = Query(default=None),
    content_type: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None),
    limit: int = Query(default=30, ge=1, le=80),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    viewer_id, _ = _uid_and_name(user)
    blocked = set(await _get_blocked_user_ids(db, viewer_id))
    try:
        res = await db.execute(
            text(
                """
                SELECT id::text, user_id::text, author_name, content_id, content_type, content_title,
                       title, body, tags, contains_spoilers, is_pinned, is_locked,
                       replies_count, likes_count, created_at
                FROM public.community_discussions
                WHERE status = 'visible'
                  AND (:cid IS NULL OR content_id = :cid)
                  AND (:ctype IS NULL OR content_type = :ctype)
                  AND (:q IS NULL OR title ILIKE :q OR body ILIKE :q OR COALESCE(content_title, '') ILIKE :q)
                ORDER BY is_pinned DESC, created_at DESC
                LIMIT :lim
                """
            ),
            {
                "cid": content_id,
                "ctype": content_type if content_type and content_type != "all" else None,
                "q": f"%{search.strip()}%" if search and search.strip() else None,
                "lim": limit,
            },
        )
        threads = [
            {
                "id": r[0],
                "user_id": r[1],
                "author_name": r[2],
                "content_id": r[3],
                "content_type": r[4],
                "content_title": r[5],
                "title": r[6],
                "body": r[7],
                "tags": r[8] if isinstance(r[8], list) else [],
                "contains_spoilers": bool(r[9]),
                "is_pinned": bool(r[10]),
                "is_locked": bool(r[11]),
                "replies_count": int(r[12] or 0),
                "likes_count": int(r[13] or 0),
                "created_at": r[14].isoformat() if hasattr(r[14], "isoformat") else str(r[14]),
            }
            for r in res.fetchall()
            if r[1] not in blocked
        ]
        return {"discussions": threads}
    except Exception:
        await db.rollback()
        return {"discussions": []}


@router.post("/discussions")
async def create_discussion(
    payload: DiscussionCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, name = _require_uid(user)
    allowed, block_reason = await check_user_can_post(db, uid)
    if not allowed:
        raise HTTPException(status_code=403, detail=block_reason)

    verdict = evaluate_community_text(f"{payload.title}\n{payload.body}", uid)
    if verdict.action == "block":
        raise HTTPException(status_code=400, detail=verdict.reason)

    try:
        ins = await db.execute(
            text(
                """
                INSERT INTO public.community_discussions (
                    user_id, author_name, content_id, content_type, content_title,
                    title, body, tags, contains_spoilers, status, moderation_reason
                )
                VALUES (
                    CAST(:uid AS uuid), :aname, :cid, :ctype, :ctitle,
                    :title, :body, CAST(:tags AS jsonb), :spoilers, :st, :mreason
                )
                RETURNING id::text, created_at
                """
            ),
            {
                "uid": uid,
                "aname": name,
                "cid": payload.content_id,
                "ctype": payload.content_type,
                "ctitle": payload.content_title.strip() if payload.content_title else None,
                "title": payload.title.strip(),
                "body": payload.body.strip(),
                "tags": json.dumps([t.strip().lower() for t in payload.tags[:6] if t.strip()]),
                "spoilers": payload.contains_spoilers,
                "st": verdict.status,
                "mreason": verdict.reason,
            },
        )
        row = ins.first()
        disc_id = row[0] if row else str(uuid.uuid4())
        if verdict.action == "flag" and verdict.reason:
            await _log_auto_flag_report(db, uid, "discussion", disc_id, verdict.reason)
        await db.commit()
        return {
            "ok": True,
            "id": disc_id,
            "status": verdict.status,
            "moderation_notice": verdict.reason,
            "created_at": row[1].isoformat() if row and hasattr(row[1], "isoformat") else None,
        }
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/discussions/{discussion_id}")
async def get_discussion_detail(
    discussion_id: str,
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    viewer_id, _ = _uid_and_name(user)
    blocked = set(await _get_blocked_user_ids(db, viewer_id))
    try:
        t_res = await db.execute(
            text(
                """
                SELECT id::text, user_id::text, author_name, content_id, content_type, content_title,
                       title, body, tags, contains_spoilers, is_pinned, is_locked,
                       replies_count, likes_count, created_at
                FROM public.community_discussions
                WHERE id = CAST(:did AS uuid) AND status = 'visible'
                LIMIT 1
                """
            ),
            {"did": discussion_id},
        )
        t = t_res.first()
        if not t:
            raise HTTPException(status_code=404, detail="Discussion thread not found")

        r_res = await db.execute(
            text(
                """
                SELECT id::text, user_id::text, author_name, parent_reply_id::text, body,
                       contains_spoilers, likes_count, created_at
                FROM public.community_discussion_replies
                WHERE discussion_id = CAST(:did AS uuid) AND status = 'visible'
                ORDER BY created_at ASC
                LIMIT 100
                """
            ),
            {"did": discussion_id},
        )
        replies = [
            {
                "id": r[0],
                "user_id": r[1],
                "author_name": r[2],
                "parent_reply_id": r[3],
                "body": r[4],
                "contains_spoilers": bool(r[5]),
                "likes_count": int(r[6] or 0),
                "created_at": r[7].isoformat() if hasattr(r[7], "isoformat") else str(r[7]),
            }
            for r in r_res.fetchall()
            if r[1] not in blocked
        ]
        return {
            "discussion": {
                "id": t[0],
                "user_id": t[1],
                "author_name": t[2],
                "content_id": t[3],
                "content_type": t[4],
                "content_title": t[5],
                "title": t[6],
                "body": t[7],
                "tags": t[8] if isinstance(t[8], list) else [],
                "contains_spoilers": bool(t[9]),
                "is_pinned": bool(t[10]),
                "is_locked": bool(t[11]),
                "replies_count": len(replies),
                "likes_count": int(t[13] or 0),
                "created_at": t[14].isoformat() if hasattr(t[14], "isoformat") else str(t[14]),
            },
            "replies": replies,
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/discussions/{discussion_id}/replies")
async def reply_to_discussion(
    discussion_id: str,
    payload: DiscussionReplyCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, name = _require_uid(user)
    allowed, block_reason = await check_user_can_post(db, uid)
    if not allowed:
        raise HTTPException(status_code=403, detail=block_reason)

    verdict = evaluate_community_text(payload.body, uid)
    if verdict.action == "block":
        raise HTTPException(status_code=400, detail=verdict.reason)

    try:
        locked = (
            await db.execute(
                text("SELECT is_locked FROM public.community_discussions WHERE id = CAST(:did AS uuid)"),
                {"did": discussion_id},
            )
        ).first()
        if not locked:
            raise HTTPException(status_code=404, detail="Discussion not found")
        if bool(locked[0]):
            raise HTTPException(status_code=403, detail="This discussion is locked by moderators.")

        ins = await db.execute(
            text(
                """
                INSERT INTO public.community_discussion_replies (
                    discussion_id, user_id, author_name, parent_reply_id,
                    body, contains_spoilers, status, moderation_reason
                )
                VALUES (
                    CAST(:did AS uuid), CAST(:uid AS uuid), :aname,
                    CASE WHEN :pid IS NULL THEN NULL ELSE CAST(:pid AS uuid) END,
                    :body, :spoilers, :st, :mreason
                )
                RETURNING id::text, created_at
                """
            ),
            {
                "did": discussion_id,
                "uid": uid,
                "aname": name,
                "pid": payload.parent_reply_id,
                "body": payload.body.strip(),
                "spoilers": payload.contains_spoilers,
                "st": verdict.status,
                "mreason": verdict.reason,
            },
        )
        row = ins.first()
        reply_id = row[0] if row else str(uuid.uuid4())
        if verdict.status == "visible":
            await db.execute(
                text("UPDATE public.community_discussions SET replies_count = replies_count + 1, updated_at = NOW() WHERE id = CAST(:did AS uuid)"),
                {"did": discussion_id},
            )
        elif verdict.action == "flag" and verdict.reason:
            await _log_auto_flag_report(db, uid, "reply", reply_id, verdict.reason)
        await db.commit()
        return {
            "ok": True,
            "id": reply_id,
            "status": verdict.status,
            "moderation_notice": verdict.reason,
        }
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


# ── 4. Community Peer-to-Peer Recommendations ────────────────────────────────


@router.get("/recommendations")
async def list_community_recommendations(
    source_content_id: Optional[int] = Query(default=None),
    mood_tag: Optional[str] = Query(default=None),
    limit: int = Query(default=30, ge=1, le=80),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    viewer_id, _ = _uid_and_name(user)
    blocked = set(await _get_blocked_user_ids(db, viewer_id))
    try:
        res = await db.execute(
            text(
                """
                SELECT id::text, user_id::text, author_name, source_content_id, source_title,
                       recommended_content_id, recommended_content_type, recommended_title,
                       recommended_poster, reason, mood_tag, upvotes_count, created_at
                FROM public.community_recommendations
                WHERE status = 'visible'
                  AND (:scid IS NULL OR source_content_id = :scid)
                  AND (:mood IS NULL OR LOWER(mood_tag) = LOWER(:mood))
                ORDER BY upvotes_count DESC, created_at DESC
                LIMIT :lim
                """
            ),
            {
                "scid": source_content_id,
                "mood": mood_tag if mood_tag and mood_tag != "all" else None,
                "lim": limit,
            },
        )
        return {
            "recommendations": [
                {
                    "id": r[0],
                    "user_id": r[1],
                    "author_name": r[2],
                    "source_content_id": r[3],
                    "source_title": r[4],
                    "recommended_content_id": int(r[5]),
                    "recommended_content_type": r[6],
                    "recommended_title": r[7],
                    "recommended_poster": r[8],
                    "reason": r[9],
                    "mood_tag": r[10],
                    "upvotes_count": int(r[11] or 0),
                    "created_at": r[12].isoformat() if hasattr(r[12], "isoformat") else str(r[12]),
                }
                for r in res.fetchall()
                if r[1] not in blocked
            ]
        }
    except Exception:
        await db.rollback()
        return {"recommendations": []}


@router.post("/recommendations")
async def create_community_recommendation(
    payload: CommunityRecommendationCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, name = _require_uid(user)
    allowed, block_reason = await check_user_can_post(db, uid)
    if not allowed:
        raise HTTPException(status_code=403, detail=block_reason)

    verdict = evaluate_community_text(f"{payload.recommended_title}\n{payload.reason}", uid)
    if verdict.action == "block":
        raise HTTPException(status_code=400, detail=verdict.reason)

    try:
        ins = await db.execute(
            text(
                """
                INSERT INTO public.community_recommendations (
                    user_id, author_name, source_content_id, source_title,
                    recommended_content_id, recommended_content_type, recommended_title,
                    recommended_poster, reason, mood_tag, status, moderation_reason
                )
                VALUES (
                    CAST(:uid AS uuid), :aname, :scid, :stitle,
                    :rcid, :rctype, :rtitle, :rposter, :reason, :mood, :st, :mreason
                )
                RETURNING id::text, created_at
                """
            ),
            {
                "uid": uid,
                "aname": name,
                "scid": payload.source_content_id,
                "stitle": payload.source_title.strip() if payload.source_title else None,
                "rcid": payload.recommended_content_id,
                "rctype": payload.recommended_content_type,
                "rtitle": payload.recommended_title.strip(),
                "rposter": payload.recommended_poster,
                "reason": payload.reason.strip(),
                "mood": payload.mood_tag.strip().lower(),
                "st": verdict.status,
                "mreason": verdict.reason,
            },
        )
        row = ins.first()
        rec_id = row[0] if row else str(uuid.uuid4())
        if verdict.action == "flag" and verdict.reason:
            await _log_auto_flag_report(db, uid, "recommendation", rec_id, verdict.reason)
        await db.commit()
        return {"ok": True, "id": rec_id, "status": verdict.status, "moderation_notice": verdict.reason}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


# ── 5. Unified Likes & Emoji Reactions ───────────────────────────────────────


@router.post("/reactions")
async def toggle_community_reaction(
    payload: ReactionToggleIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Toggles a like/reaction (like, love, fire, mind_blown, applause, funny, upvote) on any community target."""
    uid, _ = _require_uid(user)
    try:
        exists = (
            await db.execute(
                text(
                    "SELECT 1 FROM public.community_reactions "
                    "WHERE user_id = CAST(:uid AS uuid) AND target_type = :ttype AND target_id = :tid AND reaction_type = :rtype"
                ),
                {"uid": uid, "ttype": payload.target_type, "tid": payload.target_id, "rtype": payload.reaction_type},
            )
        ).first()
        if exists:
            await db.execute(
                text(
                    "DELETE FROM public.community_reactions "
                    "WHERE user_id = CAST(:uid AS uuid) AND target_type = :ttype AND target_id = :tid AND reaction_type = :rtype"
                ),
                {"uid": uid, "ttype": payload.target_type, "tid": payload.target_id, "rtype": payload.reaction_type},
            )
            active = False
            delta = -1
        else:
            await db.execute(
                text(
                    "INSERT INTO public.community_reactions (user_id, target_type, target_id, reaction_type) "
                    "VALUES (CAST(:uid AS uuid), :ttype, :tid, :rtype)"
                ),
                {"uid": uid, "ttype": payload.target_type, "tid": payload.target_id, "rtype": payload.reaction_type},
            )
            active = True
            delta = 1

        # Keep cached counter columns in sync for collections, discussions, and recommendations
        if payload.target_type == "collection" and not payload.target_id.startswith("starter-"):
            await db.execute(
                text("UPDATE public.community_collections SET likes_count = GREATEST(0, likes_count + :d) WHERE id = CAST(:tid AS uuid)"),
                {"d": delta, "tid": payload.target_id},
            )
        elif payload.target_type == "discussion":
            await db.execute(
                text("UPDATE public.community_discussions SET likes_count = GREATEST(0, likes_count + :d) WHERE id = CAST(:tid AS uuid)"),
                {"d": delta, "tid": payload.target_id},
            )
        elif payload.target_type == "recommendation":
            await db.execute(
                text("UPDATE public.community_recommendations SET upvotes_count = GREATEST(0, upvotes_count + :d) WHERE id = CAST(:tid AS uuid)"),
                {"d": delta, "tid": payload.target_id},
            )
        await db.commit()
        return {"ok": True, "active": active, "reaction_type": payload.reaction_type}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/reactions/{target_type}/{target_id}")
async def get_target_reactions(
    target_type: str,
    target_id: str,
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    viewer_id, _ = _uid_and_name(user)
    try:
        res = await db.execute(
            text(
                "SELECT reaction_type, COUNT(*) FROM public.community_reactions "
                "WHERE target_type = :ttype AND target_id = :tid GROUP BY reaction_type"
            ),
            {"ttype": target_type, "tid": target_id},
        )
        counts = {str(r[0]): int(r[1]) for r in res.fetchall()}
        my_reactions: List[str] = []
        if viewer_id:
            m_res = await db.execute(
                text(
                    "SELECT reaction_type FROM public.community_reactions "
                    "WHERE user_id = CAST(:uid AS uuid) AND target_type = :ttype AND target_id = :tid"
                ),
                {"uid": viewer_id, "ttype": target_type, "tid": target_id},
            )
            my_reactions = [str(r[0]) for r in m_res.fetchall()]
        return {"counts": counts, "total": sum(counts.values()), "my_reactions": my_reactions}
    except Exception:
        await db.rollback()
        return {"counts": {}, "total": 0, "my_reactions": []}


# ── 6. Reporting, Blocking & Admin Moderation Queue ──────────────────────────


@router.post("/report")
async def report_community_abuse(
    payload: CommunityReportCreateIn,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Allows any signed-in user to report spam, harassment, hate speech, or unmarked spoilers."""
    uid, _ = _require_uid(user)
    try:
        ins = await db.execute(
            text(
                """
                INSERT INTO public.community_reports (
                    reporter_user_id, target_type, target_id, target_user_id,
                    category, details, auto_flagged, status
                )
                VALUES (
                    CAST(:uid AS uuid), :ttype, :tid,
                    CASE WHEN :tuid IS NULL THEN NULL ELSE CAST(:tuid AS uuid) END,
                    :cat, :details, FALSE, 'open'
                )
                RETURNING id::text
                """
            ),
            {
                "uid": uid,
                "ttype": payload.target_type,
                "tid": payload.target_id,
                "tuid": payload.target_user_id,
                "cat": payload.category,
                "details": payload.details.strip(),
            },
        )
        rid = ins.scalar()
        await db.commit()
        return {"ok": True, "report_id": rid, "message": "Thank you. Our moderation team has received your report."}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/block/{target_user_id}")
async def block_community_user(
    target_user_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    if uid == target_user_id:
        raise HTTPException(status_code=400, detail="You cannot block yourself.")
    try:
        await db.execute(
            text(
                "INSERT INTO public.user_blocks (blocker_id, blocked_id) "
                "VALUES (CAST(:me AS uuid), CAST(:tgt AS uuid)) ON CONFLICT DO NOTHING"
            ),
            {"me": uid, "tgt": target_user_id},
        )
        await db.execute(
            text("DELETE FROM public.user_follows WHERE follower_id = CAST(:me AS uuid) AND following_id = CAST(:tgt AS uuid)"),
            {"me": uid, "tgt": target_user_id},
        )
        await db.commit()
        return {"ok": True, "blocked": True, "target_user_id": target_user_id}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.delete("/block/{target_user_id}")
async def unblock_community_user(
    target_user_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid, _ = _require_uid(user)
    try:
        await db.execute(
            text("DELETE FROM public.user_blocks WHERE blocker_id = CAST(:me AS uuid) AND blocked_id = CAST(:tgt AS uuid)"),
            {"me": uid, "tgt": target_user_id},
        )
        await db.commit()
        return {"ok": True, "blocked": False}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/admin/moderation-queue", dependencies=[Depends(RoleChecker(ADMIN_MOD_ROLES))])
async def admin_list_community_moderation_queue(
    status_filter: str = Query(default="open"),
    limit: int = Query(default=100, ge=1, le=200),
    db: AsyncSession = Depends(get_db),
):
    """Admin CMS queue of user-reported & auto-flagged collections, discussions, replies, recommendations & abuse."""
    try:
        res = await db.execute(
            text(
                """
                SELECT r.id::text, r.target_type, r.target_id, r.target_user_id::text,
                       r.category, r.details, r.auto_flagged, r.status,
                       r.resolution_notes, r.created_at,
                       COALESCE(p.username, split_part(p.email, '@', 1), 'User') AS reporter_name
                FROM public.community_reports r
                LEFT JOIN public.profiles p ON p.id = r.reporter_user_id
                WHERE (:st = 'all' OR r.status = :st)
                ORDER BY r.auto_flagged DESC, r.created_at DESC
                LIMIT :lim
                """
            ),
            {"st": status_filter, "lim": limit},
        )
        items = [
            {
                "id": r[0],
                "target_type": r[1],
                "target_id": r[2],
                "target_user_id": r[3],
                "category": r[4],
                "details": r[5],
                "auto_flagged": bool(r[6]),
                "status": r[7],
                "resolution_notes": r[8],
                "created_at": r[9].isoformat() if hasattr(r[9], "isoformat") else str(r[9]),
                "reporter_name": r[10],
            }
            for r in res.fetchall()
        ]
        return {"available": True, "items": items}
    except Exception:
        await db.rollback()
        return {"available": False, "items": []}


@router.post("/admin/moderation/{report_id}/resolve", dependencies=[Depends(RoleChecker(ADMIN_MOD_ROLES))])
async def admin_resolve_community_report(
    report_id: str,
    payload: ModerationResolveIn,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Resolves a community moderation report and updates target visibility atomically."""
    admin_uid = str(admin.get("sub") or "")
    try:
        rep = (
            await db.execute(
                text("SELECT target_type, target_id FROM public.community_reports WHERE id = CAST(:rid AS uuid)"),
                {"rid": report_id},
            )
        ).first()
        if not rep:
            raise HTTPException(status_code=404, detail="Moderation report not found")

        target_type, target_id = str(rep[0]), str(rep[1])
        table_map = {
            "collection": "public.community_collections",
            "discussion": "public.community_discussions",
            "reply": "public.community_discussion_replies",
            "recommendation": "public.community_recommendations",
        }
        status_map = {
            "approve": ("dismissed", "visible"),
            "dismiss": ("dismissed", None),
            "hide": ("resolved_hidden", "hidden"),
            "remove": ("resolved_removed", "deleted"),
        }
        new_report_status, new_target_status = status_map[payload.action]

        if new_target_status and target_type in table_map:
            tbl = table_map[target_type]
            await db.execute(
                text(f"UPDATE {tbl} SET status = :st, moderation_reason = :notes WHERE id = CAST(:tid AS uuid)"),
                {"st": new_target_status, "notes": payload.resolution_notes or f"Moderator action: {payload.action}", "tid": target_id},
            )

        await db.execute(
            text(
                """
                UPDATE public.community_reports
                SET status = :rst,
                    resolution_notes = :notes,
                    resolved_by = CASE WHEN :aid = '' THEN NULL ELSE CAST(:aid AS uuid) END,
                    resolved_at = NOW()
                WHERE id = CAST(:rid AS uuid)
                """
            ),
            {"rst": new_report_status, "notes": payload.resolution_notes or "", "aid": admin_uid, "rid": report_id},
        )
        await db.commit()
        return {"ok": True, "report_id": report_id, "status": new_report_status, "target_status": new_target_status}
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))
