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
from starlette.exceptions import HTTPException as StarletteHTTPException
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
from app.api.content_studio import router as content_studio_router
from app.api.notifications import router as notifications_router
from app.api.scrobble import router as scrobble_router
from app.api.goblin import admin_router as goblin_admin_router, router as goblin_router
from app.config import settings
from app.core.cache import cache_service
from app.core.network import DEV_LAN_ORIGIN_REGEX
from app.core.logging_config import setup_logging
from app.core.metrics import metrics_router
from app.core.observability import (
    capture_exception_safe,
    init_opentelemetry,
    init_sentry,
    request_id_ctx,
)
from app.db.database import ensure_sqlite_fts5
from app.middleware.csrf import CSRFProtectionMiddleware
from app.middleware.request_logging import RequestLoggingMiddleware
from app.middleware.security_headers import SecurityHeadersMiddleware
from app.services.security_monitor_service import SecurityMonitorService
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import upstream_request_manager
from app.services.sync.scheduler import start_scheduler, stop_scheduler
from app.services.sync_version_service import register_sqlalchemy_listeners
from app.services.watch_party_ws_manager import watch_party_ws_manager

setup_logging()
init_sentry()
register_sqlalchemy_listeners()

logger = logging.getLogger("anitrack.backend")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan context manager for startup and shutdown events."""
    if settings.RUN_SCHEMA_CHECK_ON_STARTUP:
        await ensure_sqlite_fts5()
    await SecurityMonitorService.warm_distributed_state()
    await watch_party_ws_manager.start_pubsub()
    upstream_request_manager.start_workers()
    if settings.APP_ENV != "test" and settings.ENABLE_IN_PROCESS_SCHEDULER:
        try:
            start_scheduler()
            logger.info("Background synchronization scheduler started successfully.")
        except Exception as e:
            logger.error(f"Failed to start background scheduler: {e}", exc_info=True)
    yield
    await watch_party_ws_manager.stop_pubsub()
    await flush_analytics_buffer()
    await upstream_request_manager.shutdown()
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
init_opentelemetry(app)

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
    capture_exception_safe(exc, request_id=request_id_ctx.get())
    logger.error(
        "Unhandled exception on %s %s: %s",
        request.method,
        request.url.path,
        type(exc).__name__,
        exc_info=True,
    )
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "detail": "An internal server error occurred. Please try again later.",
            "status_code": status.HTTP_500_INTERNAL_SERVER_ERROR,
        },
    )

@app.middleware("http")
async def enforce_maintenance_mode(request: Request, call_next):
    """Block public mutating requests when maintenance_mode is enabled while allowing auth/admin/health."""
    if request.method in ("POST", "PUT", "PATCH", "DELETE"):
        path = request.url.path
        prefix = settings.API_V1_PREFIX.rstrip("/")
        exempt_prefixes = (
            "/health",
            "/ready",
            "/metrics",
            f"{prefix}/health",
            f"{prefix}/ping",
            f"{prefix}/system",
            f"{prefix}/admin",
            f"{prefix}/auth/login",
            f"{prefix}/auth/refresh",
            f"{prefix}/auth/logout",
            f"{prefix}/auth/2fa",
            f"{prefix}/auth/oauth",
        )
        if not any(path == p or path.startswith(p + "/") for p in exempt_prefixes):
            maint_raw = await cache_service.get_raw("sys:maintenance_mode")
            is_maint = maint_raw == "1"
            if maint_raw is None:
                is_maint = False
                try:
                    import json as _json
                    from sqlalchemy import select as _select
                    from app.db import database as _db_mod
                    from app.models.admin import SystemSetting as _SystemSetting

                    async with _db_mod.async_session_factory() as _db:
                        val_json = (
                            await _db.execute(
                                _select(_SystemSetting.value_json).where(
                                    _SystemSetting.key == "maintenance_mode"
                                )
                            )
                        ).scalar_one_or_none()
                        if val_json is not None:
                            is_maint = bool(_json.loads(val_json))
                except Exception:
                    is_maint = False
                await cache_service.set_raw(
                    "sys:maintenance_mode",
                    "1" if is_maint else "0",
                    ttl_seconds=10,
                )

            if is_maint:
                allow_staff = False
                auth_hdr = request.headers.get("authorization", "")
                if auth_hdr.lower().startswith("bearer "):
                    from app.auth.jwt import decode_access_token as _decode_jwt

                    payload = _decode_jwt(auth_hdr[7:].strip())
                    if payload and payload.get("role") in {
                        "super_admin",
                        "admin",
                        "moderator",
                        "catalog_editor",
                        "analyst",
                    }:
                        allow_staff = True
                if not allow_staff:
                    return JSONResponse(
                        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                        content={
                            "detail": "Service is currently in maintenance mode. Please try again later.",
                            "status_code": status.HTTP_503_SERVICE_UNAVAILABLE,
                        },
                    )
    return await call_next(request)


# CORS setup
_allow_wildcard_cors = "*" in settings.CORS_ORIGINS
app.add_middleware(GZipMiddleware, minimum_size=512)
app.add_middleware(CSRFProtectionMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_origin_regex=(
        DEV_LAN_ORIGIN_REGEX
        if (not _allow_wildcard_cors and settings.DEBUG and settings.APP_ENV != "production")
        else None
    ),
    allow_credentials=not _allow_wildcard_cors,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=[
        "X-Auth-Scope",
        "X-Request-ID",
        "X-Bg-Sync",
        "ETag",
        "Retry-After",
        "X-CSRF-Token",
    ],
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
app.include_router(content_studio_router, prefix=settings.API_V1_PREFIX)
app.include_router(notifications_router, prefix=settings.API_V1_PREFIX)
app.include_router(scrobble_router, prefix=settings.API_V1_PREFIX)
app.include_router(goblin_router, prefix=settings.API_V1_PREFIX)
app.include_router(goblin_admin_router, prefix=settings.API_V1_PREFIX)


MEDIA_ROOT.mkdir(parents=True, exist_ok=True)


@app.get("/media/reports/{filename}", include_in_schema=False)
async def serve_protected_report_screenshot(
    filename: str,
    request: Request,
    exp: int | None = None,
    sig: str | None = None,
):
    """Serve report screenshots only with valid HMAC signature or authenticated staff bearer token."""
    from app.auth.crypto import verify_media_signature
    from app.auth.jwt import decode_access_token
    from app.db.database import async_session_factory
    from app.dependencies import ADMIN_ROLES, _validate_token_session
    from app.models.user import User

    rel_path = f"/media/reports/{filename}"
    authorized = verify_media_signature(rel_path, exp, sig)
    if not authorized:
        auth_hdr = request.headers.get("Authorization", "")
        if auth_hdr.lower().startswith("bearer "):
            payload = decode_access_token(auth_hdr[7:].strip())
            if payload and payload.get("role") in ADMIN_ROLES and payload.get("sub"):
                try:
                    uid = int(payload["sub"])
                    async with async_session_factory() as db:
                        user = await db.get(User, uid)
                        if user and user.is_active and user.role in ADMIN_ROLES:
                            validated = await _validate_token_session(db, user, payload, strict=False)
                            if validated is not None:
                                authorized = True
                except (TypeError, ValueError):
                    authorized = False
    if not authorized:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Signed URL or admin credentials required.")

    from app.services.report_service import REPORTS_DIR as PRIVATE_REPORTS_DIR

    candidate_dirs = (
        PRIVATE_REPORTS_DIR.resolve(),
        (MEDIA_ROOT / "reports").resolve(),
    )
    target = None
    for base_dir in candidate_dirs:
        candidate = (base_dir / filename).resolve()
        if (candidate == base_dir or candidate.is_relative_to(base_dir)) and candidate.is_file():
            target = candidate
            break
    if target is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Not found")
    return FileResponse(str(target))


class ProtectedMediaStaticFiles(StaticFiles):
    """StaticFiles mount that refuses path-normalization or case tricks targeting private reports."""

    async def get_response(self, path: str, scope):
        normalized_parts = [seg.lower() for seg in Path(path.replace("\\", "/")).parts if seg not in ("", ".", "/")]
        if "reports" in normalized_parts:
            raise StarletteHTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access denied")
        return await super().get_response(path, scope)


app.mount("/media", ProtectedMediaStaticFiles(directory=str(MEDIA_ROOT)), name="media")


def _get_alembic_expected_heads() -> set[str]:
    """Resolve Alembic migration head revisions without relying on current working directory."""
    try:
        from alembic.config import Config as AlembicConfig
        from alembic.script import ScriptDirectory
        from app.config import BACKEND_DIR

        cfg = AlembicConfig(str(BACKEND_DIR / "alembic.ini"))
        cfg.set_main_option("script_location", str(BACKEND_DIR / "alembic"))
        return set(ScriptDirectory.from_config(cfg).get_heads())
    except Exception:
        return set()


@app.get("/health", tags=["Health"])
@app.get(f"{settings.API_V1_PREFIX}/health", tags=["Health"])
async def health_check():
    """Lightweight process liveness probe with truthful cache component reporting."""
    import asyncio

    if not cache_service.is_enabled:
        cache_state = "disabled"
    elif cache_service.effective_redis_url:
        try:
            connected = await asyncio.wait_for(cache_service.is_connected(), timeout=0.5)
            cache_state = "redis" if connected else "degraded"
        except Exception:
            cache_state = "degraded"
    else:
        cache_state = "in_memory_fallback"

    return JSONResponse(
        status_code=status.HTTP_200_OK,
        content={
            "status": "healthy",
            "app": settings.APP_NAME,
            "environment": settings.APP_ENV,
            "version": "0.1.0",
            "components": {
                "process": "alive",
                "cache": cache_state,
            },
        },
    )


@app.get("/ready", tags=["Health"])
async def readiness_check():
    """Strict readiness probe verifying database, read replica, Redis, and Alembic head."""
    import asyncio
    from sqlalchemy import inspect as sa_inspect, text
    from app.db import database as db_mod

    checks: dict[str, str] = {}
    all_ready = True

    # 1. Primary DB check
    try:
        async with db_mod.async_session_factory() as session:
            await asyncio.wait_for(session.execute(text("SELECT 1")), timeout=2.0)
        checks["database"] = "ok"
    except Exception as exc:
        logger.error("Readiness primary DB check failed: %s", type(exc).__name__)
        checks["database"] = "unreachable"
        all_ready = False

    # 2. Read Replica check (if configured distinctly)
    if settings.DATABASE_READ_URL:
        try:
            async with db_mod.read_session_factory() as r_session:
                await asyncio.wait_for(r_session.execute(text("SELECT 1")), timeout=2.0)
            checks["read_replica"] = "ok"
        except Exception:
            checks["read_replica"] = "unreachable"
            all_ready = False

    # 3. Alembic migration head verification
    if checks.get("database") == "ok":
        try:
            def _inspect_alembic(sync_conn):
                inspector = sa_inspect(sync_conn)
                if not inspector.has_table("alembic_version"):
                    return None
                rows = sync_conn.execute(text("SELECT version_num FROM alembic_version")).fetchall()
                return {str(r[0]) for r in rows if r and r[0]}

            async with db_mod.async_engine.connect() as conn:
                current_revs = await asyncio.wait_for(conn.run_sync(_inspect_alembic), timeout=2.0)

            expected_heads = _get_alembic_expected_heads()
            if current_revs is None:
                if settings.APP_ENV.lower() not in {"test"} and settings.REQUIRE_ALEMBIC_READY:
                    checks["migrations"] = "missing_alembic_version"
                    all_ready = False
                else:
                    checks["migrations"] = "schema_bootstrap"
            elif expected_heads and not expected_heads.issubset(current_revs):
                checks["migrations"] = "behind_head"
                all_ready = False
            else:
                checks["migrations"] = "ok"
        except Exception:
            checks["migrations"] = "error"
            all_ready = False

    # 4. Redis check when REDIS_URL is configured
    if cache_service.effective_redis_url and settings.REQUIRE_REDIS_FOR_READY:
        try:
            redis_ok = await asyncio.wait_for(cache_service.is_connected(), timeout=1.0)
            if redis_ok:
                checks["redis"] = "ok"
            else:
                checks["redis"] = "unreachable"
                all_ready = False
        except Exception:
            checks["redis"] = "unreachable"
            all_ready = False
    else:
        checks["redis"] = "local_fallback"

    code = status.HTTP_200_OK if all_ready else status.HTTP_503_SERVICE_UNAVAILABLE
    return JSONResponse(
        status_code=code,
        content={
            "status": "ready" if all_ready else "not_ready",
            "traffic_enabled": all_ready,
            "checks": checks,
        },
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
