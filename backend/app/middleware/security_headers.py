from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.requests import Request
from starlette.responses import Response


class SecurityHeadersMiddleware(BaseHTTPMiddleware):
    """Enforces essential OWASP compliance security headers across all HTTP responses."""

    async def dispatch(self, request: Request, call_next: RequestResponseEndpoint) -> Response:
        response = await call_next(request)

        # 1. Prevent MIME-type sniffing
        response.headers["X-Content-Type-Options"] = "nosniff"

        # 2. Clickjacking protection (Deny framing)
        response.headers["X-Frame-Options"] = "DENY"

        # 3. Referrer protection
        response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"

        # 4. Restrict dangerous browser hardware capabilities
        response.headers["Permissions-Policy"] = (
            "geolocation=(), camera=(), microphone=(), payment=(), usb=()"
        )

        # 5. Cross-Origin Opener Policy (allows OAuth popups safely)
        response.headers["Cross-Origin-Opener-Policy"] = "same-origin-allow-popups"

        # 6. Content Security Policy (modern defense-in-depth against XSS and frame injection)
        response.headers["Content-Security-Policy"] = (
            "default-src 'self'; "
            "script-src 'self'; "
            "style-src 'self' 'unsafe-inline'; "
            "img-src 'self' data: blob: https:; "
            "font-src 'self' data:; "
            "connect-src 'self' https: wss:; "
            "frame-ancestors 'none';"
        )

        # 7. Sensitive route cache prevention
        path = request.url.path
        if path.startswith("/api/v1/auth") or path.startswith("/api/v1/admin"):
            response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, private"
            response.headers["Pragma"] = "no-cache"

        # 8. HTTP Strict Transport Security (HSTS) when operating over HTTPS or behind reverse proxy
        forwarded_proto = request.headers.get("x-forwarded-proto", "")
        if request.url.scheme == "https" or forwarded_proto == "https":
            response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains; preload"

        return response
