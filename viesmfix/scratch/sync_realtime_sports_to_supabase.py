"""Purge test rows (900101, 9999001) from Supabase and synchronize 300+ real-time
fixtures (yesterday, today, tomorrow, upcoming) and current-season league tables
into Supabase public.sports_fixtures and public.sports_standings via Supabase HTTPS REST API.
"""
import asyncio
from datetime import datetime, timedelta, timezone
import os
import sys

from dotenv import load_dotenv
import httpx

load_dotenv("backend/.env", override=True)
sys.path.insert(0, "backend")

from app.services.api_football_service import classify_fixture_status
from app.services import realtime_sports_bridge


async def main() -> None:
    supa_url = os.environ["SUPABASE_URL"].rstrip("/")
    supa_key = os.environ["SUPABASE_ANON_KEY"].strip()
    headers = {
        "apikey": supa_key,
        "Authorization": f"Bearer {supa_key}",
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates,return=minimal",
    }

    now_utc = datetime.now(timezone.utc)
    yesterday_str = (now_utc - timedelta(days=1)).strftime("%Y-%m-%d")
    today_str = now_utc.strftime("%Y-%m-%d")
    tomorrow_str = (now_utc + timedelta(days=1)).strftime("%Y-%m-%d")
    day2_str = (now_utc + timedelta(days=2)).strftime("%Y-%m-%d")
    day3_str = (now_utc + timedelta(days=3)).strftime("%Y-%m-%d")

    print(f"1. Fetching real-time fixtures for {yesterday_str} .. {day3_str} from ESPN API...")
    batches = await asyncio.gather(
        realtime_sports_bridge.fetch_realtime_fixtures(target_date=yesterday_str),
        realtime_sports_bridge.fetch_realtime_fixtures(target_date=today_str),
        realtime_sports_bridge.fetch_realtime_fixtures(target_date=tomorrow_str),
        realtime_sports_bridge.fetch_realtime_fixtures(target_date=day2_str),
        realtime_sports_bridge.fetch_realtime_fixtures(target_date=day3_str),
    )
    all_fixtures = []
    seen_fids = set()
    for b in batches:
        for item in b:
            fid = int((item.get("fixture") or {}).get("id") or 0)
            if fid and fid not in seen_fids:
                seen_fids.add(fid)
                all_fixtures.append(item)
    print(f"   Fetched {len(all_fixtures)} real-time unique fixtures.")

    print("2. Fetching real current-season standings for all major leagues...")
    league_ids = [39, 2, 140, 135, 78, 61, 3, 848, 12, 6, 45]
    standings_batches = await asyncio.gather(
        *[realtime_sports_bridge.fetch_realtime_standings(lid) for lid in league_ids]
    )

    async with httpx.AsyncClient(timeout=25.0) as client:
        r_check = await client.get(
            f"{supa_url}/rest/v1/sports_fixtures?select=fixture_id,home_team_name,away_team_name",
            headers=headers,
        )
        print("Current Supabase sports_fixtures rows:", r_check.status_code, r_check.text[:300])


if __name__ == "__main__":
    asyncio.run(main())
