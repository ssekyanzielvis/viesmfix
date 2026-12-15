"""Enterprise Live Sports & API-Football V3 Router for ViesMFlix (VMF).

Provides:
- Sports Overview, Live Scores, Match Centre, Competitions, Team/Player profiles, and My Sports
- Admin API-Football Connection Verification, Quota Management Dashboard, Adaptive Sync Controls,
  Competition Prioritization, Authorized Live Video Broadcast Linkage, and Genuine Viewer Analytics.
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timedelta, timezone
import json
from typing import Any, Optional
import uuid

from fastapi import APIRouter, Body, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import get_optional_user
from app.routes.v1.engagement import _resolve_user_identity
from app.services.api_football_service import (
    DEFAULT_PRIORITY_LEAGUES,
    PRIORITY_WEIGHTS,
    SUPPORTED_ENDPOINTS,
    api_football_service,
)
from app.services.entitlement_service import resolve_user_entitlements
from app.services.sports_sync_scheduler import sports_sync_scheduler

router = APIRouter(prefix="/sports", tags=["sports"])


# ── Pydantic Request Schemas ─────────────────────────────────────────────────

class AdminSportsConfigUpdate(BaseModel):
    sync_enabled: Optional[bool] = None
    daily_budget_limit: Optional[int] = Field(default=None, ge=10, le=100000)
    reserved_admin_quota: Optional[int] = Field(default=None, ge=0, le=50)
    low_quota_threshold: Optional[int] = Field(default=None, ge=5, le=90)
    critical_quota_threshold: Optional[int] = Field(default=None, ge=1, le=50)
    live_poll_interval_seconds: Optional[int] = Field(default=None, ge=60, le=7200)
    idle_poll_interval_seconds: Optional[int] = Field(default=None, ge=300, le=86400)
    cache_ttls: Optional[dict[str, int]] = None
    feature_flags: Optional[dict[str, bool]] = None


class CompetitionPriorityUpdate(BaseModel):
    priority: str = Field(..., description="critical, high, normal, low, or disabled")
    is_featured: Optional[bool] = None
    sort_order: Optional[int] = None


class ManualSyncRequest(BaseModel):
    sync_type: str = Field(default="live_and_today", description="status, live, today, live_and_today, competitions, standings, all")
    league_id: Optional[int] = None
    season: Optional[int] = None


class BroadcastLinkRequest(BaseModel):
    fixture_id: int
    title: Optional[str] = None
    stream_url: str
    cloudflare_stream_id: Optional[str] = None
    highlight_url: Optional[str] = None
    access_tier: str = Field(default="free", description="free, silver, gold, diamond, or ppv")
    ppv_price: Optional[float] = None
    ppv_currency: str = "UGX"
    is_verified_playable: bool = True
    drm_protected: bool = False
    status: str = "live"


class UserSportsPreferencesUpdate(BaseModel):
    favorite_team_ids: Optional[list[int]] = None
    favorite_teams_meta: Optional[list[dict[str, Any]]] = None
    followed_league_ids: Optional[list[int]] = None
    notify_kickoff: Optional[bool] = None
    notify_goals: Optional[bool] = None
    notify_red_cards: Optional[bool] = None
    notify_halftime: Optional[bool] = None
    notify_fulltime: Optional[bool] = None
    notify_postponements: Optional[bool] = None


class MatchReminderCreate(BaseModel):
    match_title: Optional[str] = None
    kickoff_at: Optional[str] = None
    remind_minutes_before: int = 15


# ── Backward-Compatible Helper for live.py ───────────────────────────────────

async def fetch_sports_data(
    endpoint: str,
    params: dict[str, Any] | None = None,
    db: AsyncSession | None = None,
) -> list[dict[str, Any]] | None:
    """Quota-governed helper used by legacy callers (e.g. live.py)."""
    res = await api_football_service.request(endpoint, params, db=db, source="api")
    items = res.get("response")
    if not isinstance(items, list) or not items:
        return None
    bmap = await api_football_service.get_broadcast_map(db)
    pmap = await api_football_service.get_priority_map(db)
    synced_at = str(res.get("synced_at") or datetime.now(timezone.utc).isoformat())
    is_stale = bool(res.get("is_stale", False))
    if endpoint.strip("/") == "fixtures":
        return [
            api_football_service.format_fixture_card(
                item,
                broadcast_map=bmap,
                priority_map=pmap,
                synced_at=synced_at,
                is_stale=is_stale,
            )
            for item in items
            if isinstance(item, dict)
        ]
    return items


def _group_fixtures_by_competition(fixtures: list[dict[str, Any]]) -> list[dict[str, Any]]:
    groups: dict[str, dict[str, Any]] = {}
    for fx in fixtures:
        lg = fx.get("league") or {}
        lid = str(lg.get("id") or "0")
        if lid not in groups:
            groups[lid] = {
                "league_id": int(lid) if lid.isdigit() else 0,
                "name": lg.get("name") or "Football",
                "country": lg.get("country"),
                "logo": lg.get("logo"),
                "priority": fx.get("priority") or "normal",
                "priority_weight": int(fx.get("priority_weight") or 3),
                "sort_order": int(fx.get("sort_order") or 100),
                "matches": [],
            }
        groups[lid]["matches"].append(fx)

    sorted_groups = sorted(
        groups.values(),
        key=lambda g: (int(g.get("priority_weight", 3)), int(g.get("sort_order", 100)), str(g.get("name", ""))),
    )
    return sorted_groups


async def _load_fixtures_for_date_or_live(
    db: AsyncSession,
    *,
    live_only: bool = False,
    target_date: str | None = None,
    league_id: int | None = None,
    team_id: int | None = None,
    source: str = "api",
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Fetch fixtures via quota-governed API-Football service with automatic Supabase L2 fallback."""
    bmap = await api_football_service.get_broadcast_map(db)
    pmap = await api_football_service.get_priority_map(db)

    params: dict[str, Any] = {}
    if live_only:
        params["live"] = "all"
    else:
        params["date"] = target_date or datetime.now(timezone.utc).strftime("%Y-%m-%d")
        if league_id is not None:
            params["league"] = league_id

    res = await api_football_service.request("fixtures", params, db=db, source=source)
    raw_items = res.get("response") if isinstance(res.get("response"), list) else []
    synced_at = str(res.get("synced_at") or datetime.now(timezone.utc).isoformat())
    is_stale = bool(res.get("is_stale", False))

    formatted: list[dict[str, Any]] = []
    if raw_items:
        for item in raw_items:
            if not isinstance(item, dict):
                continue
            card = api_football_service.format_fixture_card(
                item,
                broadcast_map=bmap,
                priority_map=pmap,
                synced_at=synced_at,
                is_stale=is_stale,
            )
            if card.get("priority") == "disabled":
                continue
            if league_id is not None and int((card.get("league") or {}).get("league_id") or 0) != league_id:
                continue
            if team_id is not None and team_id not in {card.get("home_team_id"), card.get("away_team_id")}:
                continue
            formatted.append(card)

    # If upstream returned empty (e.g. quota exhausted or no live matches), query Supabase sports_fixtures
    if not formatted:
        db_cards = await api_football_service.get_cached_fixtures_from_db(
            db,
            status_category="live" if live_only else None,
            target_date=None if live_only else (target_date or datetime.now(timezone.utc).strftime("%Y-%m-%d")),
            league_id=league_id,
            team_id=team_id,
            limit=120,
        )
        formatted = [c for c in db_cards if c.get("priority") != "disabled"]

    # Sort by priority weight, then sort_order, then kickoff time
    formatted.sort(
        key=lambda x: (
            0 if x.get("has_authorized_stream") else 1,
            0 if x.get("status") == "live" else 1,
            int(x.get("priority_weight", 3)),
            int(x.get("sort_order", 100)),
            str(x.get("kickoff_at", "")),
        )
    )

    meta = {
        "synced_at": synced_at,
        "data_age_seconds": int(res.get("data_age_seconds") or 0),
        "is_stale": is_stale,
        "degraded_reason": res.get("degraded_reason"),
        "cache_layer": res.get("cache_layer", "L2_SUPABASE"),
        "quota_mode": api_football_service.quota_mode,
        "remaining_requests": api_football_service.remaining_requests,
    }
    return formatted, meta


# ── 1. Sports Overview Endpoint ──────────────────────────────────────────────

@router.get("/overview")
async def get_sports_overview(
    date_str: Optional[str] = Query(default=None, alias="date"),
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Comprehensive Sports Overview payload for the Flutter Live Sports landing tab."""
    today_utc = date_str or datetime.now(timezone.utc).strftime("%Y-%m-%d")

    live_matches, live_meta = await _load_fixtures_for_date_or_live(db, live_only=True)
    today_fixtures, today_meta = await _load_fixtures_for_date_or_live(db, live_only=False, target_date=today_utc)

    # Merge live matches into today's fixtures view if any are missing
    seen_ids = {int(m.get("fixture_id") or 0) for m in today_fixtures}
    all_pool = list(today_fixtures)
    for lm in live_matches:
        fid = int(lm.get("fixture_id") or 0)
        if fid and fid not in seen_ids:
            seen_ids.add(fid)
            all_pool.insert(0, lm)

    featured_matches = [
        m for m in all_pool
        if m.get("has_authorized_stream") or m.get("is_featured") or m.get("priority") in {"critical", "high"}
    ][:12]
    if not featured_matches:
        featured_matches = all_pool[:8]

    upcoming_matches = [m for m in all_pool if m.get("status") == "upcoming"][:30]
    recent_results = [m for m in all_pool if m.get("status") == "finished"][:25]
    available_broadcasts = [m for m in all_pool if m.get("has_authorized_stream")]

    # Popular competitions
    comp_res = await get_competitions(db=db)
    competitions = comp_res.get("competitions", [])

    # User preferences (favorite teams & followed leagues)
    prefs = await _get_user_preferences_dict(db, user)
    fav_team_ids = set(int(t) for t in (prefs.get("favorite_team_ids") or []) if str(t).isdigit())
    favorite_team_matches = [
        m for m in all_pool
        if m.get("home_team_id") in fav_team_ids or m.get("away_team_id") in fav_team_ids
    ]

    return {
        "status": "success",
        "date": today_utc,
        "featured_matches": featured_matches,
        "live_matches": live_matches[:40],
        "todays_fixtures": today_fixtures[:60],
        "upcoming_matches": upcoming_matches,
        "recent_results": recent_results,
        "available_live_broadcasts": available_broadcasts,
        "popular_competitions": [c for c in competitions if c.get("priority") != "disabled"][:16],
        "favorite_teams": prefs.get("favorite_teams_meta") or [],
        "favorite_team_matches": favorite_team_matches,
        "competition_groups": _group_fixtures_by_competition(all_pool[:80]),
        "freshness": {
            "synced_at": live_meta.get("synced_at") or today_meta.get("synced_at"),
            "data_age_seconds": min(int(live_meta.get("data_age_seconds", 0)), int(today_meta.get("data_age_seconds", 0))),
            "is_stale": bool(live_meta.get("is_stale") and today_meta.get("is_stale")),
            "degraded_reason": live_meta.get("degraded_reason") or today_meta.get("degraded_reason"),
            "quota_mode": api_football_service.quota_mode,
            "remaining_requests": api_football_service.remaining_requests,
        },
    }


# ── 2. Live Scores & Fixtures Endpoints ──────────────────────────────────────

@router.get("/live")
async def get_live_matches(
    sport_type: Optional[str] = None,
    league_id: Optional[str] = None,
    region: Optional[str] = None,
    include_today_if_empty: bool = False,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    lid = int(league_id) if league_id and str(league_id).isdigit() else None
    events, meta = await _load_fixtures_for_date_or_live(db, live_only=True, league_id=lid)

    if not events and include_today_if_empty:
        events, meta = await _load_fixtures_for_date_or_live(db, live_only=False, league_id=lid)

    return {
        "status": "success",
        "count": len(events),
        "events": events,
        "competition_groups": _group_fixtures_by_competition(events),
        "freshness": meta,
    }


@router.get("/upcoming")
async def get_upcoming_matches(
    sport_type: Optional[str] = None,
    league_id: Optional[str] = None,
    region: Optional[str] = None,
    from_date: Optional[str] = None,
    to_date: Optional[str] = None,
    page: int = 1,
    page_size: int = 40,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    target_date = (from_date.split("T")[0] if from_date else None) or datetime.now(timezone.utc).strftime("%Y-%m-%d")
    lid = int(league_id) if league_id and str(league_id).isdigit() else None
    events, meta = await _load_fixtures_for_date_or_live(
        db,
        live_only=False,
        target_date=target_date,
        league_id=lid,
    )
    upcoming = [e for e in events if e.get("status") in {"upcoming", "live"}]
    start_idx = max(0, (page - 1) * page_size)
    sliced = upcoming[start_idx : start_idx + page_size]
    return {
        "status": "success",
        "date": target_date,
        "count": len(sliced),
        "events": sliced,
        "competition_groups": _group_fixtures_by_competition(sliced),
        "freshness": meta,
    }


@router.get("/fixtures")
async def get_fixtures_by_filter(
    date: Optional[str] = None,
    league_id: Optional[int] = None,
    team_id: Optional[int] = None,
    status: Optional[str] = None,
    live: Optional[bool] = None,
    limit: int = 80,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    events, meta = await _load_fixtures_for_date_or_live(
        db,
        live_only=bool(live),
        target_date=date,
        league_id=league_id,
        team_id=team_id,
    )
    if status and status.lower() != "all":
        events = [e for e in events if str(e.get("status") or "").lower() == status.lower()]
    events = events[: max(1, min(limit, 200))]
    return {
        "status": "success",
        "count": len(events),
        "fixtures": events,
        "events": events,
        "competition_groups": _group_fixtures_by_competition(events),
        "freshness": meta,
    }


# ── 3. Complete Match Centre Endpoint ────────────────────────────────────────

@router.get("/match/{match_id}")
async def get_match_details(
    match_id: str,
    include_deep_stats: bool = True,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Complete Match Centre endpoint returning scoreboard, timeline events, statistics,
    starting lineups & formations, player stats, head-to-head, predictions (labeled as estimates),
    standings, authorized live broadcast + entitlement verification, and genuine viewer analytics.
    """
    clean_id = match_id.replace("sport_", "").strip()
    if not clean_id.isdigit():
        raise HTTPException(status_code=404, detail="Valid API-Football fixture ID is required")

    fid = int(clean_id)
    bmap = await api_football_service.get_broadcast_map(db)
    pmap = await api_football_service.get_priority_map(db)

    # 1. Check in-memory mirror and DB row first
    raw_item: dict[str, Any] | None = api_football_service._memory_fixtures.get(fid)
    db_row: dict[str, Any] | None = None
    try:
        res = await asyncio.wait_for(
            db.execute(
                text("SELECT * FROM public.sports_fixtures WHERE fixture_id = :fid LIMIT 1"),
                {"fid": fid},
            ),
            timeout=10.0,
        )
        m = res.mappings().first()
        if m is not None:
            db_row = dict(m)
    except Exception:
        await db.rollback()

    # 2. Fetch or refresh fixture detail from API-Football only when needed
    fx_res: dict[str, Any] = {}
    if include_deep_stats or (raw_item is None and db_row is None):
        fx_res = await api_football_service.request(
            "fixtures",
            {"id": fid},
            db=db,
            source="on_demand",
        )
        fx_items = fx_res.get("response") if isinstance(fx_res.get("response"), list) else []
        if fx_items and isinstance(fx_items[0], dict):
            raw_item = fx_items[0]

    if raw_item is None and db_row is None:
        raise HTTPException(status_code=404, detail=f"Fixture #{fid} not found")

    base_card = api_football_service.format_fixture_card(
        raw_item if raw_item is not None else (db_row or {}),
        broadcast_map=bmap,
        priority_map=pmap,
        synced_at=str(fx_res.get("synced_at") or datetime.now(timezone.utc).isoformat()),
        is_stale=bool(fx_res.get("is_stale", False)),
    )

    # Extract embedded events, statistics, lineups, players from raw_item or db_row
    events_list: list[Any] = []
    stats_list: list[Any] = []
    lineups_list: list[Any] = []
    players_list: list[Any] = []
    predictions_obj: dict[str, Any] = {}
    h2h_list: list[Any] = []
    injuries_list: list[Any] = []

    if raw_item is not None:
        if isinstance(raw_item.get("events"), list):
            events_list = raw_item["events"]
        if isinstance(raw_item.get("statistics"), list):
            stats_list = raw_item["statistics"]
        if isinstance(raw_item.get("lineups"), list):
            lineups_list = raw_item["lineups"]
        if isinstance(raw_item.get("players"), list):
            players_list = raw_item["players"]

    if db_row is not None:
        if not events_list and isinstance(db_row.get("events_json"), list):
            events_list = db_row["events_json"]
        if not stats_list and isinstance(db_row.get("statistics_json"), list):
            stats_list = db_row["statistics_json"]
        if not lineups_list and isinstance(db_row.get("lineups_json"), list):
            lineups_list = db_row["lineups_json"]
        if not players_list and isinstance(db_row.get("players_stats_json"), list):
            players_list = db_row["players_stats_json"]
        if isinstance(db_row.get("predictions_json"), dict):
            predictions_obj = db_row["predictions_json"]
        if isinstance(db_row.get("h2h_json"), list):
            h2h_list = db_row["h2h_json"]
        if isinstance(db_row.get("injuries_json"), list):
            injuries_list = db_row["injuries_json"]

    # 3. On-demand sub-resource enrichment when quota permits
    flags = api_football_service.get_quota_summary().get("feature_flags") or {}
    can_enrich = include_deep_stats and api_football_service.quota_mode in {"normal", "conservative"}

    if can_enrich and not events_list and base_card.get("status") in {"live", "finished"}:
        ev_r = await api_football_service.request("fixtures/events", {"fixture": fid}, db=db, source="on_demand")
        if isinstance(ev_r.get("response"), list):
            events_list = ev_r["response"]

    if can_enrich and not stats_list and flags.get("enable_on_demand_stats", True) and base_card.get("status") in {"live", "finished"}:
        st_r = await api_football_service.request("fixtures/statistics", {"fixture": fid}, db=db, source="on_demand")
        if isinstance(st_r.get("response"), list):
            stats_list = st_r["response"]

    if can_enrich and not lineups_list and flags.get("enable_lineups", True):
        ln_r = await api_football_service.request("fixtures/lineups", {"fixture": fid}, db=db, source="on_demand")
        if isinstance(ln_r.get("response"), list):
            lineups_list = ln_r["response"]

    if can_enrich and not predictions_obj and flags.get("enable_predictions", True) and api_football_service.quota_mode == "normal":
        pr_r = await api_football_service.request("predictions", {"fixture": fid}, db=db, source="on_demand")
        pr_items = pr_r.get("response") if isinstance(pr_r.get("response"), list) else []
        if pr_items and isinstance(pr_items[0], dict):
            predictions_obj = pr_items[0]

    home_id = base_card.get("home_team_id")
    away_id = base_card.get("away_team_id")
    if can_enrich and not h2h_list and home_id and away_id and api_football_service.quota_mode == "normal":
        h2h_r = await api_football_service.request(
            "fixtures/headtohead",
            {"h2h": f"{home_id}-{away_id}"},
            db=db,
            source="on_demand",
        )
        if isinstance(h2h_r.get("response"), list):
            h2h_list = [
                api_football_service.format_fixture_card(item, broadcast_map=bmap, priority_map=pmap)
                for item in h2h_r["response"][:10]
                if isinstance(item, dict)
            ]

    # 4. Relevant League Standings from Supabase cache
    league_standings: list[Any] = []
    lid = int((base_card.get("league") or {}).get("league_id") or 0)
    season = int((base_card.get("league") or {}).get("season") or 2024)
    if lid and include_deep_stats:
        try:
            st_db = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT standings_json FROM public.sports_standings "
                        "WHERE league_id = :lid ORDER BY season DESC LIMIT 1"
                    ),
                    {"lid": lid},
                ),
                timeout=2.0,
            )
            st_row = st_db.first()
            if st_row and isinstance(st_row[0], list):
                league_standings = st_row[0]
        except Exception:
            await db.rollback()

    # 5. Subscription & Entitlement Verification for Authorized Broadcast
    broadcast = base_card.get("broadcast")
    entitlement_access = {
        "can_watch_video": False,
        "requires_upgrade": False,
        "required_tier": None,
        "reason": "no_video_broadcast_linked",
    }
    if broadcast and broadcast.get("is_verified_playable") and broadcast.get("stream_url"):
        req_tier = str(broadcast.get("access_tier") or "free").lower()
        if req_tier == "free":
            entitlement_access = {
                "can_watch_video": True,
                "requires_upgrade": False,
                "required_tier": "FREE",
                "reason": "free_authorized_broadcast",
            }
        else:
            uid, _ = await _resolve_user_identity(db, user)
            eff = await resolve_user_entitlements(db, uid)
            ent_map = eff.get("entitlements") or {}
            plan_code = str(eff.get("effective_tier") or eff.get("plan_code") or "FREE").upper()
            can_live = bool(ent_map.get("can_watch_live_sports", False))
            can_prem = bool(ent_map.get("can_watch_premium_sports", False))
            allowed = (
                (req_tier == "silver" and (can_live or plan_code in {"SILVER", "GOLD", "DIAMOND"}))
                or (req_tier == "gold" and (can_live and plan_code in {"GOLD", "DIAMOND"}))
                or (req_tier == "diamond" and (can_prem or plan_code == "DIAMOND"))
            )
            entitlement_access = {
                "can_watch_video": allowed,
                "requires_upgrade": not allowed,
                "required_tier": req_tier.upper(),
                "current_plan": plan_code,
                "reason": "entitled" if allowed else f"Requires {req_tier.upper()} subscription plan",
            }

    # 6. Genuine Viewer Analytics
    viewer_metrics = await api_football_service.get_real_viewer_metrics(db, content_id=str(fid))

    # Normalize timeline events
    timeline = [
        {
            "minute": (e.get("time") or {}).get("elapsed"),
            "extra": (e.get("time") or {}).get("extra"),
            "team_id": (e.get("team") or {}).get("id"),
            "team_name": (e.get("team") or {}).get("name"),
            "team_logo": (e.get("team") or {}).get("logo"),
            "player_id": (e.get("player") or {}).get("id"),
            "player_name": (e.get("player") or {}).get("name"),
            "assist_name": (e.get("assist") or {}).get("name"),
            "type": e.get("type"),
            "detail": e.get("detail"),
            "comments": e.get("comments"),
        }
        for e in events_list
        if isinstance(e, dict)
    ]

    # Normalize team comparison statistics
    normalized_stats: list[dict[str, Any]] = []
    if len(stats_list) >= 2 and isinstance(stats_list[0], dict) and isinstance(stats_list[1], dict):
        home_stats_raw = {
            str(s.get("type")): s.get("value")
            for s in (stats_list[0].get("statistics") or [])
            if isinstance(s, dict) and s.get("type")
        }
        away_stats_raw = {
            str(s.get("type")): s.get("value")
            for s in (stats_list[1].get("statistics") or [])
            if isinstance(s, dict) and s.get("type")
        }
        for stat_label, h_val in home_stats_raw.items():
            a_val = away_stats_raw.get(stat_label)
            if h_val is None and a_val is None:
                continue
            normalized_stats.append({
                "type": stat_label,
                "home": h_val if h_val is not None else 0,
                "away": a_val if a_val is not None else 0,
                "is_percentage": "%" in str(h_val or "") or "%" in str(a_val or ""),
            })

    match_centre_payload = {
        **base_card,
        "timeline": timeline,
        "statistics": normalized_stats,
        "raw_statistics": stats_list,
        "lineups": lineups_list,
        "players_statistics": players_list,
        "head_to_head": h2h_list,
        "predictions": {
            "is_estimate": True,
            "disclaimer": "Statistical estimate provided by API-Football. Not guaranteed.",
            "data": predictions_obj.get("predictions") if isinstance(predictions_obj, dict) else None,
            "comparison": predictions_obj.get("comparison") if isinstance(predictions_obj, dict) else None,
        } if predictions_obj else None,
        "standings": league_standings,
        "injuries": injuries_list,
        "entitlement_access": entitlement_access,
        "viewer_analytics": viewer_metrics,
        "sections_available": {
            "timeline": len(timeline) > 0,
            "statistics": len(normalized_stats) > 0,
            "lineups": len(lineups_list) > 0,
            "players": len(players_list) > 0,
            "head_to_head": len(h2h_list) > 0,
            "predictions": bool(predictions_obj and predictions_obj.get("predictions")),
            "standings": len(league_standings) > 0,
            "live_video": bool(base_card.get("has_authorized_stream")),
            "highlights": bool(broadcast and broadcast.get("highlight_url")),
        },
    }

    return {
        "status": "success",
        "event": match_centre_payload,
        "match_centre": match_centre_payload,
    }


# ── 4. Competitions, Standings, Teams & Players Endpoints ────────────────────

@router.get("/leagues")
@router.get("/competitions")
async def get_competitions(
    sport_type: Optional[str] = None,
    country: Optional[str] = None,
    priority: Optional[str] = None,
    include_disabled: bool = False,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    competitions: list[dict[str, Any]] = []
    try:
        res = await asyncio.wait_for(
            db.execute(
                text(
                    "SELECT league_id, name, type, country_name, country_code, country_flag, logo_url, "
                    "current_season, priority, is_featured, sort_order, coverage_json, synced_at "
                    "FROM public.sports_competitions ORDER BY sort_order ASC, name ASC LIMIT 250"
                )
            ),
            timeout=10.0,
        )
        for r in res.all():
            p = str(r[8] or "normal")
            if not include_disabled and p == "disabled":
                continue
            if priority and p != priority.lower():
                continue
            if country and str(r[3] or "").lower() != country.lower():
                continue
            competitions.append({
                "id": str(r[0]),
                "league_id": int(r[0]),
                "name": r[1],
                "type": r[2] or "League",
                "country": r[3] or "World",
                "country_code": r[4],
                "country_flag": r[5],
                "logo": r[6],
                "current_season": int(r[7] or 2024),
                "priority": p,
                "priority_weight": PRIORITY_WEIGHTS.get(p, 3),
                "is_featured": bool(r[9]),
                "sort_order": int(r[10] or 100),
                "coverage": r[11] if isinstance(r[11], dict) else {},
                "sport_type": "football",
                "synced_at": r[12].isoformat() if hasattr(r[12], "isoformat") else str(r[12]),
            })
    except Exception:
        await db.rollback()

    if not competitions:
        competitions = [
            {
                "id": str(c["league_id"]),
                "league_id": c["league_id"],
                "name": c["name"],
                "type": c["type"],
                "country": c["country_name"],
                "country_code": c["country_code"],
                "logo": c["logo_url"],
                "current_season": c["current_season"],
                "priority": c["priority"],
                "priority_weight": PRIORITY_WEIGHTS.get(c["priority"], 3),
                "is_featured": c["is_featured"],
                "sort_order": c["sort_order"],
                "sport_type": "football",
            }
            for c in DEFAULT_PRIORITY_LEAGUES
        ]

    competitions.sort(key=lambda c: (int(c.get("priority_weight", 3)), int(c.get("sort_order", 100)), str(c.get("name", ""))))
    return {
        "status": "success",
        "count": len(competitions),
        "leagues": competitions,
        "competitions": competitions,
    }


@router.get("/competitions/{league_id}")
@router.get("/standings/{league_id}")
async def get_competition_detail(
    league_id: int,
    season: Optional[int] = None,
    include_leaders: bool = False,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Competition detail including League Standings, Fixtures, Results, Top Scorers, Top Assists, and Teams."""
    pmap = await api_football_service.get_priority_map(db)
    comp_meta = pmap.get(league_id, {"league_id": league_id, "name": f"League #{league_id}", "current_season": 2024, "priority": "normal"})
    yr = season or int(comp_meta.get("current_season") or 2024)

    standings_groups: list[Any] = []
    top_scorers: list[Any] = []
    top_assists: list[Any] = []
    top_yellow: list[Any] = []
    top_red: list[Any] = []
    synced_at: str | None = None

    # 1. Check Supabase sports_standings first
    try:
        res = await db.execute(
            text(
                "SELECT standings_json, top_scorers_json, top_assists_json, "
                "top_yellow_cards_json, top_red_cards_json, synced_at "
                "FROM public.sports_standings WHERE league_id = :lid AND season = :yr LIMIT 1"
            ),
            {"lid": league_id, "yr": yr},
        )
        row = res.first()
        if row is not None:
            standings_groups = row[0] if isinstance(row[0], list) else []
            top_scorers = row[1] if isinstance(row[1], list) else []
            top_assists = row[2] if isinstance(row[2], list) else []
            top_yellow = row[3] if isinstance(row[3], list) else []
            top_red = row[4] if isinstance(row[4], list) else []
            synced_at = row[5].isoformat() if hasattr(row[5], "isoformat") else str(row[5])
    except Exception:
        await db.rollback()

    # 2. Fetch standings from API-Football if empty or expired
    st_res = await api_football_service.request(
        "standings",
        {"league": league_id, "season": yr},
        db=db,
        source="on_demand",
    )
    st_items = st_res.get("response") if isinstance(st_res.get("response"), list) else []
    if st_items and isinstance(st_items[0], dict):
        lg_obj = st_items[0].get("league") or {}
        if isinstance(lg_obj.get("standings"), list):
            standings_groups = lg_obj["standings"]
            synced_at = str(st_res.get("synced_at") or synced_at)

    # 3. Optionally fetch top scorers & top assists when requested and quota is in normal mode
    if include_leaders and api_football_service.quota_mode == "normal":
        if not top_scorers:
            ts_res = await api_football_service.request(
                "players/topscorers",
                {"league": league_id, "season": yr},
                db=db,
                source="on_demand",
            )
            if isinstance(ts_res.get("response"), list):
                top_scorers = ts_res["response"][:20]
        if not top_assists:
            ta_res = await api_football_service.request(
                "players/topassists",
                {"league": league_id, "season": yr},
                db=db,
                source="on_demand",
            )
            if isinstance(ta_res.get("response"), list):
                top_assists = ta_res["response"][:20]

    # 4. Competition fixtures & results from Supabase cache or real-time bridge
    all_comp_fixtures = await api_football_service.get_cached_fixtures_from_db(
        db,
        league_id=league_id,
        limit=60,
    )
    if not all_comp_fixtures:
        all_comp_fixtures, _ = await _load_fixtures_for_date_or_live(
            db,
            live_only=False,
            league_id=league_id,
        )
    upcoming_fixtures = [f for f in all_comp_fixtures if f.get("status") in {"upcoming", "live"}]
    recent_results = [f for f in all_comp_fixtures if f.get("status") == "finished"]

    # Extract teams from standings
    teams_list: list[dict[str, Any]] = []
    for grp in standings_groups:
        if isinstance(grp, list):
            for entry in grp:
                if isinstance(entry, dict) and isinstance(entry.get("team"), dict):
                    t = entry["team"]
                    teams_list.append({
                        "team_id": t.get("id"),
                        "name": t.get("name"),
                        "logo": t.get("logo"),
                        "rank": entry.get("rank"),
                        "points": entry.get("points"),
                        "played": (entry.get("all") or {}).get("played"),
                        "goals_diff": entry.get("goalsDiff"),
                        "form": entry.get("form"),
                    })

    return {
        "status": "success",
        "competition": {
            "league_id": league_id,
            "name": comp_meta.get("name"),
            "season": yr,
            "priority": comp_meta.get("priority", "normal"),
        },
        "standings": standings_groups,
        "fixtures": upcoming_fixtures,
        "results": recent_results,
        "top_scorers": top_scorers,
        "top_assists": top_assists,
        "top_yellow_cards": top_yellow,
        "top_red_cards": top_red,
        "teams": teams_list,
        "sections_available": {
            "standings": len(standings_groups) > 0,
            "fixtures": len(upcoming_fixtures) > 0,
            "results": len(recent_results) > 0,
            "top_scorers": len(top_scorers) > 0,
            "top_assists": len(top_assists) > 0,
            "teams": len(teams_list) > 0,
        },
        "freshness": {
            "synced_at": synced_at or st_res.get("synced_at"),
            "is_stale": bool(st_res.get("is_stale", False)),
            "quota_mode": api_football_service.quota_mode,
            "remaining_requests": api_football_service.remaining_requests,
        },
    }


@router.get("/teams/{team_id}")
async def get_team_detail(
    team_id: int,
    league_id: Optional[int] = None,
    season: Optional[int] = None,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    tm_res = await api_football_service.request("teams", {"id": team_id}, db=db, source="on_demand")
    tm_items = tm_res.get("response") if isinstance(tm_res.get("response"), list) else []
    team_info = tm_items[0] if tm_items and isinstance(tm_items[0], dict) else {}

    squad_res = await api_football_service.request("players/squads", {"team": team_id}, db=db, source="on_demand")
    squad_items = squad_res.get("response") if isinstance(squad_res.get("response"), list) else []
    players = squad_items[0].get("players", []) if squad_items and isinstance(squad_items[0], dict) else []

    team_fixtures = await api_football_service.get_cached_fixtures_from_db(db, team_id=team_id, limit=30)

    team_stats: dict[str, Any] = {}
    if league_id and api_football_service.quota_mode == "normal":
        st_res = await api_football_service.request(
            "teams/statistics",
            {"team": team_id, "league": league_id, "season": season or 2024},
            db=db,
            source="on_demand",
        )
        if isinstance(st_res.get("response"), dict):
            team_stats = st_res["response"]

    return {
        "status": "success",
        "team": team_info.get("team") or {"id": team_id},
        "venue": team_info.get("venue") or {},
        "squad": players,
        "statistics": team_stats,
        "fixtures": team_fixtures,
        "freshness": {
            "synced_at": tm_res.get("synced_at"),
            "is_stale": bool(tm_res.get("is_stale", False)),
            "quota_mode": api_football_service.quota_mode,
        },
    }


@router.get("/players/{player_id}")
async def get_player_detail(
    player_id: int,
    season: int = 2024,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    pl_res = await api_football_service.request(
        "players",
        {"id": player_id, "season": season},
        db=db,
        source="on_demand",
    )
    items = pl_res.get("response") if isinstance(pl_res.get("response"), list) else []
    profile = items[0] if items and isinstance(items[0], dict) else {}
    return {
        "status": "success",
        "player": profile.get("player") or {"id": player_id},
        "statistics": profile.get("statistics") or [],
        "freshness": {
            "synced_at": pl_res.get("synced_at"),
            "is_stale": bool(pl_res.get("is_stale", False)),
            "quota_mode": api_football_service.quota_mode,
        },
    }


# ── 5. Direct Governed Access to All 26 Supported API-Football Endpoints ─────

@router.get("/provider/{endpoint_path:path}")
async def query_supported_api_football_endpoint(
    endpoint_path: str,
    league: Optional[int] = None,
    season: Optional[int] = None,
    team: Optional[int] = None,
    player: Optional[int] = None,
    fixture: Optional[int] = None,
    id: Optional[int] = None,
    date: Optional[str] = None,
    live: Optional[str] = None,
    h2h: Optional[str] = None,
    country: Optional[str] = None,
    search: Optional[str] = None,
    coach: Optional[int] = None,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Unified quota-governed access to any of the 26 supported API-Football endpoints."""
    norm = endpoint_path.strip("/")
    if norm not in SUPPORTED_ENDPOINTS:
        raise HTTPException(
            status_code=400,
            detail=f"Unsupported endpoint '{norm}'. Supported: {sorted(SUPPORTED_ENDPOINTS.keys())}",
        )
    params = {
        "league": league,
        "season": season,
        "team": team,
        "player": player,
        "fixture": fixture,
        "id": id,
        "date": date,
        "live": live,
        "h2h": h2h,
        "country": country,
        "search": search,
        "coach": coach,
    }
    return await api_football_service.request(norm, params, db=db, source="on_demand")


# ── 6. Search, Streaming Providers & My Sports Preferences ───────────────────

@router.get("/search")
async def search_matches(
    query: str = "",
    sport_type: Optional[str] = None,
    status: Optional[str] = None,
    from_date: Optional[str] = None,
    to_date: Optional[str] = None,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    q = query.strip()
    events = await api_football_service.get_cached_fixtures_from_db(
        db,
        status_category=status.lower() if status and status.lower() in {"live", "upcoming", "finished"} else None,
        search_query=q if q else None,
        limit=50,
    )
    if not events:
        live_or_today, _ = await _load_fixtures_for_date_or_live(db, live_only=False)
        if q:
            ql = q.lower()
            events = [
                e for e in live_or_today
                if ql in str(e.get("home_team") or "").lower()
                or ql in str(e.get("away_team") or "").lower()
                or ql in str((e.get("league") or {}).get("name") or "").lower()
            ]
        else:
            events = live_or_today
    return {"status": "success", "count": len(events), "events": events}


@router.get("/providers")
async def get_providers(region: Optional[str] = None) -> dict[str, Any]:
    return {
        "status": "success",
        "providers": [
            {"id": "viesmfix", "name": "ViesMFlix Live Sports", "type": "subscription"},
        ],
    }


@router.get("/streaming/{match_id}")
async def get_match_streaming(
    match_id: str,
    region: Optional[str] = None,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Never presents an unavailable video stream as playable."""
    clean_id = match_id.replace("sport_", "").strip()
    bmap = await api_football_service.get_broadcast_map(db)
    broadcast = bmap.get(int(clean_id)) if clean_id.isdigit() else None

    if broadcast and broadcast.get("is_verified_playable") and broadcast.get("stream_url"):
        tier = str(broadcast.get("access_tier") or "free")
        return {
            "status": "success",
            "has_authorized_stream": True,
            "broadcast_action": "watch_live",
            "options": [
                {
                    "id": f"vmf_broadcast_{clean_id}",
                    "provider": {
                        "id": "viesmfix",
                        "name": "ViesMFlix Live Sports HD",
                        "type": "subscription" if tier != "free" else "free",
                    },
                    "requires_subscription": tier != "free",
                    "access_tier": tier,
                    "ppv_price": broadcast.get("ppv_price"),
                    "ppv_currency": broadcast.get("ppv_currency", "UGX"),
                    "stream_url": broadcast.get("stream_url"),
                    "type": "live",
                }
            ],
        }
    return {
        "status": "success",
        "has_authorized_stream": False,
        "broadcast_action": "follow_live_scores",
        "options": [],
    }


async def _get_user_preferences_dict(
    db: AsyncSession,
    user: dict[str, Any] | None,
) -> dict[str, Any]:
    default_prefs: dict[str, Any] = {
        "favorite_team_ids": [],
        "favorite_teams_meta": [],
        "followed_league_ids": [39, 2, 140, 585, 6],
        "notify_kickoff": True,
        "notify_goals": True,
        "notify_red_cards": True,
        "notify_halftime": False,
        "notify_fulltime": True,
        "notify_postponements": True,
    }
    try:
        uid, _ = await _resolve_user_identity(db, user)
        if not uid:
            return default_prefs
        res = await db.execute(
            text(
                "SELECT favorite_team_ids, favorite_teams_meta, followed_league_ids, "
                "notify_kickoff, notify_goals, notify_red_cards, notify_halftime, "
                "notify_fulltime, notify_postponements "
                "FROM public.sports_user_preferences WHERE user_id = CAST(:uid AS UUID) LIMIT 1"
            ),
            {"uid": uid},
        )
        row = res.first()
        if row is not None:
            return {
                "favorite_team_ids": row[0] if isinstance(row[0], list) else [],
                "favorite_teams_meta": row[1] if isinstance(row[1], list) else [],
                "followed_league_ids": row[2] if isinstance(row[2], list) else [39, 2, 140, 585, 6],
                "notify_kickoff": bool(row[3]),
                "notify_goals": bool(row[4]),
                "notify_red_cards": bool(row[5]),
                "notify_halftime": bool(row[6]),
                "notify_fulltime": bool(row[7]),
                "notify_postponements": bool(row[8]),
            }
    except Exception:
        await db.rollback()
    return default_prefs


@router.get("/my-sports")
async def get_my_sports(
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    prefs = await _get_user_preferences_dict(db, user)
    uid, _ = await _resolve_user_identity(db, user)

    reminders: list[dict[str, Any]] = []
    if uid:
        try:
            r_res = await db.execute(
                text(
                    "SELECT id::text, fixture_id, match_title, kickoff_at, remind_minutes_before, is_sent "
                    "FROM public.sports_match_reminders WHERE user_id = CAST(:uid AS UUID) "
                    "ORDER BY kickoff_at ASC NULLS LAST LIMIT 50"
                ),
                {"uid": uid},
            )
            reminders = [
                {
                    "id": r[0],
                    "fixture_id": int(r[1]),
                    "match_title": r[2],
                    "kickoff_at": r[3].isoformat() if hasattr(r[3], "isoformat") else str(r[3] or ""),
                    "remind_minutes_before": int(r[4] or 15),
                    "is_sent": bool(r[5]),
                }
                for r in r_res.all()
            ]
        except Exception:
            await db.rollback()

    followed_leagues = set(int(x) for x in (prefs.get("followed_league_ids") or []) if str(x).isdigit())
    fav_teams = set(int(x) for x in (prefs.get("favorite_team_ids") or []) if str(x).isdigit())

    all_cached = await api_football_service.get_cached_fixtures_from_db(db, limit=100)
    personalized_fixtures = [
        f for f in all_cached
        if int((f.get("league") or {}).get("league_id") or 0) in followed_leagues
        or f.get("home_team_id") in fav_teams
        or f.get("away_team_id") in fav_teams
    ]

    return {
        "status": "success",
        "preferences": prefs,
        "reminders": reminders,
        "personalized_fixtures": personalized_fixtures[:40],
    }


@router.put("/preferences")
async def update_my_sports_preferences(
    payload: UserSportsPreferencesUpdate,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    uid, _ = await _resolve_user_identity(db, user)
    current = await _get_user_preferences_dict(db, user)
    updated = {
        "favorite_team_ids": payload.favorite_team_ids if payload.favorite_team_ids is not None else current["favorite_team_ids"],
        "favorite_teams_meta": payload.favorite_teams_meta if payload.favorite_teams_meta is not None else current["favorite_teams_meta"],
        "followed_league_ids": payload.followed_league_ids if payload.followed_league_ids is not None else current["followed_league_ids"],
        "notify_kickoff": payload.notify_kickoff if payload.notify_kickoff is not None else current["notify_kickoff"],
        "notify_goals": payload.notify_goals if payload.notify_goals is not None else current["notify_goals"],
        "notify_red_cards": payload.notify_red_cards if payload.notify_red_cards is not None else current["notify_red_cards"],
        "notify_halftime": payload.notify_halftime if payload.notify_halftime is not None else current["notify_halftime"],
        "notify_fulltime": payload.notify_fulltime if payload.notify_fulltime is not None else current["notify_fulltime"],
        "notify_postponements": payload.notify_postponements if payload.notify_postponements is not None else current["notify_postponements"],
    }
    if uid:
        try:
            await db.execute(
                text(
                    "INSERT INTO public.sports_user_preferences "
                    "(user_id, favorite_team_ids, favorite_teams_meta, followed_league_ids, "
                    "notify_kickoff, notify_goals, notify_red_cards, notify_halftime, notify_fulltime, notify_postponements, updated_at) "
                    "VALUES (CAST(:uid AS UUID), CAST(:ftids AS JSONB), CAST(:ftmeta AS JSONB), CAST(:flids AS JSONB), "
                    ":nk, :ng, :nr, :nh, :nf, :np, NOW()) "
                    "ON CONFLICT (user_id) DO UPDATE SET "
                    "favorite_team_ids = EXCLUDED.favorite_team_ids, "
                    "favorite_teams_meta = EXCLUDED.favorite_teams_meta, "
                    "followed_league_ids = EXCLUDED.followed_league_ids, "
                    "notify_kickoff = EXCLUDED.notify_kickoff, "
                    "notify_goals = EXCLUDED.notify_goals, "
                    "notify_red_cards = EXCLUDED.notify_red_cards, "
                    "notify_halftime = EXCLUDED.notify_halftime, "
                    "notify_fulltime = EXCLUDED.notify_fulltime, "
                    "notify_postponements = EXCLUDED.notify_postponements, "
                    "updated_at = NOW()"
                ),
                {
                    "uid": uid,
                    "ftids": json.dumps(updated["favorite_team_ids"]),
                    "ftmeta": json.dumps(updated["favorite_teams_meta"]),
                    "flids": json.dumps(updated["followed_league_ids"]),
                    "nk": updated["notify_kickoff"],
                    "ng": updated["notify_goals"],
                    "nr": updated["notify_red_cards"],
                    "nh": updated["notify_halftime"],
                    "nf": updated["notify_fulltime"],
                    "np": updated["notify_postponements"],
                },
            )
            await db.commit()
        except Exception:
            await db.rollback()
    return {"status": "success", "preferences": updated}


@router.post("/reminders/{fixture_id}")
async def set_match_reminder(
    fixture_id: int,
    payload: MatchReminderCreate = Body(default=MatchReminderCreate()),
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    uid, _ = await _resolve_user_identity(db, user)
    if not uid:
        return {"status": "success", "fixture_id": fixture_id, "reminded": True}
    try:
        k_dt = datetime.fromisoformat(payload.kickoff_at.replace("Z", "+00:00")) if payload.kickoff_at else None
        await db.execute(
            text(
                "INSERT INTO public.sports_match_reminders "
                "(user_id, fixture_id, match_title, kickoff_at, remind_minutes_before, is_sent) "
                "VALUES (CAST(:uid AS UUID), :fid, :title, :kat, :mins, FALSE) "
                "ON CONFLICT (user_id, fixture_id) DO UPDATE SET "
                "match_title = COALESCE(EXCLUDED.match_title, public.sports_match_reminders.match_title), "
                "kickoff_at = COALESCE(EXCLUDED.kickoff_at, public.sports_match_reminders.kickoff_at), "
                "remind_minutes_before = EXCLUDED.remind_minutes_before"
            ),
            {
                "uid": uid,
                "fid": fixture_id,
                "title": payload.match_title,
                "kat": k_dt,
                "mins": payload.remind_minutes_before,
            },
        )
        await db.commit()
    except Exception:
        await db.rollback()
    return {"status": "success", "fixture_id": fixture_id, "reminded": True}


@router.delete("/reminders/{fixture_id}")
async def remove_match_reminder(
    fixture_id: int,
    user: dict[str, Any] | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    uid, _ = await _resolve_user_identity(db, user)
    if uid:
        try:
            await db.execute(
                text("DELETE FROM public.sports_match_reminders WHERE user_id = CAST(:uid AS UUID) AND fixture_id = :fid"),
                {"uid": uid, "fid": fixture_id},
            )
            await db.commit()
        except Exception:
            await db.rollback()
    return {"status": "success", "fixture_id": fixture_id, "reminded": False}


# ── 7. Admin API-Football Management Dashboard & Connection Verification ─────

@router.get("/admin/dashboard")
async def get_admin_sports_dashboard(db: AsyncSession = Depends(get_db)) -> dict[str, Any]:
    """Comprehensive API-Football Management Dashboard payload for the React Admin CMS.
    Never exposes the API key.
    """
    await api_football_service.sync_config_and_quota_from_db(db)
    quota = api_football_service.get_quota_summary()
    comp_res = await get_competitions(include_disabled=True, db=db)
    broadcasts = await api_football_service.get_broadcast_map(db)
    viewer_analytics = await api_football_service.get_real_viewer_metrics(db)

    # Request history from DB + in-memory
    logs: list[dict[str, Any]] = list(api_football_service._recent_logs[:40])
    if not logs:
        try:
            l_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT id, endpoint, query_params, source, cache_hit, coalesced, "
                        "http_status, latency_ms, quota_remaining, error_message, created_at "
                        "FROM public.sports_api_request_logs ORDER BY created_at DESC LIMIT 40"
                    )
                ),
                timeout=10.0,
            )
            db_logs = [
                {
                    "id": int(r[0]),
                    "endpoint": r[1],
                    "query_params": r[2] if isinstance(r[2], dict) else {},
                    "source": r[3],
                    "cache_hit": bool(r[4]),
                    "coalesced": bool(r[5]),
                    "http_status": r[6],
                    "latency_ms": r[7],
                    "quota_remaining": r[8],
                    "error_message": r[9],
                    "created_at": r[10].isoformat() if hasattr(r[10], "isoformat") else str(r[10]),
                }
                for r in l_res.all()
            ]
            if db_logs:
                logs = db_logs
        except Exception:
            await db.rollback()

    cached_fixtures_count = len(api_football_service._memory_fixtures)
    try:
        cf_res = await asyncio.wait_for(
            db.execute(text("SELECT COUNT(*) FROM public.sports_fixtures")),
            timeout=10.0,
        )
        cf_row = cf_res.first()
        cached_fixtures_count = max(cached_fixtures_count, int(cf_row[0] or 0) if cf_row else 0)
    except Exception:
        await db.rollback()

    return {
        "status": "success",
        "provider_status": {
            "provider": "api_football",
            "host": quota["api_host"],
            "connected": bool(quota["api_key_configured"]),
            "subscription": quota["subscription"],
            "sync_enabled": quota["sync_enabled"],
            "last_latency_ms": quota["last_latency_ms"],
        },
        "quota": quota,
        "supported_endpoints": list(SUPPORTED_ENDPOINTS.keys()),
        "competitions": comp_res.get("competitions", []),
        "authorized_broadcasts": list(broadcasts.values()),
        "viewer_analytics": viewer_analytics,
        "cached_fixtures_count": cached_fixtures_count,
        "request_history": logs,
    }


@router.post("/admin/test-connection")
async def admin_test_api_football_connection(db: AsyncSession = Depends(get_db)) -> dict[str, Any]:
    """Administrator connection verification test using `/status` (0 quota cost).
    Verifies credentials, connectivity, subscription status, daily request allowance,
    consumed/remaining requests, rate limits, supported competitions, and available seasons.
    """
    st_res = await api_football_service.request("status", db=db, source="admin_test", force_refresh=True)
    resp_obj = st_res.get("response") if isinstance(st_res.get("response"), dict) else {}
    errors = st_res.get("errors") or []

    account = resp_obj.get("account") if isinstance(resp_obj, dict) else {}
    subscription = resp_obj.get("subscription") if isinstance(resp_obj, dict) else {}
    requests_info = resp_obj.get("requests") if isinstance(resp_obj, dict) else {}

    is_valid = bool(resp_obj) and not errors
    comp_res = await get_competitions(include_disabled=True, db=db)
    comps = comp_res.get("competitions", [])
    seasons = sorted({int(c.get("current_season") or 2024) for c in comps})

    if is_valid and subscription:
        try:
            await db.execute(
                text(
                    "UPDATE public.sports_provider_config "
                    "SET last_status_json = CAST(:st AS JSONB), updated_at = NOW() WHERE id = 1"
                ),
                {"st": json.dumps(subscription)},
            )
            await db.commit()
        except Exception:
            await db.rollback()

    quota = api_football_service.get_quota_summary()
    return {
        "status": "connected" if is_valid else "error",
        "credentials_valid": is_valid,
        "connectivity": "reachable" if not st_res.get("degraded_reason") else "degraded",
        "account": {
            "firstname": account.get("firstname") if isinstance(account, dict) else None,
            "lastname": account.get("lastname") if isinstance(account, dict) else None,
        },
        "subscription": subscription or quota["subscription"],
        "quota": {
            "daily_limit": requests_info.get("limit_day", quota["daily_limit"]) if isinstance(requests_info, dict) else quota["daily_limit"],
            "requests_consumed": requests_info.get("current", quota["requests_consumed"]) if isinstance(requests_info, dict) else quota["requests_consumed"],
            "remaining_requests": quota["remaining_requests"],
            "rate_limit_per_minute": quota["rate_limit_per_minute"],
            "quota_mode": quota["quota_mode"],
        },
        "supported_competitions_count": len(comps),
        "available_seasons": seasons or [2022, 2023, 2024],
        "feature_coverage": {
            "live_scores": True,
            "fixtures": True,
            "standings": True,
            "match_events": True,
            "match_statistics": True,
            "lineups": True,
            "head_to_head": True,
            "predictions": True,
            "top_scorers": True,
            "live_video_from_provider": False,
        },
        "errors": errors,
        "checked_at": datetime.now(timezone.utc).isoformat(),
    }


@router.put("/admin/config")
async def admin_update_sports_config(
    payload: AdminSportsConfigUpdate,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    if payload.sync_enabled is not None:
        api_football_service._sync_enabled = payload.sync_enabled
    if payload.daily_budget_limit is not None:
        api_football_service._daily_limit = payload.daily_budget_limit
    if payload.reserved_admin_quota is not None:
        api_football_service._reserved_admin_quota = payload.reserved_admin_quota
    if payload.low_quota_threshold is not None:
        api_football_service._low_quota_threshold = payload.low_quota_threshold
    if payload.critical_quota_threshold is not None:
        api_football_service._critical_quota_threshold = payload.critical_quota_threshold
    if payload.live_poll_interval_seconds is not None:
        api_football_service._live_poll_interval_seconds = payload.live_poll_interval_seconds
    if payload.idle_poll_interval_seconds is not None:
        api_football_service._idle_poll_interval_seconds = payload.idle_poll_interval_seconds
    if payload.cache_ttls:
        for k, v in payload.cache_ttls.items():
            api_football_service._cache_ttls[str(k)] = max(30, int(v))
    if payload.feature_flags:
        for k, v in payload.feature_flags.items():
            api_football_service._feature_flags[str(k)] = bool(v)

    try:
        await db.execute(
            text(
                "UPDATE public.sports_provider_config SET "
                "sync_enabled = :se, "
                "daily_budget_limit = :dbl, "
                "reserved_admin_quota = :raq, "
                "low_quota_threshold = :lqt, "
                "critical_quota_threshold = :cqt, "
                "live_poll_interval_seconds = :lpi, "
                "idle_poll_interval_seconds = :ipi, "
                "cache_ttls_json = CAST(:cttls AS JSONB), "
                "feature_flags_json = CAST(:fflags AS JSONB), "
                "updated_at = NOW() WHERE id = 1"
            ),
            {
                "se": api_football_service._sync_enabled,
                "dbl": api_football_service._daily_limit,
                "raq": api_football_service._reserved_admin_quota,
                "lqt": api_football_service._low_quota_threshold,
                "cqt": api_football_service._critical_quota_threshold,
                "lpi": api_football_service._live_poll_interval_seconds,
                "ipi": api_football_service._idle_poll_interval_seconds,
                "cttls": json.dumps(api_football_service._cache_ttls),
                "fflags": json.dumps(api_football_service._feature_flags),
            },
        )
        await db.commit()
    except Exception:
        await db.rollback()

    return {"status": "success", "quota": api_football_service.get_quota_summary()}


@router.put("/admin/competitions/{league_id}/priority")
async def admin_update_competition_priority(
    league_id: int,
    payload: CompetitionPriorityUpdate,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    prio = payload.priority.lower().strip()
    if prio not in {"critical", "high", "normal", "low", "disabled"}:
        raise HTTPException(status_code=422, detail="Priority must be critical, high, normal, low, or disabled")

    if api_football_service._cached_priority_map is not None and league_id in api_football_service._cached_priority_map:
        api_football_service._cached_priority_map[league_id]["priority"] = prio

    try:
        await asyncio.wait_for(
            db.execute(
                text(
                    "UPDATE public.sports_competitions SET "
                    "priority = :p, "
                    "is_featured = COALESCE(:feat, is_featured), "
                    "sort_order = COALESCE(:so, sort_order), "
                    "updated_at = NOW() WHERE league_id = :lid"
                ),
                {
                    "p": prio,
                    "feat": payload.is_featured,
                    "so": payload.sort_order,
                    "lid": league_id,
                },
            ),
            timeout=2.5,
        )
        await asyncio.wait_for(db.commit(), timeout=2.0)
    except Exception:
        await db.rollback()

    return {"status": "success", "league_id": league_id, "priority": prio}


@router.post("/admin/sync")
async def admin_trigger_manual_sync(
    payload: ManualSyncRequest = Body(default=ManualSyncRequest()),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    return await sports_sync_scheduler.trigger_manual_sync(
        db,
        sync_type=payload.sync_type,
        league_id=payload.league_id,
        season=payload.season,
    )


@router.get("/admin/broadcasts")
async def admin_list_broadcasts(db: AsyncSession = Depends(get_db)) -> dict[str, Any]:
    bmap = await api_football_service.get_broadcast_map(db)
    return {"status": "success", "broadcasts": list(bmap.values())}


@router.post("/admin/broadcasts")
async def admin_link_broadcast_to_fixture(
    payload: BroadcastLinkRequest,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    """Associate an authorized Cloudflare/HLS live video broadcast and entitlement tier with an API-Football fixture."""
    stream_url = payload.stream_url.strip()
    if not stream_url:
        raise HTTPException(status_code=422, detail="A valid stream_url is required to link a live broadcast")

    tier = payload.access_tier.lower().strip()
    if tier not in {"free", "silver", "gold", "diamond", "ppv"}:
        tier = "free"

    title = (payload.title or f"Live Match #{payload.fixture_id}").strip()
    bid = str(uuid.uuid4())
    playable = bool(payload.is_verified_playable) and bool(stream_url)
    bcast_entry = {
        "broadcast_id": bid,
        "fixture_id": payload.fixture_id,
        "live_stream_id": None,
        "title": title,
        "stream_url": stream_url if playable else None,
        "cloudflare_stream_id": payload.cloudflare_stream_id,
        "highlight_url": payload.highlight_url,
        "access_tier": tier,
        "ppv_price": payload.ppv_price,
        "ppv_currency": payload.ppv_currency,
        "is_verified_playable": playable,
        "drm_protected": payload.drm_protected,
        "status": payload.status,
    }
    if api_football_service._cached_broadcast_map is None:
        api_football_service._cached_broadcast_map = {}
    api_football_service._cached_broadcast_map[payload.fixture_id] = bcast_entry
    import time as _time
    api_football_service._cached_broadcast_mono = _time.monotonic()
    if payload.fixture_id not in api_football_service._memory_fixtures:
        api_football_service._memory_fixtures[payload.fixture_id] = {
            "fixture_id": payload.fixture_id,
            "league_id": 39,
            "league_name": "Live Football",
            "home_team_name": title.split(" vs ")[0] if " vs " in title else title,
            "away_team_name": title.split(" vs ")[-1] if " vs " in title else "Opponent",
            "kickoff_at": datetime.now(timezone.utc).isoformat(),
            "status_short": "LIVE",
            "status_category": "live",
        }

    try:
        await asyncio.wait_for(
            db.execute(
                text(
                    "INSERT INTO public.sports_fixtures "
                    "(fixture_id, league_name, home_team_name, away_team_name, kickoff_at, status_short, status_category) "
                    "VALUES (:fid, 'Live Football', :ht, :at, NOW(), 'LIVE', 'live') "
                    "ON CONFLICT (fixture_id) DO NOTHING"
                ),
                {"fid": payload.fixture_id, "ht": title.split(" vs ")[0] if " vs " in title else title, "at": title.split(" vs ")[-1] if " vs " in title else "Opponent"},
            ),
            timeout=2.5,
        )

        res = await asyncio.wait_for(
            db.execute(
                text(
                    "INSERT INTO public.sports_live_broadcasts "
                    "(fixture_id, title, stream_url, cloudflare_stream_id, highlight_url, access_tier, "
                    "ppv_price, ppv_currency, is_verified_playable, drm_protected, status, updated_at) "
                    "VALUES (:fid, :title, :surl, :cfid, :hurl, :tier, :ppv, :curr, :play, :drm, :st, NOW()) "
                    "ON CONFLICT (fixture_id) DO UPDATE SET "
                    "title = EXCLUDED.title, "
                    "stream_url = EXCLUDED.stream_url, "
                    "cloudflare_stream_id = EXCLUDED.cloudflare_stream_id, "
                    "highlight_url = EXCLUDED.highlight_url, "
                    "access_tier = EXCLUDED.access_tier, "
                    "ppv_price = EXCLUDED.ppv_price, "
                    "ppv_currency = EXCLUDED.ppv_currency, "
                    "is_verified_playable = EXCLUDED.is_verified_playable, "
                    "drm_protected = EXCLUDED.drm_protected, "
                    "status = EXCLUDED.status, "
                    "updated_at = NOW() RETURNING id::text"
                ),
                {
                    "fid": payload.fixture_id,
                    "title": title,
                    "surl": stream_url,
                    "cfid": payload.cloudflare_stream_id,
                    "hurl": payload.highlight_url,
                    "tier": tier,
                    "ppv": payload.ppv_price,
                    "curr": payload.ppv_currency,
                    "play": payload.is_verified_playable,
                    "drm": payload.drm_protected,
                    "st": payload.status,
                },
            ),
            timeout=2.5,
        )
        row = res.first()
        await asyncio.wait_for(db.commit(), timeout=2.0)
        if row:
            bid = row[0]
            bcast_entry["broadcast_id"] = bid
    except Exception:
        await db.rollback()

    return {
        "status": "success",
        "broadcast": {
            "broadcast_id": bid,
            "fixture_id": payload.fixture_id,
            "title": title,
            "stream_url": stream_url,
            "access_tier": tier,
            "is_verified_playable": payload.is_verified_playable,
            "status": payload.status,
        },
    }


@router.delete("/admin/broadcasts/{fixture_id}")
async def admin_unlink_broadcast(
    fixture_id: int,
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    if api_football_service._cached_broadcast_map is not None:
        api_football_service._cached_broadcast_map.pop(fixture_id, None)
    try:
        await asyncio.wait_for(
            db.execute(
                text("DELETE FROM public.sports_live_broadcasts WHERE fixture_id = :fid"),
                {"fid": fixture_id},
            ),
            timeout=2.5,
        )
        await asyncio.wait_for(db.commit(), timeout=2.0)
    except Exception:
        await db.rollback()
    return {"status": "success", "fixture_id": fixture_id}
