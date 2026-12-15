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

# Shared In-Memory store for live runtime broadcasts when DB is unavailable (never seeded with fake items)
IN_MEMORY_NOTIFICATIONS: list[dict] = []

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

@router.post(
    "/push",
    dependencies=[Depends(RoleChecker(["super_admin", "admin", "content_admin", "support_agent"]))],
)
async def send_push_notification(payload: PushNotificationPayload, admin: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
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
                "uid": None if "all" in payload.user_ids else payload.user_ids[0],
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
    """Fetch real in-app notifications & admin feedback replies for the mobile app."""
    raw_uid = str(user.get("sub") or "").strip() if user else ""
    db_uid = raw_uid
    if raw_uid:
        import uuid as _uuid
        try:
            _uuid.UUID(raw_uid)
        except Exception:
            db_uid = ""

    items: list[dict] = []
    seen_reply_keys: set[tuple[str, str]] = set()

    try:
        if db_uid:
            notif_sql = (
                "SELECT id, user_id, type, title, body, is_read, reference_id, target, created_at "
                "FROM notifications "
                "WHERE COALESCE(target, 'everyone') <> 'admins' "
                "AND (user_id IS NULL OR user_id = CAST(:uid AS UUID)) "
                "ORDER BY created_at DESC LIMIT 50"
            )
            notif_params = {"uid": db_uid}
        else:
            notif_sql = (
                "SELECT id, user_id, type, title, body, is_read, reference_id, target, created_at "
                "FROM notifications "
                "WHERE COALESCE(target, 'everyone') <> 'admins' "
                "ORDER BY created_at DESC LIMIT 50"
            )
            notif_params = {}
        res = await db.execute(text(notif_sql), notif_params)
        for r in res.all():
            entry = {
                "id": r[0],
                "user_id": str(r[1]) if r[1] else None,
                "type": r[2],
                "title": r[3],
                "body": r[4],
                "is_read": bool(r[5]),
                "reference_id": r[6],
                "target": r[7],
                "created_at": r[8].isoformat() if hasattr(r[8], "isoformat") else str(r[8]),
            }
            items.append(entry)
            if r[2] == "support_reply":
                seen_reply_keys.add((str(r[6] or ""), str(r[4] or "")))
    except Exception as e:
        logger.debug(f"DB query error reading notifications: {e}")
        await db.rollback()

    try:
        if db_uid:
            rep_sql = (
                "SELECT fr.id, fr.ticket_id, fr.message, fr.created_at, uf.user_id, uf.subject "
                "FROM feedback_replies fr "
                "JOIN user_feedback uf ON uf.id = fr.ticket_id "
                "WHERE (uf.user_id IS NULL OR uf.user_id = CAST(:uid AS UUID)) "
                "ORDER BY fr.created_at DESC LIMIT 50"
            )
            rep_params = {"uid": db_uid}
        else:
            rep_sql = (
                "SELECT fr.id, fr.ticket_id, fr.message, fr.created_at, uf.user_id, uf.subject "
                "FROM feedback_replies fr "
                "JOIN user_feedback uf ON uf.id = fr.ticket_id "
                "ORDER BY fr.created_at DESC LIMIT 50"
            )
            rep_params = {}
        rep_res = await db.execute(text(rep_sql), rep_params)
        for rr in rep_res.all():
            tid = str(rr[1])
            msg = str(rr[2] or "")
            if (tid, msg) in seen_reply_keys:
                continue
            items.append({
                "id": str(rr[0]),
                "user_id": str(rr[4]) if rr[4] else None,
                "type": "support_reply",
                "title": f"Reply to your feedback: {rr[5] or 'Support'}",
                "body": msg,
                "is_read": False,
                "reference_id": tid,
                "target": "user",
                "created_at": rr[3].isoformat() if hasattr(rr[3], "isoformat") else str(rr[3]),
            })
    except Exception as e:
        logger.debug(f"DB query error reading feedback_replies: {e}")
        await db.rollback()

    for mem in IN_MEMORY_NOTIFICATIONS:
        if mem.get("target") == "admins":
            continue
        m_uid = mem.get("user_id")
        if m_uid in ("all", None) or (db_uid and str(m_uid) == db_uid):
            items.append(mem)

    items.sort(key=lambda x: str(x.get("created_at") or ""), reverse=True)
    return items

@router.put("/{notification_id}/read")
async def mark_notification_read(notification_id: int, user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Mark a single notification as read"""
    for notif in IN_MEMORY_NOTIFICATIONS:
        if notif["id"] == notification_id:
            notif["is_read"] = True
            break
            
    if user and user.get("sub"):
        try:
            await db.execute(
                text("UPDATE notifications SET is_read = true WHERE id = :nid AND user_id = CAST(NULLIF(:uid, '') AS UUID)"),
                {"nid": notification_id, "uid": str(user.get("sub"))}
            )
            await db.commit()
        except Exception:
            await db.rollback()
            
    return {"status": "success"}

@router.put("/read-all")
async def mark_all_notifications_read(user: Optional[dict] = Depends(get_optional_user), db: AsyncSession = Depends(get_db)):
    """Mark all notifications as read"""
    for notif in IN_MEMORY_NOTIFICATIONS:
        if notif.get("target") != "admins":
            notif["is_read"] = True
        
    if user and user.get("sub"):
        try:
            await db.execute(
                text("UPDATE notifications SET is_read = true WHERE user_id = CAST(NULLIF(:uid, '') AS UUID) AND is_read = false"),
                {"uid": str(user.get("sub"))}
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
