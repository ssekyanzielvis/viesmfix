from typing import Dict, List, Set, Any
from fastapi import WebSocket
import json
import logging
from datetime import datetime, timezone

logger = logging.getLogger("WebSocketManager")

class ConnectionManager:
    def __init__(self):
        # Room -> List of active websockets
        self.active_connections: Dict[str, List[WebSocket]] = {}
        # UserID -> Set of Rooms they are in
        self.user_connections: Dict[str, Set[str]] = {}
        # WS -> Metadata mapping
        self.connection_metadata: Dict[WebSocket, Dict[str, Any]] = {}

    async def connect(self, websocket: WebSocket, room: str, user_id: str):
        await websocket.accept()
        
        if room not in self.active_connections:
            self.active_connections[room] = []
        self.active_connections[room].append(websocket)
        
        if user_id not in self.user_connections:
            self.user_connections[user_id] = set()
        self.user_connections[user_id].add(room)
        
        self.connection_metadata[websocket] = {
            "user_id": user_id,
            "connected_at": datetime.now(timezone.utc).isoformat()
        }
        logger.info(f"User {user_id} connected to room {room}.")

    def disconnect(self, websocket: WebSocket, room: str, user_id: str):
        if room in self.active_connections:
            if websocket in self.active_connections[room]:
                self.active_connections[room].remove(websocket)
            if len(self.active_connections[room]) == 0:
                del self.active_connections[room]
                
        if user_id in self.user_connections:
            if room in self.user_connections[user_id]:
                self.user_connections[user_id].remove(room)
            if len(self.user_connections[user_id]) == 0:
                del self.user_connections[user_id]
                
        if websocket in self.connection_metadata:
            del self.connection_metadata[websocket]
            
        logger.info(f"User {user_id} disconnected from room {room}.")

    async def send_personal_message(self, message: dict, websocket: WebSocket):
        await websocket.send_text(json.dumps(message))

    async def broadcast(self, message: dict, room: str):
        if room in self.active_connections:
            payload = json.dumps(message)
            # Send to all connected clients in the room concurrently
            for connection in self.active_connections[room]:
                try:
                    await connection.send_text(payload)
                except Exception as e:
                    logger.warning(f"Failed to send message to a client in {room}: {e}")

manager = ConnectionManager()
