"""Adaptive Sports Synchronization & Deduplicated Event Notification Engine.

Adjusts synchronization intervals dynamically based on:
- Remaining daily API-Football quota (Free tier: 100 requests/day)
- Presence of active live matches (`GET /fixtures?live=all` consolidated call)
- Competition priorities (`critical`, `high`, `normal`, `low`, `disabled`)
- Upcoming match kickoff windows

Also processes deduplicated notifications for:
- Kickoff reminders
- Goal events
- Red card events
- Half-time & Full-time score alerts
- Match postponements
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timedelta, timezone
import json
import logging
from typing import Any

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import async_session
from app.services.api_football_service import api_football_service

logger = logging.getLogger("SportsSyncScheduler")


class SportsSyncScheduler:
    _instance: SportsSyncScheduler | None = None

    def __init__(self) -> None:
        self._running: bool = False
        self._task: asyncio.Task[None] | None = None
        self._last_live_count: int = 0
        self._sent_event_keys: set[str] = set()
        self._previous_fixture_states: dict[int, dict[str, Any]] = {}

    @classmethod
    def get_instance(cls) -> SportsSyncScheduler:
        if cls._instance is None:
            cls._instance = SportsSyncScheduler()
        return cls._instance

    def compute_next_interval_seconds(self, active_live_matches: int) -> int:
        """Calculate the next adaptive poll interval based on remaining quota and active live fixtures."""
        summary = api_football_service.get_quota_summary()
        if not summary.get("sync_enabled", True):
            return 3600

        mode = str(summary.get("quota_mode", "normal"))
        base_live = int(summary.get("live_poll_interval_seconds", 360))
        base_idle = int(summary.get("idle_poll_interval_seconds", 3600))

        if mode == "exhausted":
            return 3600
        if active_live_matches <= 0:
            return base_idle
        if mode == "critical":
            return max(base_live * 4, 1500)  # 25 min when <=15 requests remain
        if mode == "conservative":
            return max(base_live * 2, 720)   # 12 min when <=35 requests remain
        return max(240, base_live)           # 6 min default during live games in normal mode

    async def trigger_manual_sync(
        self,
        db: AsyncSession,
        *,
        sync_type: str = "live_and_today",
        league_id: int | None = None,
        season: int | None = None,
    ) -> dict[str, Any]:
        """Authorized manual synchronization triggered from the React Admin CMS.
        Respects remaining API allowance and updates next scheduled sync timestamp.
        """
        await api_football_service.sync_config_and_quota_from_db(db)
        if api_football_service.remaining_requests <= 0 and sync_type != "status":
            return {
                "status": "quota_exhausted",
                "message": "Daily API-Football request allowance is exhausted. Serving cached data until 00:00 UTC reset.",
                "quota": api_football_service.get_quota_summary(),
            }

        results_summary: dict[str, Any] = {}
        now_utc = datetime.now(timezone.utc)
        today_str = now_utc.strftime("%Y-%m-%d")

        if sync_type in {"status", "all"}:
            st = await api_football_service.request("status", db=db, source="admin", force_refresh=True)
            results_summary["status"] = st.get("response")

        if sync_type in {"live", "live_and_today", "all"}:
            live_res = await api_football_service.request(
                "fixtures",
                {"live": "all"},
                db=db,
                source="admin",
                force_refresh=True,
            )
            live_items = live_res.get("response") if isinstance(live_res.get("response"), list) else []
            self._last_live_count = len(live_items)
            results_summary["live_fixtures_synced"] = len(live_items)
            await self.process_match_notifications(db, live_items)

        if sync_type in {"today", "live_and_today", "all"}:
            today_res = await api_football_service.request(
                "fixtures",
                {"date": today_str},
                db=db,
                source="admin",
                force_refresh=True,
            )
            today_items = today_res.get("response") if isinstance(today_res.get("response"), list) else []
            results_summary["today_fixtures_synced"] = len(today_items)

        if sync_type in {"competitions", "all"}:
            comp_res = await api_football_service.request(
                "leagues",
                {"current": "true"},
                db=db,
                source="admin",
                force_refresh=True,
            )
            comp_items = comp_res.get("response") if isinstance(comp_res.get("response"), list) else []
            results_summary["competitions_synced"] = len(comp_items)

        if sync_type == "standings" and league_id is not None:
            yr = season or 2024
            st_res = await api_football_service.request(
                "standings",
                {"league": league_id, "season": yr},
                db=db,
                source="admin",
                force_refresh=True,
            )
            st_items = st_res.get("response") if isinstance(st_res.get("response"), list) else []
            results_summary["standings_synced"] = len(st_items)

        next_interval = self.compute_next_interval_seconds(self._last_live_count)
        next_sync = now_utc + timedelta(seconds=next_interval)
        api_football_service._last_sync_at = now_utc.isoformat()
        api_football_service._next_sync_at = next_sync.isoformat()

        try:
            await db.execute(
                text(
                    "UPDATE public.sports_provider_config "
                    "SET last_sync_at = :ls, next_sync_at = :ns, updated_at = NOW() WHERE id = 1"
                ),
                {"ls": now_utc, "ns": next_sync},
            )
            await db.commit()
        except Exception:
            await db.rollback()

        return {
            "status": "success",
            "sync_type": sync_type,
            "synced_at": now_utc.isoformat(),
            "next_sync_at": next_sync.isoformat(),
            "results": results_summary,
            "quota": api_football_service.get_quota_summary(),
        }

    async def process_match_notifications(
        self,
        db: AsyncSession | None,
        fixture_items: list[dict[str, Any]],
    ) -> int:
        """Emit deduplicated notifications for goals, red cards, half-time, full-time,
        postponements, and kickoff reminders.
        """
        if db is None:
            return 0
        flags = api_football_service.get_quota_summary().get("feature_flags") or {}
        if not flags.get("enable_notifications", True):
            return 0

        emitted = 0
        for item in fixture_items[:30]:
            if not isinstance(item, dict):
                continue
            fx = item.get("fixture") or {}
            tm = item.get("teams") or {}
            gl = item.get("goals") or {}
            st = fx.get("status") or {}
            fid = int(fx.get("id") or 0)
            if not fid:
                continue

            home_name = str((tm.get("home") or {}).get("name") or "Home")
            away_name = str((tm.get("away") or {}).get("name") or "Away")
            h_goals = int(gl.get("home") or 0)
            a_goals = int(gl.get("away") or 0)
            short_status = str(st.get("short") or "NS").upper()
            elapsed = st.get("elapsed")

            prev = self._previous_fixture_states.get(fid)
            self._previous_fixture_states[fid] = {
                "status": short_status,
                "home_goals": h_goals,
                "away_goals": a_goals,
            }

            events_to_notify: list[tuple[str, str, str, str]] = []

            # 1. Score change (Goal notification)
            if prev is not None and (h_goals > int(prev.get("home_goals", 0)) or a_goals > int(prev.get("away_goals", 0))):
                dedup_key = f"goal:{fid}:{h_goals}-{a_goals}"
                title = f"⚽ GOAL! {home_name} {h_goals} - {a_goals} {away_name}"
                body = f"Live score update ({elapsed or short_status}'): {home_name} {h_goals} - {a_goals} {away_name}."
                events_to_notify.append((dedup_key, "goal", title, body))

            # 2. Half-Time transition
            if short_status == "HT" and (prev is None or prev.get("status") != "HT"):
                dedup_key = f"ht:{fid}"
                title = f"⏱️ Half-Time: {home_name} {h_goals} - {a_goals} {away_name}"
                body = f"Half-time whistle at {home_name} vs {away_name}."
                events_to_notify.append((dedup_key, "halftime", title, body))

            # 3. Full-Time transition
            if short_status in {"FT", "AET", "PEN"} and (prev is None or prev.get("status") not in {"FT", "AET", "PEN"}):
                dedup_key = f"ft:{fid}"
                title = f"🏁 Full-Time: {home_name} {h_goals} - {a_goals} {away_name}"
                body = f"Final score: {home_name} {h_goals} - {a_goals} {away_name}."
                events_to_notify.append((dedup_key, "fulltime", title, body))

            # 4. Postponement
            if short_status == "PST" and (prev is None or prev.get("status") != "PST"):
                dedup_key = f"pst:{fid}"
                title = f"⚠️ Match Postponed: {home_name} vs {away_name}"
                body = f"The fixture {home_name} vs {away_name} has been postponed."
                events_to_notify.append((dedup_key, "postponed", title, body))

            # 5. Red cards in events array
            raw_events = item.get("events")
            if isinstance(raw_events, list):
                for ev in raw_events:
                    if not isinstance(ev, dict):
                        continue
                    ev_type = str(ev.get("type") or "").lower()
                    ev_detail = str(ev.get("detail") or "").lower()
                    if ev_type == "card" and "red" in ev_detail:
                        player_name = str((ev.get("player") or {}).get("name") or "Player")
                        minute = (ev.get("time") or {}).get("elapsed") or ""
                        dedup_key = f"redcard:{fid}:{player_name}:{minute}"
                        title = f"🟥 Red Card: {player_name} ({minute}')"
                        body = f"{player_name} sent off in {home_name} vs {away_name} ({h_goals}-{a_goals})."
                        events_to_notify.append((dedup_key, "red_card", title, body))

            for dedup_key, ev_kind, title, body in events_to_notify:
                if await self._emit_deduplicated_notification(db, dedup_key, fid, ev_kind, title, body):
                    emitted += 1

        # 6. Process pending user kickoff reminders due within 30 minutes
        try:
            rem_res = await db.execute(
                text(
                    "SELECT id::text, user_id::text, fixture_id, match_title, kickoff_at "
                    "FROM public.sports_match_reminders "
                    "WHERE is_sent = FALSE AND kickoff_at IS NOT NULL "
                    "AND kickoff_at <= NOW() + INTERVAL '30 minutes' "
                    "AND kickoff_at >= NOW() - INTERVAL '15 minutes' LIMIT 25"
                )
            )
            for row in rem_res.all():
                rem_id, uid, rfid, mtitle, _ = row
                dedup_key = f"kickoff_rem:{uid}:{rfid}"
                if await self._emit_deduplicated_notification(
                    db,
                    dedup_key,
                    int(rfid),
                    "kickoff_reminder",
                    f"🔔 Kickoff Soon: {mtitle or f'Match #{rfid}'}",
                    f"{mtitle or 'Your followed match'} kicks off shortly! Tap to follow live scores.",
                    target_user_id=uid,
                ):
                    await db.execute(
                        text("UPDATE public.sports_match_reminders SET is_sent = TRUE WHERE id = CAST(:id AS UUID)"),
                        {"id": rem_id},
                    )
                    emitted += 1
            await db.commit()
        except Exception:
            await db.rollback()

        return emitted

    async def _emit_deduplicated_notification(
        self,
        db: AsyncSession,
        dedup_key: str,
        fixture_id: int,
        event_type: str,
        title: str,
        body: str,
        *,
        target_user_id: str | None = None,
    ) -> bool:
        if dedup_key in self._sent_event_keys:
            return False
        self._sent_event_keys.add(dedup_key)
        try:
            ins = await db.execute(
                text(
                    "INSERT INTO public.sports_notification_events_sent (event_dedup_key, fixture_id, event_type) "
                    "VALUES (:k, :fid, :et) ON CONFLICT (event_dedup_key) DO NOTHING RETURNING event_dedup_key"
                ),
                {"k": dedup_key, "fid": fixture_id, "et": event_type},
            )
            if ins.first() is None:
                return False
            await db.execute(
                text(
                    "INSERT INTO public.notifications (user_id, type, title, body, reference_id, target) "
                    "VALUES (CAST(NULLIF(:uid, '') AS UUID), 'sports_alert', :title, :body, :ref, 'user')"
                ),
                {
                    "uid": target_user_id or "",
                    "title": title,
                    "body": body,
                    "ref": str(fixture_id),
                },
            )
            await db.commit()
            return True
        except Exception:
            await db.rollback()
            return False


sports_sync_scheduler = SportsSyncScheduler.get_instance()
