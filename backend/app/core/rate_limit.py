from typing import Callable
from fastapi import HTTPException, Request, status
from app.config import settings
from app.core.cache import cache_service
from app.core.network import extract_client_ip


def rate_limit_dependency(
    bucket: str,
    limit: int,
    window_seconds: int = 60,
) -> Callable[[Request], None]:
    """Build a FastAPI dependency enforcing distributed sliding-window IP throttling."""

    async def _limiter(request: Request) -> None:
        if not settings.RATE_LIMIT_ENABLED:
            return
        client_ip = extract_client_ip(request)
        route_obj = request.scope.get("route")
        route_key = getattr(route_obj, "path", None) or request.url.path
        key = f"rl:{bucket}:{route_key}:{client_ip}"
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
