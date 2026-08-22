from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Depends, Query
import json
import logging
from datetime import datetime, timezone

from app.websockets.manager import manager
from app.core.security import verify_jwt_token
from app.core.database import get_db
from sqlalchemy.ext.asyncio import AsyncSession

logger = logging.getLogger("WebSocketRoutes")

router = APIRouter()

# Simple profanity filter
PROFANITY_LIST = ["badword1", "badword2", "spam"]

def contains_profanity(text: str) -> bool:
    text_lower = text.lower()
    return any(bad in text_lower for bad in PROFANITY_LIST)

@router.websocket("/chat/{content_id}")
async def websocket_chat_endpoint(
    websocket: WebSocket, 
    content_id: str, 
    token: str = Query(...),
    db: AsyncSession = Depends(get_db)
):
    """WebSocket for VOD/Live Event Watch Party Chat Rooms"""
    # 1. Authenticate via token
    user_payload = verify_jwt_token(token)
    if not user_payload:
        await websocket.close(code=1008, reason="Invalid authentication token")
        return
        
    user_id = user_payload.get("sub", "unknown_user")
    username = user_payload.get("username", "Anonymous")
    room_name = f"chat_{content_id}"

    # 2. Connect user
    await manager.connect(websocket, room_name, user_id)
    
    # 3. Announce connection
    await manager.broadcast({
        "type": "system",
        "message": f"{username} joined the watch party",
        "timestamp": datetime.now(timezone.utc).isoformat()
    }, room_name)
    
    try:
        while True:
            # 4. Receive messages
            data = await websocket.receive_text()
            try:
                payload = json.loads(data)
                msg_type = payload.get("type", "chat")
                text_content = payload.get("text", "").strip()
                
                # Apply profanity filter
                if msg_type == "chat" and contains_profanity(text_content):
                    await manager.send_personal_message({
                        "type": "system",
                        "error": "Message blocked due to profanity filter."
                    }, websocket)
                    continue
                    
                # Broadcast valid message
                await manager.broadcast({
                    "type": msg_type,
                    "user_id": user_id,
                    "username": username,
                    "text": text_content,
                    "timestamp": datetime.now(timezone.utc).isoformat()
                }, room_name)
                
            except json.JSONDecodeError:
                await manager.send_personal_message({"type": "error", "message": "Invalid JSON format"}, websocket)

    except WebSocketDisconnect:
        manager.disconnect(websocket, room_name, user_id)
        await manager.broadcast({
            "type": "system",
            "message": f"{username} left the watch party",
            "timestamp": datetime.now(timezone.utc).isoformat()
        }, room_name)

@router.websocket("/live/{event_id}")
async def websocket_live_endpoint(
    websocket: WebSocket, 
    event_id: str, 
    token: str = Query(...)
):
    """Dedicated WebSocket for synchronous live stream events (status, polling, synced playback)"""
    user_payload = verify_jwt_token(token)
    if not user_payload:
        await websocket.close(code=1008)
        return
        
    user_id = user_payload.get("sub", "unknown")
    room_name = f"live_{event_id}"
    
    await manager.connect(websocket, room_name, user_id)
    try:
        while True:
            # Clients can send sync events
            data = await websocket.receive_text()
            payload = json.loads(data)
            
            # e.g., vote on a live poll
            if payload.get("type") == "poll_vote":
                # handle vote...
                pass
                
    except WebSocketDisconnect:
        manager.disconnect(websocket, room_name, user_id)

# ---------- Phase 8: AI Integration ----------
@router.websocket("/support")
async def websocket_support_endpoint(websocket: WebSocket, token: str = Query(...)):
    """Customer Support Chatbot: Handles Tier 1 automated support queries via WebSocket"""
    user_payload = verify_jwt_token(token)
    if not user_payload:
        await websocket.close(code=1008)
        return
        
    user_id = user_payload.get("sub", "unknown")
    room_name = f"support_{user_id}"
    
    await manager.connect(websocket, room_name, user_id)
    
    # Send welcome message
    await manager.send_personal_message({
        "type": "support_bot",
        "text": "Hello! I am your AI automated support assistant. How can I help you today?",
        "timestamp": datetime.now(timezone.utc).isoformat()
    }, websocket)
    
    try:
        while True:
            data = await websocket.receive_text()
            try:
                payload = json.loads(data)
                user_text = payload.get("text", "").lower()
                
                # Simple heuristical Tier-1 bot logic
                bot_reply = "I've routed your request to our human administrative team. They will email you shortly."
                if "password" in user_text:
                    bot_reply = "You can reset your password by going to the Profile settings and clicking 'Forgot Password'."
                elif "cancel" in user_text or "refund" in user_text:
                    bot_reply = "You can manage your active subscription in the Billing dashboard. If you need a refund, I can create a ticket."
                elif "video" in user_text or "play" in user_text:
                    bot_reply = "If you are experiencing playback issues, try clearing your browser cache or lowering the stream quality."
                    
                await manager.send_personal_message({
                    "type": "support_bot",
                    "text": bot_reply,
                    "timestamp": datetime.now(timezone.utc).isoformat()
                }, websocket)
                
            except json.JSONDecodeError:
                await manager.send_personal_message({"type": "error", "message": "Invalid JSON"}, websocket)

    except WebSocketDisconnect:
        manager.disconnect(websocket, room_name, user_id)
