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
    CLOUDFLARE_STREAM_TOKEN: str = os.getenv(
        "CLOUDFLARE_STREAM_TOKEN",
        os.getenv("CLOUDFLARE_API_TOKEN", "mock"),
    )
    CLOUDFLARE_STREAM_WEBHOOK_SECRET: str = os.getenv("CLOUDFLARE_STREAM_WEBHOOK_SECRET", "mock")
    CLOUDFLARE_IMAGES_TOKEN: str = os.getenv("CLOUDFLARE_IMAGES_TOKEN", "mock")
    CLOUDFLARE_TURNSTILE_SECRET: str = os.getenv("CLOUDFLARE_TURNSTILE_SECRET", "mock")

    # TMDB — admin import tool only, NOT used by the app at runtime
    TMDB_API_KEY: str = os.getenv("TMDB_API_KEY", "")
    
    # AI Credentials (Google Gemini Free Tier by default)
    AI_API_KEY: str = os.getenv("AI_API_KEY", os.getenv("GEMINI_API_KEY", "mock"))
    AI_MODEL_NAME: str = os.getenv("AI_MODEL_NAME", "gemini-3.1-flash-lite")

    # Sports Data API (Live scores, fixtures, standings)
    # Get from: https://www.api-football.com or https://dashboard.api-football.com
    SPORTS_API_PROVIDER: str = os.getenv("SPORTS_API_PROVIDER", "api_football")
    SPORTS_API_KEY: str = os.getenv("SPORTS_API_KEY", "")
    SPORTS_API_HOST: str = os.getenv("SPORTS_API_HOST", "https://v3.football.api-sports.io")

    # News API
    NEWS_API_KEY: str = os.getenv("NEWS_API_KEY", "")
    NEWS_API_HOST: str = os.getenv("NEWS_API_HOST", "")

    # Global feature defaults (mocked database fallback override)
    ENABLE_SUBSCRIPTIONS_DEFAULT: bool = True
    GLOBAL_SUBSCRIPTION_KILL_SWITCH_DEFAULT: bool = False
    
    # Payments (Flutterwave v3)
    FLW_PUBLIC_KEY: str = os.getenv("FLW_PUBLIC_KEY", "mock")
    FLW_SECRET_KEY: str = os.getenv("FLW_SECRET_KEY", "mock")
    FLW_SECRET_HASH: str = os.getenv("FLW_SECRET_HASH", "mock")
    FLW_ENCRYPTION_KEY: str = os.getenv("FLW_ENCRYPTION_KEY", "mock")

    # Payments (Pesapal API 3.0)
    PESAPAL_CONSUMER_KEY: str = os.getenv("PESAPAL_CONSUMER_KEY", "mock")
    PESAPAL_CONSUMER_SECRET: str = os.getenv("PESAPAL_CONSUMER_SECRET", "mock")
    PESAPAL_IPN_ID: str = os.getenv("PESAPAL_IPN_ID", "")
    PESAPAL_BASE_URL: str = os.getenv("PESAPAL_BASE_URL", "https://cybqa.pesapal.com/pesapalv3")

    # Payment Redirect & Webhook Callback Base URLs
    PAYMENT_REDIRECT_URL: str = os.getenv("PAYMENT_REDIRECT_URL", "https://viesmfix.com/payment/callback")
    PAYMENT_WEBHOOK_BASE_URL: str = os.getenv("PAYMENT_WEBHOOK_BASE_URL", "http://localhost:8000/api/v1")
    
    class Config:
        env_file = ".env"
        case_sensitive = True
        extra = "ignore"

settings = Settings()
