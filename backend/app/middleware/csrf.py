"""Double-submit CSRF guard for HttpOnly cookie-authenticated mutating requests."""
from __future__ import annotations

import hmac
from http.cookies import SimpleCookie
from urllib.parse import urlparse
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Receive, Scope, Send

from app.auth.cookies import (
    ACCESS_COOKIE_NAME,
    CSRF_COOKIE_NAME,
    CSRF_HEADER_NAME,
    REFRESH_COOKIE_NAME,
)
from app.config import settings
from app.core.network import is_dev_lan_origin


def _parse_cookie_header(raw_cookie: str) -> dict[str, str]:
    parsed: dict[str, str] = {}
    if not raw_cookie:
        return parsed
    cookie = SimpleCookie()
    try:
        cookie.load(raw_cookie)
        for k, morsel in cookie.items():
            parsed[k] = morsel.value
    except Exception:
        pass
    return parsed


class CSRFProtectionMiddleware:
    """Enforces X-CSRF-Token validation on unsafe requests authenticated via cookies (never blocks Bearer APIs)."""

    UNSAFE_METHODS = {"POST", "PUT", "PATCH", "DELETE"}

    def __init__(self, app: ASGIApp) -> None:
        self.app = app
        prefix = settings.API_V1_PREFIX.rstrip("/")
        self.exempt_paths = {
            f"{prefix}/auth/login",
            f"{prefix}/auth/register",
            f"{prefix}/auth/2fa/verify",
            f"{prefix}/auth/2fa/send-otp",
            f"{prefix}/auth/password-reset/request",
            f"{prefix}/auth/password-reset/confirm",
            f"{prefix}/auth/phone-login/send-otp",
            f"{prefix}/auth/phone-login/verify-otp",
            f"{prefix}/auth/email/resend-unverified",
            f"{prefix}/auth/email/verify-unverified",
        }

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        method = str(scope.get("method", "GET")).upper()
        if method not in self.UNSAFE_METHODS:
            await self.app(scope, receive, send)
            return

        path = str(scope.get("path", ""))
        if path in self.exempt_paths:
            await self.app(scope, receive, send)
            return

        headers: dict[str, str] = {}
        for name, value in scope.get("headers", []):
            headers[name.decode("latin1").lower()] = value.decode("latin1")

        # Native/Bearer clients remain unaffected
        if headers.get("authorization", "").lower().startswith("bearer "):
            await self.app(scope, receive, send)
            return

        cookies = _parse_cookie_header(headers.get("cookie", ""))
        has_auth_cookie = bool(
            cookies.get(ACCESS_COOKIE_NAME) or cookies.get(REFRESH_COOKIE_NAME)
        )
        if not has_auth_cookie:
            await self.app(scope, receive, send)
            return

        # Optional Origin sanity verification when Origin header is present
        origin_hdr = headers.get("origin", "").strip().rstrip("/")
        if origin_hdr:
            allowed = set(o.rstrip("/") for o in settings.CORS_ORIGINS if o != "*")
            host_hdr = headers.get("host", "").strip()
            same_host = False
            if host_hdr:
                parsed_origin = urlparse(origin_hdr)
                same_host = parsed_origin.netloc.lower() == host_hdr.lower()
            is_dev_lan = (
                settings.DEBUG
                and settings.APP_ENV.lower() != "production"
                and is_dev_lan_origin(origin_hdr)
            )
            if not same_host and allowed and origin_hdr not in allowed and not is_dev_lan:
                res = JSONResponse(
                    status_code=403,
                    content={"detail": "CSRF validation failed: untrusted origin."},
                )
                await res(scope, receive, send)
                return

        csrf_cookie = cookies.get(CSRF_COOKIE_NAME, "")
        csrf_header = headers.get(CSRF_HEADER_NAME, "").strip()
        if not csrf_cookie or not csrf_header or not hmac.compare_digest(csrf_cookie, csrf_header):
            res = JSONResponse(
                status_code=403,
                content={"detail": "CSRF validation failed: missing or mismatched X-CSRF-Token."},
            )
            await res(scope, receive, send)
            return

        await self.app(scope, receive, send)
