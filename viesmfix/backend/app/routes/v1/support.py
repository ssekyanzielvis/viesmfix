import asyncio
import time
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, Body
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from pydantic import BaseModel, Field
import uuid

from app.core.database import get_db, async_session
from app.core.security import get_optional_user
from app.services.ai_service import AIService
from app.services.notification_service import NotificationService
from app.routes.v1.notifications import IN_MEMORY_NOTIFICATIONS

router = APIRouter()

IN_MEMORY_TICKETS: list[dict] = []

class TicketRequest(BaseModel):
    category: str = Field(..., description="Category of the ticket")
    subject: str = Field(..., description="Brief summary")
    message: str = Field(..., description="Detailed message")


async def _enrich_ticket_sentiment(ticket_id: str, subject: str, message: str) -> None:
    """Enrich a saved ticket without delaying the user's submission response."""
    try:
        ai_result = await AIService.analyze_ticket_sentiment(subject, message)
        async with async_session() as session:
            await session.execute(
                text(
                    "UPDATE user_feedback SET priority = :priority, ai_sentiment = :sentiment "
                    "WHERE id = CAST(:id AS UUID)"
                ),
                {
                    "id": ticket_id,
                    "priority": ai_result.get("priority", "Normal"),
                    "sentiment": ai_result.get("sentiment", "Neutral"),
                },
            )
            await session.commit()
    except Exception:
        # Ticket persistence and support notification must not depend on AI uptime.
        return

@router.post("/tickets")
async def create_ticket(
    payload: TicketRequest,
    user: dict | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db)
):
    raw_user_id = str(user.get("sub")) if user and user.get("sub") else None
    db_user_id: str | None = None
    if raw_user_id:
        try:
            uuid.UUID(raw_user_id)
            u_res = await asyncio.wait_for(
                db.execute(
                    text("SELECT id FROM auth.users WHERE id = CAST(:uid AS UUID) LIMIT 1"),
                    {"uid": raw_user_id},
                ),
                timeout=8.0,
            )
            if u_res.first() is not None:
                db_user_id = raw_user_id
        except Exception:
            db_user_id = None

    allowed_categories = {"Bug", "Feature Request", "General Inquiry", "Other"}
    category = payload.category if payload.category in allowed_categories else "Other"
    ticket_id = str(uuid.uuid4())

    # Save first with safe defaults so a slow/unavailable AI provider cannot
    # make a user's feedback request time out or lose the ticket.
    query = text("""
        INSERT INTO user_feedback (id, user_id, category, subject, message, priority, ai_sentiment, status)
        VALUES (CAST(:id AS UUID), CAST(NULLIF(:user_id, '') AS UUID), :category, :subject, :message, :priority, :ai_sentiment, 'Open')
    """)
    
    ticket_data = {
        "id": ticket_id,
        "user_id": db_user_id,
        "category": category,
        "subject": payload.subject,
        "message": payload.message,
        "priority": "Normal",
        "ai_sentiment": "Pending analysis",
        "status": "Open",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    try:
        await asyncio.wait_for(
            db.execute(query, {
                "id": ticket_id,
                "user_id": db_user_id or "",
                "category": category,
                "subject": payload.subject,
                "message": payload.message,
                "priority": "Normal",
                "ai_sentiment": "Pending analysis",
            }),
            timeout=8.0,
        )
        await asyncio.wait_for(db.commit(), timeout=8.0)
    except Exception:
        await db.rollback()
        IN_MEMORY_TICKETS.insert(0, ticket_data)
    
    # Notify administrators immediately, then enrich the ticket asynchronously.
    try:
        await asyncio.wait_for(
            db.execute(
                text(
                    "INSERT INTO notifications "
                    "(user_id, type, title, body, reference_id, target) "
                    "VALUES (NULL, 'support_ticket', :title, :body, :reference_id, 'admins')"
                ),
                {
                    "title": f"New feedback: {payload.subject}",
                    "body": f"{category} feedback requires review.",
                    "reference_id": ticket_id,
                },
            ),
            timeout=8.0,
        )
        await asyncio.wait_for(db.commit(), timeout=8.0)
    except Exception:
        await db.rollback()
        IN_MEMORY_NOTIFICATIONS.insert(0, {
            "id": int(time.time() * 1000),
            "user_id": "all",
            "type": "support_ticket",
            "title": f"New feedback: {payload.subject}",
            "body": f"{category} feedback requires review.",
            "is_read": False,
            "reference_id": ticket_id,
            "target": "admins",
            "created_at": ticket_data["created_at"],
        })

    asyncio.create_task(_enrich_ticket_sentiment(ticket_id, payload.subject, payload.message))
    asyncio.create_task(NotificationService.send_support_email(ticket_data))
    asyncio.create_task(NotificationService.send_slack_webhook(ticket_data))

    return {
        "success": True,
        "message": "Ticket submitted successfully.",
        "ticket": ticket_data
    }
