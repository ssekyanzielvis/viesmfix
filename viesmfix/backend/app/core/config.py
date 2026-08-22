import os
from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    PROJECT_NAME: str = "Enterprise Streaming Platform API"
    API_V1_STR: str = "/api/v1"
    
    # Database and Cache
    DATABASE_URL: str = os.getenv("DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5432/postgres")
    REDIS_URL: str = os.getenv("REDIS_URL", "redis://localhost:6379/0")
    
    # Supabase (Auth only)
    SUPABASE_URL: str = os.getenv("SUPABASE_URL", "https://your-supabase-project.supabase.co")
    SUPABASE_ANON_KEY: str = os.getenv("SUPABASE_ANON_KEY", "your-supabase-anon-key-here")
    # For JWT verification of Supabase auth tokens
    SUPABASE_JWT_SECRET: str = os.getenv("SUPABASE_JWT_SECRET", "your-supabase-jwt-secret-key-here")
    
    # Cloudflare Credentials
    CLOUDFLARE_ACCOUNT_ID: str = os.getenv("CLOUDFLARE_ACCOUNT_ID", "mock")
    CLOUDFLARE_R2_ACCESS_KEY: str = os.getenv("CLOUDFLARE_R2_ACCESS_KEY", "mock")
    CLOUDFLARE_R2_SECRET_KEY: str = os.getenv("CLOUDFLARE_R2_SECRET_KEY", "mock")
    CLOUDFLARE_R2_BUCKET: str = os.getenv("CLOUDFLARE_R2_BUCKET", "mock")
    CLOUDFLARE_STREAM_TOKEN: str = os.getenv("CLOUDFLARE_STREAM_TOKEN", "mock")
    CLOUDFLARE_IMAGES_TOKEN: str = os.getenv("CLOUDFLARE_IMAGES_TOKEN", "mock")
    CLOUDFLARE_TURNSTILE_SECRET: str = os.getenv("CLOUDFLARE_TURNSTILE_SECRET", "mock")

    # TMDB — admin import tool only, NOT used by the app at runtime
    TMDB_API_KEY: str = os.getenv("TMDB_API_KEY", "")
    
    # AI Credentials
    AI_API_KEY: str = os.getenv("AI_API_KEY", "mock")
    AI_MODEL_NAME: str = os.getenv("AI_MODEL_NAME", "gemini-1.5-flash")

    # Sports Data API (Live scores, fixtures, standings)
    # Get from: https://www.api-football.com or https://rapidapi.com/api-sports
    SPORTS_API_KEY: str = os.getenv("SPORTS_API_KEY", "")
    SPORTS_API_HOST: str = os.getenv("SPORTS_API_HOST", "v3.football.api-sports.io")

    # News API
    NEWS_API_KEY: str = os.getenv("NEWS_API_KEY", "")
    NEWS_API_HOST: str = os.getenv("NEWS_API_HOST", "")

    # Global feature defaults (mocked database fallback override)
    ENABLE_SUBSCRIPTIONS_DEFAULT: bool = True
    GLOBAL_SUBSCRIPTION_KILL_SWITCH_DEFAULT: bool = False
    
    # Payments (Flutterwave)
    FLW_PUBLIC_KEY: str = os.getenv("FLW_PUBLIC_KEY", "mock")
    FLW_SECRET_KEY: str = os.getenv("FLW_SECRET_KEY", "mock")
    FLW_SECRET_HASH: str = os.getenv("FLW_SECRET_HASH", "mock")
    
    class Config:
        env_file = ".env"
        case_sensitive = True
        extra = "ignore"

settings = Settings()
