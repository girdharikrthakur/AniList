import asyncio
import json
import logging
import time
from collections import deque
from typing import Any, Awaitable, Callable, Optional, Tuple
from urllib.parse import urlparse, urlunparse
from app.config import settings

logger = logging.getLogger("anitrack.cache")


def redact_redis_url(url: str) -> str:
    """Redact user/password credentials from a Redis connection URI before logging."""
    try:
        parsed = urlparse(url)
        if not parsed.scheme or not parsed.netloc:
            return "[redacted-redis-url]"
        host = parsed.hostname or ""
        if ":" in host and not host.startswith("["):
            host = f"[{host}]"
        port = f":{parsed.port}" if parsed.port else ""
        if parsed.username or parsed.password:
            netloc = f"***@{host}{port}"
        else:
            netloc = f"{host}{port}"
        return urlunparse((parsed.scheme, netloc, parsed.path or "", "", "", ""))
    except Exception:
        return "[redacted-redis-url]"

try:
    import redis.asyncio as aioredis  # type: ignore
except ImportError:  # pragma: no cover - optional in lightweight local test venv
    aioredis = None  # type: ignore


class CacheService:
    """
    Unified distributed cache, singleflight stampede-guard, and rate-limiter.

    Uses Redis (`settings.REDIS_URL`) when available and automatically degrades to a
    process-local bounded TTL store in single-node/test environments without Redis.
    """

    def __init__(self, max_local_entries: int = 4096) -> None:
        self._redis: Any = None
        self._redis_url: Optional[str] = None
        self._enabled: bool = True
        self._key_prefix: str = "anitrack:"
        self._default_ttl: int = 300
        self._redis_init_attempted = False
        self._last_redis_retry_at: float = 0.0
        self._local_store: dict[str, Tuple[float, str]] = {}
        self._local_rate_windows: dict[str, deque[float]] = {}
        self._singleflight_locks: dict[str, asyncio.Lock] = {}
        self._seen_key_prefixes: set[str] = set()
        self._inflight_prefix_scans: set[str] = set()
        self._max_local_entries = max_local_entries
        self._hits = 0
        self._misses = 0
        self._start_time = time.monotonic()

    def _prefix_key(self, key: str) -> str:
        prefix = self._key_prefix or ""
        if not prefix or key.startswith(prefix):
            return key
        return f"{prefix}{key}"

    @property
    def hits(self) -> int:
        return self._hits

    @property
    def misses(self) -> int:
        return self._misses

    @property
    def effective_redis_url(self) -> Optional[str]:
        if self._redis_url is not None:
            return self._redis_url.strip() if self._redis_url else None
        return settings.REDIS_URL.strip() if settings.REDIS_URL else None

    @property
    def is_enabled(self) -> bool:
        return self._enabled

    @property
    def key_prefix(self) -> str:
        return self._key_prefix

    @property
    def default_ttl(self) -> int:
        return self._default_ttl

    async def is_connected(self) -> bool:
        client = await self._get_redis()
        if client is None:
            return False
        try:
            res = await client.ping()
            return bool(res)
        except Exception:
            return False

    async def reconfigure(
        self,
        redis_url: Optional[str],
        enabled: bool = True,
        key_prefix: str = "anitrack:",
        default_ttl: int = 300,
    ) -> bool:
        """Safely reconfigure and hot-reload the Redis connection pool."""
        await self.close()
        self._redis_url = redis_url
        self._enabled = enabled
        self._key_prefix = key_prefix if key_prefix is not None else "anitrack:"
        self._default_ttl = max(1, default_ttl)
        self._redis_init_attempted = False
        self._last_redis_retry_at = 0.0
        self._local_store.clear()
        self._singleflight_locks.clear()
        self._seen_key_prefixes.clear()
        self._inflight_prefix_scans.clear()
        if enabled and self.effective_redis_url:
            client = await self._get_redis()
            return client is not None
        return True

    async def _get_redis(self) -> Any:
        if not self._enabled:
            return None
        if self._redis is not None:
            return self._redis
        url = self.effective_redis_url
        if not url or aioredis is None:
            return None
        now = time.monotonic()
        if self._redis is None and (not self._redis_init_attempted or (now - self._last_redis_retry_at) >= 30.0):
            self._redis_init_attempted = True
            self._last_redis_retry_at = now
            try:
                client = aioredis.from_url(
                    url,
                    encoding="utf-8",
                    decode_responses=True,
                    socket_connect_timeout=2.0,
                    socket_timeout=2.0,
                    health_check_interval=30,
                )
                await client.ping()
                self._redis = client
                logger.info("Connected distributed Redis cache at %s", redact_redis_url(url))
            except Exception as exc:
                logger.warning("Redis unavailable (%s); using local cache fallback.", type(exc).__name__)
                self._redis = None
        return self._redis

    def _evict_if_needed(self) -> None:
        if len(self._local_store) < self._max_local_entries:
            return
        now = time.monotonic()
        expired = [k for k, (exp, _) in self._local_store.items() if exp <= now]
        for k in expired:
            self._local_store.pop(k, None)
        while len(self._local_store) >= self._max_local_entries:
            oldest_key = next(iter(self._local_store))
            self._local_store.pop(oldest_key, None)

    async def get_raw(self, key: str) -> Optional[str]:
        pkey = self._prefix_key(key)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                val = await redis_client.get(pkey)
                if val is not None:
                    self._hits += 1
                    return val
                self._misses += 1
                return None
            except Exception:
                pass

        entry = self._local_store.get(pkey)
        if entry is None:
            self._misses += 1
            return None
        expires_at, value = entry
        if expires_at <= time.monotonic():
            self._local_store.pop(pkey, None)
            self._misses += 1
            return None
        self._hits += 1
        return value

    def _record_prefix(self, key: str) -> None:
        if ":" in key:
            ns = key.split(":", 1)[0] + ":"
            self._seen_key_prefixes.add(ns)

    def has_seen_prefix(self, prefix: str) -> bool:
        pprefix = self._prefix_key(prefix)
        if any(k.startswith(pprefix) for k in self._local_store):
            return True
        return prefix in self._seen_key_prefixes or any(p.startswith(prefix) for p in self._seen_key_prefixes)

    async def set_raw(self, key: str, value: str, ttl_seconds: int = 60) -> None:
        self._record_prefix(key)
        pkey = self._prefix_key(key)
        ttl = max(1, ttl_seconds)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                await redis_client.set(pkey, value, ex=ttl)
                self._local_store.pop(pkey, None)
                return
            except Exception:
                pass

        self._evict_if_needed()
        self._local_store[pkey] = (time.monotonic() + ttl, value)

    async def set_nx(self, key: str, value: str, ttl_seconds: int = 60) -> bool:
        """Atomic set-if-not-exists. Returns True if key was set, False if it already existed."""
        pkey = self._prefix_key(key)
        ttl = max(1, ttl_seconds)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                res = await redis_client.set(pkey, value, ex=ttl, nx=True)
                return bool(res)
            except Exception:
                pass

        now = time.monotonic()
        entry = self._local_store.get(pkey)
        if entry is not None:
            expires_at, _ = entry
            if expires_at > now:
                return False
            self._local_store.pop(pkey, None)

        self._evict_if_needed()
        self._local_store[pkey] = (now + ttl, value)
        return True

    def set_raw_sync(self, key: str, value: str, ttl_seconds: int = 3600) -> None:
        """Fast non-blocking local write for sync SQLAlchemy hooks; schedules Redis sync."""
        self._record_prefix(key)
        pkey = self._prefix_key(key)
        ttl = max(1, ttl_seconds)
        if self._enabled and self._redis is not None:
            try:
                loop = asyncio.get_running_loop()
                loop.create_task(self.set_raw(key, value, ttl_seconds))
                return
            except RuntimeError:
                pass
        self._evict_if_needed()
        self._local_store[pkey] = (time.monotonic() + ttl, value)

    async def delete(self, *keys: str) -> None:
        if not keys:
            return
        pkeys = [self._prefix_key(k) for k in keys]
        for pkey in pkeys:
            self._local_store.pop(pkey, None)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                await redis_client.delete(*pkeys)
            except Exception:
                pass

    def delete_sync(self, *keys: str) -> None:
        if not keys:
            return
        for k in keys:
            self._local_store.pop(self._prefix_key(k), None)
        if self._enabled and self._redis is not None:
            try:
                loop = asyncio.get_running_loop()
                loop.create_task(self.delete(*keys))
            except RuntimeError:
                pass

    async def delete_prefix(self, prefix: str) -> None:
        """Evict all keys starting with prefix from process memory and Redis."""
        pprefix = self._prefix_key(prefix)
        matching = [k for k in list(self._local_store.keys()) if k.startswith(pprefix)]
        for k in matching:
            self._local_store.pop(k, None)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                cursor = 0
                while True:
                    cursor, keys = await redis_client.scan(cursor, match=f"{pprefix}*", count=200)
                    if keys:
                        await redis_client.delete(*keys)
                    if cursor == 0:
                        break
            except Exception:
                pass

    def delete_prefix_sync(self, prefix: str) -> None:
        """Thread-safe synchronous eviction of all keys starting with prefix (coalesces overlapping Redis SCANs)."""
        pprefix = self._prefix_key(prefix)
        matching = [k for k in list(self._local_store.keys()) if k.startswith(pprefix)]
        for k in matching:
            self._local_store.pop(k, None)
        if self._enabled and self._redis is not None:
            if pprefix in self._inflight_prefix_scans:
                return
            try:
                loop = asyncio.get_running_loop()
                self._inflight_prefix_scans.add(pprefix)
                task = loop.create_task(self.delete_prefix(prefix))
                task.add_done_callback(lambda _t, p=pprefix: self._inflight_prefix_scans.discard(p))
            except RuntimeError:
                self._inflight_prefix_scans.discard(pprefix)

    async def get_json(self, key: str) -> Optional[Any]:
        raw = await self.get_raw(key)
        if raw is None:
            return None
        try:
            return json.loads(raw)
        except Exception:
            return None

    async def set_json(self, key: str, value: Any, ttl_seconds: int = 60) -> None:
        await self.set_raw(
            key,
            json.dumps(value, default=str, separators=(",", ":")),
            ttl_seconds=ttl_seconds,
        )

    _RATE_LIMIT_LUA = """
    local current = redis.call("INCR", KEYS[1])
    if current == 1 then
        redis.call("EXPIRE", KEYS[1], tonumber(ARGV[1]))
        return {current, tonumber(ARGV[1])}
    end
    local ttl = redis.call("TTL", KEYS[1])
    if ttl < 0 then
        redis.call("EXPIRE", KEYS[1], tonumber(ARGV[1]))
        ttl = tonumber(ARGV[1])
    end
    return {current, ttl}
    """

    async def get_or_set_singleflight(
        self,
        key: str,
        ttl_seconds: int,
        factory: Callable[[], Awaitable[Any]],
    ) -> Any:
        """Fetch cached JSON or coalesce concurrent misses into a single origin compute."""
        cached = await self.get_json(key)
        if cached is not None:
            return cached

        pkey = self._prefix_key(key)
        lock = self._singleflight_locks.setdefault(pkey, asyncio.Lock())
        async with lock:
            cached_after_wait = await self.get_json(key)
            if cached_after_wait is not None:
                return cached_after_wait
            fresh = await factory()
            if fresh is not None:
                await self.set_json(key, fresh, ttl_seconds=ttl_seconds)
            if len(self._singleflight_locks) > 4096:
                idle_keys = [k for k, lk in self._singleflight_locks.items() if k != pkey and not lk.locked()]
                for k in idle_keys[:2048]:
                    self._singleflight_locks.pop(k, None)
            return fresh

    async def check_rate_limit(
        self,
        key: str,
        limit: int,
        window_seconds: int = 60,
    ) -> Tuple[bool, int, int]:
        """
        Sliding/fixed window rate limit check.
        Returns (allowed, remaining, retry_after_seconds).
        """
        pkey = self._prefix_key(key)
        redis_client = await self._get_redis()
        if redis_client is not None:
            try:
                res = await redis_client.eval(self._RATE_LIMIT_LUA, 1, pkey, int(window_seconds))
                count, ttl = int(res[0]), int(res[1])
                remaining = max(0, limit - count)
                return count <= limit, remaining, max(1, ttl)
            except AttributeError:
                try:
                    pipe = redis_client.pipeline()
                    pipe.incr(pkey)
                    pipe.ttl(pkey)
                    count, ttl = await pipe.execute()
                    if ttl is None or ttl < 0:
                        await redis_client.expire(pkey, window_seconds)
                        ttl = window_seconds
                    remaining = max(0, limit - int(count))
                    return int(count) <= limit, remaining, max(1, int(ttl))
                except Exception:
                    pass
            except Exception:
                pass

        now = time.monotonic()
        bucket = self._local_rate_windows.setdefault(pkey, deque())
        cutoff = now - window_seconds
        while bucket and bucket[0] <= cutoff:
            bucket.popleft()
        if len(bucket) >= limit:
            retry_after = max(1, int(bucket[0] + window_seconds - now))
            return False, 0, retry_after
        bucket.append(now)
        if len(self._local_rate_windows) > 8192:
            stale_keys = [k for k, win in self._local_rate_windows.items() if not win or win[-1] <= cutoff]
            for k in stale_keys:
                self._local_rate_windows.pop(k, None)
            if len(self._local_rate_windows) > 8192:
                keys_to_pop = list(self._local_rate_windows.keys())[:1024]
                for k in keys_to_pop:
                    self._local_rate_windows.pop(k, None)
        return True, max(0, limit - len(bucket)), window_seconds

    def clear_local_rate_limits(self) -> None:
        self._local_rate_windows.clear()

    async def test_connection(self, candidate_url: Optional[str] = None) -> dict:
        """Execute a 4-phase non-destructive probe to test Redis connectivity and throughput."""
        url = candidate_url.strip() if candidate_url else self.effective_redis_url
        if not url:
            return {
                "success": False,
                "latency_ms": None,
                "server_version": None,
                "used_memory_human": None,
                "connected_clients": None,
                "read_write_verified": False,
                "message": "No Redis connection URL provided.",
                "error_detail": "Please enter a valid redis:// or rediss:// connection string.",
            }
        if aioredis is None:
            return {
                "success": False,
                "latency_ms": None,
                "server_version": None,
                "used_memory_human": None,
                "connected_clients": None,
                "read_write_verified": False,
                "message": "redis-py dependency is not installed in the backend environment.",
                "error_detail": "Install redis with: pip install redis",
            }

        probe_client = None
        try:
            probe_client = aioredis.from_url(
                url,
                encoding="utf-8",
                decode_responses=True,
                socket_connect_timeout=3.0,
                socket_timeout=3.0,
            )
            # Phase 1: Ping & measure latency
            t0 = time.monotonic()
            pong = await probe_client.ping()
            latency_ms = (time.monotonic() - t0) * 1000.0
            if not pong:
                raise RuntimeError("Redis PING did not return PONG")

            # Phase 2: Read / Write / Delete verification
            probe_key = f"{self._key_prefix}probe:{int(time.time())}"
            probe_value = f"probe_{time.monotonic()}"
            await probe_client.set(probe_key, probe_value, ex=15)
            read_back = await probe_client.get(probe_key)
            if read_back != probe_value:
                raise RuntimeError(f"Read-after-write mismatch: expected '{probe_value}', got '{read_back}'")
            await probe_client.delete(probe_key)

            # Phase 3: Server metadata inspection
            info_server = {}
            info_memory = {}
            info_clients = {}
            try:
                info_server = await probe_client.info("server")
                info_memory = await probe_client.info("memory")
                info_clients = await probe_client.info("clients")
            except Exception:
                pass

            version = str(info_server.get("redis_version") or "unknown")
            used_mem = str(info_memory.get("used_memory_human") or "N/A")
            clients = int(info_clients.get("connected_clients") or 1)

            return {
                "success": True,
                "latency_ms": round(latency_ms, 2),
                "server_version": version,
                "used_memory_human": used_mem,
                "connected_clients": clients,
                "read_write_verified": True,
                "message": f"Connection verified. Redis v{version} responded in {round(latency_ms, 1)}ms with full write/read/delete cycle confirmed.",
                "error_detail": None,
            }
        except Exception as exc:
            logger.error("Redis connection probe failed for %s: %s", redact_redis_url(url), type(exc).__name__)
            err_str = str(exc)
            if "auth" in err_str.lower() or "password" in err_str.lower() or "noauth" in err_str.lower():
                clean_detail = "Authentication failed. Verify Redis username and password."
            elif "timed out" in err_str.lower() or "timeout" in err_str.lower():
                clean_detail = "Connection timed out. Verify Redis host address and firewall rules."
            elif "refused" in err_str.lower():
                clean_detail = "Connection refused. Verify that Redis service is running on the target port."
            else:
                clean_detail = "Unable to establish connection to Redis server."
            return {
                "success": False,
                "latency_ms": None,
                "server_version": None,
                "used_memory_human": None,
                "connected_clients": None,
                "read_write_verified": False,
                "message": "Failed to connect to Redis server.",
                "error_detail": clean_detail,
            }
        finally:
            if probe_client is not None:
                try:
                    await probe_client.aclose()
                except Exception:
                    pass

    async def get_stats(self) -> dict:
        total_requests = self._hits + self._misses
        hit_ratio = (self._hits / total_requests * 100.0) if total_requests > 0 else 0.0

        client = await self._get_redis()
        if client is not None:
            try:
                info_server = await client.info("server")
                info_memory = await client.info("memory")
                info_stats = await client.info("stats")

                uptime_days = float(info_server.get("uptime_in_days", 0))
                used_memory_human = str(info_memory.get("used_memory_human", "N/A"))
                version = str(info_server.get("redis_version", "unknown"))

                total_keys = 0
                try:
                    if self._key_prefix:
                        cursor = 0
                        while True:
                            cursor, batch = await client.scan(cursor, match=f"{self._key_prefix}*", count=500)
                            total_keys += len(batch)
                            if cursor == 0 or total_keys >= 50000:
                                break
                    else:
                        total_keys = int(await client.dbsize())
                except Exception:
                    pass

                r_hits = int(info_stats.get("keyspace_hits", self._hits))
                r_misses = int(info_stats.get("keyspace_misses", self._misses))
                r_total = r_hits + r_misses
                if r_total > 0:
                    hit_ratio = (r_hits / r_total) * 100.0

                return {
                    "connected": True,
                    "engine": "redis",
                    "server_version": version,
                    "uptime_days": round(uptime_days, 1),
                    "used_memory_human": used_memory_human,
                    "total_keys": total_keys,
                    "hits": r_hits,
                    "misses": r_misses,
                    "hit_ratio_percent": round(hit_ratio, 1),
                }
            except Exception as exc:
                logger.warning("Error fetching Redis stats: %s", exc)

        uptime_days = (time.monotonic() - self._start_time) / 86400.0
        return {
            "connected": False,
            "engine": "in_memory_fallback",
            "server_version": "Local-Memory-TTL",
            "uptime_days": round(uptime_days, 2),
            "used_memory_human": f"{round(len(self._local_store) * 0.5, 1)} KB (est)",
            "total_keys": len(self._local_store),
            "hits": self._hits,
            "misses": self._misses,
            "hit_ratio_percent": round(hit_ratio, 1),
        }

    async def close(self) -> None:
        if self._redis is not None:
            try:
                await self._redis.aclose()
            except Exception:
                pass
            self._redis = None


cache_service = CacheService()
