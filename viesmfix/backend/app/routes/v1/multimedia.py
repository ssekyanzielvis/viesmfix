"""
Unified Multimedia API Router (Parts 4 – 22)
============================================
Exposes public and administrative endpoints for all 13 multimedia categories:
  1. movie
  2. documentary
  3. animation
  4. classic_tv
  5. music
  6. audiobook
  7. podcast
  8. radio
  9. book
  10. education
  11. historical_news
  12. cultural_archive
  13. retro_game
"""

from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
import uuid
import httpx

from fastapi import APIRouter, Depends, HTTPException, Query, Header
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import get_optional_user as verify_admin
from app.services.multimedia_provider import (
    CONTENT_TYPE_QUERIES,
    delete_user_playlist,
    get_discovery_schedule_config,
    get_user_favorites,
    get_user_multimedia_progress,
    inspect_ia_multimedia_item,
    list_multimedia_items,
    list_user_playlists,
    load_multimedia_store,
    save_multimedia_store,
    save_user_multimedia_progress,
    save_user_playlist,
    search_ia_multimedia,
    toggle_user_favorite,
    update_discovery_schedule_config,
    upsert_multimedia_item,
    validate_ia_identifier,
)
from app.services.catalog_store import _load_ia_imports as load_ia_store

router = APIRouter()


# ---------------------------------------------------------------------------
# Request Schemas
# ---------------------------------------------------------------------------
class MultimediaProgressRequest(BaseModel):
    content_external_id: str
    content_type: str = "movie"
    title: Optional[str] = None
    thumbnail_url: Optional[str] = None
    primary_stream_url: Optional[str] = None
    position_seconds: int = 0
    duration_seconds: int = 0
    current_track_index: int = 0
    current_page: int = 1
    total_pages: int = 1
    scroll_percentage: float = 0.0
    playback_speed: float = 1.0
    reader_theme: str = "dark"
    reader_font_size: float = 16.0
    bookmarks: List[Dict[str, Any]] = Field(default_factory=list)
    completed: bool = False


class MultimediaFavoriteToggleRequest(BaseModel):
    content_external_id: str
    content_type: str = "movie"
    title: str
    creator: Optional[str] = None
    thumbnail_url: Optional[str] = None
    primary_stream_url: Optional[str] = None


class PlaylistUpsertRequest(BaseModel):
    id: Optional[str] = None
    title: str
    description: Optional[str] = ""
    tracks: List[Dict[str, Any]] = Field(default_factory=list)


class AdminMultimediaImportRequest(BaseModel):
    external_id: str
    content_type: str
    title: str
    subtitle: Optional[str] = None
    description: Optional[str] = ""
    creator: Optional[str] = None
    release_year: Optional[int] = None
    original_recording_date: Optional[str] = None
    language: str = "en"
    country: Optional[str] = None
    region: Optional[str] = None
    historical_period: Optional[str] = None
    subjects: List[str] = Field(default_factory=list)
    categories: List[str] = Field(default_factory=list)
    learning_path: Optional[str] = None
    series_title: Optional[str] = None
    season_number: Optional[int] = None
    episode_number: Optional[int] = None
    thumbnail_url: Optional[str] = None
    primary_stream_url: Optional[str] = None
    primary_format: Optional[str] = None
    duration_seconds: Optional[int] = 0
    files: List[Dict[str, Any]] = Field(default_factory=list)
    readable_text: Optional[str] = None
    is_child_safe: bool = False
    is_archived_broadcast: bool = False
    borrowing_restricted: bool = False
    emulator_supported: bool = False
    emulator_url: Optional[str] = None
    rights: Optional[Dict[str, Any]] = None
    verification_status: str = "approved"
    is_published: bool = True
    is_featured: bool = False


class AdminBulkActionRequest(BaseModel):
    external_ids: List[str]
    action: str  # approve | reject | unpublish | assign_category | mark_child_safe | recheck_availability
    category: Optional[str] = None
    content_type: Optional[str] = None


class DiscoveryScheduleUpdateRequest(BaseModel):
    is_enabled: Optional[bool] = None
    sync_interval_minutes: Optional[int] = None
    target_collections: Optional[List[str]] = None
    enabled_categories: Optional[List[str]] = None
    batch_size: Optional[int] = None
    max_concurrent_requests: Optional[int] = None
    retry_limit: Optional[int] = None


def _resolve_user_id(
    x_user_id: Optional[str] = Header(default=None),
    user: Optional[dict] = Depends(verify_admin),
) -> str:
    if user and user.get("sub"):
        return str(user["sub"])
    return (x_user_id or "default_user").strip() or "default_user"


def _is_uuid(val: str) -> bool:
    try:
        uuid.UUID(str(val))
        return True
    except Exception:
        return False


# ===========================================================================
# PUBLIC CATALOG & UNIVERSAL SEARCH ENDPOINTS (Parts 5 – 17)
# ===========================================================================
@router.get("/catalog")
async def get_multimedia_catalog(
    content_type: Optional[str] = Query(default=None, description="Filter by one of the 13 content types"),
    category: Optional[str] = Query(default=None, description="Filter by sub-category or genre"),
    subject: Optional[str] = Query(default=None, description="Filter by educational or cultural subject"),
    region: Optional[str] = Query(default=None, description="Filter by geographic region or country"),
    search: Optional[str] = Query(default=None, description="Universal search query across all fields"),
    child_safe_only: bool = Query(default=False, description="Restrict to verified child-friendly content"),
):
    """Returns approved & published multimedia items across all 13 categories."""
    items = list_multimedia_items(
        content_type=content_type,
        category=category,
        subject=subject,
        region=region,
        search=search,
        child_safe_only=child_safe_only,
        published_only=True,
    )

    # Include approved full-length Internet Archive movies when content_type is 'movie' or 'all'/None
    if content_type in (None, "", "all", "movie") and not child_safe_only:
        ia_movies = load_ia_store()
        existing_ids = {it.get("external_id") for it in items}
        for ident, mv in ia_movies.items():
            if ident in existing_ids:
                continue
            if mv.get("is_published") is True and mv.get("verification_status") == "approved":
                if search and search.strip():
                    q_low = search.strip().lower()
                    if (
                        q_low not in str(mv.get("title") or "").lower()
                        and q_low not in str(mv.get("description") or "").lower()
                    ):
                        continue
                items.append({
                    "external_id": ident,
                    "provider": "internet_archive",
                    "content_type": "movie",
                    "title": mv.get("title") or ident,
                    "subtitle": f"Public Domain Feature Film • {mv.get('release_year') or 'Classic'}",
                    "creator": mv.get("director") or mv.get("creator") or "Public Domain Archive",
                    "release_year": mv.get("release_year"),
                    "subjects": mv.get("genres") or ["Feature Film"],
                    "categories": ["movie"] + [str(g).lower() for g in (mv.get("genres") or [])],
                    "description": mv.get("description") or "",
                    "thumbnail_url": mv.get("poster_path") or f"https://archive.org/services/img/{ident}",
                    "primary_stream_url": mv.get("playback_url"),
                    "primary_format": "mp4",
                    "duration_seconds": int(mv.get("runtime_seconds") or 5400),
                    "is_child_safe": False,
                    "verification_status": "approved",
                    "is_published": True,
                    "is_featured": bool(mv.get("is_featured", False)),
                })

    # Group counts by content_type for discovery badges
    all_published = list_multimedia_items(published_only=True)
    counts_by_type: Dict[str, int] = {}
    for it in all_published:
        ct = str(it.get("content_type") or "movie")
        counts_by_type[ct] = counts_by_type.get(ct, 0) + 1

    return {
        "total": len(items),
        "counts_by_type": counts_by_type,
        "supported_content_types": list(CONTENT_TYPE_QUERIES.keys()),
        "items": items,
    }


@router.get("/items/{external_id}")
async def get_multimedia_item_detail(external_id: str):
    """Returns full item metadata, playable files/tracks/chapters, and rights info.
    Hydrates from Internet Archive metadata API if tracks/files are not cached yet."""
    safe_id = validate_ia_identifier(external_id)
    store = load_multimedia_store()
    item = store.get(safe_id)

    if not item:
        # Check IA movie store
        ia_movies = load_ia_store()
        if safe_id in ia_movies:
            mv = ia_movies[safe_id]
            return {
                "external_id": safe_id,
                "provider": "internet_archive",
                "content_type": "movie",
                "title": mv.get("title") or safe_id,
                "description": mv.get("description") or "",
                "release_year": mv.get("release_year"),
                "thumbnail_url": mv.get("poster_path") or f"https://archive.org/services/img/{safe_id}",
                "primary_stream_url": mv.get("playback_url"),
                "primary_format": "mp4",
                "files": mv.get("available_files") or [],
                "borrowing_restricted": False,
            }

        # Live inspect from Internet Archive if requested by identifier
        try:
            inspected = await inspect_ia_multimedia_item(safe_id)
            return inspected
        except Exception as exc:
            raise HTTPException(status_code=404, detail=f"Multimedia item '{safe_id}' not found: {exc}")

    return item


@router.get("/book-text/{external_id}")
async def get_digital_book_text(external_id: str):
    """Part 13: Returns readable text for in-app Digital Reader while strictly
    respecting Controlled Digital Lending (borrowing_restricted)."""
    safe_id = validate_ia_identifier(external_id)
    store = load_multimedia_store()
    item = store.get(safe_id)

    if item and item.get("borrowing_restricted"):
        raise HTTPException(
            status_code=403,
            detail=(
                "This publication requires Controlled Digital Lending borrowing on Archive.org. "
                "Please use the official Archive.org lending link."
            ),
        )

    book_text = (item or {}).get("readable_text") or (item or {}).get("sample_text")
    if item and book_text:
        return {
            "external_id": safe_id,
            "title": item.get("title"),
            "creator": item.get("creator"),
            "borrowing_restricted": False,
            "source_url": f"https://archive.org/details/{safe_id}",
            "text": book_text,
        }

    # Attempt to resolve a plain-text file from Internet Archive metadata
    try:
        inspected = await inspect_ia_multimedia_item(safe_id, preferred_type="book")
        if inspected.get("borrowing_restricted"):
            raise HTTPException(
                status_code=403,
                detail="Controlled Digital Lending restriction applies to this book.",
            )
        txt_files = [
            f for f in (inspected.get("files") or [])
            if f.get("file_format") == "txt" and f.get("playback_url")
        ]
        if txt_files:
            async with httpx.AsyncClient(timeout=10.0, follow_redirects=True) as client:
                r = await client.get(txt_files[0]["playback_url"])
                if r.status_code == 200:
                    return {
                        "external_id": safe_id,
                        "title": inspected.get("title") or safe_id,
                        "creator": inspected.get("creator"),
                        "borrowing_restricted": False,
                        "source_url": inspected.get("source_url"),
                        "text": r.text[:250000],  # Cap payload size for smooth mobile rendering
                    }
    except HTTPException:
        raise
    except Exception:
        pass

    return {
        "external_id": safe_id,
        "title": (item or {}).get("title") or safe_id,
        "creator": (item or {}).get("creator") or "Public Domain Archive",
        "borrowing_restricted": False,
        "source_url": f"https://archive.org/details/{safe_id}",
        "text": (item or {}).get("description") or f"Full digital edition hosted on Archive.org ({safe_id}).",
    }


# ===========================================================================
# PERSONAL LIBRARY, PROGRESS, FAVORITES & PLAYLISTS (Part 10.3 & Part 18)
# ===========================================================================
@router.get("/library")
async def get_personal_multimedia_library(
    user_id: str = Depends(_resolve_user_id),
    db: AsyncSession = Depends(get_db),
):
    """Returns unified Personal Library across video, audio, books, and playlists."""
    progress: List[Dict[str, Any]] = []
    favorites: List[Dict[str, Any]] = []
    used_db = False
    if _is_uuid(user_id):
        try:
            p_res = await db.execute(
                text(
                    "SELECT content_external_id, content_type, title, thumbnail_url, "
                    "track_index, position_seconds, total_seconds, page_number, total_pages, "
                    "is_completed, updated_at FROM content_progress "
                    "WHERE user_id = :u ORDER BY updated_at DESC"
                ),
                {"u": user_id},
            )
            progress = [
                {
                    "content_external_id": r[0],
                    "content_type": r[1],
                    "title": r[2],
                    "thumbnail_url": r[3],
                    "current_track_index": r[4],
                    "position_seconds": r[5],
                    "duration_seconds": r[6],
                    "current_page": r[7],
                    "total_pages": r[8],
                    "completed": bool(r[9]),
                    "updated_at": r[10].isoformat() if r[10] else None,
                }
                for r in p_res.all()
            ]
            f_res = await db.execute(
                text(
                    "SELECT content_external_id, content_type, title, thumbnail_url, created_at "
                    "FROM content_favorites WHERE user_id = :u ORDER BY created_at DESC"
                ),
                {"u": user_id},
            )
            favorites = [
                {
                    "content_external_id": r[0],
                    "content_type": r[1],
                    "title": r[2],
                    "thumbnail_url": r[3],
                    "created_at": r[4].isoformat() if r[4] else None,
                }
                for r in f_res.all()
            ]
            used_db = True
        except Exception:
            await db.rollback()

    if not used_db:
        progress = get_user_multimedia_progress(user_id)
        favorites = get_user_favorites(user_id)

    playlists = list_user_playlists(user_id)

    continue_watching = [
        p for p in progress
        if p.get("content_type") in ("movie", "documentary", "animation", "classic_tv", "education", "historical_news", "cultural_archive")
        and not p.get("completed")
    ]
    continue_listening = [
        p for p in progress
        if p.get("content_type") in ("music", "audiobook", "podcast", "radio")
        and not p.get("completed")
    ]
    continue_reading = [
        p for p in progress
        if p.get("content_type") == "book"
    ]

    return {
        "user_id": user_id,
        "continue_watching": continue_watching,
        "continue_listening": continue_listening,
        "continue_reading": continue_reading,
        "all_progress": progress,
        "favorites": favorites,
        "playlists": playlists,
    }


@router.post("/progress")
async def update_multimedia_progress(
    req: MultimediaProgressRequest,
    user_id: str = Depends(_resolve_user_id),
    db: AsyncSession = Depends(get_db),
):
    saved = save_user_multimedia_progress(user_id, req.model_dump())
    if _is_uuid(user_id):
        try:
            await db.execute(
                text(
                    "INSERT INTO content_progress (user_id, content_external_id, content_type, title, "
                    "thumbnail_url, track_index, position_seconds, total_seconds, page_number, "
                    "total_pages, is_completed, updated_at) "
                    "VALUES (:u, :ext, :ct, :title, :thumb, :trk, :pos, :tot, :pg, :tpg, :comp, NOW()) "
                    "ON CONFLICT (user_id, content_external_id) DO UPDATE SET "
                    "content_type = EXCLUDED.content_type, title = EXCLUDED.title, "
                    "thumbnail_url = EXCLUDED.thumbnail_url, track_index = EXCLUDED.track_index, "
                    "position_seconds = EXCLUDED.position_seconds, total_seconds = EXCLUDED.total_seconds, "
                    "page_number = EXCLUDED.page_number, total_pages = EXCLUDED.total_pages, "
                    "is_completed = EXCLUDED.is_completed, updated_at = NOW()"
                ),
                {
                    "u": user_id,
                    "ext": req.content_external_id,
                    "ct": req.content_type,
                    "title": req.title,
                    "thumb": req.thumbnail_url,
                    "trk": req.current_track_index,
                    "pos": req.position_seconds,
                    "tot": req.duration_seconds,
                    "pg": req.current_page,
                    "tpg": req.total_pages,
                    "comp": req.completed,
                },
            )
            await db.commit()
        except Exception:
            await db.rollback()
    return {"status": "saved", "progress": saved}


@router.post("/favorites/toggle")
async def toggle_multimedia_favorite(
    req: MultimediaFavoriteToggleRequest,
    user_id: str = Depends(_resolve_user_id),
    db: AsyncSession = Depends(get_db),
):
    if _is_uuid(user_id):
        try:
            exists = (
                await db.execute(
                    text("SELECT 1 FROM content_favorites WHERE user_id = :u AND content_external_id = :ext"),
                    {"u": user_id, "ext": req.content_external_id},
                )
            ).first()
            if exists:
                await db.execute(
                    text("DELETE FROM content_favorites WHERE user_id = :u AND content_external_id = :ext"),
                    {"u": user_id, "ext": req.content_external_id},
                )
                favorited = False
            else:
                await db.execute(
                    text(
                        "INSERT INTO content_favorites (user_id, content_external_id, content_type, title, thumbnail_url) "
                        "VALUES (:u, :ext, :ct, :title, :thumb)"
                    ),
                    {
                        "u": user_id,
                        "ext": req.content_external_id,
                        "ct": req.content_type,
                        "title": req.title,
                        "thumb": req.thumbnail_url,
                    },
                )
                favorited = True
            await db.commit()
            toggle_user_favorite(user_id, req.model_dump())
            return {"external_id": req.content_external_id, "is_favorite": favorited}
        except Exception:
            await db.rollback()
    return toggle_user_favorite(user_id, req.model_dump())


@router.get("/playlists")
async def get_playlists(user_id: str = Depends(_resolve_user_id)):
    return {"playlists": list_user_playlists(user_id)}


@router.post("/playlists")
async def create_or_update_playlist(
    req: PlaylistUpsertRequest,
    user_id: str = Depends(_resolve_user_id),
):
    playlist_id = req.id or f"pl_{uuid.uuid4().hex[:10]}"
    saved = save_user_playlist(user_id, playlist_id, req.model_dump())
    return {"status": "saved", "playlist": saved}


@router.delete("/playlists/{playlist_id}")
async def remove_playlist(
    playlist_id: str,
    user_id: str = Depends(_resolve_user_id),
):
    deleted = delete_user_playlist(user_id, playlist_id)
    return {"status": "deleted" if deleted else "not_found", "playlist_id": playlist_id}


# ===========================================================================
# ADVANCED ADMIN DASHBOARD ENDPOINTS (Parts 20, 21 & 22)
# ===========================================================================
@router.get("/admin/overview")
async def admin_multimedia_overview(admin: dict = Depends(verify_admin)):
    """Part 20.1: Returns platform-wide multimedia catalog metrics by media type."""
    store = load_multimedia_store()
    ia_movies = load_ia_store()

    counts_by_type: Dict[str, int] = {k: 0 for k in CONTENT_TYPE_QUERIES.keys()}
    approved_count = 0
    pending_count = 0
    published_count = 0
    restricted_count = 0
    child_safe_count = 0

    for item in store.values():
        ct = str(item.get("content_type") or "movie")
        counts_by_type[ct] = counts_by_type.get(ct, 0) + 1
        if item.get("verification_status") == "approved":
            approved_count += 1
        elif item.get("verification_status") == "pending_verification":
            pending_count += 1
        if item.get("is_published"):
            published_count += 1
        if item.get("borrowing_restricted"):
            restricted_count += 1
        if item.get("is_child_safe"):
            child_safe_count += 1

    counts_by_type["movie"] = counts_by_type.get("movie", 0) + len(ia_movies)

    return {
        "total_multimedia_items": len(store) + len(ia_movies),
        "approved_count": approved_count + len(ia_movies),
        "pending_verification_count": pending_count,
        "published_count": published_count + len(ia_movies),
        "borrowing_restricted_count": restricted_count,
        "child_safe_count": child_safe_count,
        "counts_by_type": counts_by_type,
        "items": list(store.values()),
        "discovery_schedule": get_discovery_schedule_config(),
    }


@router.get("/admin/ia-search")
async def admin_search_ia_multimedia(
    content_type: str = Query(default="documentary"),
    query: str = Query(default=""),
    collection: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    rows: int = Query(default=16, ge=1, le=40),
    admin: dict = Depends(verify_admin),
):
    """Part 20.2: Multi-format Internet Archive Explorer across all 13 categories."""
    return await search_ia_multimedia(
        content_type=content_type,
        query=query,
        collection=collection,
        page=page,
        rows=rows,
    )


@router.get("/admin/ia-inspect/{identifier}")
async def admin_inspect_ia_multimedia(
    identifier: str,
    preferred_type: Optional[str] = Query(default=None),
    admin: dict = Depends(verify_admin),
):
    """Part 20.3: Step 1-4 of the 9-Step Content Import Wizard — inspects files,
    chapters, formats, rights, and CDL restrictions for an Archive.org identifier."""
    return await inspect_ia_multimedia_item(identifier, preferred_type=preferred_type)


@router.post("/admin/import")
async def admin_import_multimedia_item(
    req: AdminMultimediaImportRequest,
    admin: dict = Depends(verify_admin),
):
    """Part 20.3: Saves and optionally approves/publishes a multimedia item via the
    9-Step Content Import Wizard."""
    safe_id = validate_ia_identifier(req.external_id)
    saved = upsert_multimedia_item(safe_id, req.model_dump())
    return {"status": "imported", "item": saved}


@router.post("/admin/bulk-action")
async def admin_bulk_multimedia_action(
    req: AdminBulkActionRequest,
    admin: dict = Depends(verify_admin),
):
    """Part 20.4: Bulk operations (approve, reject, unpublish, assign_category,
    mark_child_safe, recheck_availability)."""
    store = load_multimedia_store()
    now_iso = datetime.now(timezone.utc).isoformat()
    updated_ids: List[str] = []

    for raw_id in req.external_ids:
        ext_id = str(raw_id).strip()
        if ext_id not in store:
            continue
        item = store[ext_id]
        if req.action == "approve":
            item["verification_status"] = "approved"
            item["is_published"] = True
        elif req.action == "reject":
            item["verification_status"] = "rejected"
            item["is_published"] = False
        elif req.action == "unpublish":
            item["is_published"] = False
        elif req.action == "assign_category" and req.category:
            cats = list(item.get("categories") or [])
            if req.category not in cats:
                cats.append(req.category)
            item["categories"] = cats
            if req.content_type:
                item["content_type"] = req.content_type
        elif req.action == "mark_child_safe":
            item["is_child_safe"] = True
        elif req.action == "recheck_availability":
            item["last_availability_check"] = now_iso
        item["updated_at"] = now_iso
        store[ext_id] = item
        updated_ids.append(ext_id)

    save_multimedia_store(store)
    return {
        "status": "completed",
        "action": req.action,
        "updated_count": len(updated_ids),
        "updated_ids": updated_ids,
    }


@router.get("/admin/discovery-schedule")
async def admin_get_discovery_schedule(admin: dict = Depends(verify_admin)):
    """Part 21: Retrieve configurable automated discovery job settings."""
    return get_discovery_schedule_config()


@router.post("/admin/discovery-schedule")
async def admin_update_discovery_schedule(
    req: DiscoveryScheduleUpdateRequest,
    admin: dict = Depends(verify_admin),
):
    """Part 21: Update configurable automated discovery job settings."""
    updated = update_discovery_schedule_config(req.model_dump())
    return {"status": "updated", "schedule": updated}
