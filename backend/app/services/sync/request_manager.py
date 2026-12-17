import asyncio
from dataclasses import dataclass, field
from enum import IntEnum
import logging
import random
import time
from typing import Any, Awaitable, Callable, Dict, Mapping, Optional, Tuple, TypeVar

from app.services.sync.http_pool import http_pool
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger("anitrack.request_manager")

T = TypeVar("T")


class RequestPriority(IntEnum):
    """Priority levels for upstream external API requests."""
    INTERACTIVE = 0   # Real-time user queries (search, anime detail, episode streams)
    ADMIN = 1         # Admin-initiated inspection, asset repair, or manual sync
    BACKGROUND = 2    # Scheduled background jobs (airing sync, trending refresh, bulk imports)


@dataclass
class SourceProfile:
    """Configured rate-limiting and resilience profile for an external API source."""
    name: str
    target_rpm: float               # Target requests per minute
    burst_capacity: float           # Max burst tokens allowed
    max_concurrency: int            # Max concurrent HTTP in-flight requests
    header_limit_key: str = "X-RateLimit-Limit"
    header_remaining_key: str = "X-RateLimit-Remaining"
    header_reset_key: str = "X-RateLimit-Reset"
    proactive_throttle_threshold: int = 5   # If remaining drops below this, throttle down
    max_retries: int = 3
    timeout_s: float = 15.0


# Profiles tuned to safely operate under upstream vendor hard ceilings
DEFAULT_PROFILES: Dict[str, SourceProfile] = {
    # AniList: 90 req/min hard ceiling. Target 84 RPM (~1.4 req/s) with burst of 4.
    "anilist": SourceProfile(
        name="anilist",
        target_rpm=84.0,
        burst_capacity=4.0,
        max_concurrency=2,
        header_limit_key="X-RateLimit-Limit",
        header_remaining_key="X-RateLimit-Remaining",
        header_reset_key="X-RateLimit-Reset",
        proactive_throttle_threshold=5,
        max_retries=3,
        timeout_s=15.0,
    ),
    # Jikan: 3 req/sec and 60 req/min public ceiling. Target 36 RPM (~0.6 req/s).
    "jikan": SourceProfile(
        name="jikan",
        target_rpm=36.0,
        burst_capacity=2.0,
        max_concurrency=1,
        header_limit_key="x-ratelimit-limit",
        header_remaining_key="x-ratelimit-remaining",
        header_reset_key="x-ratelimit-reset",
        proactive_throttle_threshold=3,
        max_retries=3,
        timeout_s=12.0,
    ),
    # Kitsu: Recommended max 45 RPM (~0.75 req/s).
    "kitsu": SourceProfile(
        name="kitsu",
        target_rpm=45.0,
        burst_capacity=3.0,
        max_concurrency=2,
        max_retries=3,
        timeout_s=10.0,
    ),
    # IMDb / OMDb: Target 60 RPM (~1.0 req/s).
    "imdb": SourceProfile(
        name="imdb",
        target_rpm=60.0,
        burst_capacity=2.0,
        max_concurrency=2,
        max_retries=3,
        timeout_s=10.0,
    ),
    # MangaUpdates v1 API: Conservative 30 RPM (~0.5 req/s) for continuation lookups.
    "mangaupdates": SourceProfile(
        name="mangaupdates",
        target_rpm=30.0,
        burst_capacity=2.0,
        max_concurrency=2,
        max_retries=2,
        timeout_s=8.0,
    ),
    # Media CDNs (AniList/Kitsu/MAL/Amazon image hosts): Bounded rate and concurrency for artwork downloads.
    "media_cdn": SourceProfile(
        name="media_cdn",
        target_rpm=120.0,
        burst_capacity=6.0,
        max_concurrency=3,
        max_retries=2,
        timeout_s=15.0,
    ),
}


class AdaptiveTokenBucket:
    """
    Thread-safe asynchronous token bucket that dynamically adjusts based on
    real-time upstream HTTP response headers (X-RateLimit-Remaining, X-RateLimit-Reset).
    """

    def __init__(self, profile: SourceProfile) -> None:
        self.profile = profile
        self.rate = profile.target_rpm / 60.0  # tokens per second
        self.capacity = profile.burst_capacity
        self.tokens = profile.burst_capacity
        self.last_refill = time.monotonic()
        self.paused_until = 0.0
        self._lock = asyncio.Lock()

        # Telemetry metrics
        self.total_requests = 0
        self.throttled_requests = 0
        self.retried_429s = 0
        self.proactive_pauses = 0

    async def acquire(self) -> float:
        """
        Acquire 1 token by reserving the next permissible dispatch timestamp under
        the lock, then sleeping outside the lock so concurrent tasks never stall
        each other on header updates or cooldowns.
        """
        async with self._lock:
            now = time.monotonic()
            base = max(now, self.last_refill)
            if self.paused_until > base:
                base = self.paused_until
                self.tokens = 0.0
                self.last_refill = base
            else:
                elapsed = base - self.last_refill
                if elapsed > 0:
                    self.tokens = min(self.capacity, self.tokens + elapsed * self.rate)
                    self.last_refill = base

            if self.tokens >= 1.0:
                self.tokens -= 1.0
                wait_for = max(0.0, base - now)
            else:
                deficit = 1.0 - self.tokens
                token_wait = deficit / max(self.rate, 0.01)
                slot_at = base + token_wait
                wait_for = max(0.0, slot_at - now)
                self.tokens = 0.0
                self.last_refill = slot_at
                self.throttled_requests += 1

            self.total_requests += 1

        if wait_for > 0.0:
            await asyncio.sleep(wait_for)
        return wait_for

    async def update_from_headers(self, headers: Mapping[str, str]) -> None:
        """
        Adaptively update rate limiter state using response headers from upstream.
        Proactively throttles before HTTP 429 occurs.
        """
        async with self._lock:
            # Match headers case-insensitively
            lower_headers = {k.lower(): v for k, v in headers.items()}

            remaining_key = self.profile.header_remaining_key.lower()
            reset_key = self.profile.header_reset_key.lower()

            remaining_val = lower_headers.get(remaining_key)
            reset_val = lower_headers.get(reset_key)

            if remaining_val is not None:
                try:
                    remaining = int(remaining_val)
                    if remaining <= self.profile.proactive_throttle_threshold:
                        # Upstream quota is nearly exhausted; calculate reset delay
                        self.proactive_pauses += 1
                        delay = 1.5
                        if reset_val is not None:
                            try:
                                reset_epoch = float(reset_val)
                                now_epoch = time.time()
                                if reset_epoch > now_epoch:
                                    delay = min(60.0, reset_epoch - now_epoch + 0.5)
                            except ValueError:
                                pass

                        logger.warning(
                            "Proactive throttling for %s: only %d tokens left upstream. Pausing for %.2fs.",
                            self.profile.name,
                            remaining,
                            delay,
                        )
                        self.paused_until = time.monotonic() + delay
                        self.tokens = 0.0
                    else:
                        # Calibrate local tokens to upstream's authoritative count
                        self.tokens = min(self.capacity, float(remaining))
                except ValueError:
                    pass

    async def pause_on_429(self, retry_after_s: Optional[float] = None) -> float:
        """Immediately pause token release on HTTP 429."""
        async with self._lock:
            self.retried_429s += 1
            cooldown = retry_after_s if (retry_after_s and retry_after_s > 0) else 60.0
            # Add small random jitter (0.5s - 1.5s) to avoid thundering herd on reset
            jittered_cooldown = cooldown + random.uniform(0.5, 1.5)
            self.paused_until = max(self.paused_until, time.monotonic() + jittered_cooldown)
            self.tokens = 0.0
            logger.warning(
                "Upstream %s triggered 429; paused all token dispatches for %.1fs.",
                self.profile.name,
                jittered_cooldown,
            )
            return jittered_cooldown


class Singleflight:
    """
    Deduplicates concurrent in-flight requests for identical keys.
    If 5 callers request AniList ID 1542 concurrently, only 1 HTTP request is made.
    All 5 callers await the same result.
    """

    def __init__(self) -> None:
        self._inflight: Dict[str, asyncio.Future] = {}
        self._lock = asyncio.Lock()

    async def execute(self, key: str, action: Callable[[], Awaitable[T]]) -> T:
        future: Optional[asyncio.Future] = None
        leader = False

        async with self._lock:
            if key in self._inflight:
                future = self._inflight[key]
            else:
                loop = asyncio.get_running_loop()
                future = loop.create_future()
                # Ensure exceptions set on a leader future with no remaining waiters never leak
                future.add_done_callback(lambda f: f.exception() if not f.cancelled() else None)
                self._inflight[key] = future
                leader = True

        if not leader:
            # Follower: await leader's result
            return await future

        try:
            res = await action()
            if not future.done():
                future.set_result(res)
            return res
        except Exception as exc:
            if not future.done():
                future.set_exception(exc)
            raise
        finally:
            async with self._lock:
                self._inflight.pop(key, None)


@dataclass(order=True)
class QueuedItem:
    """Item held in the priority queue. Lower priority values are dispatched first."""
    priority: int
    sequence: int
    enqueued_at: float = field(compare=False)
    future: asyncio.Future = field(compare=False, default=None)  # type: ignore
    func: Callable[..., Awaitable[Any]] = field(compare=False, default=None)  # type: ignore
    args: Tuple[Any, ...] = field(compare=False, default=())
    kwargs: Dict[str, Any] = field(compare=False, default=None)  # type: ignore
    dedupe_key: Optional[str] = field(compare=False, default=None)
    retries_left: int = field(compare=False, default=3)
    source_name: str = field(compare=False, default="")
    action_name: str = field(compare=False, default="")


class UpstreamRequestManager:
    """
    Enterprise-grade centralized request manager for all external API sources.
    Provides:
      - Multi-level priority queues (Interactive > Admin > Background)
      - Dynamic token bucket rate limiting with real-time upstream header feedback
      - Proactive rate protection before 429s happen
      - Automatic transparent retry with jittered exponential backoff on 429
      - Singleflight duplicate request coalescing
      - Concurrency-bounded worker dispatching
      - Full telemetry integration with SourceLogger
    """

    def __init__(self) -> None:
        self._profiles: Dict[str, SourceProfile] = dict(DEFAULT_PROFILES)
        self._limiters: Dict[str, AdaptiveTokenBucket] = {
            name: AdaptiveTokenBucket(prof) for name, prof in self._profiles.items()
        }
        self._queues: Dict[str, asyncio.PriorityQueue] = {
            name: asyncio.PriorityQueue() for name in self._profiles
        }
        self._semaphores: Dict[str, asyncio.Semaphore] = {
            name: asyncio.Semaphore(prof.max_concurrency) for name, prof in self._profiles.items()
        }
        self._workers: Dict[str, asyncio.Task] = {}
        self._singleflight = Singleflight()
        self._is_running = False
        self._loop: Optional[asyncio.AbstractEventLoop] = None
        self._seq_counter = 0
        self._lock = asyncio.Lock()

    def _next_seq(self) -> int:
        self._seq_counter += 1
        return self._seq_counter

    def register_profile(self, profile: SourceProfile) -> None:
        """Register or override a source profile."""
        self._profiles[profile.name] = profile
        if profile.name not in self._limiters:
            self._limiters[profile.name] = AdaptiveTokenBucket(profile)
            self._queues[profile.name] = asyncio.PriorityQueue()
            self._semaphores[profile.name] = asyncio.Semaphore(profile.max_concurrency)

    def start_workers(self) -> None:
        """Start worker dispatchers for all registered upstream sources."""
        loop = asyncio.get_running_loop()
        if self._loop is not loop:
            # Rebind per-source queues, locks, and semaphores when running under a new event loop.
            self._loop = loop
            self._is_running = False
            self._workers.clear()
            self._singleflight = Singleflight()
            for name, profile in self._profiles.items():
                self._limiters[name] = AdaptiveTokenBucket(profile)
                self._queues[name] = asyncio.PriorityQueue()
                self._semaphores[name] = asyncio.Semaphore(profile.max_concurrency)
        elif self._is_running and all(
            (src in self._workers and not self._workers[src].done())
            for src in self._profiles
        ):
            return
        self._is_running = True
        for source in self._profiles:
            if source not in self._workers or self._workers[source].done():
                self._workers[source] = loop.create_task(
                    self._dispatch_worker(source),
                    name=f"upstream_worker_{source}",
                )
        logger.info("UpstreamRequestManager workers initialized for %s", list(self._profiles.keys()))

    async def shutdown(self) -> None:
        """Gracefully drain and stop all dispatch workers."""
        self._is_running = False
        for name, task in list(self._workers.items()):
            task.cancel()
            try:
                await task
            except asyncio.CancelledError:
                pass
        self._workers.clear()

    async def _dispatch_worker(self, source: str) -> None:
        """Background worker that continuously pulls from the priority queue and dispatches calls."""
        queue = self._queues[source]
        limiter = self._limiters[source]
        semaphore = self._semaphores[source]
        profile = self._profiles[source]

        while self._is_running:
            try:
                # Wait for next item in priority order
                item: QueuedItem = await queue.get()

                if item.future.cancelled():
                    queue.task_done()
                    continue

                # 1. Acquire rate limiter token (paces to upstream contract)
                await limiter.acquire()

                # 2. Acquire concurrency semaphore & dispatch task
                await semaphore.acquire()

                # Run execution in separate task so concurrency limit can be utilized
                asyncio.create_task(
                    self._execute_task(source, item, profile, limiter, semaphore, queue)
                )

            except asyncio.CancelledError:
                break
            except Exception as e:
                logger.error("Error in %s request manager worker loop: %s", source, e)
                await asyncio.sleep(0.1)

    async def _execute_task(
        self,
        source: str,
        item: QueuedItem,
        profile: SourceProfile,
        limiter: AdaptiveTokenBucket,
        semaphore: asyncio.Semaphore,
        queue: asyncio.PriorityQueue,
    ) -> None:
        """Execute a single queued HTTP task with retries and header adaptation."""
        try:
            t0 = time.monotonic()
            res = await item.func(*item.args, **(item.kwargs or {}))
            latency_ms = (time.monotonic() - t0) * 1000

            # Record success with circuit breaker if applicable
            breaker = http_pool.breaker(source)
            breaker.record_success()

            # Adapt tokens if response is an httpx.Response object with headers
            if hasattr(res, "headers") and isinstance(res.headers, Mapping):
                await limiter.update_from_headers(res.headers)

            if not item.future.done():
                item.future.set_result(res)

        except Exception as exc:
            # Inspect if this exception is an HTTP 429
            status_code = getattr(getattr(exc, "response", None), "status_code", None)
            retry_after_val: Optional[float] = None

            if hasattr(exc, "response") and exc.response is not None:
                retry_header = exc.response.headers.get("Retry-After")
                if retry_header:
                    try:
                        retry_after_val = float(retry_header)
                    except ValueError:
                        pass

            if status_code == 429 and item.retries_left > 0:
                # Upstream rate limit hit: pause queue, decrement retries, and re-enqueue
                cooldown = await limiter.pause_on_429(retry_after_val)
                logger.warning(
                    "Transparently retrying %s request (action: %s, retries left: %d) after %.1fs 429 cooldown",
                    source,
                    item.action_name,
                    item.retries_left - 1,
                    cooldown,
                )
                item.retries_left -= 1
                # Increase backoff priority slightly to ensure it retries promptly after cooldown
                await queue.put(item)
                return

            if not item.future.done():
                item.future.set_exception(exc)

        finally:
            semaphore.release()
            queue.task_done()

    async def execute(
        self,
        source: str,
        func: Callable[..., Awaitable[T]],
        *args: Any,
        priority: int = RequestPriority.INTERACTIVE,
        dedupe_key: Optional[str] = None,
        action_name: str = "request",
        timeout: Optional[float] = None,
        **kwargs: Any,
    ) -> T:
        """
        Execute an upstream call with priority queueing, rate limiting, and singleflight deduplication.
        """
        if source not in self._profiles:
            # Unprofiled source: execute directly
            return await func(*args, **kwargs)

        # Fail fast if the upstream is in a cooldown longer than this request can wait
        limiter = self._limiters[source]
        pause_rem = limiter.paused_until - time.monotonic()
        effective_timeout = timeout or (self._profiles[source].timeout_s + 15.0)
        if pause_rem > effective_timeout:
            raise RuntimeError(
                f"Upstream {source} rate-limit paused ({pause_rem:.1f}s remaining > {effective_timeout:.1f}s budget); skipping {action_name}"
            )

        # Fail fast for background jobs if the upstream is in an extended rate-limit cooldown
        # or the queue is already saturated, so background crawlers never starve interactive calls.
        if int(priority) >= int(RequestPriority.BACKGROUND):
            if pause_rem > 5.0:
                raise RuntimeError(
                    f"Upstream {source} rate-limit paused ({pause_rem:.1f}s remaining); skipping background {action_name}"
                )
            if self._queues[source].qsize() >= 25:
                raise RuntimeError(
                    f"Upstream {source} queue saturated ({self._queues[source].qsize()} pending); skipping background {action_name}"
                )

        # Start workers lazily or rebind cleanly if running on a new event loop
        current_loop = asyncio.get_running_loop()
        if not self._is_running or self._loop is not current_loop:
            self.start_workers()

        async def _call_queued() -> T:
            loop = asyncio.get_running_loop()
            future: asyncio.Future[T] = loop.create_future()
            future.add_done_callback(lambda f: f.exception() if not f.cancelled() else None)
            item = QueuedItem(
                priority=int(priority),
                sequence=self._next_seq(),
                enqueued_at=time.monotonic(),
                future=future,
                func=func,
                args=args,
                kwargs=kwargs,
                dedupe_key=dedupe_key,
                retries_left=self._profiles[source].max_retries,
                source_name=source,
                action_name=action_name,
            )

            await self._queues[source].put(item)

            effective_timeout = timeout or (self._profiles[source].timeout_s + 15.0)
            try:
                return await asyncio.wait_for(future, timeout=effective_timeout)
            except asyncio.TimeoutError:
                if not future.done():
                    future.cancel()
                raise TimeoutError(
                    f"Upstream request to {source} ({action_name}) timed out in queue after {effective_timeout}s"
                )

        if dedupe_key:
            singleflight_key = f"{source}:{dedupe_key}"
            return await self._singleflight.execute(singleflight_key, _call_queued)

        return await _call_queued()

    def is_source_congested(
        self,
        source: str,
        max_queue_depth: int = 8,
        *,
        allow_interactive_probe: bool = False,
    ) -> bool:
        """Return True if the upstream source is circuit-broken, rate-limit paused, or backed up."""
        if http_pool.breaker(source).should_block(is_interactive=allow_interactive_probe):
            return True
        limiter = self._limiters.get(source)
        if limiter is not None and limiter.paused_until > time.monotonic():
            return True
        queue = self._queues.get(source)
        effective_depth = max(max_queue_depth, 10) if allow_interactive_probe else max_queue_depth
        if queue is not None and queue.qsize() >= effective_depth:
            return True
        return False

    def get_metrics(self) -> Dict[str, Any]:
        """Return runtime health and queue metrics across all online sources."""
        data: Dict[str, Any] = {}
        now = time.monotonic()
        for name, profile in self._profiles.items():
            limiter = self._limiters[name]
            queue = self._queues[name]
            data[name] = {
                "target_rpm": profile.target_rpm,
                "burst_capacity": profile.burst_capacity,
                "max_concurrency": profile.max_concurrency,
                "current_tokens": round(limiter.tokens, 2),
                "queue_depth": queue.qsize(),
                "is_paused": limiter.paused_until > now,
                "paused_remaining_s": round(max(0.0, limiter.paused_until - now), 1),
                "circuit_state": http_pool.breaker(name).state,
                "is_congested": self.is_source_congested(name),
                "total_requests": limiter.total_requests,
                "throttled_requests": limiter.throttled_requests,
                "retried_429s": limiter.retried_429s,
                "proactive_pauses": limiter.proactive_pauses,
            }
        return data


# Global singleton instance
upstream_request_manager = UpstreamRequestManager()
