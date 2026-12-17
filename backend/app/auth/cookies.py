"""HttpOnly session cookies & double-submit CSRF helpers for browser-based admin/web clients."""
from __future__ import annotations

import secrets
from typing import Any, Literal, Optional
from fastapi import Request, Response
from app.config import settings

ACCESS_COOKIE_NAME = "anitrack_access_token"
REFRESH_COOKIE_NAME = "anitrack_refresh_token"
DEVICE_COOKIE_NAME = "anitrack_device_token"
CSRF_COOKIE_NAME = "anitrack_csrf_token"
CSRF_HEADER_NAME = "x-csrf-token"


def wants_cookie_auth(request: Request) -> bool:
    """Return True when the caller explicitly requested cookie transport or already uses auth cookies."""
    transport = request.headers.get("x-auth-transport", "").strip().lower()
    if transport == "cookie":
        return True
    if transport == "bearer":
        return False
    return bool(
        request.cookies.get(ACCESS_COOKIE_NAME)
        or request.cookies.get(REFRESH_COOKIE_NAME)
    )


def _cookie_security_params(request: Request) -> tuple[bool, Literal["lax", "strict", "none"]]:
    forwarded_proto = request.headers.get("x-forwarded-proto", "").strip().lower()
    is_https = (
        request.url.scheme == "https"
        or forwarded_proto == "https"
        or settings.APP_ENV.lower() in {"production", "staging"}
    )
    origin_hdr = request.headers.get("origin", "").strip().lower()
    host_hdr = request.headers.get("host", "").strip().lower()
    cross_site_https = (
        is_https
        and bool(origin_hdr)
        and bool(host_hdr)
        and not origin_hdr.endswith(f"://{host_hdr}")
    )
    samesite: Literal["lax", "strict", "none"] = "none" if cross_site_https else "lax"
    return is_https, samesite


def ensure_csrf_cookie(response: Response, request: Request) -> str:
    """Ensure an active CSRF cookie and mirrored X-CSRF-Token response header exist."""
    token = request.cookies.get(CSRF_COOKIE_NAME)
    if not token or len(token) < 16:
        token = secrets.token_urlsafe(32)
    secure, samesite = _cookie_security_params(request)
    response.set_cookie(
        key=CSRF_COOKIE_NAME,
        value=token,
        max_age=int(settings.REFRESH_TOKEN_EXPIRE_DAYS) * 86400,
        path="/",
        httponly=False,
        secure=secure,
        samesite=samesite,
    )
    response.headers["X-CSRF-Token"] = token
    return token


def issue_auth_cookies(
    response: Response,
    request: Request,
    *,
    access_token: Optional[str],
    refresh_token: Optional[str],
    trusted_device_token: Optional[str] = None,
) -> str:
    """Attach HttpOnly access/refresh/trusted-device cookies and CSRF cookie/header."""
    secure, samesite = _cookie_security_params(request)
    auth_prefix = f"{settings.API_V1_PREFIX.rstrip('/')}/auth"

    if access_token:
        response.set_cookie(
            key=ACCESS_COOKIE_NAME,
            value=access_token,
            max_age=int(settings.ACCESS_TOKEN_EXPIRE_MINUTES) * 60,
            path="/",
            httponly=True,
            secure=secure,
            samesite=samesite,
        )
    if refresh_token:
        response.set_cookie(
            key=REFRESH_COOKIE_NAME,
            value=refresh_token,
            max_age=int(settings.REFRESH_TOKEN_EXPIRE_DAYS) * 86400,
            path=auth_prefix,
            httponly=True,
            secure=secure,
            samesite=samesite,
        )
    if trusted_device_token:
        response.set_cookie(
            key=DEVICE_COOKIE_NAME,
            value=trusted_device_token,
            max_age=30 * 86400,
            path=auth_prefix,
            httponly=True,
            secure=secure,
            samesite=samesite,
        )
    return ensure_csrf_cookie(response, request)


def clear_auth_cookies(response: Response, request: Request) -> None:
    """Delete all auth and CSRF cookies across both root and /auth paths."""
    secure, samesite = _cookie_security_params(request)
    auth_prefix = f"{settings.API_V1_PREFIX.rstrip('/')}/auth"
    for name, path in (
        (ACCESS_COOKIE_NAME, "/"),
        (REFRESH_COOKIE_NAME, auth_prefix),
        (DEVICE_COOKIE_NAME, auth_prefix),
        (CSRF_COOKIE_NAME, "/"),
    ):
        response.delete_cookie(
            key=name,
            path=path,
            secure=secure,
            samesite=samesite,
        )


def apply_cookie_transport_if_requested(
    response: Response,
    request: Request,
    payload: Any,
) -> Any:
    """When X-Auth-Transport: cookie is active, issue HttpOnly cookies and omit raw JWT secrets from JSON."""
    if not wants_cookie_auth(request):
        return payload
    access_tok = getattr(payload, "access_token", None)
    refresh_tok = getattr(payload, "refresh_token", None)
    device_tok = getattr(payload, "trusted_device_token", None)
    if access_tok or refresh_tok:
        issue_auth_cookies(
            response,
            request,
            access_token=access_tok,
            refresh_token=refresh_tok,
            trusted_device_token=device_tok,
        )
        # Never expose raw JWTs, refresh tokens, or trusted device tokens to JS memory when in cookie mode
        if hasattr(payload, "access_token"):
            payload.access_token = None
        if hasattr(payload, "refresh_token"):
            payload.refresh_token = None
        if hasattr(payload, "trusted_device_token"):
            payload.trusted_device_token = None
        if hasattr(payload, "token_type"):
            payload.token_type = "cookie"
    return payload
