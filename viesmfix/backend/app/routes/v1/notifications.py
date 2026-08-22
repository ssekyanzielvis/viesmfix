from fastapi import APIRouter, Depends
from pydantic import BaseModel
import logging
from typing import List, Optional
from app.core.security import RoleChecker, get_current_user

logger = logging.getLogger("Notifications")

router = APIRouter()

class PushNotificationPayload(BaseModel):
    user_ids: List[str]
    title: str
    body: str
    data: Optional[dict] = None

class EmailNotificationPayload(BaseModel):
    user_ids: List[str]
    subject: str
    template_id: str
    template_vars: Optional[dict] = None

@router.post("/push", dependencies=[Depends(RoleChecker(["super_admin", "content_admin"]))])
async def send_push_notification(payload: PushNotificationPayload, admin: dict = Depends(get_current_user)):
    """Mock endpoint for dispatching APNS/FCM mobile push notifications"""
    logger.info(f"Dispatching Push Notification '{payload.title}' to {len(payload.user_ids)} users.")
    # In production, dispatch to Celery worker interacting with Firebase SDK
    return {"status": "queued", "target_count": len(payload.user_ids), "type": "push"}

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

# --- User Facing Endpoints ---

from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.models.schemas import NotificationPreferenceSchema

@router.get("/")
async def get_my_notifications(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Fetch in-app notifications for the logged in user"""
    user_id = user.get("sub")
    try:
        res = await db.execute(
            text("SELECT id, user_id, type, title, body, is_read, reference_id, created_at FROM notifications WHERE user_id = :uid ORDER BY created_at DESC LIMIT 50"),
            {"uid": user_id}
        )
        rows = res.all()
        # Fallback to mock data if table is empty or missing
        if not rows:
            return [
                {"id": 1, "user_id": user_id, "type": "new_movie", "title": "New Movie Added!", "body": "Check out the latest blockbuster now streaming.", "is_read": False, "reference_id": None, "created_at": "2026-07-16T12:00:00Z"},
                {"id": 2, "user_id": user_id, "type": "subscription_successful", "title": "Subscription Active", "body": "Your premium subscription is now active. Enjoy!", "is_read": True, "reference_id": None, "created_at": "2026-07-15T12:00:00Z"},
                {"id": 3, "user_id": user_id, "type": "payment_failed", "title": "Payment Failed", "body": "We could not process your last payment.", "is_read": False, "reference_id": None, "created_at": "2026-07-16T08:00:00Z"},
                {"id": 4, "user_id": user_id, "type": "like_received", "title": "Someone liked your comment!", "body": "John Doe reacted to your comment with a 👍", "is_read": False, "reference_id": 123, "created_at": "2026-07-16T10:00:00Z"}
            ]
        return [{"id": r[0], "user_id": r[1], "type": r[2], "title": r[3], "body": r[4], "is_read": r[5], "reference_id": r[6], "created_at": r[7]} for r in rows]
    except Exception:
        # Fallback Mock data
        return [
            {"id": 1, "user_id": user_id, "type": "new_movie", "title": "New Movie Added!", "body": "Check out the latest blockbuster now streaming.", "is_read": False, "reference_id": None, "created_at": "2026-07-16T12:00:00Z"},
            {"id": 2, "user_id": user_id, "type": "subscription_successful", "title": "Subscription Active", "body": "Your premium subscription is now active. Enjoy!", "is_read": True, "reference_id": None, "created_at": "2026-07-15T12:00:00Z"},
            {"id": 3, "user_id": user_id, "type": "payment_failed", "title": "Payment Failed", "body": "We could not process your last payment.", "is_read": False, "reference_id": None, "created_at": "2026-07-16T08:00:00Z"},
            {"id": 4, "user_id": user_id, "type": "like_received", "title": "Someone liked your comment!", "body": "John Doe reacted to your comment with a 👍", "is_read": False, "reference_id": 123, "created_at": "2026-07-16T10:00:00Z"}
        ]

@router.put("/{notification_id}/read")
async def mark_notification_read(notification_id: int, user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Mark a single notification as read"""
    user_id = user.get("sub")
    try:
        await db.execute(
            text("UPDATE notifications SET is_read = true WHERE id = :nid AND user_id = :uid"),
            {"nid": notification_id, "uid": user_id}
        )
        await db.commit()
    except Exception:
        await db.rollback()
    return {"status": "success"}

@router.put("/read-all")
async def mark_all_notifications_read(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Mark all notifications as read"""
    user_id = user.get("sub")
    try:
        await db.execute(
            text("UPDATE notifications SET is_read = true WHERE user_id = :uid AND is_read = false"),
            {"uid": user_id}
        )
        await db.commit()
    except Exception:
        await db.rollback()
    return {"status": "success"}

@router.get("/preferences")
async def get_notification_preferences(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Get user's notification delivery preferences"""
    user_id = user.get("sub")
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
