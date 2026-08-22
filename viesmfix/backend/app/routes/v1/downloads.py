from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
import uuid
import logging
from datetime import datetime, timezone, timedelta

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.schemas import DownloadCreate
from app.workers.tasks import package_download_task

logger = logging.getLogger("DownloadsAPI")

router = APIRouter()

# In-memory mock storage for development if DB table 'downloads' doesn't exist
MOCK_DOWNLOADS_DB = {}

@router.post("")
async def start_download(
    payload: DownloadCreate,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Phase 9: Initiates an offline viewing download request and spins up the packager."""
    user_id = user.get("sub")
    download_id = str(uuid.uuid4())
    
    # 1. Check storage quotas (Mocked for now)
    # 2. Verify subscription has offline viewing permissions
    
    # Enqueue background task to compile and encrypt the file
    package_download_task.delay(
        download_id=download_id,
        content_id=payload.content_id,
        quality=payload.quality,
        user_id=user_id
    )
    # Determine mock file size based on resolution
    size_mb = 800
    if payload.quality == "720p":
        size_mb = 1500
    elif payload.quality == "1080p":
        size_mb = 3200
        
    record = {
        "id": download_id,
        "content_id": payload.content_id,
        "content_type": payload.content_type,
        "quality": payload.quality,
        "status": "completed", # mocked as completed immediately for demo
        "requested_at": datetime.now(timezone.utc).isoformat(),
        "expires_at": (datetime.now(timezone.utc) + timedelta(days=30)).isoformat(),
        "size_mb": size_mb,
        "drm_key_id": f"wv-key-{download_id[:8]}",
        "license_url": f"https://drm.viesmfix.com/license/{download_id}"
    }
    
    if user_id not in MOCK_DOWNLOADS_DB:
        MOCK_DOWNLOADS_DB[user_id] = {}
    MOCK_DOWNLOADS_DB[user_id][download_id] = record

    return {"message": "Download packaging started", "download_id": download_id, "status": "pending"}

@router.get("")
async def list_my_downloads(user: dict = Depends(get_current_user)):
    """Phase 9: Retrieves the user's offline viewing library."""
    user_id = user.get("sub")
    downloads = MOCK_DOWNLOADS_DB.get(user_id, {})
    return {"downloads": list(downloads.values())}

@router.get("/{download_id}")
async def get_download_status(download_id: str, user: dict = Depends(get_current_user)):
    """Phase 9: Checks the packaging status of a specific download."""
    user_id = user.get("sub")
    user_downloads = MOCK_DOWNLOADS_DB.get(user_id, {})
    if download_id not in user_downloads:
        raise HTTPException(status_code=404, detail="Download not found")
        
    return user_downloads[download_id]

@router.delete("/{download_id}")
async def cancel_or_delete_download(download_id: str, user: dict = Depends(get_current_user)):
    """Phase 9: Frees up local storage by deleting an offline payload."""
    user_id = user.get("sub")
    user_downloads = MOCK_DOWNLOADS_DB.get(user_id, {})
    if download_id in user_downloads:
        del user_downloads[download_id]
        return {"success": True, "message": "Download removed from local library."}
    raise HTTPException(status_code=404, detail="Download not found")
