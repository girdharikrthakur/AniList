"""Unified observability helpers: Request ID context, PII scrubbing, Sentry, and OpenTelemetry."""
from __future__ import annotations

from contextvars import ContextVar
import json
import logging
import re
from typing import Any, Dict, Optional
import uuid

from app.config import settings

logger = logging.getLogger("anitrack.observability")

request_id_ctx: ContextVar[str] = ContextVar("request_id", default="-")

_VALID_REQUEST_ID_RE = re.compile(r"^[A-Za-z0-9_.\-]{4,64}$")
_INLINE_SECRET_RE = re.compile(
    r"(?:authorization\s*[:=]\s*)?bearer\s+[^\s,;\"']+|"
    r"(?:password|token|secret|api_key|otp|authorization)\s*[:=]\s*[^\s,;\"']+",
    re.IGNORECASE,
)

SENSITIVE_HEADER_KEYS = frozenset(
    {
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "x-metrics-token",
        "x-api-key",
        "x-auth-token",
        "x-scrobble-token",
    }
)

SENSITIVE_BODY_KEYS = frozenset(
    {
        "password",
        "current_password",
        "new_password",
        "confirm_password",
        "access_token",
        "refresh_token",
        "id_token",
        "token",
        "secret",
        "secret_access_key",
        "client_secret",
        "smtp_password",
        "otp",
        "code",
        "recovery_code",
        "totp_secret",
        "api_key",
    }
)

_sentry_initialized = False
_otel_initialized = False


def sanitize_request_id(raw_value: Optional[str]) -> str:
    """Validate inbound X-Request-ID against strict safe alphabet; generate fresh ID otherwise."""
    if raw_value:
        candidate = raw_value.strip()
        if _VALID_REQUEST_ID_RE.fullmatch(candidate):
            return candidate
    return uuid.uuid4().hex[:16]


def redact_inline_secrets(text: str) -> str:
    """Mask inline Bearer tokens and key=secret fragments in unstructured strings."""
    if not text:
        return text
    cleaned = text.replace("\r", " ").replace("\n", " ")
    return _INLINE_SECRET_RE.sub("[REDACTED]", cleaned)


def scrub_headers(headers: Optional[Dict[str, str]]) -> Dict[str, str]:
    """Return a copy of HTTP headers with auth, cookie, and API-key headers redacted."""
    if not headers:
        return {}
    out: Dict[str, str] = {}
    for key, val in headers.items():
        low = str(key).lower()
        if low in SENSITIVE_HEADER_KEYS or "token" in low and low != "x-request-id" and low != "x-device-id":
            out[key] = "[REDACTED]"
        else:
            out[key] = redact_inline_secrets(str(val))
    return out


def _scrub_nested(value: Any) -> Any:
    if isinstance(value, dict):
        scrubbed: Dict[str, Any] = {}
        for k, v in value.items():
            if str(k).lower() in SENSITIVE_BODY_KEYS:
                scrubbed[k] = "[REDACTED]"
            else:
                scrubbed[k] = _scrub_nested(v)
        return scrubbed
    if isinstance(value, list):
        return [_scrub_nested(item) for item in value[:50]]
    return value


def scrub_body_sample(raw_text: Optional[str], max_chars: int = 4096) -> Optional[str]:
    """Scrub secret JSON fields/inline credentials and cap size before telemetry ingestion."""
    if not raw_text:
        return None
    trimmed = raw_text[:max_chars]
    stripped = trimmed.lstrip()
    if stripped.startswith(("{", "[")):
        try:
            parsed = json.loads(trimmed)
            return json.dumps(_scrub_nested(parsed), default=str)[:max_chars]
        except Exception:
            pass
    return redact_inline_secrets(trimmed)[:max_chars]


def scrub_query_params(params: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    """Redact sensitive keys inside parsed query-parameter dicts."""
    if not params:
        return {}
    return {
        k: ("[REDACTED]" if str(k).lower() in SENSITIVE_BODY_KEYS else v)
        for k, v in params.items()
    }


def sentry_before_send(event: Dict[str, Any], _hint: Optional[Dict[str, Any]] = None) -> Optional[Dict[str, Any]]:
    """Strip Authorization headers, cookies, and secret body fields before dispatching Sentry events."""
    req = event.get("request")
    if isinstance(req, dict):
        hdrs = req.get("headers")
        if isinstance(hdrs, dict):
            req["headers"] = scrub_headers(hdrs)
        if "cookies" in req:
            req["cookies"] = "[REDACTED]"
        if "data" in req:
            data = req["data"]
            if isinstance(data, str):
                req["data"] = scrub_body_sample(data)
            elif isinstance(data, (dict, list)):
                req["data"] = _scrub_nested(data)
    return event


def init_sentry() -> bool:
    """Initialize Sentry FastAPI/SQLAlchemy integration when SENTRY_DSN is configured."""
    global _sentry_initialized
    if _sentry_initialized:
        return True
    dsn = (settings.SENTRY_DSN or "").strip()
    if not dsn:
        return False
    try:
        import sentry_sdk  # type: ignore
        from sentry_sdk.integrations.fastapi import FastApiIntegration  # type: ignore
        from sentry_sdk.integrations.logging import LoggingIntegration  # type: ignore

        sentry_sdk.init(
            dsn=dsn,
            environment=settings.APP_ENV,
            traces_sample_rate=max(0.0, min(1.0, float(settings.SENTRY_TRACES_SAMPLE_RATE))),
            send_default_pii=False,
            before_send=sentry_before_send,
            integrations=[
                FastApiIntegration(transaction_style="url"),
                LoggingIntegration(level=logging.INFO, event_level=logging.ERROR),
            ],
        )
        _sentry_initialized = True
        return True
    except Exception as exc:
        logger.warning("Sentry initialization skipped: %s", type(exc).__name__)
        return False


def capture_exception_safe(exc: BaseException, request_id: Optional[str] = None) -> None:
    """Safely report unhandled exceptions to Sentry when initialized."""
    if not _sentry_initialized:
        return
    try:
        import sentry_sdk  # type: ignore

        with sentry_sdk.push_scope() as scope:
            rid = request_id or request_id_ctx.get()
            if rid and rid != "-":
                scope.set_tag("request_id", rid)
            sentry_sdk.capture_exception(exc)
    except Exception:
        pass


def init_opentelemetry(app: Any) -> bool:
    """Initialize OpenTelemetry tracing on FastAPI when OTEL_ENABLED=True."""
    global _otel_initialized
    if _otel_initialized or not settings.OTEL_ENABLED:
        return _otel_initialized
    try:
        from opentelemetry import trace  # type: ignore
        from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor  # type: ignore
        from opentelemetry.sdk.resources import Resource  # type: ignore
        from opentelemetry.sdk.trace import TracerProvider  # type: ignore
        from opentelemetry.sdk.trace.export import BatchSpanProcessor  # type: ignore

        resource = Resource.create({"service.name": settings.OTEL_SERVICE_NAME})
        provider = TracerProvider(resource=resource)
        endpoint = (settings.OTEL_EXPORTER_OTLP_ENDPOINT or "").strip()
        if endpoint:
            from opentelemetry.exporter.otlp.proto.http.trace_exporter import (  # type: ignore
                OTLPSpanExporter,
            )

            provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter(endpoint=endpoint)))
        trace.set_tracer_provider(provider)
        FastAPIInstrumentor.instrument_app(app, tracer_provider=provider, excluded_urls="health,ready,metrics")
        _otel_initialized = True
        return True
    except Exception as exc:
        logger.warning("OpenTelemetry initialization skipped: %s", type(exc).__name__)
        return False


def get_current_trace_id() -> Optional[str]:
    """Return active 32-hex OpenTelemetry trace ID when inside a traced span, else None."""
    try:
        from opentelemetry import trace  # type: ignore

        span = trace.get_current_span()
        ctx = span.get_span_context() if span is not None else None
        if ctx and getattr(ctx, "is_valid", False):
            return f"{ctx.trace_id:032x}"
    except Exception:
        pass
    return None
