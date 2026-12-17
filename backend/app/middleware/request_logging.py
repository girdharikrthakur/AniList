import logging
import time
from typing import Any, Dict, Optional
from urllib.parse import parse_qsl
from starlette.datastructures import MutableHeaders
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send
from app.core.metrics import metrics_registry, resolve_route_template
from app.core.network import extract_client_ip
from app.core.observability import (
    request_id_ctx,
    sanitize_request_id,
    scrub_body_sample,
    scrub_headers,
    scrub_query_params,
)
from app.services.security_monitor_service import SecurityMonitorService

request_logger = logging.getLogger("anitrack.http")


def _normalize_route_group(path: str) -> str:
    """Fallback route normalizer for compatibility when Starlette route template is absent."""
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
    """Pure ASGI observability middleware with sanitized request tracing and secret scrubbing."""

    SLOW_THRESHOLD_MS = 500.0
    SKIP_PATHS = {"/health", "/ready", "/api/v1/ping", "/favicon.ico", "/metrics"}
    MAX_INSPECT_BODY_BYTES = 4096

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

        client_ip = extract_client_ip(scope)
        user_agent: Optional[str] = None
        raw_request_id: Optional[str] = None
        has_auth = False
        raw_headers: dict[str, str] = {}

        for name, value in scope.get("headers", []):
            h_name = name.decode("latin1").lower()
            h_val = value.decode("latin1")
            raw_headers[h_name] = h_val
            if h_name == "x-request-id":
                raw_request_id = h_val
            elif h_name == "user-agent":
                user_agent = h_val
            elif h_name == "authorization":
                has_auth = True

        request_id = sanitize_request_id(raw_request_id)
        ctx_token = request_id_ctx.set(request_id)

        client_platform = raw_headers.get("x-client-platform")
        app_version = raw_headers.get("x-app-version")
        device_id = raw_headers.get("x-device-id")

        if SecurityMonitorService.is_ip_quarantined(client_ip):
            try:
                res = JSONResponse(
                    status_code=403,
                    headers={"X-Request-ID": request_id},
                    content={
                        "detail": "Forbidden: Client IP has been quarantined by administrator due to security violations."
                    },
                )
                await res(scope, receive, send)
            finally:
                request_id_ctx.reset(ctx_token)
            return

        method = scope.get("method", "GET")
        query_string = scope.get("query_string", b"").decode("latin1")
        parsed_qparams: Optional[Dict[str, Any]] = None
        if query_string:
            parsed_qparams = scrub_query_params(
                {k: v for k, v in parse_qsl(query_string, keep_blank_values=True)}
            )

        actor = "Anonymous"
        if has_auth:
            auth_val = raw_headers.get("authorization", "")
            if auth_val.lower().startswith("bearer "):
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

        safe_headers = scrub_headers(raw_headers)
        start = time.perf_counter()
        status_code = 500
        data_source = "local_db"
        metrics_registry.inc_in_flight()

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
                if "X-Data-Source" not in headers:
                    headers["X-Data-Source"] = "local_db"
                else:
                    data_source = headers["X-Data-Source"]
            await send(message)

        captured_chunks: list[bytes] = []
        captured_bytes = 0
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
            nonlocal captured_bytes
            msg = await receive()
            if is_inspectable_body and msg.get("type") == "http.request":
                b = msg.get("body", b"")
                if b and captured_bytes < self.MAX_INSPECT_BODY_BYTES:
                    remaining = self.MAX_INSPECT_BODY_BYTES - captured_bytes
                    chunk = b[:remaining]
                    captured_chunks.append(chunk)
                    captured_bytes += len(chunk)
            return msg

        def _extract_scrubbed_body() -> Optional[str]:
            if not captured_chunks:
                return None
            try:
                raw_text = b"".join(captured_chunks)[: self.MAX_INSPECT_BODY_BYTES].decode(
                    "utf-8", errors="ignore"
                )
                return scrub_body_sample(raw_text, max_chars=self.MAX_INSPECT_BODY_BYTES)
            except Exception:
                return None

        try:
            await self.app(scope, receive_wrapper, send_wrapper)
        except Exception as exc:
            elapsed_ms = (time.perf_counter() - start) * 1000.0
            route_label = resolve_route_template(scope, path, 500)
            metrics_registry.record(method, route_label, 500, elapsed_ms)
            request_logger.error(
                "http_request_error method=%s route=%s latency_ms=%.1f error=%s",
                method,
                route_label,
                elapsed_ms,
                type(exc).__name__,
            )
            SecurityMonitorService.record_request(
                method=method,
                path=path,
                status_code=500,
                latency_ms=elapsed_ms,
                client_ip=client_ip,
                user_agent=user_agent,
                headers=safe_headers,
                actor=actor,
                data_source=data_source,
                query_params=parsed_qparams,
                query_string=query_string,
                request_id=request_id,
                response_error=type(exc).__name__,
                client_platform=client_platform,
                app_version=app_version,
                device_id=device_id,
                body_content=_extract_scrubbed_body(),
            )
            raise
        finally:
            metrics_registry.dec_in_flight()
            request_id_ctx.reset(ctx_token)

        elapsed_ms = (time.perf_counter() - start) * 1000.0
        route_label = resolve_route_template(scope, path, status_code)
        metrics_registry.record(method, route_label, status_code, elapsed_ms)

        SecurityMonitorService.record_request(
            method=method,
            path=path,
            status_code=status_code,
            latency_ms=elapsed_ms,
            client_ip=client_ip,
            user_agent=user_agent,
            headers=safe_headers,
            actor=actor,
            data_source=data_source,
            query_params=parsed_qparams,
            query_string=query_string,
            request_id=request_id,
            client_platform=client_platform,
            app_version=app_version,
            device_id=device_id,
            body_content=_extract_scrubbed_body(),
        )

        if status_code >= 500:
            request_logger.error(
                "http_request method=%s route=%s status=%s latency_ms=%.1f",
                method,
                route_label,
                status_code,
                elapsed_ms,
            )
        elif elapsed_ms >= self.SLOW_THRESHOLD_MS:
            request_logger.warning(
                "http_request method=%s route=%s status=%s latency_ms=%.1f slow=true",
                method,
                route_label,
                status_code,
                elapsed_ms,
            )
