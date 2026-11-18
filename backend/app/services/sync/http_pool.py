import asyncio
import importlib.util
import logging
import time
from typing import Dict, Optional
import httpx

logger = logging.getLogger("anitrack.http_pool")

_HTTP2_AVAILABLE = importlib.util.find_spec("h2") is not None


class CircuitBreaker:
    """Lightweight async circuit breaker to isolate slow/throttled third-party APIs."""

    def __init__(self, name: str, failure_threshold: int = 5, reset_timeout_s: float = 30.0) -> None:
        self.name = name
        self.failure_threshold = failure_threshold
        self.reset_timeout_s = reset_timeout_s
        self._failures = 0
        self._opened_until = 0.0

    @property
    def is_open(self) -> bool:
        if self._opened_until <= 0.0:
            return False
        if time.monotonic() >= self._opened_until:
            # Half-open trial window
            self._opened_until = 0.0
            self._failures = max(0, self.failure_threshold - 1)
            return False
        return True

    def record_success(self) -> None:
        self._failures = 0
        self._opened_until = 0.0

    def record_failure(self, status_code: Optional[int] = None) -> None:
        if status_code in (400, 404):
            # Resource not found or bad request does not indicate upstream outage/throttling
            return
        if status_code == 429:
            # Immediate short cooldown on upstream rate limits
            self._failures = self.failure_threshold
            self._opened_until = time.monotonic() + self.reset_timeout_s
            logger.warning("Upstream %s hit 429; circuit open for %.0fs.", self.name, self.reset_timeout_s)
            return
        if status_code is None or status_code >= 500:
            self._failures += 1
            if self._failures >= self.failure_threshold:
                self._opened_until = time.monotonic() + self.reset_timeout_s
                logger.warning(
                    "Upstream %s tripped circuit breaker after %d failures.",
                    self.name,
                    self._failures,
                )


class HttpPoolManager:
    """Maintains singleton pooled httpx.AsyncClient instances across the app lifecycle."""

    def __init__(self) -> None:
        self._clients: Dict[str, httpx.AsyncClient] = {}
        self._breakers: Dict[str, CircuitBreaker] = {}
        self._lock = asyncio.Lock()

    def breaker(self, name: str) -> CircuitBreaker:
        if name not in self._breakers:
            self._breakers[name] = CircuitBreaker(name=name)
        return self._breakers[name]

    def get_client(
        self,
        name: str,
        *,
        timeout: float = 12.0,
        headers: Optional[Dict[str, str]] = None,
        follow_redirects: bool = False,
        max_connections: int = 100,
        max_keepalive: int = 30,
    ) -> httpx.AsyncClient:
        client = self._clients.get(name)
        if client is not None and not client.is_closed:
            return client
        client = httpx.AsyncClient(
            timeout=httpx.Timeout(timeout),
            headers=headers,
            follow_redirects=follow_redirects,
            http2=_HTTP2_AVAILABLE,
            limits=httpx.Limits(
                max_connections=max_connections,
                max_keepalive_connections=max_keepalive,
                keepalive_expiry=30.0,
            ),
        )
        self._clients[name] = client
        return client

    async def close_all(self) -> None:
        async with self._lock:
            for name, client in list(self._clients.items()):
                if not client.is_closed:
                    try:
                        await client.aclose()
                    except Exception:
                        pass
            self._clients.clear()


http_pool = HttpPoolManager()
