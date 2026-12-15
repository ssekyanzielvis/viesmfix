from fastapi import FastAPI, Request
from fastapi import status as http_status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import JSONResponse
from fastapi.exceptions import HTTPException, RequestValidationError
from fastapi.openapi.utils import get_openapi
import time
import logging
import os
from fastapi.staticfiles import StaticFiles

from dotenv import load_dotenv
import os
load_dotenv(os.path.join(os.path.dirname(__file__), "../.env"))

from app.core.config import settings
from app.routes.v1 import catalog, streaming, admin, ai, engagement, notifications, live, monetization, downloads, ws, health, observability, categories, support, news, sports, user_profile, multimedia
from app.core.logging import setup_logging

logger = logging.getLogger("uvicorn.error")
# Initialize structured logging
setup_logging()

# ─── App Initialization ───────────────────────────────────────────────────────
app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    description=(
        "Enterprise-grade streaming & media ecosystem API. "
        "Provides VOD catalog, live programming, adaptive HLS/DASH streaming, "
        "CMS administration, AI integrations, subscriptions, and real-time WebSockets."
    ),
    docs_url="/docs",
    redoc_url="/redoc",
    openapi_url="/openapi.json"
)

# ─── Compression & CORS Middleware ────────────────────────────────────────────
app.add_middleware(GZipMiddleware, minimum_size=1024)
app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:3000",   # React CMS dev
        "http://localhost:5173",   # Vite CMS dev
        "http://localhost:8000",   # FastAPI self
        "https://viesmfix.com",    # Production domain
    ],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ─── Request Timing Middleware ────────────────────────────────────────────────
@app.middleware("http")
async def add_process_time_header(request: Request, call_next):
    start_time = time.perf_counter()
    response = await call_next(request)
    process_time = (time.perf_counter() - start_time) * 1000
    response.headers["X-Process-Time-Ms"] = f"{process_time:.2f}"
    return response

# ─── HTTPException Handler (must be declared BEFORE the generic Exception handler) ───
# FIX 1: Separate HTTPException handler so 4xx/5xx API errors keep their correct
#         HTTP status codes instead of being swallowed by the generic 500 handler.
@app.exception_handler(HTTPException)
async def http_exception_handler_override(request: Request, exc: HTTPException):
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "error": exc.detail,
            "path": str(request.url)
        }
    )

# ─── Validation Error Handler ─────────────────────────────────────────────────
@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    return JSONResponse(
        status_code=http_status.HTTP_422_UNPROCESSABLE_ENTITY,
        content={
            "error": "Request validation failed",
            "detail": exc.errors(),
            "path": str(request.url)
        }
    )

# ─── Global Exception Handler ─────────────────────────────────────────────────
# FIX 2: Only catches unexpected exceptions (HTTPException is handled above).
#         Detail is logged server-side but NOT exposed to the client in full,
#         preventing internal stack info leaks.
@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    logger.error(f"Unhandled exception on {request.url}: {exc}", exc_info=True)
    return JSONResponse(
        status_code=http_status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "error": "Internal Server Error",
            "message": "An unexpected error occurred. Please try again later.",
            "path": str(request.url)
        }
    )

# ─── API v1 Routers ───────────────────────────────────────────────────────────
API_PREFIX = settings.API_V1_STR

app.include_router(catalog.router,      prefix=f"{API_PREFIX}/catalog",      tags=["Catalog"])
app.include_router(streaming.router,    prefix=f"{API_PREFIX}/streaming",    tags=["Streaming"])
app.include_router(live.router,         prefix=f"{API_PREFIX}/live",         tags=["Live Programming"])
app.include_router(monetization.router, prefix=f"{API_PREFIX}/monetization", tags=["Monetization"])
app.include_router(monetization.router, prefix=f"{API_PREFIX}/subscriptions", tags=["Subscriptions & Billing"])
app.include_router(monetization.router, prefix=f"{API_PREFIX}/payments", tags=["Payments & Webhooks"])
app.include_router(monetization.router, prefix=f"{API_PREFIX}/billing", tags=["Billing & Invoices"])
app.include_router(monetization.router, prefix=f"{API_PREFIX}/entitlements", tags=["Entitlements & Devices"])
app.include_router(engagement.router,   prefix=f"{API_PREFIX}/engagement",   tags=["Engagement & WebSockets"])
app.include_router(ai.router,           prefix=f"{API_PREFIX}/ai",           tags=["AI Services"])
app.include_router(admin.router, prefix="/api/v1/admin", tags=["Admin CMS"])
from app.routes.v1 import admin_analytics, admin_subscriptions, engagement_events, series_admin, series_public, discovery, gamification, recommendations, community
app.include_router(community.router, prefix="/api/v1/community", tags=["Entertainment Community & Moderation"])
app.include_router(recommendations.router, prefix="/api/v1/recommendations", tags=["Intelligent Recommendation Engine"])
app.include_router(admin_subscriptions.router, prefix="/api/v1/admin/subscriptions", tags=["Admin Subscriptions & Revenue"])
app.include_router(admin_subscriptions.router, prefix="/api/v1/admin/monetization", tags=["Admin Subscriptions & Revenue"])
app.include_router(engagement_events.router, prefix="/api/v1/engagement", tags=["Engagement Events"])
app.include_router(admin_analytics.router, prefix="/api/v1/admin", tags=["Admin Analytics"])
app.include_router(series_admin.router, prefix="/api/v1/admin/series", tags=["Admin Series & Bulk Upload"])
app.include_router(series_public.router, prefix="/api/v1/series", tags=["Series & Episodes"])
app.include_router(discovery.router, prefix="/api/v1/discovery", tags=["Unified Discovery & Availability"])
app.include_router(gamification.router, prefix="/api/v1/gamification", tags=["Gamification & Quizzes"])
app.include_router(ws.router, prefix="/api/v1/ws", tags=["WebSockets"])
app.include_router(notifications.router, prefix=f"{settings.API_V1_STR}/notifications", tags=["notifications"])
app.include_router(live.router, prefix=f"{settings.API_V1_STR}/live", tags=["live"])
app.include_router(downloads.router, prefix="/api/v1/downloads", tags=["Downloads"])
app.include_router(observability.router, prefix="/api/v1/observability", tags=["System Observability"])
app.include_router(categories.router, prefix="/api/v1/categories", tags=["Categories"])
app.include_router(support.router, prefix="/api/v1/support", tags=["Support & Feedback"])
app.include_router(news.router, prefix="/api/v1", tags=["News"])
app.include_router(sports.router, prefix="/api/v1", tags=["Sports"])
app.include_router(user_profile.router, prefix="/api/v1/user", tags=["User Profile & Telemetry"])
app.include_router(multimedia.router, prefix="/api/v1/multimedia", tags=["Unified Multimedia Platform"])
# ─── Static Mounts for HLS Video & Uploaded Avatars ──────────────────────────
# Mount from catalog_store.DATA_DIR/STREAMS_DIR so uploads & streams match regardless of cwd
from app.services.catalog_store import DATA_DIR, STREAMS_DIR

os.makedirs(STREAMS_DIR, exist_ok=True)
app.mount("/streams", StaticFiles(directory=STREAMS_DIR), name="streams")

avatars_dir = os.path.join(DATA_DIR, "avatars")
os.makedirs(avatars_dir, exist_ok=True)
app.mount("/avatars", StaticFiles(directory=avatars_dir), name="avatars")

# ─── Health & Root Endpoints ──────────────────────────────────────────────────
@app.get("/", tags=["System"])
async def root():
    return {
        "platform": settings.PROJECT_NAME,
        "version": "1.0.0",
        "status": "operational",
        "docs": "/docs",
        "openapi": "/openapi.json"
    }

@app.get("/health", tags=["System"])
async def health_check():
    return {
        "status": "healthy",
        "subscriptions_enabled": settings.ENABLE_SUBSCRIPTIONS_DEFAULT,
        "global_bypass": settings.GLOBAL_SUBSCRIPTION_KILL_SWITCH_DEFAULT
    }

# ─── Custom OpenAPI Schema ────────────────────────────────────────────────────
# FIX 3 & 4: Use explicit `is not None` guard (truthy check is fragile when schema
#             is an empty dict). Also aliased `status` import to `http_status`
#             throughout to avoid any shadowing of the name in route handlers.
def custom_openapi():
    if app.openapi_schema is not None:
        return app.openapi_schema
    schema = get_openapi(
        title=settings.PROJECT_NAME,
        version="1.0.0",
        description="Netflix-class enterprise streaming platform REST + WebSocket API",
        routes=app.routes,
    )
    schema["info"]["x-logo"] = {"url": "https://viesmfix.com/logo.png"}
    app.openapi_schema = schema
    return schema

app.openapi = custom_openapi
