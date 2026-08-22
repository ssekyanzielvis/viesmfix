from fastapi import APIRouter, Query, HTTPException
from typing import Optional
import os
import httpx
from datetime import datetime, timedelta

router = APIRouter(prefix="/sports", tags=["sports"])

def adapt_api_football_event(item):
    fixture = item.get("fixture", {})
    league = item.get("league", {})
    teams = item.get("teams", {})
    goals = item.get("goals", {})
    
    # Map status
    status_short = fixture.get("status", {}).get("short", "")
    if status_short in ["1H", "HT", "2H", "ET", "P", "LIVE"]:
        status = "LIVE"
    elif status_short in ["NS", "TBD"]:
        status = "UPCOMING"
    elif status_short in ["FT", "AET", "PEN"]:
        status = "FINISHED"
    else:
        status = "UNKNOWN"
        
    return {
        "id": str(fixture.get("id")),
        "league": {
            "id": str(league.get("id")),
            "name": league.get("name"),
            "logo": league.get("logo")
        },
        "homeTeam": {
            "id": str(teams.get("home", {}).get("id")),
            "name": teams.get("home", {}).get("name"),
            "logo": teams.get("home", {}).get("logo")
        },
        "awayTeam": {
            "id": str(teams.get("away", {}).get("id")),
            "name": teams.get("away", {}).get("name"),
            "logo": teams.get("away", {}).get("logo")
        },
        "startTime": fixture.get("date"),
        "status": status,
        "score": {
            "home": goals.get("home", 0) if goals.get("home") is not None else 0,
            "away": goals.get("away", 0) if goals.get("away") is not None else 0
        },
        "sportType": "football",
        "streamUrl": None
    }

# Shared mock events for endpoints to return
MOCK_EVENTS = [
    {
        "id": "match_1",
        "league": {"id": "1", "name": "Premier League"},
        "homeTeam": {"id": "1", "name": "Arsenal", "logo": "https://media.api-sports.io/football/teams/42.png"},
        "awayTeam": {"id": "2", "name": "Chelsea", "logo": "https://media.api-sports.io/football/teams/49.png"},
        "startTime": datetime.utcnow().isoformat() + "Z",
        "status": "LIVE",
        "score": {"home": 2, "away": 1},
        "sportType": "football",
        "streamUrl": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": "match_2",
        "league": {"id": "2", "name": "NBA"},
        "homeTeam": {"id": "3", "name": "Lakers", "logo": "https://upload.wikimedia.org/wikipedia/commons/3/3c/Los_Angeles_Lakers_logo.svg"},
        "awayTeam": {"id": "4", "name": "Warriors", "logo": "https://upload.wikimedia.org/wikipedia/en/0/01/Golden_State_Warriors_logo.svg"},
        "startTime": (datetime.utcnow() + timedelta(hours=2)).isoformat() + "Z",
        "status": "UPCOMING",
        "sportType": "basketball"
    }
]

async def fetch_sports_data(endpoint: str, params: dict = None):
    sports_api_key = os.getenv("SPORTS_API_KEY")
    sports_api_host = os.getenv("SPORTS_API_HOST", "https://v3.football.api-sports.io").rstrip("/")
    
    if sports_api_key and sports_api_key != "your_sports_api_key_here":
        try:
            async with httpx.AsyncClient() as client:
                headers = {"x-apisports-key": sports_api_key}
                response = await client.get(
                    f"{sports_api_host}/{endpoint}",
                    headers=headers,
                    params=params,
                    timeout=10.0
                )
                response.raise_for_status()
                data = response.json()
                
                if data.get("response"):
                    return [adapt_api_football_event(item) for item in data["response"]]
        except Exception:
            pass
    return None

@router.get("/live")
async def get_live_matches(
    sport_type: Optional[str] = None,
    league_id: Optional[str] = None,
    region: Optional[str] = None
):
    events = await fetch_sports_data("fixtures", {"live": "all"})
    if events is not None:
        return {"status": "success", "events": events}
        
    return {"status": "success", "events": [e for e in MOCK_EVENTS if e["status"] == "LIVE"]}

@router.get("/upcoming")
async def get_upcoming_matches(
    sport_type: Optional[str] = None,
    league_id: Optional[str] = None,
    region: Optional[str] = None,
    from_date: Optional[str] = None,
    to_date: Optional[str] = None,
    page: int = 1,
    page_size: int = 20
):
    # If from_date isn't specified, use today's date for upcoming fixtures
    date_str = from_date or datetime.utcnow().strftime("%Y-%m-%d")
    events = await fetch_sports_data("fixtures", {"date": date_str})
    
    if events is not None:
        return {"status": "success", "events": [e for e in events if e["status"] == "UPCOMING"]}
        
    return {"status": "success", "events": [e for e in MOCK_EVENTS if e["status"] == "UPCOMING"]}

@router.get("/match/{match_id}")
async def get_match_details(match_id: str):
    events = await fetch_sports_data("fixtures", {"id": match_id})
    if events and len(events) > 0:
        return {"status": "success", "event": events[0]}
        
    event = next((e for e in MOCK_EVENTS if e["id"] == match_id), None)
    if not event:
        raise HTTPException(status_code=404, detail="Match not found")
        
    return {"status": "success", "event": event}
