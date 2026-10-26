from fastapi import APIRouter, Depends
from pydantic import BaseModel
import logging
import time
from datetime import datetime, timezone
from typing import List, Optional
from app.core.security import RoleChecker, get_current_user, get_optional_user
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.models.schemas import NotificationPreferenceSchema

logger = logging.getLogger("Notifications")

router = APIRouter()

# Shared In-Memory store for dynamic notifications & broadcasts
IN_MEMORY_NOTIFICATIONS = [
    {
        "id": 1,
        "user_id": "all",
        "type": "sports",
        "title": "⚽ Premier League Derby Live",
        "body": "Liverpool vs Chelsea kicks off in 30 minutes! Watch the official 4K stream live now.",
        "is_read": False,
        "reference_id": "match_101",
        "target": "everyone",
        "created_at": "2026-10-23T06:30:00Z"
    },
    {
        "id": 2,
        "user_id": "all",
        "type": "new_movie",
        "title": "🎬 New Release: Dune - Part Two",
        "body": "Stream the critically acclaimed blockbuster sci-fi epic now in Dolby Vision.",
        "is_read": False,
        "reference_id": "movie_202",
        "target": "everyone",
        "created_at": "2026-10-23T04:15:00Z"
    },
    {
        "id": 3,
        "user_id": "all",
        "type": "subscription_successful",
        "title": "💎 VIP Subscription Confirmed",
        "body": "Your Premium VIP pass is active. 4K Ultra HD & offline downloads are unlocked.",
        "is_read": True,
        "reference_id": "sub_303",
        "target": "subscribers",
        "created_at": "2026-10-22T20:00:00Z"
    },
    {
        "id": 4,
        "user_id": "all",
        "type": "new_message_from_admin",
        "title": "📢 Scheduled System Maintenance",
        "body": "Server maintenance is scheduled tonight from 02:00 to 02:30 UTC for performance upgrades.",
        "is_read": False,
        "reference_id": "sys_404",
        "target": "everyone",
        "created_at": "2026-10-22T16:00:00Z"
    }
]

class PushNotificationPayload(BaseModel):
    user_ids: List[str] = ["all"]
    title: str
    body: str
    target: Optional[str] = "everyone"
    data: Optional[dict] = None

class EmailNotificationPayload(BaseModel):
    user_ids: List[str]
    subject: str
    template_id: str
    template_vars: Optional[dict] = None

# --- Admin Broadcast Endpoints ---

@router.post("/push")
async def send_push_notification(payload: PushNotificationPayload, admin: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Dispatch push notification from Admin CMS to mobile app users"""
    logger.info(f"Dispatching Push Notification '{payload.title}' (target: {payload.target}).")
    
    notif_id = int(time.time() * 1000)
    created_str = datetime.now(timezone.utc).isoformat()
    
    new_notif = {
        "id": notif_id,
        "user_id": "all",
        "type": payload.data.get("type", "new_message_from_admin") if payload.data else "new_message_from_admin",
        "title": payload.title,
        "body": payload.body,
        "is_read": False,
        "reference_id": payload.data.get("reference_id") if payload.data else None,
        "target": payload.target or "everyone",
        "created_at": created_str
    }
    
    # Store in memory for instant broadcast delivery
    IN_MEMORY_NOTIFICATIONS.insert(0, new_notif)
    
    # Also attempt database persistence if DB is configured
    try:
        await db.execute(
            text("""
                INSERT INTO notifications (id, user_id, type, title, body, is_read, reference_id, created_at)
                VALUES (:id, :uid, :type, :title, :body, false, :ref, NOW())
            """),
            {
                "id": notif_id % 2147483647,
                "uid": "00000000-0000-0000-0000-000000000000",
                "type": new_notif["type"],
                "title": new_notif["title"],
                "body": new_notif["body"],
                "ref": new_notif["reference_id"]
            }
        )
        await db.commit()
    except Exception as e:
        logger.warning(f"Database insert for notification skipped (using memory store): {e}")
        await db.rollback()
        
    return {
        "status": "success",
        "message": "Notification dispatched to all connected clients",
        "notification": new_notif,
        "target_count": len(payload.user_ids)
    }

@router.get("/broadcasts")
async def get_recent_broadcasts():
    """Admin endpoint to fetch recently dispatched push broadcasts"""
    return IN_MEMORY_NOTIFICATIONS[:20]

@router.post("/email", dependencies=[Depends(RoleChecker(["super_admin", "content_admin"]))])
async def send_email_notification(payload: EmailNotificationPayload, admin: dict = Depends(get_current_user)):
    """Mock endpoint for dispatching transactional emails (SendGrid/AWS SES)"""
    logger.info(f"Dispatching Email '{payload.subject}' to {len(payload.user_ids)} users via template {payload.template_id}.")
    return {"status": "queued", "target_count": len(payload.user_ids), "type": "email"}

@router.post("/sms", dependencies=[Depends(RoleChecker(["super_admin"]))])
async def send_sms_notification(payload: PushNotificationPayload, admin: dict = Depends(get_current_user)):
    """Mock endpoint for dispatching SMS alerts (Twilio)"""
    logger.info(f"Dispatching SMS '{payload.title}' to {len(payload.user_ids)} users.")
    return {"status": "queued", "target_count": len(payload.user_ids), "type": "sms"}

# --- User Facing Endpoints (Mobile App & CMS) ---

@router.get("/")
async def get_my_notifications(user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Fetch in-app notifications for mobile app and CMS (works for both authenticated users and guests)"""
    user_id = user.get("sub") if user else None
    
    if user_id:
        try:
            res = await db.execute(
                text("SELECT id, user_id, type, title, body, is_read, reference_id, created_at FROM notifications WHERE user_id = :uid ORDER BY created_at DESC LIMIT 50"),
                {"uid": user_id}
            )
            rows = res.all()
            if rows:
                db_notifs = [{"id": r[0], "user_id": r[1], "type": r[2], "title": r[3], "body": r[4], "is_read": r[5], "reference_id": r[6], "created_at": str(r[7])} for r in rows]
                # Prepend recent live broadcasts that may not be in DB
                return IN_MEMORY_NOTIFICATIONS[:5] + db_notifs
        except Exception as e:
            logger.debug(f"DB query error (falling back to memory notifications): {e}")

    # Return active in-memory notifications
    return IN_MEMORY_NOTIFICATIONS

@router.put("/{notification_id}/read")
async def mark_notification_read(notification_id: int, user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Mark a single notification as read"""
    # Mark in-memory
    for notif in IN_MEMORY_NOTIFICATIONS:
        if notif["id"] == notification_id:
            notif["is_read"] = True
            break
            
    if user and user.get("sub"):
        try:
            await db.execute(
                text("UPDATE notifications SET is_read = true WHERE id = :nid AND user_id = :uid"),
                {"nid": notification_id, "uid": user.get("sub")}
            )
            await db.commit()
        except Exception:
            await db.rollback()
            
    return {"status": "success"}

@router.put("/read-all")
async def mark_all_notifications_read(user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Mark all notifications as read"""
    for notif in IN_MEMORY_NOTIFICATIONS:
        notif["is_read"] = True
        
    if user and user.get("sub"):
        try:
            await db.execute(
                text("UPDATE notifications SET is_read = true WHERE user_id = :uid AND is_read = false"),
                {"uid": user.get("sub")}
            )
            await db.commit()
        except Exception:
            await db.rollback()
            
    return {"status": "success"}

@router.get("/preferences")
async def get_notification_preferences(user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Get user's notification delivery preferences"""
    user_id = user.get("sub") if user else None
    if user_id:
        try:
            res = await db.execute(
                text("SELECT push_enabled, email_enabled, in_app_enabled FROM notification_preferences WHERE user_id = :uid"),
                {"uid": user_id}
            )
            row = res.first()
            if row:
                return {"push_enabled": row[0], "email_enabled": row[1], "in_app_enabled": row[2]}
        except Exception:
            pass
    return {"push_enabled": True, "email_enabled": False, "in_app_enabled": True}

@router.put("/preferences")
async def update_notification_preferences(prefs: NotificationPreferenceSchema, user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Update user's notification delivery preferences"""
    user_id = user.get("sub")
    try:
        await db.execute(
            text("""
                INSERT INTO notification_preferences (user_id, push_enabled, email_enabled, in_app_enabled)
                VALUES (:uid, :push, :email, :in_app)
                ON CONFLICT (user_id) DO UPDATE SET 
                push_enabled = EXCLUDED.push_enabled,
                email_enabled = EXCLUDED.email_enabled,
                in_app_enabled = EXCLUDED.in_app_enabled
            """),
            {"uid": user_id, "push": prefs.push_enabled, "email": prefs.email_enabled, "in_app": prefs.in_app_enabled}
        )
        await db.commit()
    except Exception:
        await db.rollback()
    return {"status": "success"}
