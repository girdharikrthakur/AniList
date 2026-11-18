import logging
from contextlib import asynccontextmanager
from pathlib import Path
from fastapi import FastAPI, HTTPException, Request, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from app.api.auth import router as auth_router
from app.api.anime import router as anime_router
from app.api.search import router as search_router
from app.api.watchlist import router as watchlist_router
from app.api.admin import router as admin_router
from app.api.analytics import flush_analytics_buffer, router as analytics_router
from app.api.community import router as community_router
from app.api.reports import router as reports_router
from app.api.sync import router as sync_router
from app.api.system import router as system_router
from app.api.uploads import MEDIA_ROOT, router as uploads_router
from app.api.voice_actor import router as voice_actor_router
from app.config import settings
from app.core.cache import cache_service
from app.core.logging_config import setup_logging
from app.core.metrics import metrics_router
from app.db.database import ensure_schema_columns
from app.middleware.request_logging import RequestLoggingMiddleware
from app.middleware.security_headers import SecurityHeadersMiddleware
from app.services.sync.http_pool import http_pool
from app.services.sync.scheduler import start_scheduler, stop_scheduler
from app.services.sync_version_service import register_sqlalchemy_listeners

setup_logging()
register_sqlalchemy_listeners()

logger = logging.getLogger("anitrack.backend")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan context manager for startup and shutdown events."""
    if settings.RUN_SCHEMA_CHECK_ON_STARTUP:
        await ensure_schema_columns()
    if settings.APP_ENV != "test" and settings.ENABLE_IN_PROCESS_SCHEDULER:
        try:
            start_scheduler()
            logger.info("Background synchronization scheduler started successfully.")
        except Exception as e:
            logger.error(f"Failed to start background scheduler: {e}", exc_info=True)
    yield
    await flush_analytics_buffer()
    await http_pool.close_all()
    await cache_service.close()
    if settings.APP_ENV != "test" and settings.ENABLE_IN_PROCESS_SCHEDULER:
        try:
            stop_scheduler()
            logger.info("Background synchronization scheduler stopped successfully.")
        except Exception as e:
            logger.error(f"Failed to stop background scheduler: {e}", exc_info=True)


app = FastAPI(
    title=settings.APP_NAME,
    version="0.1.0",
    description="Backend API for AniTrack - Modern Anime Watchlist Application",
    docs_url="/docs",
    redoc_url="/redoc",
    openapi_url=f"{settings.API_V1_PREFIX}/openapi.json",
    lifespan=lifespan,
)

# Global Exception Handlers
@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    """Normalize Pydantic request validation errors into a single, clean message."""
    messages = []
    for error in exc.errors():
        loc = " -> ".join([str(x) for x in error.get("loc", []) if x != "body"])
        msg = error.get("msg", "Invalid value")
        messages.append(f"{loc}: {msg}" if loc else msg)
    combined_detail = "; ".join(messages)
    logger.warning(f"Validation error on {request.method} {request.url.path}: {combined_detail}")
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        content={"detail": combined_detail, "errors": jsonable_encoder(exc.errors())},
    )


@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    """Standardize HTTP exception responses."""
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": exc.detail, "status_code": exc.status_code},
        headers=exc.headers,
    )


@app.exception_handler(Exception)
async def unhandled_exception_handler(request: Request, exc: Exception):
    """Capture and log unexpected server errors safely."""
    logger.error(f"Unhandled exception on {request.method} {request.url.path}: {exc}", exc_info=True)
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "detail": "An internal server error occurred. Please try again later.",
            "status_code": status.HTTP_500_INTERNAL_SERVER_ERROR,
        },
    )

# CORS setup
_allow_wildcard_cors = "*" in settings.CORS_ORIGINS
app.add_middleware(GZipMiddleware, minimum_size=512)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$" if not _allow_wildcard_cors else None,
    allow_credentials=not _allow_wildcard_cors,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(RequestLoggingMiddleware)
app.add_middleware(SecurityHeadersMiddleware)


# Mount API Routers
app.include_router(metrics_router)
app.include_router(auth_router, prefix=settings.API_V1_PREFIX)
app.include_router(anime_router, prefix=settings.API_V1_PREFIX)
app.include_router(search_router, prefix=settings.API_V1_PREFIX)
app.include_router(watchlist_router, prefix=settings.API_V1_PREFIX)
app.include_router(admin_router, prefix=settings.API_V1_PREFIX)
app.include_router(analytics_router, prefix=settings.API_V1_PREFIX)
app.include_router(community_router, prefix=settings.API_V1_PREFIX)
app.include_router(uploads_router, prefix=settings.API_V1_PREFIX)
app.include_router(reports_router, prefix=settings.API_V1_PREFIX)
app.include_router(sync_router, prefix=settings.API_V1_PREFIX)
app.include_router(system_router, prefix=settings.API_V1_PREFIX)
app.include_router(voice_actor_router, prefix=settings.API_V1_PREFIX)

MEDIA_ROOT.mkdir(parents=True, exist_ok=True)
app.mount("/media", StaticFiles(directory=str(MEDIA_ROOT)), name="media")


@app.get("/health", tags=["Health"])
async def health_check():
    """Liveness probe verifying server process health and database reachability."""
    db_ok = True
    try:
        from app.db.database import async_session_factory
        from sqlalchemy import text
        async with async_session_factory() as session:
            await session.execute(text("SELECT 1"))
    except Exception as e:
        logger.error(f"Health probe database check failed: {e}")
        db_ok = False

    status_code = status.HTTP_200_OK if db_ok else status.HTTP_503_SERVICE_UNAVAILABLE
    return JSONResponse(
        status_code=status_code,
        content={
            "status": "healthy" if db_ok else "unhealthy",
            "app": settings.APP_NAME,
            "environment": settings.APP_ENV,
            "version": "0.1.0",
            "components": {
                "database": "reachable" if db_ok else "unreachable",
                "cache": "operational",
            },
        },
    )


@app.get("/ready", tags=["Health"])
async def readiness_check():
    """Readiness probe for container orchestrators (Docker, Kubernetes, Railway)."""
    return JSONResponse(
        status_code=status.HTTP_200_OK,
        content={"status": "ready", "traffic_enabled": True},
    )


@app.get(f"{settings.API_V1_PREFIX}/ping", tags=["System"])
async def ping():
    """API v1 ping test."""
    return {"message": "pong", "api_version": "v1"}


# Serve built Enterprise Admin WebUI (admin-web/dist) at /admin if present
_ADMIN_WEB_DIST = Path(__file__).resolve().parent.parent.parent / "admin-web" / "dist"
if _ADMIN_WEB_DIST.exists() and (_ADMIN_WEB_DIST / "index.html").exists():
    _ADMIN_WEB_DIST_RESOLVED = _ADMIN_WEB_DIST.resolve()
    _assets_dir = _ADMIN_WEB_DIST / "assets"
    if _assets_dir.exists():
        app.mount("/admin/assets", StaticFiles(directory=str(_assets_dir)), name="admin-assets")

    @app.get("/admin", include_in_schema=False)
    @app.get("/admin/{full_path:path}", include_in_schema=False)
    async def serve_admin_webui(full_path: str = ""):
        if full_path:
            candidate = (_ADMIN_WEB_DIST / full_path).resolve()
            if candidate.is_relative_to(_ADMIN_WEB_DIST_RESOLVED) and candidate.is_file():
                return FileResponse(str(candidate))
        return FileResponse(str(_ADMIN_WEB_DIST / "index.html"))
