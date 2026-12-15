import asyncio
import json
import os
import time
from typing import Dict, Any
from sqlalchemy import text
from app.services.catalog_store import DATA_DIR

_FLAGS_PATH = os.path.join(DATA_DIR, "feature_flags.json")

class SettingsService:
    _cache: Dict[str, Any] = {
        "subscriptions_enabled": True,
        "comments_enabled": True,
        "ratings_enabled": True,
        "downloads_enabled": True,
        "live_sports_enabled": True,
        "live_news_enabled": True,
        "ai_recommendations_enabled": True,
        "watch_parties_enabled": False,
        "maintenance_mode": False,
        "kill_sports_streams": False,
        "disable_ai_generation": False,
        "disable_chat": False,
        "enforce_strict_auth": True,
        "block_all_vpn": False,
    }
    _last_fetched: float = 0
    _ttl_seconds: int = 60

    @classmethod
    async def get_all_settings(cls, db=None) -> Dict[str, Any]:
        """Fetch settings from the database, with a short-lived local cache."""
        current_time = time.time()
        
        # If cache is expired, we would query the database here.
        # e.g., result = await db.execute(text("SELECT setting_key, setting_value FROM system_settings"))
        # cls._cache = {row.setting_key: row.setting_value for row in result}
        
        if os.path.exists(_FLAGS_PATH):
            try:
                with open(_FLAGS_PATH, "r", encoding="utf-8") as fh:
                    saved = json.load(fh)
                if isinstance(saved, dict):
                    cls._cache.update(saved)
            except Exception:
                pass

        if db is not None and current_time - cls._last_fetched > cls._ttl_seconds:
            try:
                result = await asyncio.wait_for(
                    db.execute(text("SELECT key, value FROM feature_flags")),
                    timeout=2.5,
                )
                for key, value in result.all():
                    cls._cache[key] = str(value).lower() == "true" if str(value).lower() in {"true", "false"} else value
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass
            cls._last_fetched = current_time
            
        return cls._cache

    @classmethod
    async def get_setting(cls, key: str, default: Any = False, db=None) -> Any:
        """Helper to quickly check a specific feature flag."""
        settings = await cls.get_all_settings(db)
        return settings.get(key, default)

    @classmethod
    async def update_setting(cls, key: str, value: Any, db=None) -> Dict[str, Any]:
        """Persist a setting and update the local cache immediately."""
        if db is not None:
            try:
                await asyncio.wait_for(
                    db.execute(
                        text(
                            "INSERT INTO feature_flags (key, value, updated_at) VALUES (:key, :value, NOW()) "
                            "ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = NOW()"
                        ),
                        {"key": key, "value": str(value).lower() if isinstance(value, bool) else str(value)},
                    ),
                    timeout=2.5,
                )
                await asyncio.wait_for(db.commit(), timeout=2.5)
            except Exception:
                try:
                    await asyncio.wait_for(db.rollback(), timeout=1.0)
                except Exception:
                    pass
        cls._cache[key] = value
        cls._last_fetched = time.time()
        try:
            os.makedirs(DATA_DIR, exist_ok=True)
            with open(_FLAGS_PATH, "w", encoding="utf-8") as fh:
                json.dump(cls._cache, fh, indent=2)
        except Exception:
            pass
        
        return cls._cache
