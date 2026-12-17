import asyncio
import importlib.util
import logging
import time
from typing import Dict, Optional
import httpx

from app.core.network import build_ssl_context

logger = logging.getLogger("anitrack.http_pool")

_HTTP2_AVAILABLE = importlib.util.find_spec("h2") is not None


class CircuitBreaker:
    """Lightweight async circuit breaker to isolate slow/throttled third-party APIs with exponential backoff."""

    def __init__(
        self,
        name: str,
        failure_threshold: int = 5,
        reset_timeout_s: float = 30.0,
        max_timeout_s: float = 300.0,
    ) -> None:
        self.name = name
        self.failure_threshold = failure_threshold
        self.reset_timeout_s = reset_timeout_s
        self.max_timeout_s = max_timeout_s
        self._failures = 0
        self._consecutive_opens = 0
        self._opened_until = 0.0
        self._opened_at = 0.0
        self._opened_by_429 = False
        self._last_interactive_probe_at = 0.0

    @property
    def state(self) -> str:
        if self._opened_until <= 0.0:
            return "CLOSED"
        if time.monotonic() >= self._opened_until:
            return "HALF_OPEN"
        return "OPEN"

    @property
    def is_open(self) -> bool:
        if self._opened_until <= 0.0:
            return False
        return time.monotonic() < self._opened_until

    def should_block(self, *, is_interactive: bool = False) -> bool:
        """Return whether requests should fast-fail, allowing periodic interactive recovery probes."""
        now = time.monotonic()
        if self._opened_until <= 0.0 or now >= self._opened_until:
            return False
        if (
            is_interactive
            and not self._opened_by_429
            and (now - self._opened_at) >= 12.0
            and (now - self._last_interactive_probe_at) >= 12.0
        ):
            self._last_interactive_probe_at = now
            return False
        return True

    def record_success(self) -> None:
        self._failures = 0
        self._consecutive_opens = 0
        self._opened_until = 0.0
        self._opened_at = 0.0
        self._opened_by_429 = False
        self._last_interactive_probe_at = 0.0

    def record_failure(self, status_code: Optional[int] = None, cooldown_s: Optional[float] = None) -> None:
        if status_code in (400, 404):
            # Resource not found or bad request does not indicate upstream outage/throttling
            return

        now = time.monotonic()
        if self._opened_until > now:
            # Already open: do not escalate consecutive_opens from concurrent in-flight failures
            if status_code == 429 and cooldown_s is not None and cooldown_s > 0:
                self._opened_until = max(self._opened_until, now + cooldown_s)
                self._opened_by_429 = True
            return

        import random
        jitter = random.uniform(0.9, 1.1)
        backoff_mult = 2 ** min(self._consecutive_opens, 4)
        calculated_timeout = min(self.max_timeout_s, self.reset_timeout_s * backoff_mult * jitter)
        timeout = cooldown_s if (cooldown_s is not None and cooldown_s > 0) else calculated_timeout

        if status_code == 429:
            # Immediate cooldown on upstream rate limits
            self._failures = self.failure_threshold
            self._consecutive_opens += 1
            self._opened_at = now
            self._opened_by_429 = True
            self._opened_until = now + timeout
            logger.warning("Upstream %s hit 429; circuit open for %.1fs (cycle %d).", self.name, timeout, self._consecutive_opens)
            return
        if status_code is None or status_code >= 500:
            self._failures += 1
            if self._failures >= self.failure_threshold:
                self._consecutive_opens += 1
                self._opened_at = now
                self._opened_by_429 = False
                self._opened_until = now + timeout
                logger.warning(
                    "Upstream %s tripped circuit breaker after %d failures (cooldown %.1fs, cycle %d).",
                    self.name,
                    self._failures,
                    timeout,
                    self._consecutive_opens,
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
            verify=build_ssl_context(),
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
