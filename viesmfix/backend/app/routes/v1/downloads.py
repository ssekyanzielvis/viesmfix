from datetime import datetime, timedelta, timezone
import logging
import uuid

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.schemas import DownloadCreate, SeasonDownloadCreate
from app.services import series_store
from app.services.entitlement_service import cap_quality, resolve_user_entitlements

logger = logging.getLogger("DownloadsAPI")

router = APIRouter()


@router.post("")
async def start_download(
    payload: DownloadCreate,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Initiates an offline viewing download request after enforcing:
      1. Package `can_download` entitlement (Silver=False, Gold=True, Diamond=True)
      2. Active download allowance (`max_active_downloads`: Silver=0, Gold=20, Diamond=100)
      3. Maximum download resolution (`max_download_quality`: Silver=none, Gold=720p, Diamond=4K)
    """
    user_id = str(user.get("sub"))
    ent_state = await resolve_user_entitlements(db, user_id)
    ent = ent_state["entitlements"]
    tier_code = ent_state["effective_tier"]

    if not ent.get("can_download", False) or int(ent.get("max_active_downloads", 0)) <= 0:
        raise HTTPException(
            status_code=403,
            detail=(
                f"Offline downloads are not included in your current {tier_code} plan. "
                f"Upgrade to Gold (up to 20 downloads at 720p) or Diamond (up to 100 downloads up to 4K)."
            ),
        )

    max_downloads = int(ent.get("max_active_downloads", 0))
    count_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.download_records
            WHERE user_id::text = :uid
              AND status IN ('authorized', 'downloading', 'paused', 'completed')
              AND expires_at > NOW()
            """
        ),
        {"uid": user_id},
    )
    active_count = int(count_res.scalar() or 0)
    if active_count >= max_downloads:
        raise HTTPException(
            status_code=403,
            detail=(
                f"Active offline download limit reached ({active_count}/{max_downloads} on your {tier_code} plan). "
                f"Delete an existing download or upgrade your plan."
            ),
        )

    granted_quality = cap_quality(payload.quality or "720p", str(ent.get("max_download_quality", "720p")))
    size_mb = 800
    if granted_quality == "720p":
        size_mb = 1200
    elif granted_quality == "1080p":
        size_mb = 2600
    elif granted_quality.upper() == "4K":
        size_mb = 5800

    license_token = f"vmf-dl-{uuid.uuid4().hex}"
    expires_at = datetime.now(timezone.utc) + timedelta(days=30)

    resolved_title = payload.title
    resolved_season_num = payload.season_number
    resolved_ep_num = payload.episode_number
    if (payload.content_type or "movie") == "episode":
        ep_detail = series_store.get_episode_detail(int(payload.content_id), published_only=False)
        if ep_detail:
            resolved_title = resolved_title or f"{ep_detail.get('series_title') or 'Series'} - S{ep_detail.get('season_number', 1):02d}E{ep_detail.get('episode_number', 1):02d}: {ep_detail.get('title')}"
            resolved_season_num = resolved_season_num if resolved_season_num is not None else ep_detail.get("season_number")
            resolved_ep_num = resolved_ep_num if resolved_ep_num is not None else ep_detail.get("episode_number")

    ins = await db.execute(
        text(
            """
            INSERT INTO public.download_records (
                user_id, content_type, content_id, title, quality, status,
                progress_percent, size_mb, license_token, expires_at,
                season_number, episode_number
            )
            VALUES (
                CAST(:uid AS UUID), :ctype, :cid, :title, :qual, 'completed',
                100, :size, :token, :exp,
                :snum, :enum
            )
            RETURNING id, created_at
            """
        ),
        {
            "uid": user_id,
            "ctype": payload.content_type or "movie",
            "cid": int(payload.content_id),
            "title": resolved_title,
            "qual": granted_quality,
            "size": size_mb,
            "token": license_token,
            "exp": expires_at,
            "snum": resolved_season_num,
            "enum": resolved_ep_num,
        },
    )
    row = ins.first()
    await db.commit()
    download_id = str(row[0]) if row else str(uuid.uuid4())

    return {
        "message": "Offline download authorized and licensed",
        "download_id": download_id,
        "content_id": payload.content_id,
        "content_type": payload.content_type,
        "title": resolved_title,
        "season_number": resolved_season_num,
        "episode_number": resolved_ep_num,
        "requested_quality": payload.quality,
        "granted_quality": granted_quality,
        "max_download_quality": ent.get("max_download_quality"),
        "active_downloads_count": active_count + 1,
        "max_active_downloads": max_downloads,
        "size_mb": size_mb,
        "license_token": license_token,
        "expires_at": expires_at.isoformat(),
        "status": "completed",
    }


@router.post("/season")
async def start_season_download(
    payload: SeasonDownloadCreate,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Authorizes and licenses all playable episodes in a season in a single batch."""
    user_id = str(user.get("sub"))
    ent_state = await resolve_user_entitlements(db, user_id)
    ent = ent_state["entitlements"]
    tier_code = ent_state["effective_tier"]

    if not ent.get("can_download", False) or int(ent.get("max_active_downloads", 0)) <= 0:
        raise HTTPException(
            status_code=403,
            detail=f"Offline season downloads are not included in your {tier_code} plan. Upgrade to Gold or Diamond.",
        )

    detail = series_store.get_series_detail(payload.series_id, published_only=True)
    if not detail:
        raise HTTPException(status_code=404, detail="Series not found or not published")
    sn = next((s for s in detail.get("seasons", []) if int(s.get("season_number", -1)) == int(payload.season_number)), None)
    if not sn:
        raise HTTPException(status_code=404, detail=f"Season {payload.season_number} not found")

    playable_eps = [ep for ep in sn.get("episodes", []) if ep.get("is_playable")]
    if not playable_eps:
        raise HTTPException(status_code=400, detail="No playable episodes available in this season for offline download")

    max_downloads = int(ent.get("max_active_downloads", 0))
    count_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.download_records
            WHERE user_id::text = :uid
              AND status IN ('authorized', 'downloading', 'paused', 'completed')
              AND expires_at > NOW()
            """
        ),
        {"uid": user_id},
    )
    active_count = int(count_res.scalar() or 0)
    if active_count + len(playable_eps) > max_downloads:
        raise HTTPException(
            status_code=403,
            detail=(
                f"Season has {len(playable_eps)} playable episodes, which exceeds your remaining download quota "
                f"({active_count}/{max_downloads} used on {tier_code})."
            ),
        )

    granted_quality = cap_quality(payload.quality or "720p", str(ent.get("max_download_quality", "720p")))
    size_mb = 550 if granted_quality == "720p" else (1100 if granted_quality == "1080p" else 2400)
    expires_at = datetime.now(timezone.utc) + timedelta(days=30)

    queued: list[dict] = []
    for ep in playable_eps:
        token = f"vmf-dl-{uuid.uuid4().hex}"
        title = f"{detail.get('title')} - S{sn['season_number']:02d}E{ep['episode_number']:02d}: {ep['title']}"
        ins = await db.execute(
            text(
                """
                INSERT INTO public.download_records (
                    user_id, content_type, content_id, title, quality, status,
                    progress_percent, size_mb, license_token, expires_at,
                    season_number, episode_number
                )
                VALUES (
                    CAST(:uid AS UUID), 'episode', :cid, :title, :qual, 'completed',
                    100, :size, :token, :exp,
                    :snum, :enum
                )
                RETURNING id
                """
            ),
            {
                "uid": user_id,
                "cid": int(ep["id"]),
                "title": title,
                "qual": granted_quality,
                "size": size_mb,
                "token": token,
                "exp": expires_at,
                "snum": int(sn["season_number"]),
                "enum": int(ep["episode_number"]),
            },
        )
        row = ins.first()
        queued.append({
            "download_id": str(row[0]) if row else str(uuid.uuid4()),
            "episode_id": ep["id"],
            "episode_number": ep["episode_number"],
            "title": title,
            "quality": granted_quality,
            "size_mb": size_mb,
        })
    await db.commit()

    return {
        "message": f"Queued {len(queued)} episodes from Season {payload.season_number}",
        "series_id": payload.series_id,
        "season_number": payload.season_number,
        "granted_quality": granted_quality,
        "episodes": queued,
        "active_downloads_count": active_count + len(queued),
        "max_active_downloads": max_downloads,
    }


@router.get("")
async def list_my_downloads(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Retrieves the user's active offline viewing library from public.download_records."""
    user_id = str(user.get("sub"))
    ent_state = await resolve_user_entitlements(db, user_id)
    ent = ent_state["entitlements"]

    res = await db.execute(
        text(
            """
            SELECT id, content_type, content_id, title, quality, status,
                   progress_percent, size_mb, license_token, expires_at, created_at,
                   season_number, episode_number
            FROM public.download_records
            WHERE user_id::text = :uid
              AND status NOT IN ('deleted', 'revoked')
            ORDER BY created_at DESC
            """
        ),
        {"uid": user_id},
    )
    downloads = [
        {
            "id": str(r[0]),
            "content_type": r[1],
            "content_id": r[2],
            "title": r[3],
            "quality": r[4],
            "status": r[5],
            "progress_percent": r[6],
            "size_mb": r[7],
            "license_token": r[8],
            "expires_at": r[9].isoformat() if r[9] else None,
            "requested_at": r[10].isoformat() if r[10] else None,
            "season_number": r[11],
            "episode_number": r[12],
        }
        for r in res.fetchall()
    ]
    return {
        "downloads": downloads,
        "active_count": len([d for d in downloads if d["status"] in ("authorized", "downloading", "paused", "completed")]),
        "can_download": ent.get("can_download", False),
        "max_active_downloads": ent.get("max_active_downloads", 0),
        "max_download_quality": ent.get("max_download_quality", "none"),
    }


@router.get("/{download_id}")
async def get_download_status(
    download_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            SELECT id, content_type, content_id, title, quality, status,
                   progress_percent, size_mb, license_token, expires_at, created_at
            FROM public.download_records
            WHERE id::text = :did AND user_id::text = :uid
            LIMIT 1
            """
        ),
        {"did": download_id, "uid": user_id},
    )
    r = res.first()
    if not r:
        raise HTTPException(status_code=404, detail="Download record not found")
    return {
        "id": str(r[0]),
        "content_type": r[1],
        "content_id": r[2],
        "title": r[3],
        "quality": r[4],
        "status": r[5],
        "progress_percent": r[6],
        "size_mb": r[7],
        "license_token": r[8],
        "expires_at": r[9].isoformat() if r[9] else None,
        "requested_at": r[10].isoformat() if r[10] else None,
    }


@router.delete("/{download_id}")
async def cancel_or_delete_download(
    download_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            UPDATE public.download_records
            SET status = 'deleted', updated_at = NOW()
            WHERE id::text = :did AND user_id::text = :uid
            RETURNING id
            """
        ),
        {"did": download_id, "uid": user_id},
    )
    row = res.first()
    await db.commit()
    if not row:
        raise HTTPException(status_code=404, detail="Download not found")
    return {"success": True, "message": "Download removed from local library and quota freed."}
