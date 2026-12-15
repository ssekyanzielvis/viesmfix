"""Admin CMS routes for Series Management, Bulk Episode Uploading,
Cloudflare Direct-Upload Orchestration, TMDB TV Metadata Import, and Analytics.
"""

from __future__ import annotations

import asyncio
import os
import re
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Request
from pydantic import BaseModel, Field

from app.core.config import settings
from app.core.security import RoleChecker, get_current_user
from app.services import series_store, tmdb_service
from app.services.cloudflare import CloudflareService

router = APIRouter()

_TMDB_BASE = "https://api.themoviedb.org/3"
_TMDB_IMG = "https://image.tmdb.org/t/p"
_ADMIN_DEPS = [Depends(RoleChecker(["super_admin", "content_admin"]))]


# ── Pydantic Schemas ──────────────────────────────────────────────────────────

class SeriesCreateIn(BaseModel):
    title: str
    tagline: Optional[str] = ""
    description: Optional[str] = ""
    poster_url: Optional[str] = ""
    background_url: Optional[str] = ""
    trailer_url: Optional[str] = ""
    genres: List[str] = Field(default_factory=list)
    languages: List[str] = Field(default_factory=lambda: ["English"])
    language: Optional[str] = "English"
    country: Optional[str] = "US"
    release_year: Optional[int] = None
    first_air_date: Optional[str] = None
    last_air_date: Optional[str] = None
    status: Optional[str] = "Returning Series"
    in_production: bool = True
    cast_crew: List[Dict[str, Any]] = Field(default_factory=list)
    content_rating: Optional[str] = "TV-14"
    content_kind: str = "series"  # 'series' | 'multipart_movie'
    content_type: Optional[str] = None  # 'tv_series' | 'miniseries' | 'animated_series' | 'anime_series' | 'documentary_series' | 'multipart_content' | 'tv_special'
    streaming_quality: Optional[str] = "HD"
    tmdb_id: Optional[int] = None
    is_featured: bool = False
    is_premium: bool = False
    is_published: bool = False
    rights_verified: bool = True


class SeriesUpdateIn(BaseModel):
    title: Optional[str] = None
    tagline: Optional[str] = None
    description: Optional[str] = None
    poster_url: Optional[str] = None
    background_url: Optional[str] = None
    trailer_url: Optional[str] = None
    genres: Optional[List[str]] = None
    languages: Optional[List[str]] = None
    language: Optional[str] = None
    country: Optional[str] = None
    release_year: Optional[int] = None
    first_air_date: Optional[str] = None
    last_air_date: Optional[str] = None
    status: Optional[str] = None
    in_production: Optional[bool] = None
    cast_crew: Optional[List[Dict[str, Any]]] = None
    content_rating: Optional[str] = None
    content_kind: Optional[str] = None
    content_type: Optional[str] = None
    streaming_quality: Optional[str] = None
    admin_locked_fields: Optional[List[str]] = None
    is_featured: Optional[bool] = None
    is_premium: Optional[bool] = None
    is_published: Optional[bool] = None
    is_archived: Optional[bool] = None
    rights_verified: Optional[bool] = None


class SeasonCreateIn(BaseModel):
    season_number: int = Field(ge=0)
    title: Optional[str] = None
    description: Optional[str] = ""
    poster_url: Optional[str] = ""
    air_date: Optional[str] = None
    tmdb_season_id: Optional[int] = None


class SeasonUpdateIn(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    poster_url: Optional[str] = None
    air_date: Optional[str] = None
    is_published: Optional[bool] = None


class PublishToggleIn(BaseModel):
    publish: bool = True


class EpisodeCreateIn(BaseModel):
    episode_number: int = Field(ge=1)
    title: str
    description: Optional[str] = ""
    duration: Optional[int] = None
    thumbnail_url: Optional[str] = ""
    still_url: Optional[str] = ""
    video_url: Optional[str] = ""
    air_date: Optional[str] = None
    production_code: Optional[str] = ""
    intro_start_sec: Optional[int] = None
    intro_end_sec: Optional[int] = None
    recap_start_sec: Optional[int] = None
    recap_end_sec: Optional[int] = None
    credits_start_sec: Optional[int] = None
    availability_override: Optional[str] = "auto"
    release_scheduled_at: Optional[str] = None
    upload_status: Optional[str] = "draft"
    rights_verified: bool = True
    is_premium: bool = False


class EpisodeUpdateIn(BaseModel):
    episode_number: Optional[int] = Field(default=None, ge=1)
    title: Optional[str] = None
    description: Optional[str] = None
    duration: Optional[int] = None
    thumbnail_url: Optional[str] = None
    still_url: Optional[str] = None
    video_url: Optional[str] = None
    air_date: Optional[str] = None
    production_code: Optional[str] = None
    intro_start_sec: Optional[int] = None
    intro_end_sec: Optional[int] = None
    recap_start_sec: Optional[int] = None
    recap_end_sec: Optional[int] = None
    credits_start_sec: Optional[int] = None
    availability_override: Optional[str] = None
    release_scheduled_at: Optional[str] = None
    upload_status: Optional[str] = None
    rights_verified: Optional[bool] = None
    is_premium: Optional[bool] = None


class SubtitleTrackItem(BaseModel):
    id: Optional[str] = None
    language_code: str = "en"
    language_label: str = "English"
    format: str = "vtt"
    subtitle_url: str
    is_default: bool = False


class SubtitlesUpdateIn(BaseModel):
    subtitles: List[SubtitleTrackItem] = Field(default_factory=list)


class AudioTrackItem(BaseModel):
    id: Optional[str] = None
    language_code: str = "en"
    language_label: str = "English"
    channel_layout: str = "2.0"
    codec: str = "aac"
    is_default: bool = True


class AudioTracksUpdateIn(BaseModel):
    audio_tracks: List[AudioTrackItem] = Field(default_factory=list)


class SkipMarkersUpdateIn(BaseModel):
    intro_start_sec: Optional[int] = None
    intro_end_sec: Optional[int] = None
    recap_start_sec: Optional[int] = None
    recap_end_sec: Optional[int] = None
    credits_start_sec: Optional[int] = None


class AttachMediaIn(BaseModel):
    video_url: Optional[str] = None
    cloudflare_uid: Optional[str] = None
    r2_object_key: Optional[str] = None
    quality: str = "1080p"
    duration_seconds: Optional[int] = None


class EpisodeReorderIn(BaseModel):
    episode_ids: List[int]
    renumber: bool = False


class ParseFilenamesIn(BaseModel):
    filenames: List[str]
    season_id: Optional[int] = None


class BulkUploadFileItem(BaseModel):
    filename: str
    content_type: str = "video/mp4"
    size_bytes: Optional[int] = None
    episode_number: int = Field(ge=1)
    title: str
    description: Optional[str] = ""
    duration: Optional[int] = None
    thumbnail_url: Optional[str] = ""
    air_date: Optional[str] = None
    rights_verified: bool = True
    sort_order: Optional[int] = None


class BulkUploadInitIn(BaseModel):
    files: List[BulkUploadFileItem]
    overwrite_duplicates: bool = False
    preferred_provider: Optional[str] = None  # 'cloudflare_stream' | 'cloudflare_r2' | 'local'


class SessionStatusUpdateIn(BaseModel):
    status: str  # 'uploading' | 'uploaded' | 'processing' | 'ready' | 'failed' | 'cancelled'
    stream_url: Optional[str] = None
    hls_url: Optional[str] = None
    duration_seconds: Optional[int] = None
    error_message: Optional[str] = None


class TMDBEpisodeImportItem(BaseModel):
    episode_number: int
    title: str
    description: Optional[str] = ""
    thumbnail_url: Optional[str] = ""
    air_date: Optional[str] = None
    duration: Optional[int] = None
    tmdb_episode_id: Optional[int] = None


class TMDBImportIn(BaseModel):
    tmdb_id: int
    title: Optional[str] = None
    description: Optional[str] = None
    poster_url: Optional[str] = None
    background_url: Optional[str] = None
    genres: Optional[List[str]] = None
    languages: Optional[List[str]] = None
    release_year: Optional[int] = None
    cast_crew: Optional[List[Dict[str, Any]]] = None
    content_rating: Optional[str] = None
    season_number: Optional[int] = None
    season_title: Optional[str] = None
    season_description: Optional[str] = None
    season_poster_url: Optional[str] = None
    episodes: List[TMDBEpisodeImportItem] = Field(default_factory=list)


# ── Helper: Select Upload Provider & Generate Direct URL ──────────────────────

async def _provision_episode_upload(
    *,
    request: Request,
    episode_id: int,
    filename: str,
    content_type: str,
    size_bytes: Optional[int],
    preferred_provider: Optional[str],
) -> Dict[str, Any]:
    stream_configured = (
        bool(settings.CLOUDFLARE_ACCOUNT_ID)
        and bool(settings.CLOUDFLARE_STREAM_TOKEN)
        and settings.CLOUDFLARE_STREAM_TOKEN != "mock"
    )
    r2_configured = (
        bool(settings.CLOUDFLARE_ACCOUNT_ID)
        and bool(settings.CLOUDFLARE_R2_ACCESS_KEY)
        and bool(settings.CLOUDFLARE_R2_SECRET_KEY)
        and settings.CLOUDFLARE_R2_ACCESS_KEY != "mock"
    )

    chosen = preferred_provider
    if not chosen:
        if stream_configured:
            chosen = "cloudflare_stream"
        elif r2_configured:
            chosen = "cloudflare_r2"
        else:
            chosen = "local"

    if chosen == "cloudflare_stream" and stream_configured:
        cf = await CloudflareService.create_direct_upload(
            movie_id=episode_id,
            upload_session_id=f"ep-{episode_id}",
        )
        return {
            "provider": "cloudflare_stream",
            "upload_url": cf["upload_url"],
            "cloudflare_uid": cf.get("uid"),
            "r2_object_key": None,
            "stream_url": None,
        }

    if chosen == "cloudflare_r2" and r2_configured:
        safe_name = re.sub(r"[^a-zA-Z0-9._-]", "_", os.path.basename(filename))
        key = f"episodes/{episode_id}/{safe_name}"
        put_url = await CloudflareService.get_r2_signed_url(key, expires_in=3600, method="PUT")
        get_url = await CloudflareService.get_r2_signed_url(key, expires_in=86400, method="GET")
        return {
            "provider": "cloudflare_r2",
            "upload_url": put_url,
            "cloudflare_uid": None,
            "r2_object_key": key,
            "stream_url": get_url,
        }

    # Local direct upload fallback (works cleanly in dev/offline mode without routing through JSON body)
    base_url = str(request.base_url).rstrip("/")
    return {
        "provider": "local",
        "upload_url": f"{base_url}/api/v1/admin/series/upload-sessions/__SESSION_ID__/local-put",
        "cloudflare_uid": None,
        "r2_object_key": None,
        "stream_url": None,
    }


# ── Series Endpoints ──────────────────────────────────────────────────────────

@router.get("/", dependencies=_ADMIN_DEPS)
async def admin_list_series(
    search: Optional[str] = None,
    include_archived: bool = False,
):
    items = series_store.list_series(search=search, include_archived=include_archived, published_only=False)
    return {"series": items, "total": len(items)}


@router.post("/", dependencies=_ADMIN_DEPS)
async def admin_create_series(payload: SeriesCreateIn):
    created = series_store.create_series(payload.model_dump())
    return {"series": created}


@router.get("/tmdb/search", dependencies=_ADMIN_DEPS)
async def admin_tmdb_search_tv(
    q: str = Query(..., min_length=1),
    page: int = Query(1, ge=1),
    year: Optional[int] = None,
):
    try:
        return await tmdb_service.search_tv(q, page=page, first_air_date_year=year)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/tmdb/discover", dependencies=_ADMIN_DEPS)
async def admin_tmdb_discover_tv(
    category: Optional[str] = None,
    page: int = Query(1, ge=1),
    genre: Optional[str] = None,
    year: Optional[int] = None,
    language: str = "en-US",
    original_language: Optional[str] = None,
    origin_country: Optional[str] = None,
    min_rating: Optional[float] = None,
    sort_by: str = "popularity.desc",
):
    try:
        if category:
            return await tmdb_service.discover_by_category(category, page=page)
        return await tmdb_service.discover_tv(
            page=page,
            with_genres=genre,
            first_air_date_year=year,
            language=language,
            sort_by=sort_by,
            vote_average_gte=min_rating,
            with_origin_country=origin_country,
            with_original_language=original_language,
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/tmdb/tv/{tmdb_id}", dependencies=_ADMIN_DEPS)
async def admin_tmdb_tv_detail(tmdb_id: int):
    try:
        detail = await tmdb_service.get_tv_details(tmdb_id)
        existing = series_store.find_series_by_tmdb_id(tmdb_id)
        detail["already_imported"] = existing is not None
        detail["existing_series_id"] = existing["id"] if existing else None
        return detail
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/tv/{tmdb_id}/season/{season_number}", dependencies=_ADMIN_DEPS)
async def admin_tmdb_season_detail(tmdb_id: int, season_number: int):
    try:
        return await tmdb_service.get_tv_season(tmdb_id, season_number)
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/tv/{tmdb_id}/season/{season_number}/episode/{episode_number}", dependencies=_ADMIN_DEPS)
async def admin_tmdb_episode_detail(tmdb_id: int, season_number: int, episode_number: int):
    try:
        return await tmdb_service.get_tv_episode(tmdb_id, season_number, episode_number)
    except RuntimeError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/tmdb/tv/{tmdb_id}/recommendations", dependencies=_ADMIN_DEPS)
async def admin_tmdb_recommendations(tmdb_id: int, page: int = Query(1, ge=1)):
    try:
        return await tmdb_service.get_tv_recommendations(tmdb_id, page=page)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/tmdb/tv/{tmdb_id}/similar", dependencies=_ADMIN_DEPS)
async def admin_tmdb_similar(tmdb_id: int, page: int = Query(1, ge=1)):
    try:
        return await tmdb_service.get_tv_similar(tmdb_id, page=page)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


class CompleteImportIn(BaseModel):
    include_specials: bool = False
    overwrite_admin_edits: bool = False
    season_numbers: Optional[List[int]] = None


async def _run_complete_series_import(
    *,
    job_id: str,
    tmdb_id: int,
    include_specials: bool,
    overwrite_admin_edits: bool,
    season_numbers_filter: Optional[List[int]],
    sync_mode: str = "complete_import",
) -> None:
    try:
        detail = await tmdb_service.get_tv_details(tmdb_id)
        seasons_meta = [
            s for s in (detail.get("seasons") or [])
            if (include_specials or int(s.get("season_number", 0)) >= 1)
            and (season_numbers_filter is None or int(s.get("season_number", 0)) in season_numbers_filter)
        ]
        series_store.update_tmdb_import_job(job_id, total_seasons=len(seasons_meta))

        sem = asyncio.Semaphore(3)
        season_payloads: List[Dict[str, Any]] = []
        failed_seasons: List[Dict[str, Any]] = []
        completed_count = 0
        imported_eps_count = 0

        async def _fetch_season(sn_meta: Dict[str, Any]) -> None:
            nonlocal completed_count, imported_eps_count
            job_state = series_store.get_tmdb_import_job(job_id)
            if job_state and job_state.get("cancelled"):
                return
            sn_num = int(sn_meta["season_number"])
            async with sem:
                try:
                    sn_detail = await tmdb_service.get_tv_season(tmdb_id, sn_num)
                    season_payloads.append(sn_detail)
                    completed_count += 1
                    imported_eps_count += len(sn_detail.get("episodes") or [])
                    series_store.update_tmdb_import_job(
                        job_id,
                        completed_seasons=completed_count,
                        imported_episodes=imported_eps_count,
                    )
                except Exception as exc:
                    failed_seasons.append({"season_number": sn_num, "error": str(exc)})
                    series_store.update_tmdb_import_job(job_id, failed_seasons=failed_seasons)

        await asyncio.gather(*[_fetch_season(sm) for sm in seasons_meta])

        job_state = series_store.get_tmdb_import_job(job_id)
        if job_state and job_state.get("cancelled"):
            series_store.add_tmdb_sync_log(
                series_id=None,
                tmdb_id=tmdb_id,
                sync_mode=sync_mode,
                status="failed",
                details={"reason": "Cancelled by administrator"},
            )
            return

        season_payloads.sort(key=lambda x: int(x.get("season_number", 0)))
        result = series_store.upsert_tmdb_series_and_seasons(
            tmdb_detail=detail,
            season_payloads=season_payloads,
            overwrite_admin_edits=overwrite_admin_edits,
        )
        final_status = "partial_failure" if failed_seasons else "completed"
        series_store.update_tmdb_import_job(
            job_id,
            series_id=result["series"]["id"],
            status=final_status,
            failed_seasons=failed_seasons,
            total_episodes=imported_eps_count,
        )
        series_store.add_tmdb_sync_log(
            series_id=result["series"]["id"],
            tmdb_id=tmdb_id,
            sync_mode=sync_mode,
            status="partial_failure" if failed_seasons else "success",
            seasons_added=result["seasons_added"],
            episodes_added=result["episodes_added"],
            episodes_updated=result["episodes_updated"],
            details={"failed_seasons": failed_seasons},
        )
    except Exception as exc:
        series_store.update_tmdb_import_job(job_id, status="failed", error_message=str(exc))
        series_store.add_tmdb_sync_log(
            series_id=None,
            tmdb_id=tmdb_id,
            sync_mode=sync_mode,
            status="failed",
            details={"error": str(exc)},
        )


@router.post("/tmdb/tv/{tmdb_id}/import-complete", dependencies=_ADMIN_DEPS)
async def admin_import_complete_tmdb_series(
    tmdb_id: int,
    payload: CompleteImportIn,
    background_tasks: BackgroundTasks,
    user: dict = Depends(get_current_user),
):
    if not tmdb_service.is_configured():
        raise HTTPException(status_code=503, detail="TMDB API key is not configured")
    job = series_store.create_tmdb_import_job(tmdb_id, 0, created_by=user.get("sub"))
    background_tasks.add_task(
        _run_complete_series_import,
        job_id=job["id"],
        tmdb_id=tmdb_id,
        include_specials=payload.include_specials,
        overwrite_admin_edits=payload.overwrite_admin_edits,
        season_numbers_filter=payload.season_numbers,
        sync_mode="complete_import",
    )
    return {"job": job}


@router.get("/tmdb/import-jobs/{job_id}", dependencies=_ADMIN_DEPS)
async def admin_get_tmdb_import_job(job_id: str):
    job = series_store.get_tmdb_import_job(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Import job not found")
    return {"job": job}


@router.post("/tmdb/import-jobs/{job_id}/cancel", dependencies=_ADMIN_DEPS)
async def admin_cancel_tmdb_import_job(job_id: str):
    job = series_store.cancel_tmdb_import_job(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Import job not found")
    return {"job": job}


@router.post("/tmdb/import-jobs/{job_id}/retry", dependencies=_ADMIN_DEPS)
async def admin_retry_tmdb_import_job(
    job_id: str,
    background_tasks: BackgroundTasks,
    user: dict = Depends(get_current_user),
):
    old = series_store.get_tmdb_import_job(job_id)
    if not old:
        raise HTTPException(status_code=404, detail="Import job not found")
    failed_nums = [f["season_number"] for f in (old.get("failed_seasons") or [])] or None
    new_job = series_store.create_tmdb_import_job(old["tmdb_id"], len(failed_nums or []), created_by=user.get("sub"))
    background_tasks.add_task(
        _run_complete_series_import,
        job_id=new_job["id"],
        tmdb_id=old["tmdb_id"],
        include_specials=True,
        overwrite_admin_edits=False,
        season_numbers_filter=failed_nums,
        sync_mode="complete_import",
    )
    return {"job": new_job}


@router.get("/sync-logs", dependencies=_ADMIN_DEPS)
async def admin_tmdb_sync_logs(series_id: Optional[int] = None, limit: int = 50):
    return {"logs": series_store.list_tmdb_sync_logs(series_id=series_id, limit=limit)}


@router.post("/{series_id}/sync-tmdb", dependencies=_ADMIN_DEPS)
async def admin_sync_single_series(
    series_id: int,
    background_tasks: BackgroundTasks,
    overwrite_admin_edits: bool = False,
    user: dict = Depends(get_current_user),
):
    sr = series_store.get_series_detail(series_id)
    if not sr:
        raise HTTPException(status_code=404, detail="Series not found")
    if not sr.get("tmdb_id"):
        raise HTTPException(status_code=400, detail="Series is not linked to a TMDB ID")
    job = series_store.create_tmdb_import_job(int(sr["tmdb_id"]), 0, created_by=user.get("sub"))
    background_tasks.add_task(
        _run_complete_series_import,
        job_id=job["id"],
        tmdb_id=int(sr["tmdb_id"]),
        include_specials=False,
        overwrite_admin_edits=overwrite_admin_edits,
        season_numbers_filter=None,
        sync_mode="manual",
    )
    return {"job": job}


@router.post("/sync-all-tmdb", dependencies=_ADMIN_DEPS)
async def admin_sync_all_tmdb_series(
    background_tasks: BackgroundTasks,
    user: dict = Depends(get_current_user),
):
    all_series = series_store.list_series(include_archived=False, published_only=False)
    jobs = []
    for sr in all_series:
        if sr.get("tmdb_id"):
            job = series_store.create_tmdb_import_job(int(sr["tmdb_id"]), 0, created_by=user.get("sub"))
            background_tasks.add_task(
                _run_complete_series_import,
                job_id=job["id"],
                tmdb_id=int(sr["tmdb_id"]),
                include_specials=False,
                overwrite_admin_edits=False,
                season_numbers_filter=None,
                sync_mode="scheduled",
            )
            jobs.append(job)
    return {"started_jobs": len(jobs), "jobs": jobs}


@router.post("/parse-filenames", dependencies=_ADMIN_DEPS)
async def admin_parse_filenames(payload: ParseFilenamesIn):
    parsed = [series_store.parse_episode_filename(fn) for fn in payload.filenames]
    conflicts = []
    if payload.season_id is not None:
        nums = [p["episode_number"] for p in parsed if p["episode_number"] is not None]
        conflicts = series_store.detect_duplicate_episodes(payload.season_id, nums)
    return {"items": parsed, "conflicts": conflicts}


@router.get("/{series_id}", dependencies=_ADMIN_DEPS)
async def admin_get_series(series_id: int):
    detail = series_store.get_series_detail(series_id, published_only=False)
    if not detail:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"series": detail}


@router.patch("/{series_id}", dependencies=_ADMIN_DEPS)
async def admin_update_series(series_id: int, payload: SeriesUpdateIn):
    updated = series_store.update_series(series_id, payload.model_dump(exclude_unset=True))
    if not updated:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"series": updated}


@router.post("/{series_id}/archive", dependencies=_ADMIN_DEPS)
async def admin_archive_series(series_id: int, archive: bool = True):
    updated = series_store.update_series(series_id, {"is_archived": archive, "is_published": False if archive else None})
    if not updated:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"series": updated}


@router.delete("/{series_id}", dependencies=_ADMIN_DEPS)
async def admin_delete_series(series_id: int, confirm: bool = Query(False)):
    if not confirm:
        raise HTTPException(status_code=400, detail="Deletion requires confirm=true")
    if not series_store.delete_series(series_id):
        raise HTTPException(status_code=404, detail="Series not found")
    return {"status": "deleted", "series_id": series_id}


@router.post("/{series_id}/import-tmdb", dependencies=_ADMIN_DEPS)
async def admin_import_tmdb_to_series(series_id: int, payload: TMDBImportIn):
    existing = series_store.get_series_detail(series_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Series not found")

    updates = {
        "tmdb_id": payload.tmdb_id,
        "title": payload.title,
        "description": payload.description,
        "poster_url": payload.poster_url,
        "background_url": payload.background_url,
        "genres": payload.genres,
        "languages": payload.languages,
        "release_year": payload.release_year,
        "cast_crew": payload.cast_crew,
        "content_rating": payload.content_rating,
    }
    updated_series = series_store.update_series(series_id, {k: v for k, v in updates.items() if v is not None})

    imported_season = None
    updated_episodes: List[Dict[str, Any]] = []
    if payload.season_number is not None:
        sn = next((s for s in existing.get("seasons", []) if int(s["season_number"]) == int(payload.season_number)), None)
        if not sn:
            sn, err = series_store.create_season(
                series_id,
                {
                    "season_number": payload.season_number,
                    "title": payload.season_title or f"Season {payload.season_number}",
                    "description": payload.season_description or "",
                    "poster_url": payload.season_poster_url or "",
                },
            )
            if err:
                raise HTTPException(status_code=400, detail=err)
        imported_season = sn

        # Match TMDB episode metadata to existing episodes by episode_number (or create draft metadata rows without video)
        existing_eps = {int(ep["episode_number"]): ep for ep in (sn.get("episodes") or [])}
        for ep_item in payload.episodes:
            if ep_item.episode_number in existing_eps:
                ep_id = int(existing_eps[ep_item.episode_number]["id"])
                ep_rec, _ = series_store.update_episode(ep_id, {
                    "title": ep_item.title,
                    "description": ep_item.description,
                    "thumbnail_url": ep_item.thumbnail_url,
                    "air_date": ep_item.air_date,
                    "duration": ep_item.duration,
                    "tmdb_episode_id": ep_item.tmdb_episode_id,
                })
                if ep_rec:
                    updated_episodes.append(ep_rec)
            else:
                ep_rec, _ = series_store.create_episode(
                    series_id,
                    int(sn["id"]),
                    {
                        "episode_number": ep_item.episode_number,
                        "title": ep_item.title,
                        "description": ep_item.description,
                        "thumbnail_url": ep_item.thumbnail_url,
                        "air_date": ep_item.air_date,
                        "duration": ep_item.duration,
                        "tmdb_episode_id": ep_item.tmdb_episode_id,
                        "upload_status": "draft",
                    },
                )
                if ep_rec:
                    updated_episodes.append(ep_rec)

    return {"series": updated_series, "season": imported_season, "episodes_synced": len(updated_episodes)}


# ── Season Endpoints ──────────────────────────────────────────────────────────

@router.post("/{series_id}/seasons", dependencies=_ADMIN_DEPS)
async def admin_create_season(series_id: int, payload: SeasonCreateIn):
    season, err = series_store.create_season(series_id, payload.model_dump())
    if err:
        raise HTTPException(status_code=400 if "already exists" in err else 404, detail=err)
    return {"season": season}


@router.patch("/seasons/{season_id}", dependencies=_ADMIN_DEPS)
async def admin_update_season(season_id: int, payload: SeasonUpdateIn):
    updated = series_store.update_season(season_id, payload.model_dump(exclude_unset=True))
    if not updated:
        raise HTTPException(status_code=404, detail="Season not found")
    return {"season": updated}


@router.post("/seasons/{season_id}/publish", dependencies=_ADMIN_DEPS)
async def admin_publish_season(season_id: int, payload: PublishToggleIn):
    res = series_store.publish_season(season_id, payload.publish)
    if "error" in res:
        raise HTTPException(status_code=404, detail=res["error"])
    return res


@router.delete("/seasons/{season_id}", dependencies=_ADMIN_DEPS)
async def admin_delete_season(season_id: int, confirm: bool = Query(False)):
    if not confirm:
        raise HTTPException(status_code=400, detail="Deletion requires confirm=true")
    if not series_store.delete_season(season_id):
        raise HTTPException(status_code=404, detail="Season not found")
    return {"status": "deleted", "season_id": season_id}


# ── Episode Endpoints ─────────────────────────────────────────────────────────

@router.post("/{series_id}/seasons/{season_id}/episodes", dependencies=_ADMIN_DEPS)
async def admin_create_episode(series_id: int, season_id: int, payload: EpisodeCreateIn):
    ep, err = series_store.create_episode(series_id, season_id, payload.model_dump())
    if err:
        raise HTTPException(status_code=400 if "already exists" in err else 404, detail=err)
    return {"episode": ep}


@router.patch("/episodes/{episode_id}", dependencies=_ADMIN_DEPS)
async def admin_update_episode(episode_id: int, payload: EpisodeUpdateIn):
    ep, err = series_store.update_episode(episode_id, payload.model_dump(exclude_unset=True))
    if err:
        raise HTTPException(status_code=400 if "already exists" in err else 404, detail=err)
    return {"episode": ep}


@router.post("/seasons/{season_id}/episodes/reorder", dependencies=_ADMIN_DEPS)
async def admin_reorder_episodes(season_id: int, payload: EpisodeReorderIn):
    updated = series_store.reorder_episodes(season_id, payload.episode_ids, renumber=payload.renumber)
    return {"episodes": updated}


@router.post("/episodes/{episode_id}/publish", dependencies=_ADMIN_DEPS)
async def admin_publish_episode(episode_id: int, payload: PublishToggleIn):
    ep, blockers = series_store.publish_episode(episode_id, payload.publish)
    if not ep:
        code = 404 if blockers == ["Episode not found"] else 400
        raise HTTPException(status_code=code, detail={"message": "Episode cannot be published", "blockers": blockers})
    if payload.publish:
        from app.services import discovery_service
        discovery_service.dispatch_availability_notifications("episode", episode_id, ep.get("title") or "Episode")
        sr = series_store.get_series_detail(int(ep["series_id"]))
        if sr:
            discovery_service.dispatch_availability_notifications("tv", int(sr["id"]), sr.get("title") or "Series")
    return {"episode": ep}


@router.delete("/episodes/{episode_id}", dependencies=_ADMIN_DEPS)
async def admin_delete_episode(episode_id: int, confirm: bool = Query(False)):
    if not confirm:
        raise HTTPException(status_code=400, detail="Deletion requires confirm=true")
    if not series_store.delete_episode(episode_id):
        raise HTTPException(status_code=404, detail="Episode not found")
    return {"status": "deleted", "episode_id": episode_id}


@router.put("/episodes/{episode_id}/subtitles", dependencies=_ADMIN_DEPS)
async def admin_update_episode_subtitles(episode_id: int, payload: SubtitlesUpdateIn):
    subtitles = series_store.upsert_episode_subtitles(
        episode_id,
        [s.model_dump() for s in payload.subtitles],
    )
    return {"episode_id": episode_id, "subtitles": subtitles}


@router.put("/episodes/{episode_id}/audio-tracks", dependencies=_ADMIN_DEPS)
async def admin_update_episode_audio_tracks(episode_id: int, payload: AudioTracksUpdateIn):
    audio_tracks = series_store.upsert_episode_audio_tracks(
        episode_id,
        [a.model_dump() for a in payload.audio_tracks],
    )
    return {"episode_id": episode_id, "audio_tracks": audio_tracks}


@router.put("/episodes/{episode_id}/skip-markers", dependencies=_ADMIN_DEPS)
async def admin_update_episode_skip_markers(episode_id: int, payload: SkipMarkersUpdateIn):
    ep, err = series_store.update_episode(episode_id, payload.model_dump())
    if err or not ep:
        raise HTTPException(status_code=404, detail=err or "Episode not found")
    return {"episode": ep, "skip_markers": series_store.build_episode_skip_markers(ep)}


@router.post("/episodes/{episode_id}/attach-media", dependencies=_ADMIN_DEPS)
async def admin_attach_episode_media(episode_id: int, payload: AttachMediaIn):
    if not (payload.video_url or payload.cloudflare_uid or payload.r2_object_key):
        raise HTTPException(status_code=400, detail="Provide video_url, cloudflare_uid, or r2_object_key")
    stream_url = payload.video_url or (
        f"https://videodelivery.net/{payload.cloudflare_uid}/manifest/video.m3u8"
        if payload.cloudflare_uid
        else ""
    )
    updates: Dict[str, Any] = {
        "video_url": stream_url,
        "upload_status": "ready",
        "streaming_quality": payload.quality,
    }
    if payload.duration_seconds:
        updates["duration"] = payload.duration_seconds
    ep, err = series_store.update_episode(episode_id, updates)
    if err or not ep:
        raise HTTPException(status_code=404, detail=err or "Episode not found")
    return {"episode": ep}


# ── Bulk Episode Upload & Cloudflare Direct-Upload Orchestration ──────────────

@router.post("/{series_id}/seasons/{season_id}/bulk-upload/init", dependencies=_ADMIN_DEPS)
async def admin_init_bulk_episode_upload(
    series_id: int,
    season_id: int,
    payload: BulkUploadInitIn,
    request: Request,
    user: dict = Depends(get_current_user),
):
    if not payload.files:
        raise HTTPException(status_code=400, detail="No files provided")

    # 1. Validate all files first
    validation_errors = []
    for idx, f in enumerate(payload.files):
        err = series_store.validate_video_file(f.filename, f.content_type, f.size_bytes)
        if err:
            validation_errors.append({"index": idx, "filename": f.filename, "error": err})
    if validation_errors:
        raise HTTPException(status_code=422, detail={"message": "File validation failed", "errors": validation_errors})

    # 2. Detect duplicates (never silently overwrite unless explicitly requested)
    ep_numbers = [f.episode_number for f in payload.files]
    conflicts = series_store.detect_duplicate_episodes(season_id, ep_numbers)
    if conflicts and not payload.overwrite_duplicates:
        raise HTTPException(
            status_code=409,
            detail={"message": "Duplicate episode numbers detected", "conflicts": conflicts},
        )

    # 3. Create upload job + episodes + direct-upload sessions
    job = series_store.create_upload_job(series_id, season_id, len(payload.files), user.get("sub"))
    sessions: List[Dict[str, Any]] = []

    for idx, f in enumerate(payload.files):
        ep, err = series_store.create_episode(
            series_id,
            season_id,
            {
                "episode_number": f.episode_number,
                "title": f.title,
                "description": f.description or "",
                "duration": f.duration,
                "thumbnail_url": f.thumbnail_url or "",
                "air_date": f.air_date,
                "rights_verified": f.rights_verified,
                "sort_order": f.sort_order if f.sort_order is not None else (idx + 1),
                "upload_status": "initiated",
            },
            allow_overwrite=payload.overwrite_duplicates,
        )
        if err or not ep:
            raise HTTPException(status_code=400, detail=err or "Failed to create episode")

        prov = await _provision_episode_upload(
            request=request,
            episode_id=int(ep["id"]),
            filename=f.filename,
            content_type=f.content_type,
            size_bytes=f.size_bytes,
            preferred_provider=payload.preferred_provider,
        )

        sess = series_store.register_upload_session(
            job_id=job["id"],
            episode_id=int(ep["id"]),
            filename=f.filename,
            content_type=f.content_type,
            size_bytes=f.size_bytes,
            provider=prov["provider"],
            upload_url=prov["upload_url"],
            cloudflare_uid=prov["cloudflare_uid"],
            r2_object_key=prov["r2_object_key"],
            stream_url=prov["stream_url"],
        )
        # Replace placeholder with actual session_id for local-put fallback
        if "__SESSION_ID__" in sess["upload_url"]:
            sess["upload_url"] = sess["upload_url"].replace("__SESSION_ID__", sess["id"])
        sessions.append({**sess, "episode": ep})

    return {"job": series_store.get_upload_job(job["id"]), "sessions": sessions}


@router.put("/upload-sessions/{session_id}/local-put", dependencies=_ADMIN_DEPS)
async def admin_local_put_upload(session_id: str, request: Request):
    """Local dev direct-PUT receiver when Cloudflare credentials are mocked."""
    os.makedirs(series_store.EPISODE_STREAMS_DIR, exist_ok=True)
    target_path = os.path.join(series_store.EPISODE_STREAMS_DIR, f"{session_id}.mp4")

    with open(target_path, "wb") as out_fh:
        async for chunk in request.stream():
            out_fh.write(chunk)

    base_url = str(request.base_url).rstrip("/")
    stream_url = f"{base_url}/streams/episodes/{session_id}.mp4"
    sess = series_store.update_upload_session_status(session_id, "ready", stream_url=stream_url)
    if not sess:
        raise HTTPException(status_code=404, detail="Upload session not found")
    return {"session": sess, "stream_url": stream_url}


@router.post("/upload-sessions/{session_id}/status", dependencies=_ADMIN_DEPS)
async def admin_update_upload_session_status(session_id: str, payload: SessionStatusUpdateIn):
    sess = series_store.update_upload_session_status(
        session_id,
        payload.status,
        stream_url=payload.stream_url,
        hls_url=payload.hls_url,
        duration_seconds=payload.duration_seconds,
        error_message=payload.error_message,
    )
    if not sess:
        raise HTTPException(status_code=404, detail="Upload session not found")
    return {"session": sess}


@router.get("/upload-sessions/{session_id}", dependencies=_ADMIN_DEPS)
async def admin_poll_upload_session(session_id: str):
    store = series_store._load_store()
    sess = store["upload_sessions"].get(session_id)
    if not sess:
        raise HTTPException(status_code=404, detail="Upload session not found")

    if sess.get("provider") == "cloudflare_stream" and sess.get("cloudflare_uid") and sess.get("status") in ("uploaded", "processing"):
        try:
            video = await CloudflareService.get_stream_video(sess["cloudflare_uid"])
            state = str((video.get("status") or {}).get("state") or "").lower()
            mapped = "ready" if state in {"ready", "ready_to_stream"} else ("failed" if state in {"error", "failed", "errored"} else "processing")
            playback = video.get("playback") or {}
            sess = series_store.update_upload_session_status(
                session_id,
                mapped,
                stream_url=playback.get("hls") or playback.get("dash"),
                hls_url=playback.get("hls"),
                duration_seconds=int(video["duration"]) if video.get("duration") else None,
                error_message=video.get("errorReason"),
            ) or sess
        except Exception:
            pass
    return {"session": sess}


@router.get("/upload-jobs/{job_id}", dependencies=_ADMIN_DEPS)
async def admin_get_upload_job(job_id: str):
    job = series_store.get_upload_job(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Upload job not found")
    return {"job": job}


@router.post("/upload-jobs/{job_id}/retry-failed", dependencies=_ADMIN_DEPS)
async def admin_retry_failed_upload_job(job_id: str, request: Request):
    job = series_store.get_upload_job(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Upload job not found")

    retried = []
    for sess in job.get("sessions", []):
        if sess.get("status") in ("failed", "cancelled"):
            prov = await _provision_episode_upload(
                request=request,
                episode_id=int(sess["episode_id"]),
                filename=sess["filename"],
                content_type=sess.get("content_type") or "video/mp4",
                size_bytes=sess.get("size_bytes"),
                preferred_provider=sess.get("provider"),
            )
            upload_url = prov["upload_url"].replace("__SESSION_ID__", sess["id"])
            updated = series_store.update_upload_session_status(sess["id"], "initiated", error_message=None)
            if updated:
                updated["upload_url"] = upload_url
                retried.append(updated)
    return {"retried": retried, "job": series_store.get_upload_job(job_id)}


# ── Series / Season / Episode Analytics ───────────────────────────────────────

@router.get("/{series_id}/analytics", dependencies=_ADMIN_DEPS)
async def admin_series_analytics(series_id: int):
    analytics = series_store.get_series_analytics(series_id)
    if not analytics:
        raise HTTPException(status_code=404, detail="Series not found")
    return {"analytics": analytics}
