from typing import Callable
from fastapi import HTTPException, Request, status
from app.config import settings
from app.core.cache import cache_service


def _extract_client_ip(request: Request) -> str:
    forwarded_for = request.headers.get("x-forwarded-for")
    if forwarded_for:
        return forwarded_for.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def rate_limit_dependency(
    bucket: str,
    limit: int,
    window_seconds: int = 60,
) -> Callable[[Request], None]:
    """Build a FastAPI dependency enforcing distributed sliding-window IP throttling."""

    async def _limiter(request: Request) -> None:
        if not settings.RATE_LIMIT_ENABLED:
            return
        client_ip = _extract_client_ip(request)
        key = f"rl:{bucket}:{request.url.path}:{client_ip}"
        allowed, _, retry_after = await cache_service.check_rate_limit(
            key=key,
            limit=limit,
            window_seconds=window_seconds,
        )
        if not allowed:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Rate limit exceeded. Please retry shortly.",
                headers={"Retry-After": str(retry_after)},
            )

    return _limiter
