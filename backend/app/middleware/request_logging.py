import logging
import time
import uuid
from typing import Any, Awaitable, Callable
from starlette.datastructures import MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send
from app.core.metrics import metrics_registry

request_logger = logging.getLogger("anitrack.http")


def _normalize_route_group(path: str) -> str:
    if path.startswith("/api/v1/anime/"):
        parts = path.split("/")
        if len(parts) >= 5 and parts[4].isdigit():
            return "/api/v1/anime/{id}"
    if path.startswith("/api/v1/community/posts/"):
        parts = path.split("/")
        if len(parts) >= 6 and parts[5].isdigit():
            return "/api/v1/community/posts/{id}"
    return path


class RequestLoggingMiddleware:
    """Pure ASGI observability middleware (zero body-buffering overhead)."""

    SLOW_THRESHOLD_MS = 500.0
    SKIP_PATHS = {"/health", "/api/v1/ping", "/favicon.ico", "/metrics"}

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        path = scope.get("path", "")
        if path in self.SKIP_PATHS or path.startswith("/admin/assets"):
            await self.app(scope, receive, send)
            return

        method = scope.get("method", "GET")
        request_id = None
        for name, value in scope.get("headers", []):
            if name == b"x-request-id":
                request_id = value.decode("latin1")
                break
        if not request_id:
            request_id = uuid.uuid4().hex[:12]

        start = time.perf_counter()
        status_code = 500
        metrics_registry.in_flight += 1

        async def send_wrapper(message: Message) -> None:
            nonlocal status_code
            if message["type"] == "http.response.start":
                status_code = int(message.get("status", 200))
                headers = MutableHeaders(scope=message)
                headers["X-Request-ID"] = request_id
                from app.services.sync_version_service import SyncVersionService
                ts = SyncVersionService.get_cached_global_timestamp()
                if ts and "X-Data-Timestamp" not in headers:
                    headers["X-Data-Timestamp"] = ts
            await send(message)

        try:
            await self.app(scope, receive, send_wrapper)
        except Exception as exc:
            elapsed_ms = (time.perf_counter() - start) * 1000.0
            metrics_registry.record(method, _normalize_route_group(path), 500, elapsed_ms)
            request_logger.error(
                "http_request_error request_id=%s method=%s path=%s latency_ms=%.1f error=%s",
                request_id,
                method,
                path,
                elapsed_ms,
                type(exc).__name__,
            )
            raise
        finally:
            metrics_registry.in_flight = max(0, metrics_registry.in_flight - 1)

        elapsed_ms = (time.perf_counter() - start) * 1000.0
        metrics_registry.record(method, _normalize_route_group(path), status_code, elapsed_ms)

        if status_code >= 500:
            request_logger.error(
                "http_request request_id=%s method=%s path=%s status=%s latency_ms=%.1f",
                request_id,
                method,
                path,
                status_code,
                elapsed_ms,
            )
        elif elapsed_ms >= self.SLOW_THRESHOLD_MS:
            request_logger.warning(
                "http_request request_id=%s method=%s path=%s status=%s latency_ms=%.1f slow=true",
                request_id,
                method,
                path,
                status_code,
                elapsed_ms,
            )
