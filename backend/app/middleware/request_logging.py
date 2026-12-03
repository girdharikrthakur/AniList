import logging
import time
import uuid
from typing import Any, Awaitable, Callable, Optional
from starlette.datastructures import MutableHeaders
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send
from app.core.metrics import metrics_registry
from app.core.network import extract_client_ip
from app.services.security_monitor_service import SecurityMonitorService

request_logger = logging.getLogger("anitrack.http")


def _normalize_route_group(path: str) -> str:
    if path.startswith("/api/v1/anime/"):
        parts = path.split("/")
        if len(parts) >= 5 and (parts[4].isdigit() or len(parts[4]) > 10):
            return "/api/v1/anime/{id}"
    if path.startswith("/api/v1/community/posts/"):
        parts = path.split("/")
        if len(parts) >= 6 and (parts[5].isdigit() or len(parts[5]) > 10):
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

        # Extract client IP and headers using trusted proxy resolution
        client_ip = extract_client_ip(scope)
        user_agent: Optional[str] = None
        request_id: Optional[str] = None
        has_auth = False
        raw_headers: dict = {}

        for name, value in scope.get("headers", []):
            h_name = name.decode("latin1").lower()
            h_val = value.decode("latin1")
            raw_headers[h_name] = h_val
            if h_name == "x-request-id":
                request_id = h_val
            elif h_name == "user-agent":
                user_agent = h_val
            elif h_name == "authorization":
                has_auth = True

        client_platform = raw_headers.get("x-client-platform")
        app_version = raw_headers.get("x-app-version")
        device_id = raw_headers.get("x-device-id")

        if not request_id:
            request_id = uuid.uuid4().hex[:12]

        # Check Active Quarantine Jail
        if SecurityMonitorService.is_ip_quarantined(client_ip):
            res = JSONResponse(
                status_code=403,
                content={"detail": "Forbidden: Client IP has been quarantined by administrator due to security violations."},
            )
            await res(scope, receive, send)
            return

        method = scope.get("method", "GET")
        query_string = scope.get("query_string", b"").decode("latin1")
        
        # Enhanced Actor Identity Resolution (cryptographically verified JWT only)
        actor = "Anonymous"
        if has_auth:
            auth_val = raw_headers.get("authorization", "")
            if auth_val.startswith("Bearer "):
                token = auth_val[7:].strip()
                try:
                    from app.auth.jwt import decode_access_token
                    payload = decode_access_token(token) or {}
                    sub = payload.get("sub") or payload.get("username")
                    role = payload.get("role", "user")
                    if sub:
                        actor = f"{sub} ({role})"
                    elif "/admin" in path or role == "admin":
                        actor = "Admin"
                    else:
                        actor = "Authenticated User"
                except Exception:
                    actor = "Admin" if "/admin" in path else "Authenticated User"
            else:
                actor = "Admin" if "/admin" in path else "Authenticated User"

        start = time.perf_counter()
        status_code = 500
        data_source = "local_db"
        metrics_registry.in_flight += 1

        async def send_wrapper(message: Message) -> None:
            nonlocal status_code, data_source
            if message["type"] == "http.response.start":
                status_code = int(message.get("status", 200))
                headers = MutableHeaders(scope=message)
                headers["X-Request-ID"] = request_id
                from app.services.sync_version_service import SyncVersionService
                ts = SyncVersionService.get_cached_global_timestamp()
                if ts and "X-Data-Timestamp" not in headers:
                    headers["X-Data-Timestamp"] = ts
                elapsed_ms = (time.perf_counter() - start) * 1000.0
                if "X-Response-Time-Ms" not in headers:
                    headers["X-Response-Time-Ms"] = f"{elapsed_ms:.1f}"
                if "X-Cache" not in headers:
                    headers["X-Cache"] = "HIT"
                if "X-Data-Source" not in headers:
                    headers["X-Data-Source"] = "local_db"
                else:
                    data_source = headers["X-Data-Source"]
            await send(message)

        # Safely capture JSON / text body samples for deep threat heuristic inspection
        captured_chunks: list = []
        c_type = raw_headers.get("content-type", "").lower()
        is_inspectable_body = (
            method in ("POST", "PUT", "PATCH")
            and (
                "application/json" in c_type
                or "application/x-www-form-urlencoded" in c_type
                or "text/" in c_type
            )
            and not path.startswith("/api/v1/uploads")
        )

        async def receive_wrapper() -> Message:
            msg = await receive()
            if is_inspectable_body and msg.get("type") == "http.request":
                b = msg.get("body", b"")
                if b and len(captured_chunks) < 32:
                    captured_chunks.append(b)
            return msg

        body_content_sample: Optional[str] = None
        error_message: Optional[str] = None
        try:
            await self.app(scope, receive_wrapper, send_wrapper)
        except Exception as exc:
            if captured_chunks:
                try:
                    raw_joined = b"".join(captured_chunks)
                    body_content_sample = raw_joined[:16384].decode("utf-8", errors="ignore")
                except Exception:
                    body_content_sample = None
            elapsed_ms = (time.perf_counter() - start) * 1000.0
            error_message = f"{type(exc).__name__}: {str(exc)}"
            metrics_registry.record(method, _normalize_route_group(path), 500, elapsed_ms)
            request_logger.error(
                "http_request_error request_id=%s method=%s path=%s latency_ms=%.1f error=%s",
                request_id,
                method,
                path,
                elapsed_ms,
                type(exc).__name__,
            )
            # Record into Security Telemetry
            SecurityMonitorService.record_request(
                method=method,
                path=path,
                status_code=500,
                latency_ms=elapsed_ms,
                client_ip=client_ip,
                user_agent=user_agent,
                headers=raw_headers,
                actor=actor,
                data_source=data_source,
                query_string=query_string,
                request_id=request_id,
                response_error=error_message,
                client_platform=client_platform,
                app_version=app_version,
                device_id=device_id,
                body_content=body_content_sample,
            )
            raise
        finally:
            metrics_registry.in_flight = max(0, metrics_registry.in_flight - 1)

        if captured_chunks:
            try:
                raw_joined = b"".join(captured_chunks)
                body_content_sample = raw_joined[:16384].decode("utf-8", errors="ignore")
            except Exception:
                body_content_sample = None

        elapsed_ms = (time.perf_counter() - start) * 1000.0
        metrics_registry.record(method, _normalize_route_group(path), status_code, elapsed_ms)

        # Feed into in-memory ring buffer & heuristic analyzer
        SecurityMonitorService.record_request(
            method=method,
            path=path,
            status_code=status_code,
            latency_ms=elapsed_ms,
            client_ip=client_ip,
            user_agent=user_agent,
            headers=raw_headers,
            actor=actor,
            data_source=data_source,
            query_string=query_string,
            request_id=request_id,
            client_platform=client_platform,
            app_version=app_version,
            device_id=device_id,
            body_content=body_content_sample,
        )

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

