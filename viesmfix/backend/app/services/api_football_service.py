"""Centralized API-Football V3 Service, Intelligent Quota Manager, Multi-Layer Cache,
and Supabase Sports Data Repository for ViesMFlix (VMF).

Strictly server-side: authenticates with `x-apisports-key` against
`https://v3.football.api-sports.io`. Never exposes the API key to clients.
"""
from __future__ import annotations

import asyncio
from datetime import date, datetime, timedelta, timezone
import hashlib
import json
import logging
import os
import time
from typing import Any

import httpx
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.services import realtime_sports_bridge

logger = logging.getLogger("APIFootballService")

# All 26 required API-Football V3 endpoints
SUPPORTED_ENDPOINTS: dict[str, str] = {
    "status": "/status",
    "timezone": "/timezone",
    "countries": "/countries",
    "leagues": "/leagues",
    "teams": "/teams",
    "teams/statistics": "/teams/statistics",
    "teams/seasons": "/teams/seasons",
    "venues": "/venues",
    "standings": "/standings",
    "fixtures": "/fixtures",
    "fixtures/headtohead": "/fixtures/headtohead",
    "fixtures/statistics": "/fixtures/statistics",
    "fixtures/events": "/fixtures/events",
    "fixtures/lineups": "/fixtures/lineups",
    "fixtures/players": "/fixtures/players",
    "players": "/players",
    "players/squads": "/players/squads",
    "players/topscorers": "/players/topscorers",
    "players/topassists": "/players/topassists",
    "players/topyellowcards": "/players/topyellowcards",
    "players/topredcards": "/players/topredcards",
    "injuries": "/injuries",
    "predictions": "/predictions",
    "transfers": "/transfers",
    "coachs": "/coachs",
    "trophies": "/trophies",
}

DEFAULT_CACHE_TTLS: dict[str, int] = {
    "status": 300,
    "timezone": 2592000,           # 30 days
    "countries": 2592000,          # 30 days
    "leagues": 604800,             # 7 days
    "teams": 604800,               # 7 days
    "teams/statistics": 86400,     # 24 hours
    "teams/seasons": 604800,       # 7 days
    "venues": 2592000,             # 30 days
    "standings": 43200,            # 12 hours
    "fixtures": 21600,             # 6 hours default (overridden dynamically for live=all)
    "fixtures_live": 240,          # 4 minutes base (scaled dynamically by remaining quota)
    "fixtures_date": 21600,        # 6 hours
    "fixtures_detail": 300,        # 5 minutes
    "fixtures/headtohead": 86400,  # 24 hours
    "fixtures/statistics": 300,    # 5 minutes on-demand
    "fixtures/events": 240,        # 4 minutes on-demand
    "fixtures/lineups": 900,       # 15 minutes
    "fixtures/players": 600,       # 10 minutes
    "players": 172800,             # 48 hours
    "players/squads": 172800,      # 48 hours
    "players/topscorers": 43200,   # 12 hours
    "players/topassists": 43200,   # 12 hours
    "players/topyellowcards": 43200,
    "players/topredcards": 43200,
    "injuries": 43200,             # 12 hours
    "predictions": 43200,          # 12 hours
    "transfers": 172800,           # 48 hours
    "coachs": 172800,              # 48 hours
    "trophies": 604800,            # 7 days
}

PRIORITY_WEIGHTS: dict[str, int] = {
    "critical": 1,
    "high": 2,
    "normal": 3,
    "low": 4,
    "disabled": 99,
}

DEFAULT_PRIORITY_LEAGUES: list[dict[str, Any]] = [
    {"league_id": 39,  "name": "Premier League",               "type": "League", "country_name": "England", "country_code": "GB", "logo_url": "https://media.api-sports.io/football/leagues/39.png",  "current_season": 2024, "priority": "critical", "is_featured": True,  "sort_order": 1},
    {"league_id": 2,   "name": "UEFA Champions League",        "type": "Cup",    "country_name": "World",   "country_code": "EU", "logo_url": "https://media.api-sports.io/football/leagues/2.png",   "current_season": 2024, "priority": "critical", "is_featured": True,  "sort_order": 2},
    {"league_id": 140, "name": "La Liga",                      "type": "League", "country_name": "Spain",   "country_code": "ES", "logo_url": "https://media.api-sports.io/football/leagues/140.png", "current_season": 2024, "priority": "critical", "is_featured": True,  "sort_order": 3},
    {"league_id": 585, "name": "Uganda Premier League",        "type": "League", "country_name": "Uganda",  "country_code": "UG", "logo_url": "https://media.api-sports.io/football/leagues/585.png", "current_season": 2024, "priority": "critical", "is_featured": True,  "sort_order": 4},
    {"league_id": 6,   "name": "Africa Cup of Nations",        "type": "Cup",    "country_name": "World",   "country_code": "AF", "logo_url": "https://media.api-sports.io/football/leagues/6.png",   "current_season": 2024, "priority": "critical", "is_featured": True,  "sort_order": 5},
    {"league_id": 12,  "name": "CAF Champions League",         "type": "Cup",    "country_name": "World",   "country_code": "AF", "logo_url": "https://media.api-sports.io/football/leagues/12.png",  "current_season": 2024, "priority": "high",     "is_featured": True,  "sort_order": 6},
    {"league_id": 3,   "name": "UEFA Europa League",           "type": "Cup",    "country_name": "World",   "country_code": "EU", "logo_url": "https://media.api-sports.io/football/leagues/3.png",   "current_season": 2024, "priority": "high",     "is_featured": True,  "sort_order": 7},
    {"league_id": 135, "name": "Serie A",                      "type": "League", "country_name": "Italy",   "country_code": "IT", "logo_url": "https://media.api-sports.io/football/leagues/135.png", "current_season": 2024, "priority": "high",     "is_featured": True,  "sort_order": 8},
    {"league_id": 78,  "name": "Bundesliga",                   "type": "League", "country_name": "Germany", "country_code": "DE", "logo_url": "https://media.api-sports.io/football/leagues/78.png",  "current_season": 2024, "priority": "high",     "is_featured": True,  "sort_order": 9},
    {"league_id": 61,  "name": "Ligue 1",                      "type": "League", "country_name": "France",  "country_code": "FR", "logo_url": "https://media.api-sports.io/football/leagues/61.png",  "current_season": 2024, "priority": "high",     "is_featured": False, "sort_order": 10},
    {"league_id": 848, "name": "UEFA Europa Conference League","type": "Cup",    "country_name": "World",   "country_code": "EU", "logo_url": "https://media.api-sports.io/football/leagues/848.png", "current_season": 2024, "priority": "normal",   "is_featured": False, "sort_order": 11},
    {"league_id": 20,  "name": "CAF Confederation Cup",        "type": "Cup",    "country_name": "World",   "country_code": "AF", "logo_url": "https://media.api-sports.io/football/leagues/20.png",  "current_season": 2024, "priority": "normal",   "is_featured": False, "sort_order": 12},
    {"league_id": 1,   "name": "FIFA World Cup",               "type": "Cup",    "country_name": "World",   "country_code": "WO", "logo_url": "https://media.api-sports.io/football/leagues/1.png",   "current_season": 2026, "priority": "critical", "is_featured": True,  "sort_order": 13},
    {"league_id": 45,  "name": "FA Cup",                       "type": "Cup",    "country_name": "England", "country_code": "GB", "logo_url": "https://media.api-sports.io/football/leagues/45.png",  "current_season": 2024, "priority": "normal",   "is_featured": False, "sort_order": 14},
]


def classify_fixture_status(status_short: str | None) -> str:
    code = (status_short or "NS").upper().strip()
    if code in {"1H", "HT", "2H", "ET", "BT", "P", "LIVE", "INT"}:
        return "live"
    if code in {"FT", "AET", "PEN"}:
        return "finished"
    if code in {"PST", "SUSP"}:
        return "postponed"
    if code in {"CANC", "ABD", "AWD", "WO"}:
        return "cancelled"
    return "upcoming"


class APIFootballService:
    """Singleton service managing all API-Football V3 interactions, quota enforcement,
    request coalescing, L1/L2 caching, and normalized Supabase persistence.
    """

    _instance: APIFootballService | None = None

    def __init__(self) -> None:
        self._client: httpx.AsyncClient | None = None
        self._lock = asyncio.Lock()
        self._quota_lock = asyncio.Lock()

        # L1 In-Memory Cache: cache_key -> {payload, fetched_at_epoch, expires_at_epoch, endpoint}
        self._l1_cache: dict[str, dict[str, Any]] = {}

        # In-flight Request Coalescing: cache_key -> asyncio.Future
        self._in_flight: dict[str, asyncio.Future[dict[str, Any]]] = {}

        # Per-minute sliding window timestamps
        self._minute_window: list[float] = []

        # Circuit breaker state
        self._consecutive_failures: int = 0
        self._circuit_open_until: float = 0.0

        # Unsupported endpoint+param combinations discovered at runtime (Free tier protection)
        self._unsupported_signatures: set[str] = set()
        self._unsupported_reasons: dict[str, str] = {}

        # In-memory quota & config mirror (synced with Supabase sports_quota_daily & sports_provider_config)
        self._current_utc_date: date = datetime.now(timezone.utc).date()
        self._daily_limit: int = 100
        self._requests_consumed: int = 0
        self._provider_reported_consumed: int = 0
        self._reserved_admin_quota: int = 10
        self._low_quota_threshold: int = 35
        self._critical_quota_threshold: int = 15
        self._rate_limit_per_minute: int = 10
        self._rate_limit_remaining_minute: int = 10
        self._failed_requests: int = 0
        self._cached_hits: int = 0
        self._coalesced_hits: int = 0
        self._by_endpoint: dict[str, int] = {}
        self._by_source: dict[str, int] = {}
        self._last_request_at: str | None = None
        self._last_sync_at: str | None = None
        self._next_sync_at: str | None = None
        self._last_latency_ms: int = 0
        self._sync_enabled: bool = True
        self._live_poll_interval_seconds: int = 360
        self._idle_poll_interval_seconds: int = 3600
        self._cache_ttls: dict[str, int] = dict(DEFAULT_CACHE_TTLS)
        self._feature_flags: dict[str, bool] = {
            "enable_live_polling": True,
            "enable_on_demand_stats": True,
            "enable_predictions": True,
            "enable_lineups": True,
            "enable_standings": True,
            "enable_player_stats": True,
            "enable_notifications": True,
        }
        self._subscription_meta: dict[str, Any] = {
            "plan": "Free",
            "active": True,
            "end": None,
        }
        self._recent_logs: list[dict[str, Any]] = []
        self._last_db_config_sync_mono: float = 0.0
        self._cached_broadcast_map: dict[int, dict[str, Any]] | None = None
        self._cached_broadcast_mono: float = 0.0
        self._cached_priority_map: dict[int, dict[str, Any]] | None = None
        self._cached_priority_mono: float = 0.0
        self._cached_viewer_metrics: dict[str, Any] | None = None
        self._cached_viewer_mono: float = 0.0
        self._memory_fixtures: dict[int, dict[str, Any]] = {}

    def invalidate_broadcast_cache(self) -> None:
        self._cached_broadcast_map = None
        self._cached_broadcast_mono = 0.0

    def invalidate_priority_cache(self) -> None:
        self._cached_priority_map = None
        self._cached_priority_mono = 0.0

    @classmethod
    def get_instance(cls) -> APIFootballService:
        if cls._instance is None:
            cls._instance = APIFootballService()
        return cls._instance

    def _get_api_key(self) -> str:
        key = (getattr(settings, "SPORTS_API_KEY", None) or os.getenv("SPORTS_API_KEY") or "").strip()
        if key in {"mock", "your_sports_api_key_here", "<your_api_football_key_here>"}:
            return ""
        return key

    def _get_api_host(self) -> str:
        host = (
            getattr(settings, "SPORTS_API_HOST", None)
            or os.getenv("SPORTS_API_HOST")
            or "https://v3.football.api-sports.io"
        ).strip().rstrip("/")
        if not host.startswith("http://") and not host.startswith("https://"):
            host = f"https://{host}"
        return host

    async def _get_http_client(self) -> httpx.AsyncClient:
        if self._client is None or self._client.is_closed:
            limits = httpx.Limits(max_keepalive_connections=10, max_connections=20)
            self._client = httpx.AsyncClient(timeout=httpx.Timeout(25.0, connect=15.0), limits=limits)
        return self._client

    def _check_day_rollover(self) -> None:
        today_utc = datetime.now(timezone.utc).date()
        if today_utc != self._current_utc_date:
            self._current_utc_date = today_utc
            self._requests_consumed = 0
            self._provider_reported_consumed = 0
            self._failed_requests = 0
            self._cached_hits = 0
            self._coalesced_hits = 0
            self._by_endpoint = {}
            self._by_source = {}
            self._unsupported_signatures.clear()

    @property
    def effective_consumed(self) -> int:
        self._check_day_rollover()
        return max(self._requests_consumed, self._provider_reported_consumed)

    @property
    def remaining_requests(self) -> int:
        return max(0, self._daily_limit - self.effective_consumed)

    @property
    def quota_mode(self) -> str:
        rem = self.remaining_requests
        if rem <= self._reserved_admin_quota:
            return "exhausted"
        if rem <= self._critical_quota_threshold:
            return "critical"
        if rem <= self._low_quota_threshold:
            return "conservative"
        return "normal"

    def get_dynamic_ttl(self, endpoint: str, params: dict[str, Any] | None = None) -> int:
        p = params or {}
        norm_ep = endpoint.strip("/")
        if norm_ep == "fixtures":
            if p.get("live"):
                base = self._cache_ttls.get("fixtures_live", 240)
                mode = self.quota_mode
                if mode == "normal":
                    return base
                if mode == "conservative":
                    return max(base * 2, 600)
                if mode == "critical":
                    return max(base * 4, 1200)
                return 3600
            if p.get("id"):
                return self._cache_ttls.get("fixtures_detail", 300)
            return self._cache_ttls.get("fixtures_date", 21600)
        if norm_ep in {"fixtures/events", "fixtures/statistics"}:
            base = self._cache_ttls.get(norm_ep, 300)
            if self.quota_mode in {"conservative", "critical"}:
                return base * 3
            return base
        return self._cache_ttls.get(norm_ep, self._cache_ttls.get(norm_ep.replace("/", "_"), 3600))

    @staticmethod
    def build_cache_key(endpoint: str, params: dict[str, Any] | None = None) -> str:
        norm_ep = endpoint.strip("/")
        clean_params = {str(k): str(v) for k, v in sorted((params or {}).items()) if v is not None and str(v) != ""}
        raw = f"{norm_ep}:{json.dumps(clean_params, sort_keys=True)}"
        digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()[:20]
        return f"{norm_ep}:{digest}"

    async def sync_config_and_quota_from_db(self, db: AsyncSession | None, *, force: bool = False) -> None:
        self._check_day_rollover()
        if db is None:
            return
        now_mono = time.monotonic()
        if not force and self._last_db_config_sync_mono > 0 and (now_mono - self._last_db_config_sync_mono) < 45.0:
            return
        self._last_db_config_sync_mono = now_mono
        try:
            cfg_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT sync_enabled, daily_budget_limit, reserved_admin_quota, low_quota_threshold, "
                        "critical_quota_threshold, rate_limit_per_minute, live_poll_interval_seconds, "
                        "idle_poll_interval_seconds, cache_ttls_json, feature_flags_json, last_status_json, "
                        "last_sync_at, next_sync_at FROM public.sports_provider_config WHERE id = 1"
                    )
                ),
                timeout=12.0,
            )
            cfg = cfg_res.first()
            if cfg is not None:
                self._sync_enabled = bool(cfg[0])
                self._daily_limit = max(self._daily_limit, int(cfg[1] or 100))
                self._reserved_admin_quota = int(cfg[2] or 10)
                self._low_quota_threshold = int(cfg[3] or 35)
                self._critical_quota_threshold = int(cfg[4] or 15)
                self._rate_limit_per_minute = int(cfg[5] or 10)
                self._live_poll_interval_seconds = int(cfg[6] or 360)
                self._idle_poll_interval_seconds = int(cfg[7] or 3600)
                if isinstance(cfg[8], dict):
                    for k, v in cfg[8].items():
                        try:
                            self._cache_ttls[str(k)] = int(v)
                        except Exception:
                            pass
                if isinstance(cfg[9], dict):
                    for k, v in cfg[9].items():
                        self._feature_flags[str(k)] = bool(v)
                if isinstance(cfg[10], dict) and cfg[10]:
                    self._subscription_meta.update(cfg[10])
                if cfg[11] is not None:
                    self._last_sync_at = cfg[11].isoformat() if hasattr(cfg[11], "isoformat") else str(cfg[11])
                if cfg[12] is not None:
                    self._next_sync_at = cfg[12].isoformat() if hasattr(cfg[12], "isoformat") else str(cfg[12])

            q_res = await db.execute(
                text(
                    "SELECT daily_limit, requests_consumed, provider_reported_consumed, reserved_quota, "
                    "failed_requests, cached_hits, coalesced_hits, by_endpoint, by_source, last_request_at "
                    "FROM public.sports_quota_daily WHERE usage_date = :dt"
                ),
                {"dt": self._current_utc_date},
            )
            q_row = q_res.first()
            if q_row is not None:
                self._daily_limit = max(int(q_row[0] or 100), self._daily_limit)
                self._requests_consumed = max(self._requests_consumed, int(q_row[1] or 0))
                self._provider_reported_consumed = max(self._provider_reported_consumed, int(q_row[2] or 0))
                self._reserved_admin_quota = int(q_row[3] or self._reserved_admin_quota)
                self._failed_requests = max(self._failed_requests, int(q_row[4] or 0))
                self._cached_hits = max(self._cached_hits, int(q_row[5] or 0))
                self._coalesced_hits = max(self._coalesced_hits, int(q_row[6] or 0))
                if isinstance(q_row[7], dict):
                    for k, v in q_row[7].items():
                        self._by_endpoint[str(k)] = max(self._by_endpoint.get(str(k), 0), int(v or 0))
                if isinstance(q_row[8], dict):
                    for k, v in q_row[8].items():
                        self._by_source[str(k)] = max(self._by_source.get(str(k), 0), int(v or 0))
                if q_row[9] is not None:
                    self._last_request_at = q_row[9].isoformat() if hasattr(q_row[9], "isoformat") else str(q_row[9])
        except Exception:
            await db.rollback()

    async def _persist_quota_snapshot(
        self,
        db: AsyncSession | None,
        *,
        endpoint: str,
        params_hash: str,
        query_params: dict[str, Any],
        source: str,
        cache_hit: bool,
        coalesced: bool,
        http_status: int | None,
        latency_ms: int,
        error_message: str | None = None,
    ) -> None:
        now_iso = datetime.now(timezone.utc).isoformat()
        log_entry = {
            "id": int(time.time() * 1000),
            "endpoint": endpoint,
            "params_hash": params_hash,
            "query_params": query_params,
            "source": source,
            "cache_hit": cache_hit,
            "coalesced": coalesced,
            "http_status": http_status,
            "latency_ms": latency_ms,
            "quota_remaining": self.remaining_requests,
            "error_message": error_message,
            "created_at": now_iso,
        }
        self._recent_logs.insert(0, log_entry)
        if len(self._recent_logs) > 80:
            self._recent_logs = self._recent_logs[:80]

        if db is None:
            return
        try:
            await db.execute(
                text(
                    "INSERT INTO public.sports_quota_daily "
                    "(usage_date, daily_limit, requests_consumed, provider_reported_consumed, reserved_quota, "
                    "rate_limit_per_minute, rate_limit_remaining_minute, failed_requests, cached_hits, coalesced_hits, "
                    "by_endpoint, by_source, last_request_at, updated_at) "
                    "VALUES (:dt, :lim, :cons, :pcons, :res, :rlm, :rlrem, :fail, :chits, :cohits, "
                    "CAST(:by_ep AS JSONB), CAST(:by_src AS JSONB), NOW(), NOW()) "
                    "ON CONFLICT (usage_date) DO UPDATE SET "
                    "daily_limit = EXCLUDED.daily_limit, "
                    "requests_consumed = GREATEST(public.sports_quota_daily.requests_consumed, EXCLUDED.requests_consumed), "
                    "provider_reported_consumed = GREATEST(public.sports_quota_daily.provider_reported_consumed, EXCLUDED.provider_reported_consumed), "
                    "reserved_quota = EXCLUDED.reserved_quota, "
                    "rate_limit_remaining_minute = EXCLUDED.rate_limit_remaining_minute, "
                    "failed_requests = EXCLUDED.failed_requests, "
                    "cached_hits = EXCLUDED.cached_hits, "
                    "coalesced_hits = EXCLUDED.coalesced_hits, "
                    "by_endpoint = EXCLUDED.by_endpoint, "
                    "by_source = EXCLUDED.by_source, "
                    "last_request_at = NOW(), "
                    "updated_at = NOW()"
                ),
                {
                    "dt": self._current_utc_date,
                    "lim": self._daily_limit,
                    "cons": self._requests_consumed,
                    "pcons": self._provider_reported_consumed,
                    "res": self._reserved_admin_quota,
                    "rlm": self._rate_limit_per_minute,
                    "rlrem": self._rate_limit_remaining_minute,
                    "fail": self._failed_requests,
                    "chits": self._cached_hits,
                    "cohits": self._coalesced_hits,
                    "by_ep": json.dumps(self._by_endpoint),
                    "by_src": json.dumps(self._by_source),
                },
            )
            if not cache_hit or error_message:
                await db.execute(
                    text(
                        "INSERT INTO public.sports_api_request_logs "
                        "(endpoint, params_hash, query_params, source, cache_hit, coalesced, http_status, "
                        "latency_ms, quota_remaining, error_message) "
                        "VALUES (:ep, :ph, CAST(:qp AS JSONB), :src, :ch, :co, :st, :lat, :rem, :err)"
                    ),
                    {
                        "ep": endpoint,
                        "ph": params_hash,
                        "qp": json.dumps(query_params),
                        "src": source,
                        "ch": cache_hit,
                        "co": coalesced,
                        "st": http_status,
                        "lat": latency_ms,
                        "rem": self.remaining_requests,
                        "err": error_message,
                    },
                )
            await db.commit()
        except Exception:
            await db.rollback()

    async def _read_l2_cache(
        self,
        db: AsyncSession | None,
        cache_key: str,
        *,
        allow_expired: bool = False,
    ) -> dict[str, Any] | None:
        if db is None:
            return None
        try:
            res = await db.execute(
                text(
                    "SELECT payload_json, fetched_at, expires_at "
                    "FROM public.sports_cache_entries WHERE cache_key = :ck LIMIT 1"
                ),
                {"ck": cache_key},
            )
            row = res.first()
            if row is None:
                return None
            payload = row[0] if isinstance(row[0], dict) else json.loads(str(row[0]))
            fetched_at: datetime = row[1] if isinstance(row[1], datetime) else datetime.now(timezone.utc)
            expires_at: datetime = row[2] if isinstance(row[2], datetime) else datetime.now(timezone.utc)
            now_utc = datetime.now(timezone.utc)
            is_expired = now_utc > expires_at
            if is_expired and not allow_expired:
                return None
            age_sec = max(0, int((now_utc - fetched_at).total_seconds()))
            return {
                "response": payload.get("response", []),
                "results": payload.get("results", len(payload.get("response", []))),
                "paging": payload.get("paging", {}),
                "errors": payload.get("errors", []),
                "synced_at": fetched_at.isoformat(),
                "expires_at": expires_at.isoformat(),
                "data_age_seconds": age_sec,
                "is_stale": is_expired,
                "cache_layer": "L2_SUPABASE",
            }
        except Exception:
            await db.rollback()
            return None

    async def _write_l2_cache(
        self,
        db: AsyncSession | None,
        cache_key: str,
        endpoint: str,
        params: dict[str, Any],
        payload: dict[str, Any],
        ttl_seconds: int,
    ) -> None:
        if db is None:
            return
        try:
            now_utc = datetime.now(timezone.utc)
            expires_utc = now_utc + timedelta(seconds=max(60, ttl_seconds))
            resp_list = payload.get("response")
            item_count = len(resp_list) if isinstance(resp_list, list) else 1
            await db.execute(
                text(
                    "INSERT INTO public.sports_cache_entries "
                    "(cache_key, endpoint, query_params, payload_json, item_count, fetched_at, expires_at) "
                    "VALUES (:ck, :ep, CAST(:qp AS JSONB), CAST(:pl AS JSONB), :cnt, :fat, :eat) "
                    "ON CONFLICT (cache_key) DO UPDATE SET "
                    "payload_json = EXCLUDED.payload_json, "
                    "item_count = EXCLUDED.item_count, "
                    "fetched_at = EXCLUDED.fetched_at, "
                    "expires_at = EXCLUDED.expires_at"
                ),
                {
                    "ck": cache_key,
                    "ep": endpoint,
                    "qp": json.dumps(params),
                    "pl": json.dumps(payload, default=str),
                    "cnt": item_count,
                    "fat": now_utc,
                    "eat": expires_utc,
                },
            )
            await db.commit()
        except Exception:
            await db.rollback()

    async def _try_realtime_bridge(
        self,
        norm_ep: str,
        clean_params: dict[str, Any],
        db: AsyncSession | None,
    ) -> list[dict[str, Any]]:
        """Fetch real-time fixtures, standings, or match details from the zero-key ESPN bridge
        when API-Football Free Plan restricts current dates/seasons or quota is exhausted."""
        try:
            items: list[dict[str, Any]] = []
            if norm_ep == "fixtures":
                live_flag = str(clean_params.get("live") or "").lower() == "all"
                date_val = str(clean_params.get("date") or "") or None
                lid_raw = clean_params.get("league")
                lid = int(lid_raw) if lid_raw is not None and str(lid_raw).isdigit() else None
                fid_raw = clean_params.get("id")
                items = await realtime_sports_bridge.fetch_realtime_fixtures(
                    target_date=date_val,
                    league_id=lid,
                    live_only=live_flag,
                )
                if fid_raw and str(fid_raw).isdigit():
                    target_fid = int(fid_raw)
                    items = [x for x in items if int((x.get("fixture") or {}).get("id") or 0) == target_fid]
            elif norm_ep == "standings":
                lid_raw = clean_params.get("league")
                if lid_raw is not None and str(lid_raw).isdigit():
                    items = await realtime_sports_bridge.fetch_realtime_standings(int(lid_raw))
            elif norm_ep in {"fixtures/events", "fixtures/statistics", "fixtures/lineups"}:
                fid_raw = clean_params.get("fixture")
                if fid_raw is not None and str(fid_raw).isdigit():
                    summary = await realtime_sports_bridge.fetch_realtime_match_summary(int(fid_raw))
                    if norm_ep == "fixtures/events":
                        items = summary.get("events", [])
                    elif norm_ep == "fixtures/statistics":
                        items = summary.get("statistics", [])
                    elif norm_ep == "fixtures/lineups":
                        items = summary.get("lineups", [])

            if items and db is not None:
                await self._persist_domain_entities(db, norm_ep, clean_params, items)
            return items
        except Exception as exc:
            logger.debug(f"Realtime sports bridge error ({norm_ep}): {exc}")
            return []

    def _can_spend_quota(self, source: str, endpoint: str) -> tuple[bool, str | None]:
        """Determine whether an upstream request is allowed under current quota & rate limits."""
        norm_ep = endpoint.strip("/")
        # /status never consumes API-Football daily quota
        if norm_ep == "status":
            return True, None

        if not self._sync_enabled and source not in {"admin", "admin_test"}:
            return False, "synchronization_disabled_by_admin"

        rem = self.remaining_requests
        if rem <= 0:
            return False, "daily_quota_exhausted"

        # Protect reserved admin buffer (default 10 req/day)
        if rem <= self._reserved_admin_quota and source not in {"admin", "admin_test", "critical_live"}:
            return False, f"reserved_quota_protection_active ({rem} remaining)"

        # In critical mode (<=15 remaining), block non-essential detail/player endpoints
        if (
            self.quota_mode == "critical"
            and source not in {"admin", "admin_test"}
            and norm_ep not in {"fixtures", "standings", "leagues"}
        ):
            return False, f"critical_quota_mode_deferred ({rem} remaining)"

        # Check 10 requests/minute sliding window
        now_mono = time.monotonic()
        self._minute_window = [t for t in self._minute_window if now_mono - t < 60.0]
        if len(self._minute_window) >= self._rate_limit_per_minute:
            return False, "minute_rate_limit_reached"

        # Check circuit breaker
        if now_mono < self._circuit_open_until:
            return False, "circuit_breaker_open"

        return True, None

    async def request(
        self,
        endpoint: str,
        params: dict[str, Any] | None = None,
        *,
        db: AsyncSession | None = None,
        source: str = "api",
        force_refresh: bool = False,
        ttl_override: int | None = None,
    ) -> dict[str, Any]:
        """Centralized, coalesced, quota-governed request to API-Football V3."""
        norm_ep = endpoint.strip("/")
        if norm_ep not in SUPPORTED_ENDPOINTS:
            raise ValueError(f"Unsupported API-Football endpoint: {norm_ep}")

        clean_params = {str(k): v for k, v in (params or {}).items() if v is not None and str(v) != ""}
        cache_key = self.build_cache_key(norm_ep, clean_params)
        ttl = ttl_override if ttl_override is not None else self.get_dynamic_ttl(norm_ep, clean_params)

        await self.sync_config_and_quota_from_db(db)

        # 0. Check if this exact endpoint+parameter signature was flagged unsupported by Free plan
        if cache_key in self._unsupported_signatures and not force_refresh:
            bridge_items = await self._try_realtime_bridge(norm_ep, clean_params, db)
            if bridge_items:
                now_iso = datetime.now(timezone.utc).isoformat()
                bridge_payload = {
                    "response": bridge_items,
                    "results": len(bridge_items),
                    "paging": {},
                    "errors": [],
                    "unsupported_on_tier": False,
                    "synced_at": now_iso,
                    "data_age_seconds": 0,
                    "is_stale": False,
                    "cache_layer": "REALTIME_BRIDGE",
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
                self._l1_cache[cache_key] = {
                    "payload": bridge_payload,
                    "fetched_at_epoch": time.time(),
                    "expires_at_epoch": time.time() + min(ttl, 600),
                    "synced_at": now_iso,
                }
                return bridge_payload
            return {
                "response": [],
                "results": 0,
                "errors": [self._unsupported_reasons.get(cache_key, "Unsupported on current subscription tier")],
                "unsupported_on_tier": True,
                "synced_at": datetime.now(timezone.utc).isoformat(),
                "is_stale": False,
                "quota_mode": self.quota_mode,
                "remaining_requests": self.remaining_requests,
            }

        now_epoch = time.time()

        # 1. Check L1 In-Memory Cache
        if not force_refresh:
            l1 = self._l1_cache.get(cache_key)
            if l1 is not None and now_epoch < float(l1.get("expires_at_epoch", 0)):
                self._cached_hits += 1
                age_sec = max(0, int(now_epoch - float(l1.get("fetched_at_epoch", now_epoch))))
                return {
                    **l1["payload"],
                    "synced_at": l1["synced_at"],
                    "data_age_seconds": age_sec,
                    "is_stale": False,
                    "cache_layer": "L1_MEMORY",
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }

        # 2. Check L2 Supabase Persistent Cache
        if not force_refresh and norm_ep != "status":
            l2 = await self._read_l2_cache(db, cache_key, allow_expired=False)
            if l2 is not None:
                self._cached_hits += 1
                self._l1_cache[cache_key] = {
                    "payload": l2,
                    "fetched_at_epoch": now_epoch - int(l2.get("data_age_seconds", 0)),
                    "expires_at_epoch": now_epoch + max(30, ttl - int(l2.get("data_age_seconds", 0))),
                    "synced_at": l2["synced_at"],
                }
                return {
                    **l2,
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }

        # 3. Request Coalescing: If an identical request is already in flight, await it!
        existing_future = self._in_flight.get(cache_key)
        if existing_future is not None and not existing_future.done():
            self._coalesced_hits += 1
            try:
                shared_result = await existing_future
                return {
                    **shared_result,
                    "coalesced": True,
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
            except Exception:
                pass

        # 4. Check API key & Quota before making upstream call
        api_key = self._get_api_key()
        allowed, block_reason = self._can_spend_quota(source, norm_ep)
        if not api_key or not allowed:
            # Serve stale L1 or stale L2 if available (Free-tier graceful degradation)
            stale_l1 = self._l1_cache.get(cache_key)
            if stale_l1 is not None:
                age_sec = max(0, int(now_epoch - float(stale_l1.get("fetched_at_epoch", now_epoch))))
                return {
                    **stale_l1["payload"],
                    "synced_at": stale_l1["synced_at"],
                    "data_age_seconds": age_sec,
                    "is_stale": True,
                    "degraded_reason": block_reason or "missing_api_key",
                    "cache_layer": "L1_STALE",
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
            stale_l2 = await self._read_l2_cache(db, cache_key, allow_expired=True)
            if stale_l2 is not None:
                return {
                    **stale_l2,
                    "is_stale": True,
                    "degraded_reason": block_reason or "missing_api_key",
                    "cache_layer": "L2_STALE",
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
            bridge_items = await self._try_realtime_bridge(norm_ep, clean_params, db)
            if bridge_items:
                now_iso = datetime.now(timezone.utc).isoformat()
                return {
                    "response": bridge_items,
                    "results": len(bridge_items),
                    "paging": {},
                    "errors": [],
                    "synced_at": now_iso,
                    "is_stale": False,
                    "cache_layer": "REALTIME_BRIDGE",
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
            return {
                "response": [],
                "results": 0,
                "errors": [block_reason or "SPORTS_API_KEY not configured"],
                "synced_at": datetime.now(timezone.utc).isoformat(),
                "is_stale": True,
                "degraded_reason": block_reason or "missing_api_key",
                "quota_mode": self.quota_mode,
                "remaining_requests": self.remaining_requests,
            }

        # 5. Execute Upstream Request with Coalescing Future
        loop = asyncio.get_running_loop()
        fut: asyncio.Future[dict[str, Any]] = loop.create_future()
        self._in_flight[cache_key] = fut

        start_perf = time.perf_counter()
        http_status: int | None = None
        error_msg: str | None = None

        try:
            client = await self._get_http_client()
            url = f"{self._get_api_host()}/{norm_ep}"
            headers = {
                "x-apisports-key": api_key,
                "Accept": "application/json",
            }
            if norm_ep != "status":
                async with self._quota_lock:
                    self._check_day_rollover()
                    self._requests_consumed += 1
                    self._minute_window.append(time.monotonic())
                    self._by_endpoint[norm_ep] = self._by_endpoint.get(norm_ep, 0) + 1
                    self._by_source[source] = self._by_source.get(source, 0) + 1
                    self._last_request_at = datetime.now(timezone.utc).isoformat()

            resp = await client.get(url, headers=headers, params=clean_params)
            http_status = resp.status_code
            latency_ms = int((time.perf_counter() - start_perf) * 1000)
            self._last_latency_ms = latency_ms

            # Parse API-Football rate-limit headers
            hdr_day_limit = resp.headers.get("x-ratelimit-requests-limit")
            hdr_day_rem = resp.headers.get("x-ratelimit-requests-remaining")
            hdr_min_limit = resp.headers.get("x-ratelimit-limit") or resp.headers.get("X-RateLimit-Limit")
            hdr_min_rem = resp.headers.get("x-ratelimit-remaining") or resp.headers.get("X-RateLimit-Remaining")

            if hdr_day_limit and str(hdr_day_limit).isdigit():
                self._daily_limit = int(hdr_day_limit)
            if hdr_day_rem and str(hdr_day_rem).isdigit():
                rem_val = int(hdr_day_rem)
                self._provider_reported_consumed = max(0, self._daily_limit - rem_val)
            if hdr_min_limit and str(hdr_min_limit).isdigit():
                self._rate_limit_per_minute = int(hdr_min_limit)
            if hdr_min_rem and str(hdr_min_rem).isdigit():
                self._rate_limit_remaining_minute = int(hdr_min_rem)

            if resp.status_code == 429:
                self._failed_requests += 1
                error_msg = "Provider rate limit reached (HTTP 429)"
                raise RuntimeError(error_msg)

            if resp.status_code >= 500:
                self._consecutive_failures += 1
                self._failed_requests += 1
                if self._consecutive_failures >= 4:
                    self._circuit_open_until = time.monotonic() + 60.0
                error_msg = f"Provider server error (HTTP {resp.status_code})"
                raise RuntimeError(error_msg)

            self._consecutive_failures = 0
            data = resp.json() if resp.content else {}
            if not isinstance(data, dict):
                data = {"response": []}

            raw_errors = data.get("errors")
            errors_list: list[str] = []
            if isinstance(raw_errors, dict) and raw_errors:
                errors_list = [f"{k}: {v}" for k, v in raw_errors.items()]
            elif isinstance(raw_errors, list) and raw_errors:
                errors_list = [str(e) for e in raw_errors]

            # If /status returned account subscription & request counts, sync our ledger
            if norm_ep == "status":
                resp_obj = data.get("response")
                if isinstance(resp_obj, dict):
                    sub = resp_obj.get("subscription")
                    reqs = resp_obj.get("requests")
                    if isinstance(sub, dict):
                        self._subscription_meta = {
                            "plan": sub.get("plan", "Free"),
                            "end": sub.get("end"),
                            "active": bool(sub.get("active", True)),
                        }
                    if isinstance(reqs, dict):
                        if reqs.get("limit_day") is not None:
                            self._daily_limit = int(reqs["limit_day"])
                        if reqs.get("current") is not None:
                            self._provider_reported_consumed = int(reqs["current"])

            # Detect Free-plan parameter/season restrictions so we never re-poll unsupported params
            unsupported_on_tier = False
            if errors_list:
                joined_err = " | ".join(errors_list).lower()
                if any(tok in joined_err for tok in ["plan", "free", "season", "do not have access", "not available"]):
                    unsupported_on_tier = True
                    self._unsupported_signatures.add(cache_key)
                    self._unsupported_reasons[cache_key] = " | ".join(errors_list)
                error_msg = " | ".join(errors_list)

            now_iso = datetime.now(timezone.utc).isoformat()
            resp_items = data.get("response") if data.get("response") is not None else []
            cache_layer = "UPSTREAM_LIVE"
            if (unsupported_on_tier or not resp_items) and norm_ep in {
                "fixtures",
                "standings",
                "fixtures/events",
                "fixtures/statistics",
                "fixtures/lineups",
            }:
                bridge_items = await self._try_realtime_bridge(norm_ep, clean_params, db)
                if bridge_items:
                    resp_items = bridge_items
                    errors_list = []
                    unsupported_on_tier = False
                    cache_layer = "REALTIME_BRIDGE"

            normalized_payload: dict[str, Any] = {
                "response": resp_items,
                "results": len(resp_items) if isinstance(resp_items, list) else data.get("results", 0),
                "paging": data.get("paging", {}),
                "errors": errors_list,
                "unsupported_on_tier": unsupported_on_tier,
                "synced_at": now_iso,
                "data_age_seconds": 0,
                "is_stale": False,
                "cache_layer": cache_layer,
                "quota_mode": self.quota_mode,
                "remaining_requests": self.remaining_requests,
            }

            # Cache valid responses in L1 and L2
            if not errors_list or unsupported_on_tier:
                effective_ttl = 86400 if unsupported_on_tier else ttl
                self._l1_cache[cache_key] = {
                    "payload": normalized_payload,
                    "fetched_at_epoch": time.time(),
                    "expires_at_epoch": time.time() + effective_ttl,
                    "synced_at": now_iso,
                }
                if norm_ep != "status" and not unsupported_on_tier:
                    await self._write_l2_cache(db, cache_key, norm_ep, clean_params, normalized_payload, effective_ttl)

            # Persist normalized entities to Supabase tables
            if not errors_list and db is not None:
                await self._persist_domain_entities(db, norm_ep, clean_params, normalized_payload["response"])

            await self._persist_quota_snapshot(
                db,
                endpoint=norm_ep,
                params_hash=cache_key,
                query_params=clean_params,
                source=source,
                cache_hit=False,
                coalesced=False,
                http_status=http_status,
                latency_ms=latency_ms,
                error_message=error_msg,
            )

            if not fut.done():
                fut.set_result(normalized_payload)
            return normalized_payload

        except Exception as exc:
            err_label = str(exc).strip() or exc.__class__.__name__
            latency_ms = int((time.perf_counter() - start_perf) * 1000)
            await self._persist_quota_snapshot(
                db,
                endpoint=norm_ep,
                params_hash=cache_key,
                query_params=clean_params,
                source=source,
                cache_hit=False,
                coalesced=False,
                http_status=http_status,
                latency_ms=latency_ms,
                error_message=err_label,
            )
            # Fallback to stale cache on network/provider error
            stale_l2 = await self._read_l2_cache(db, cache_key, allow_expired=True)
            if stale_l2 is not None:
                fallback_res = {
                    **stale_l2,
                    "is_stale": True,
                    "degraded_reason": err_label,
                    "quota_mode": self.quota_mode,
                    "remaining_requests": self.remaining_requests,
                }
                if not fut.done():
                    fut.set_result(fallback_res)
                return fallback_res

            err_res = {
                "response": [],
                "results": 0,
                "errors": [err_label],
                "synced_at": datetime.now(timezone.utc).isoformat(),
                "is_stale": True,
                "degraded_reason": err_label,
                "quota_mode": self.quota_mode,
                "remaining_requests": self.remaining_requests,
            }
            if not fut.done():
                fut.set_result(err_res)
            return err_res
        finally:
            self._in_flight.pop(cache_key, None)

    async def _persist_domain_entities(
        self,
        db: AsyncSession,
        endpoint: str,
        params: dict[str, Any],
        response_data: Any,
    ) -> None:
        if not isinstance(response_data, list) or not response_data:
            return
        try:
            if endpoint == "fixtures":
                await self._upsert_fixtures(db, response_data)
            elif endpoint == "leagues":
                await self._upsert_competitions(db, response_data)
            elif endpoint == "standings":
                await self._upsert_standings(db, params, response_data)
            elif endpoint == "teams":
                await self._upsert_teams(db, response_data)
            elif endpoint == "venues":
                await self._upsert_venues(db, response_data)
            elif endpoint in {"fixtures/events", "fixtures/statistics", "fixtures/lineups", "fixtures/players"}:
                fixture_id = params.get("fixture")
                if fixture_id and str(fixture_id).isdigit():
                    await self._update_fixture_subresource(db, int(fixture_id), endpoint, response_data)
            elif endpoint == "predictions":
                fixture_id = params.get("fixture")
                if fixture_id and str(fixture_id).isdigit():
                    await db.execute(
                        text(
                            "UPDATE public.sports_fixtures SET predictions_json = CAST(:pl AS JSONB), "
                            "updated_at = NOW() WHERE fixture_id = :fid"
                        ),
                        {"fid": int(fixture_id), "pl": json.dumps(response_data[0] if response_data else {})},
                    )
                    await db.commit()
            elif endpoint in {"players/topscorers", "players/topassists", "players/topyellowcards", "players/topredcards"}:
                league_id = params.get("league")
                season = params.get("season")
                if league_id and season and str(league_id).isdigit() and str(season).isdigit():
                    col_map = {
                        "players/topscorers": "top_scorers_json",
                        "players/topassists": "top_assists_json",
                        "players/topyellowcards": "top_yellow_cards_json",
                        "players/topredcards": "top_red_cards_json",
                    }
                    col = col_map[endpoint]
                    await db.execute(
                        text(
                            f"INSERT INTO public.sports_standings (league_id, season, {col}, synced_at) "
                            f"VALUES (:lid, :yr, CAST(:pl AS JSONB), NOW()) "
                            f"ON CONFLICT (league_id, season) DO UPDATE SET "
                            f"{col} = EXCLUDED.{col}, synced_at = NOW()"
                        ),
                        {"lid": int(league_id), "yr": int(season), "pl": json.dumps(response_data[:25])},
                    )
                    await db.commit()
        except Exception:
            await db.rollback()

    async def _upsert_fixtures(self, db: AsyncSession, items: list[dict[str, Any]]) -> None:
        now_utc = datetime.now(timezone.utc)
        # Deduplicate items by fixture_id in memory first (latest correction wins)
        deduped_by_id: dict[int, dict[str, Any]] = {}
        for raw_item in items:
            if not isinstance(raw_item, dict):
                continue
            fx_obj = raw_item.get("fixture") or {}
            raw_fid = fx_obj.get("id")
            if raw_fid is not None and str(raw_fid).isdigit():
                fid_int = int(raw_fid)
                deduped_by_id[fid_int] = raw_item
                self._memory_fixtures[fid_int] = raw_item

        for fid, item in deduped_by_id.items():
            fx = item.get("fixture") or {}
            lg = item.get("league") or {}
            tm = item.get("teams") or {}
            gl = item.get("goals") or {}
            sc = item.get("score") or {}
            ev = item.get("events")
            st = item.get("statistics")
            ln = item.get("lineups")

            status_info = fx.get("status") or {}
            status_short = str(status_info.get("short") or "NS")
            status_long = str(status_info.get("long") or "Not Started")
            status_cat = classify_fixture_status(status_short)
            elapsed = status_info.get("elapsed")
            extra_min = status_info.get("extra")

            venue_obj = fx.get("venue") or {}
            home_obj = tm.get("home") or {}
            away_obj = tm.get("away") or {}
            ht_obj = sc.get("halftime") or {}
            ft_obj = sc.get("fulltime") or {}
            et_obj = sc.get("extratime") or {}
            pen_obj = sc.get("penalty") or {}

            raw_date = fx.get("date")
            try:
                kickoff_dt = datetime.fromisoformat(str(raw_date).replace("Z", "+00:00")) if raw_date else now_utc
            except Exception:
                kickoff_dt = now_utc

            lid = lg.get("id")
            is_featured = int(lid or 0) in {39, 2, 140, 585, 6, 12, 3, 135, 78, 1}

            try:
                await asyncio.wait_for(
                    db.execute(
                        text(
                            "INSERT INTO public.sports_fixtures ("
                            "fixture_id, league_id, league_name, league_country, league_logo, season, round, "
                            "home_team_id, home_team_name, home_team_logo, home_team_winner, "
                            "away_team_id, away_team_name, away_team_logo, away_team_winner, "
                            "kickoff_at, timezone, venue_id, venue_name, venue_city, referee, "
                            "status_short, status_long, status_category, elapsed_minutes, extra_minutes, "
                            "home_goals, away_goals, halftime_home, halftime_away, fulltime_home, fulltime_away, "
                            "extratime_home, extratime_away, penalty_home, penalty_away, "
                            "events_json, statistics_json, lineups_json, is_featured, source_timestamp, synced_at, updated_at"
                            ") VALUES ("
                            ":fid, :lid, :lname, :lcountry, :llogo, :season, :round, "
                            ":htid, :htname, :htlogo, :htwin, "
                            ":atid, :atname, :atlogo, :atwin, "
                            ":kickoff, :tz, :vid, :vname, :vcity, :ref, "
                            ":sshort, :slong, :scat, :elapsed, :extra, "
                            ":hgoals, :agoals, :ht_h, :ht_a, :ft_h, :ft_a, "
                            ":et_h, :et_a, :pen_h, :pen_a, "
                            "CAST(:ev_json AS JSONB), CAST(:st_json AS JSONB), CAST(:ln_json AS JSONB), "
                            ":feat, :ts, NOW(), NOW()"
                            ") ON CONFLICT (fixture_id) DO UPDATE SET "
                            "status_short = EXCLUDED.status_short, "
                            "status_long = EXCLUDED.status_long, "
                            "status_category = EXCLUDED.status_category, "
                            "elapsed_minutes = EXCLUDED.elapsed_minutes, "
                            "extra_minutes = EXCLUDED.extra_minutes, "
                            "home_goals = EXCLUDED.home_goals, "
                            "away_goals = EXCLUDED.away_goals, "
                            "halftime_home = COALESCE(EXCLUDED.halftime_home, public.sports_fixtures.halftime_home), "
                            "halftime_away = COALESCE(EXCLUDED.halftime_away, public.sports_fixtures.halftime_away), "
                            "fulltime_home = COALESCE(EXCLUDED.fulltime_home, public.sports_fixtures.fulltime_home), "
                            "fulltime_away = COALESCE(EXCLUDED.fulltime_away, public.sports_fixtures.fulltime_away), "
                            "kickoff_at = EXCLUDED.kickoff_at, "
                            "venue_name = COALESCE(EXCLUDED.venue_name, public.sports_fixtures.venue_name), "
                            "referee = COALESCE(EXCLUDED.referee, public.sports_fixtures.referee), "
                            "events_json = CASE WHEN jsonb_array_length(EXCLUDED.events_json) > 0 THEN EXCLUDED.events_json ELSE public.sports_fixtures.events_json END, "
                            "statistics_json = CASE WHEN jsonb_array_length(EXCLUDED.statistics_json) > 0 THEN EXCLUDED.statistics_json ELSE public.sports_fixtures.statistics_json END, "
                            "lineups_json = CASE WHEN jsonb_array_length(EXCLUDED.lineups_json) > 0 THEN EXCLUDED.lineups_json ELSE public.sports_fixtures.lineups_json END, "
                            "synced_at = NOW(), updated_at = NOW()"
                        ),
                        {
                            "fid": int(fid),
                            "lid": int(lid) if lid is not None else None,
                            "lname": str(lg.get("name") or "Football"),
                            "lcountry": lg.get("country"),
                            "llogo": lg.get("logo"),
                            "season": int(lg["season"]) if lg.get("season") is not None else None,
                            "round": lg.get("round"),
                            "htid": int(home_obj["id"]) if home_obj.get("id") is not None else None,
                            "htname": str(home_obj.get("name") or "Home Team"),
                            "htlogo": home_obj.get("logo"),
                            "htwin": home_obj.get("winner"),
                            "atid": int(away_obj["id"]) if away_obj.get("id") is not None else None,
                            "atname": str(away_obj.get("name") or "Away Team"),
                            "atlogo": away_obj.get("logo"),
                            "atwin": away_obj.get("winner"),
                            "kickoff": kickoff_dt,
                            "tz": str(fx.get("timezone") or "UTC"),
                            "vid": int(venue_obj["id"]) if venue_obj.get("id") is not None else None,
                            "vname": venue_obj.get("name"),
                            "vcity": venue_obj.get("city"),
                            "ref": fx.get("referee"),
                            "sshort": status_short,
                            "slong": status_long,
                            "scat": status_cat,
                            "elapsed": int(elapsed) if elapsed is not None else None,
                            "extra": int(extra_min) if extra_min is not None else None,
                            "hgoals": int(gl["home"]) if gl.get("home") is not None else None,
                            "agoals": int(gl["away"]) if gl.get("away") is not None else None,
                            "ht_h": int(ht_obj["home"]) if ht_obj.get("home") is not None else None,
                            "ht_a": int(ht_obj["away"]) if ht_obj.get("away") is not None else None,
                            "ft_h": int(ft_obj["home"]) if ft_obj.get("home") is not None else None,
                            "ft_a": int(ft_obj["away"]) if ft_obj.get("away") is not None else None,
                            "et_h": int(et_obj["home"]) if et_obj.get("home") is not None else None,
                            "et_a": int(et_obj["away"]) if et_obj.get("away") is not None else None,
                            "pen_h": int(pen_obj["home"]) if pen_obj.get("home") is not None else None,
                            "pen_a": int(pen_obj["away"]) if pen_obj.get("away") is not None else None,
                            "ev_json": json.dumps(ev if isinstance(ev, list) else []),
                            "st_json": json.dumps(st if isinstance(st, list) else []),
                            "ln_json": json.dumps(ln if isinstance(ln, list) else []),
                            "feat": is_featured,
                            "ts": int(fx["timestamp"]) if fx.get("timestamp") is not None else None,
                        },
                    ),
                    timeout=3.5,
                )
            except Exception:
                await db.rollback()
        try:
            await asyncio.wait_for(db.commit(), timeout=2.5)
        except Exception:
            await db.rollback()

    async def _update_fixture_subresource(
        self,
        db: AsyncSession,
        fixture_id: int,
        endpoint: str,
        items: list[dict[str, Any]],
    ) -> None:
        col_map = {
            "fixtures/events": "events_json",
            "fixtures/statistics": "statistics_json",
            "fixtures/lineups": "lineups_json",
            "fixtures/players": "players_stats_json",
        }
        col = col_map.get(endpoint)
        if not col:
            return
        await db.execute(
            text(
                f"UPDATE public.sports_fixtures SET {col} = CAST(:pl AS JSONB), "
                f"synced_at = NOW(), updated_at = NOW() WHERE fixture_id = :fid"
            ),
            {"fid": fixture_id, "pl": json.dumps(items)},
        )
        await db.commit()

    async def _upsert_competitions(self, db: AsyncSession, items: list[dict[str, Any]]) -> None:
        for item in items[:250]:
            if not isinstance(item, dict):
                continue
            lg = item.get("league") or {}
            ct = item.get("country") or {}
            seasons = item.get("seasons") or []
            lid = lg.get("id")
            if not lid:
                continue
            current_yr = 2024
            coverage: dict[str, Any] = {}
            for s in seasons:
                if isinstance(s, dict) and s.get("current"):
                    current_yr = int(s.get("year") or 2024)
                    coverage = s.get("coverage") or {}
                    break
            elif_yr = seasons[-1].get("year") if seasons and isinstance(seasons[-1], dict) else 2024
            if not coverage and seasons and isinstance(seasons[-1], dict):
                current_yr = int(elif_yr or 2024)
                coverage = seasons[-1].get("coverage") or {}

            await db.execute(
                text(
                    "INSERT INTO public.sports_competitions "
                    "(league_id, name, type, country_name, country_code, country_flag, logo_url, "
                    "current_season, seasons_json, coverage_json, synced_at, updated_at) "
                    "VALUES (:lid, :name, :type, :cname, :ccode, :cflag, :logo, :season, "
                    "CAST(:sjson AS JSONB), CAST(:cjson AS JSONB), NOW(), NOW()) "
                    "ON CONFLICT (league_id) DO UPDATE SET "
                    "name = EXCLUDED.name, "
                    "type = EXCLUDED.type, "
                    "country_name = COALESCE(EXCLUDED.country_name, public.sports_competitions.country_name), "
                    "country_code = COALESCE(EXCLUDED.country_code, public.sports_competitions.country_code), "
                    "country_flag = COALESCE(EXCLUDED.country_flag, public.sports_competitions.country_flag), "
                    "logo_url = COALESCE(EXCLUDED.logo_url, public.sports_competitions.logo_url), "
                    "current_season = EXCLUDED.current_season, "
                    "seasons_json = EXCLUDED.seasons_json, "
                    "coverage_json = EXCLUDED.coverage_json, "
                    "synced_at = NOW(), updated_at = NOW()"
                ),
                {
                    "lid": int(lid),
                    "name": str(lg.get("name") or "League"),
                    "type": str(lg.get("type") or "League"),
                    "cname": ct.get("name"),
                    "ccode": ct.get("code"),
                    "cflag": ct.get("flag"),
                    "logo": lg.get("logo"),
                    "season": current_yr,
                    "sjson": json.dumps(seasons),
                    "cjson": json.dumps(coverage),
                },
            )
        await db.commit()

    async def _upsert_standings(
        self,
        db: AsyncSession,
        params: dict[str, Any],
        items: list[dict[str, Any]],
    ) -> None:
        for item in items:
            if not isinstance(item, dict):
                continue
            lg = item.get("league") or {}
            lid = lg.get("id") or params.get("league")
            season = lg.get("season") or params.get("season") or 2024
            if not lid:
                continue
            standings_groups = lg.get("standings") or []
            await db.execute(
                text(
                    "INSERT INTO public.sports_standings "
                    "(league_id, season, league_name, league_logo, country_name, standings_json, synced_at) "
                    "VALUES (:lid, :yr, :lname, :llogo, :cname, CAST(:st AS JSONB), NOW()) "
                    "ON CONFLICT (league_id, season) DO UPDATE SET "
                    "league_name = COALESCE(EXCLUDED.league_name, public.sports_standings.league_name), "
                    "league_logo = COALESCE(EXCLUDED.league_logo, public.sports_standings.league_logo), "
                    "country_name = COALESCE(EXCLUDED.country_name, public.sports_standings.country_name), "
                    "standings_json = EXCLUDED.standings_json, "
                    "synced_at = NOW()"
                ),
                {
                    "lid": int(lid),
                    "yr": int(season),
                    "lname": lg.get("name"),
                    "llogo": lg.get("logo"),
                    "cname": lg.get("country"),
                    "st": json.dumps(standings_groups),
                },
            )
        await db.commit()

    async def _upsert_teams(self, db: AsyncSession, items: list[dict[str, Any]]) -> None:
        for item in items[:200]:
            if not isinstance(item, dict):
                continue
            tm = item.get("team") or item
            vn = item.get("venue") or {}
            tid = tm.get("id")
            if not tid:
                continue
            await db.execute(
                text(
                    "INSERT INTO public.sports_teams "
                    "(team_id, name, code, country, founded, national, logo_url, venue_id, venue_name, venue_city, venue_capacity, synced_at) "
                    "VALUES (:tid, :name, :code, :country, :founded, :nat, :logo, :vid, :vname, :vcity, :vcap, NOW()) "
                    "ON CONFLICT (team_id) DO UPDATE SET "
                    "name = EXCLUDED.name, code = EXCLUDED.code, country = EXCLUDED.country, "
                    "logo_url = COALESCE(EXCLUDED.logo_url, public.sports_teams.logo_url), "
                    "venue_id = COALESCE(EXCLUDED.venue_id, public.sports_teams.venue_id), "
                    "venue_name = COALESCE(EXCLUDED.venue_name, public.sports_teams.venue_name), "
                    "venue_city = COALESCE(EXCLUDED.venue_city, public.sports_teams.venue_city), "
                    "venue_capacity = COALESCE(EXCLUDED.venue_capacity, public.sports_teams.venue_capacity), "
                    "synced_at = NOW()"
                ),
                {
                    "tid": int(tid),
                    "name": str(tm.get("name") or "Team"),
                    "code": tm.get("code"),
                    "country": tm.get("country"),
                    "founded": int(tm["founded"]) if tm.get("founded") is not None else None,
                    "nat": bool(tm.get("national", False)),
                    "logo": tm.get("logo"),
                    "vid": int(vn["id"]) if vn.get("id") is not None else None,
                    "vname": vn.get("name"),
                    "vcity": vn.get("city"),
                    "vcap": int(vn["capacity"]) if vn.get("capacity") is not None else None,
                },
            )
            if vn.get("id") and vn.get("name"):
                await self._upsert_venues(db, [vn])
        await db.commit()

    async def _upsert_venues(self, db: AsyncSession, items: list[dict[str, Any]]) -> None:
        for vn in items[:200]:
            if not isinstance(vn, dict):
                continue
            vid = vn.get("id")
            if not vid:
                continue
            await db.execute(
                text(
                    "INSERT INTO public.sports_venues "
                    "(venue_id, name, address, city, country, capacity, surface, image_url, synced_at) "
                    "VALUES (:vid, :name, :addr, :city, :country, :cap, :surf, :img, NOW()) "
                    "ON CONFLICT (venue_id) DO UPDATE SET "
                    "name = EXCLUDED.name, city = EXCLUDED.city, capacity = EXCLUDED.capacity, "
                    "image_url = COALESCE(EXCLUDED.image_url, public.sports_venues.image_url), "
                    "synced_at = NOW()"
                ),
                {
                    "vid": int(vid),
                    "name": str(vn.get("name") or "Stadium"),
                    "addr": vn.get("address"),
                    "city": vn.get("city"),
                    "country": vn.get("country"),
                    "cap": int(vn["capacity"]) if vn.get("capacity") is not None else None,
                    "surf": vn.get("surface"),
                    "img": vn.get("image"),
                },
            )
        await db.commit()

    # ── Domain Query & Formatting Helpers ─────────────────────────────────────

    async def get_broadcast_map(self, db: AsyncSession | None) -> dict[int, dict[str, Any]]:
        now_mono = time.monotonic()
        if self._cached_broadcast_map is not None and (now_mono - self._cached_broadcast_mono) < 20.0:
            return dict(self._cached_broadcast_map)
        if db is None:
            return dict(self._cached_broadcast_map or {})
        try:
            res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT b.id::text, b.fixture_id, b.live_stream_id, b.title, b.stream_url, "
                        "b.cloudflare_stream_id, b.highlight_url, b.access_tier, b.ppv_price, b.ppv_currency, "
                        "b.is_verified_playable, b.drm_protected, b.status "
                        "FROM public.sports_live_broadcasts b WHERE b.status IN ('live', 'scheduled')"
                    )
                ),
                timeout=12.0,
            )
            out: dict[int, dict[str, Any]] = {}
            for r in res.all():
                fid = int(r[1])
                stream_url = str(r[4] or "").strip()
                playable = bool(r[10]) and bool(stream_url)
                out[fid] = {
                    "broadcast_id": r[0],
                    "fixture_id": fid,
                    "live_stream_id": r[2],
                    "title": r[3],
                    "stream_url": stream_url if playable else None,
                    "cloudflare_stream_id": r[5],
                    "highlight_url": r[6],
                    "access_tier": r[7] or "free",
                    "ppv_price": float(r[8]) if r[8] is not None else None,
                    "ppv_currency": r[9] or "UGX",
                    "is_verified_playable": playable,
                    "drm_protected": bool(r[11]),
                    "status": r[12] or "live",
                }
            self._cached_broadcast_map = out
            self._cached_broadcast_mono = now_mono
            return dict(out)
        except Exception:
            await db.rollback()
            return dict(self._cached_broadcast_map or {})

    async def get_priority_map(self, db: AsyncSession | None) -> dict[int, dict[str, Any]]:
        now_mono = time.monotonic()
        if self._cached_priority_map is not None and (now_mono - self._cached_priority_mono) < 30.0:
            return dict(self._cached_priority_map)
        out: dict[int, dict[str, Any]] = {
            int(item["league_id"]): dict(item) for item in DEFAULT_PRIORITY_LEAGUES
        }
        if db is None:
            return out
        try:
            res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT league_id, name, priority, is_featured, sort_order, current_season "
                        "FROM public.sports_competitions"
                    )
                ),
                timeout=12.0,
            )
            for r in res.all():
                lid = int(r[0])
                out[lid] = {
                    "league_id": lid,
                    "name": r[1],
                    "priority": r[2] or "normal",
                    "is_featured": bool(r[3]),
                    "sort_order": int(r[4] or 100),
                    "current_season": int(r[5] or 2024),
                }
            self._cached_priority_map = out
            self._cached_priority_mono = now_mono
        except Exception:
            await db.rollback()
        return dict(out)

    async def get_real_viewer_metrics(self, db: AsyncSession | None, content_id: str | None = None) -> dict[str, Any]:
        """Compute genuine viewer analytics from playback_sessions and engagement_events."""
        now_mono = time.monotonic()
        if self._cached_viewer_metrics is not None and (now_mono - self._cached_viewer_mono) < 25.0:
            return dict(self._cached_viewer_metrics)
        metrics: dict[str, Any] = {
            "concurrent_viewers": 0,
            "unique_viewers_24h": 0,
            "peak_viewers_24h": 0,
            "watch_hours_24h": 0.0,
            "avg_duration_seconds": 0,
            "buffering_events_24h": 0,
            "playback_failures_24h": 0,
        }
        if db is None:
            return metrics
        try:
            combined_res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT "
                        "(SELECT COUNT(*) FROM public.playback_sessions WHERE is_active = TRUE AND last_heartbeat_at >= NOW() - INTERVAL '5 minutes'), "
                        "(SELECT COUNT(DISTINCT user_id) FROM public.playback_sessions WHERE started_at >= NOW() - INTERVAL '24 hours'), "
                        "(SELECT COALESCE(SUM(EXTRACT(EPOCH FROM (COALESCE(ended_at, last_heartbeat_at) - started_at))), 0) FROM public.playback_sessions WHERE started_at >= NOW() - INTERVAL '24 hours'), "
                        "(SELECT COALESCE(AVG(EXTRACT(EPOCH FROM (COALESCE(ended_at, last_heartbeat_at) - started_at))), 0) FROM public.playback_sessions WHERE started_at >= NOW() - INTERVAL '24 hours')"
                    )
                ),
                timeout=12.0,
            )
            cr = combined_res.first()
            if cr is not None:
                metrics["concurrent_viewers"] = int(cr[0] or 0)
                metrics["unique_viewers_24h"] = int(cr[1] or 0)
                total_sec = float(cr[2] or 0.0)
                metrics["watch_hours_24h"] = round(max(0.0, total_sec) / 3600.0, 2)
                metrics["avg_duration_seconds"] = max(0, int(float(cr[3] or 0)))
                metrics["peak_viewers_24h"] = max(metrics["concurrent_viewers"], metrics["unique_viewers_24h"])
            self._cached_viewer_metrics = metrics
            self._cached_viewer_mono = now_mono
        except Exception:
            await db.rollback()
        return metrics

    def format_fixture_card(
        self,
        raw_or_row: dict[str, Any],
        *,
        broadcast_map: dict[int, dict[str, Any]] | None = None,
        priority_map: dict[int, dict[str, Any]] | None = None,
        synced_at: str | None = None,
        is_stale: bool = False,
    ) -> dict[str, Any]:
        """Format either a raw API-Football item or a normalized DB row into the unified ViesMFlix fixture contract.
        Never attaches fake Mux streams to unlinked matches.
        """
        bmap = broadcast_map or {}
        pmap = priority_map or {}

        if "fixture" in raw_or_row and isinstance(raw_or_row.get("fixture"), dict):
            fx = raw_or_row.get("fixture") or {}
            lg = raw_or_row.get("league") or {}
            tm = raw_or_row.get("teams") or {}
            gl = raw_or_row.get("goals") or {}
            sc = raw_or_row.get("score") or {}
            st_info = fx.get("status") or {}
            vn_info = fx.get("venue") or {}
            home_obj = tm.get("home") or {}
            away_obj = tm.get("away") or {}

            fid = int(fx.get("id") or 0)
            lid = int(lg.get("id") or 0)
            status_short = str(st_info.get("short") or "NS")
            status_long = str(st_info.get("long") or "Not Started")
            status_cat = classify_fixture_status(status_short)
            elapsed = st_info.get("elapsed")
            extra_min = st_info.get("extra")
            home_goals = gl.get("home")
            away_goals = gl.get("away")
            kickoff_iso = str(fx.get("date") or datetime.now(timezone.utc).isoformat())
            venue_name = vn_info.get("name")
            venue_city = vn_info.get("city")
            referee = fx.get("referee")
            league_name = str(lg.get("name") or "Football")
            league_country = lg.get("country")
            league_logo = lg.get("logo")
            season = lg.get("season")
            round_str = lg.get("round")
            home_id = home_obj.get("id")
            home_name = str(home_obj.get("name") or "Home Team")
            home_logo = home_obj.get("logo")
            away_id = away_obj.get("id")
            away_name = str(away_obj.get("name") or "Away Team")
            away_logo = away_obj.get("logo")
            events_list = raw_or_row.get("events") if isinstance(raw_or_row.get("events"), list) else []
            ht_score = sc.get("halftime") or {}
        else:
            fid = int(raw_or_row.get("fixture_id") or raw_or_row.get("id") or 0)
            lid = int(raw_or_row.get("league_id") or 0)
            status_short = str(raw_or_row.get("status_short") or "NS")
            status_long = str(raw_or_row.get("status_long") or "Not Started")
            status_cat = str(raw_or_row.get("status_category") or classify_fixture_status(status_short))
            elapsed = raw_or_row.get("elapsed_minutes")
            extra_min = raw_or_row.get("extra_minutes")
            home_goals = raw_or_row.get("home_goals")
            away_goals = raw_or_row.get("away_goals")
            k_val = raw_or_row.get("kickoff_at") or raw_or_row.get("start_time")
            kickoff_iso = k_val.isoformat() if hasattr(k_val, "isoformat") else str(k_val or datetime.now(timezone.utc).isoformat())
            venue_name = raw_or_row.get("venue_name") or raw_or_row.get("venue")
            venue_city = raw_or_row.get("venue_city")
            referee = raw_or_row.get("referee")
            league_name = str(raw_or_row.get("league_name") or "Football")
            league_country = raw_or_row.get("league_country")
            league_logo = raw_or_row.get("league_logo")
            season = raw_or_row.get("season")
            round_str = raw_or_row.get("round")
            home_id = raw_or_row.get("home_team_id")
            home_name = str(raw_or_row.get("home_team_name") or raw_or_row.get("home_team") or "Home Team")
            home_logo = raw_or_row.get("home_team_logo")
            away_id = raw_or_row.get("away_team_id")
            away_name = str(raw_or_row.get("away_team_name") or raw_or_row.get("away_team") or "Away Team")
            away_logo = raw_or_row.get("away_team_logo")
            events_list = raw_or_row.get("events_json") if isinstance(raw_or_row.get("events_json"), list) else []
            ht_score = {
                "home": raw_or_row.get("halftime_home"),
                "away": raw_or_row.get("halftime_away"),
            }
            if raw_or_row.get("synced_at") and not synced_at:
                s_val = raw_or_row["synced_at"]
                synced_at = s_val.isoformat() if hasattr(s_val, "isoformat") else str(s_val)

        if elapsed is not None:
            clock_str = f"{elapsed}+{extra_min}'" if extra_min else f"{elapsed}'"
        else:
            clock_str = status_short if status_cat in {"live", "finished"} else None

        broadcast = bmap.get(fid)
        has_authorized_stream = bool(broadcast and broadcast.get("is_verified_playable") and broadcast.get("stream_url"))
        stream_url = broadcast.get("stream_url") if has_authorized_stream and broadcast else None
        access_tier = broadcast.get("access_tier", "free") if broadcast else None
        broadcast_action = "watch_live" if has_authorized_stream else "follow_live_scores"
        broadcast_label = (
            "Watch Live"
            if has_authorized_stream and access_tier == "free"
            else (
                f"Watch Live ({str(access_tier).upper()})"
                if has_authorized_stream
                else "Follow Live Scores"
            )
        )

        p_info = pmap.get(lid, {})
        priority = str(p_info.get("priority") or "normal")
        sort_order = int(p_info.get("sort_order") or 100)
        is_featured = bool(p_info.get("is_featured") or lid in {39, 2, 140, 585, 6, 12})

        streaming_options: list[dict[str, Any]] = []
        if has_authorized_stream and broadcast:
            streaming_options.append({
                "id": f"vmf_broadcast_{fid}",
                "provider": {
                    "id": "viesmfix",
                    "name": "ViesMFlix Live Broadcast",
                    "type": "subscription" if access_tier != "free" else "free",
                },
                "requires_subscription": access_tier not in {"free", None},
                "access_tier": access_tier,
                "ppv_price": broadcast.get("ppv_price"),
                "ppv_currency": broadcast.get("ppv_currency", "UGX"),
                "stream_url": stream_url,
                "type": "live",
            })

        h_goals_int = int(home_goals) if home_goals is not None else 0
        a_goals_int = int(away_goals) if away_goals is not None else 0

        goal_events = [
            {
                "minute": (e.get("time") or {}).get("elapsed"),
                "extra": (e.get("time") or {}).get("extra"),
                "team_id": (e.get("team") or {}).get("id"),
                "team_name": (e.get("team") or {}).get("name"),
                "player_name": (e.get("player") or {}).get("name"),
                "assist_name": (e.get("assist") or {}).get("name"),
                "type": e.get("type"),
                "detail": e.get("detail"),
            }
            for e in events_list
            if isinstance(e, dict) and str(e.get("type") or "").lower() == "goal"
        ]

        return {
            "id": str(fid),
            "fixture_id": fid,
            "home_team": home_name,
            "away_team": away_name,
            "home_team_id": home_id,
            "away_team_id": away_id,
            "home_team_logo": home_logo,
            "away_team_logo": away_logo,
            "homeTeam": {
                "id": str(home_id or ""),
                "name": home_name,
                "logo": home_logo,
            },
            "awayTeam": {
                "id": str(away_id or ""),
                "name": away_name,
                "logo": away_logo,
            },
            "league": {
                "id": str(lid),
                "league_id": lid,
                "name": league_name,
                "logo": league_logo,
                "country": league_country,
                "season": season,
                "round": round_str,
                "priority": priority,
                "sort_order": sort_order,
                "sport_type": "football",
            },
            "start_time": kickoff_iso,
            "startTime": kickoff_iso,
            "kickoff_at": kickoff_iso,
            "status": status_cat,
            "status_short": status_short,
            "status_long": status_long,
            "elapsed": elapsed,
            "extra_minutes": extra_min,
            "clock": clock_str,
            "score": {
                "home": h_goals_int if status_cat in {"live", "finished"} else home_goals,
                "away": a_goals_int if status_cat in {"live", "finished"} else away_goals,
                "home_score": h_goals_int,
                "away_score": a_goals_int,
                "halftime": ht_score,
                "period": status_short,
                "time": clock_str,
            },
            "goal_events": goal_events,
            "venue": venue_name,
            "venue_city": venue_city,
            "referee": referee,
            "sport_type": "football",
            "sportType": "football",
            "is_featured": is_featured,
            "priority": priority,
            "priority_weight": PRIORITY_WEIGHTS.get(priority, 3),
            "sort_order": sort_order,
            "has_authorized_stream": has_authorized_stream,
            "broadcast_action": broadcast_action,
            "broadcast_label": broadcast_label,
            "broadcast": broadcast,
            "streamUrl": stream_url,
            "stream_url": stream_url,
            "streaming_options": streaming_options,
            "freshness": {
                "synced_at": synced_at or datetime.now(timezone.utc).isoformat(),
                "is_stale": is_stale,
                "quota_mode": self.quota_mode,
            },
        }

    async def get_cached_fixtures_from_db(
        self,
        db: AsyncSession | None,
        *,
        status_category: str | None = None,
        target_date: str | None = None,
        league_id: int | None = None,
        team_id: int | None = None,
        search_query: str | None = None,
        limit: int = 100,
    ) -> list[dict[str, Any]]:
        if db is None:
            return []
        try:
            clauses: list[str] = ["fixture_id NOT IN (900101, 9999001)"]
            params: dict[str, Any] = {"lim": max(1, min(limit, 250))}
            if status_category:
                clauses.append("status_category = :scat")
                params["scat"] = status_category
            if target_date:
                clauses.append("(kickoff_at AT TIME ZONE 'UTC')::date = CAST(:tdate AS DATE)")
                params["tdate"] = target_date
            if league_id is not None:
                clauses.append("league_id = :lid")
                params["lid"] = league_id
            if team_id is not None:
                clauses.append("(home_team_id = :tid OR away_team_id = :tid)")
                params["tid"] = team_id
            if search_query:
                clauses.append(
                    "(LOWER(home_team_name) LIKE :q OR LOWER(away_team_name) LIKE :q OR LOWER(league_name) LIKE :q)"
                )
                params["q"] = f"%{search_query.lower().strip()}%"

            where_sql = " AND ".join(clauses)
            res = await asyncio.wait_for(
                db.execute(
                    text(
                        "SELECT fixture_id, league_id, league_name, league_country, league_logo, season, round, "
                        "home_team_id, home_team_name, home_team_logo, away_team_id, away_team_name, away_team_logo, "
                        "kickoff_at, venue_name, venue_city, referee, status_short, status_long, status_category, "
                        "elapsed_minutes, extra_minutes, home_goals, away_goals, halftime_home, halftime_away, "
                        "events_json, is_featured, synced_at "
                        f"FROM public.sports_fixtures WHERE {where_sql} "
                        "ORDER BY CASE WHEN status_category = 'live' THEN 0 WHEN is_featured THEN 1 ELSE 2 END, "
                        "kickoff_at ASC LIMIT :lim"
                    ),
                    params,
                ),
                timeout=12.0,
            )
            rows = res.mappings().all()
            bmap = await self.get_broadcast_map(db)
            pmap = await self.get_priority_map(db)
            cards_by_id: dict[int, dict[str, Any]] = {}
            for r in rows:
                c = self.format_fixture_card(dict(r), broadcast_map=bmap, priority_map=pmap)
                cards_by_id[int(c.get("fixture_id") or 0)] = c
            for mfid, mraw in self._memory_fixtures.items():
                if mfid not in cards_by_id:
                    mc = self.format_fixture_card(mraw, broadcast_map=bmap, priority_map=pmap)
                    if status_category and mc.get("status") != status_category:
                        continue
                    if league_id is not None and int((mc.get("league") or {}).get("league_id") or 0) != league_id:
                        continue
                    if team_id is not None and team_id not in {mc.get("home_team_id"), mc.get("away_team_id")}:
                        continue
                    if search_query:
                        q_low = search_query.lower().strip()
                        if (
                            q_low not in str(mc.get("home_team") or "").lower()
                            and q_low not in str(mc.get("away_team") or "").lower()
                            and q_low not in str((mc.get("league") or {}).get("name") or "").lower()
                        ):
                            continue
                    cards_by_id[mfid] = mc
            return list(cards_by_id.values())[:limit]
        except Exception:
            await db.rollback()
            bmap = await self.get_broadcast_map(db)
            pmap = await self.get_priority_map(db)
            fallback_cards: list[dict[str, Any]] = []
            for mraw in self._memory_fixtures.values():
                mc = self.format_fixture_card(mraw, broadcast_map=bmap, priority_map=pmap)
                if status_category and mc.get("status") != status_category:
                    continue
                if search_query:
                    q_low = search_query.lower().strip()
                    if (
                        q_low not in str(mc.get("home_team") or "").lower()
                        and q_low not in str(mc.get("away_team") or "").lower()
                        and q_low not in str((mc.get("league") or {}).get("name") or "").lower()
                    ):
                        continue
                fallback_cards.append(mc)
            return fallback_cards[:limit]

    def get_quota_summary(self) -> dict[str, Any]:
        self._check_day_rollover()
        consumed = self.effective_consumed
        rem = self.remaining_requests
        pct = round((consumed / max(1, self._daily_limit)) * 100.0, 1)
        next_reset = datetime.combine(
            self._current_utc_date + timedelta(days=1),
            datetime.min.time(),
            tzinfo=timezone.utc,
        ).isoformat()
        return {
            "provider": "api_football",
            "api_host": self._get_api_host(),
            "api_key_configured": bool(self._get_api_key()),
            "subscription": self._subscription_meta,
            "sync_enabled": self._sync_enabled,
            "daily_limit": self._daily_limit,
            "requests_consumed": consumed,
            "remaining_requests": rem,
            "reserved_admin_quota": self._reserved_admin_quota,
            "usage_percentage": pct,
            "quota_mode": self.quota_mode,
            "rate_limit_per_minute": self._rate_limit_per_minute,
            "rate_limit_remaining_minute": self._rate_limit_remaining_minute,
            "failed_requests": self._failed_requests,
            "cached_hits": self._cached_hits,
            "coalesced_hits": self._coalesced_hits,
            "requests_by_endpoint": self._by_endpoint,
            "requests_by_source": self._by_source,
            "last_request_at": self._last_request_at,
            "last_sync_at": self._last_sync_at,
            "next_sync_at": self._next_sync_at,
            "last_latency_ms": self._last_latency_ms,
            "quota_reset_at": next_reset,
            "live_poll_interval_seconds": self._live_poll_interval_seconds,
            "idle_poll_interval_seconds": self._idle_poll_interval_seconds,
            "low_quota_threshold": self._low_quota_threshold,
            "critical_quota_threshold": self._critical_quota_threshold,
            "cache_ttls": self._cache_ttls,
            "feature_flags": self._feature_flags,
            "unsupported_signatures_count": len(self._unsupported_signatures),
            "unsupported_reasons": self._unsupported_reasons,
        }


api_football_service = APIFootballService.get_instance()
