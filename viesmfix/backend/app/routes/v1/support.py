import asyncio
from fastapi import APIRouter, Depends, HTTPException, Body
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from pydantic import BaseModel, Field
import uuid

from app.core.database import get_db
from app.core.security import get_optional_user
from app.services.ai_service import AIService
from app.services.notification_service import NotificationService

router = APIRouter()

class TicketRequest(BaseModel):
    category: str = Field(..., description="Category of the ticket")
    subject: str = Field(..., description="Brief summary")
    message: str = Field(..., description="Detailed message")

@router.post("/tickets")
async def create_ticket(
    payload: TicketRequest,
    user: dict | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db)
):
    user_id = user.get("sub") if user else None
    
    # 1. Analyze Sentiment via AI
    ai_result = await AIService.analyze_ticket_sentiment(payload.subject, payload.message)
    priority = ai_result.get("priority", "Normal")
    sentiment = ai_result.get("sentiment", "Neutral")

    ticket_id = str(uuid.uuid4())

    # 2. Save to Database using SQLAlchemy raw SQL
    query = text("""
        INSERT INTO user_feedback (id, user_id, category, subject, message, priority, ai_sentiment, status)
        VALUES (CAST(:id AS UUID), CAST(:user_id AS UUID), :category, :subject, :message, :priority, :ai_sentiment, 'Open')
    """)
    
    await db.execute(query, {
        "id": ticket_id,
        "user_id": user_id,
        "category": payload.category,
        "subject": payload.subject,
        "message": payload.message,
        "priority": priority,
        "ai_sentiment": sentiment
    })
    
    ticket_data = {
        "id": ticket_id,
        "user_id": user_id,
        "category": payload.category,
        "subject": payload.subject,
        "message": payload.message,
        "priority": priority,
        "ai_sentiment": sentiment,
        "status": "Open"
    }

    # 3. Trigger Async Notifications
    asyncio.create_task(NotificationService.send_support_email(ticket_data))
    asyncio.create_task(NotificationService.send_slack_webhook(ticket_data))

    return {
        "success": True,
        "message": "Ticket submitted successfully.",
        "ticket": ticket_data
    }
