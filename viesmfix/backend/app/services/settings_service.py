import time
from typing import Dict, Any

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
        "maintenance_mode": False
    }
    _last_fetched: float = 0
    _ttl_seconds: int = 60

    @classmethod
    async def get_all_settings(cls) -> Dict[str, Any]:
        """Fetches all system settings. Uses in-memory cache to prevent DB overload."""
        current_time = time.time()
        
        # If cache is expired, we would query the database here.
        # e.g., result = await db.execute(text("SELECT setting_key, setting_value FROM system_settings"))
        # cls._cache = {row.setting_key: row.setting_value for row in result}
        
        if current_time - cls._last_fetched > cls._ttl_seconds:
            # Mock DB fetch
            cls._last_fetched = current_time
            
        return cls._cache

    @classmethod
    async def get_setting(cls, key: str, default: Any = False) -> Any:
        """Helper to quickly check a specific feature flag."""
        settings = await cls.get_all_settings()
        return settings.get(key, default)

    @classmethod
    async def update_setting(cls, key: str, value: Any) -> Dict[str, Any]:
        """Updates a setting in the database and invalidates the cache."""
        # Here we would update the database:
        # await db.execute(text("INSERT INTO system_settings (setting_key, setting_value) VALUES (:k, :v) ON CONFLICT (setting_key) DO UPDATE SET setting_value = :v"), {"k": key, "v": value})
        
        # Update the local cache immediately
        cls._cache[key] = value
        cls._last_fetched = time.time()
        
        return cls._cache
