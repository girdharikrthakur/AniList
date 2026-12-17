"""Redis-backed & PostgreSQL/SQLite-persistent distributed security state store.

Shares IP quarantine bans, sliding brute-force counters, security incidents, threat actors,
and auto-quarantine rules cleanly across multi-worker Uvicorn processes while degrading
gracefully to worker-local memory when Redis is disabled or temporarily unreachable.
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timezone
import json
import logging
import time
from typing import Any, Coroutine, Dict, List, Optional, Tuple

from app.config import settings

logger = logging.getLogger("anitrack.security_store")

try:
    import redis  # type: ignore
except ImportError:  # pragma: no cover - optional fallback
    redis = None  # type: ignore


def _utc_now() -> datetime:
    from app.core.time_utils import utc_now

    return utc_now()


class SecurityDistributedStore:
    """Thin fault-tolerant Redis + async DB persistence adapter for SecurityMonitorService."""

    _sync_redis: Any = None
    _last_connect_attempt: float = 0.0
    _retry_cooldown_seconds: float = 3.0
    _prefix: str = "anitrack:sec:"

    @classmethod
    def _effective_redis_url(cls) -> Optional[str]:
        from app.core.cache import cache_service

        if not cache_service.is_enabled:
            return None
        url = cache_service.effective_redis_url or settings.REDIS_URL
        return url.strip() if url and url.strip() else None

    @classmethod
    def set_test_redis_client(cls, client: Any) -> None:
        """Allow isolated multi-worker unit tests to inject a synchronous Redis/fake client."""
        cls._sync_redis = client
        cls._last_connect_attempt = time.monotonic()

    @classmethod
    def get_redis_client(cls) -> Any:
        """Return a short-timeout synchronous Redis client, or None if disabled/unavailable."""
        url = cls._effective_redis_url()
        if cls._sync_redis is not None:
            return cls._sync_redis
        if not url or redis is None:
            return None
        now = time.monotonic()
        if (now - cls._last_connect_attempt) < cls._retry_cooldown_seconds:
            return None
        cls._last_connect_attempt = now
        try:
            client = redis.Redis.from_url(
                url,
                decode_responses=True,
                socket_timeout=0.35,
                socket_connect_timeout=0.35,
                retry_on_timeout=False,
            )
            client.ping()
            cls._sync_redis = client
            return cls._sync_redis
        except Exception as exc:
            logger.debug("Sync Redis security store unavailable: %s", type(exc).__name__)
            cls._sync_redis = None
            return None

    @classmethod
    def reset_connection(cls) -> None:
        if cls._sync_redis is not None:
            try:
                close_fn = getattr(cls._sync_redis, "close", None)
                if callable(close_fn):
                    close_fn()
            except Exception:
                pass
            cls._sync_redis = None
        cls._last_connect_attempt = 0.0

    @classmethod
    def _k(cls, suffix: str) -> str:
        return f"{cls._prefix}{suffix}"

    # ------------------------------------------------------------------
    # IP Quarantine Jail (Cross-Worker Redis + Async DB Persistence)
    # ------------------------------------------------------------------

    @classmethod
    def check_quarantined_redis(cls, clean_ip: str) -> Optional[bool]:
        """Return True/False when Redis has authoritative state, or None to fall back locally."""
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            val = client.get(cls._k(f"q:{clean_ip}"))
            if val == "1":
                return True
            if val == "0":
                return False
            return False
        except Exception as exc:
            logger.debug("Redis quarantine read failed: %s", type(exc).__name__)
            return None

    @classmethod
    def set_quarantined_redis(
        cls,
        clean_ip: str,
        ttl_seconds: Optional[int] = 86400,
    ) -> bool:
        client = cls.get_redis_client()
        if client is None:
            return False
        try:
            key = cls._k(f"q:{clean_ip}")
            set_key = cls._k("qset")
            if ttl_seconds and ttl_seconds > 0:
                client.set(key, "1", ex=int(ttl_seconds))
            else:
                client.set(key, "1")
            client.sadd(set_key, clean_ip)
            return True
        except Exception as exc:
            logger.debug("Redis quarantine write failed: %s", type(exc).__name__)
            return False

    @classmethod
    def clear_quarantined_redis(cls, clean_ip: str) -> bool:
        client = cls.get_redis_client()
        if client is None:
            return False
        try:
            client.set(cls._k(f"q:{clean_ip}"), "0", ex=60)
            client.srem(cls._k("qset"), clean_ip)
            return True
        except Exception as exc:
            logger.debug("Redis quarantine delete failed: %s", type(exc).__name__)
            return False

    @classmethod
    def count_quarantined_redis(cls) -> Optional[int]:
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            members = list(client.smembers(cls._k("qset")) or [])
            active = 0
            for ip in members:
                if client.get(cls._k(f"q:{ip}")) == "1":
                    active += 1
                else:
                    client.srem(cls._k("qset"), ip)
            return active
        except Exception:
            return None

    # ------------------------------------------------------------------
    # Distributed Sliding Counters & Policy Config
    # ------------------------------------------------------------------

    @classmethod
    def incr_window_counter(cls, bucket: str, client_ip: str, window_seconds: int = 60) -> Optional[int]:
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            key = cls._k(f"cnt:{bucket}:{client_ip}")
            pipe = client.pipeline()
            pipe.incr(key)
            pipe.expire(key, max(1, int(window_seconds)), nx=True)
            res = pipe.execute()
            return int(res[0]) if res else None
        except Exception:
            return None

    @classmethod
    def save_auto_quarantine_config(cls, enabled: bool, threshold: int) -> None:
        client = cls.get_redis_client()
        if client is None:
            return
        try:
            client.set(
                cls._k("autoq"),
                json.dumps({"enabled": bool(enabled), "threshold": int(threshold)}),
            )
        except Exception:
            pass

    @classmethod
    def load_auto_quarantine_config(cls) -> Optional[Tuple[bool, int]]:
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            raw = client.get(cls._k("autoq"))
            if not raw:
                return None
            parsed = json.loads(raw)
            return bool(parsed.get("enabled", True)), int(parsed.get("threshold", 80))
        except Exception:
            return None

    # ------------------------------------------------------------------
    # Distributed Incidents & Threat Actors Replication via Redis
    # ------------------------------------------------------------------

    @classmethod
    def upsert_incident_redis(cls, incident_dict: Dict[str, Any]) -> None:
        client = cls.get_redis_client()
        if client is None:
            return
        try:
            inc_id = str(incident_dict["id"])
            client.hset(cls._k("incidents_map"), inc_id, json.dumps(incident_dict, default=str))
            score = float(time.time())
            client.zadd(cls._k("incidents_idx"), {inc_id: score})
            total = int(client.zcard(cls._k("incidents_idx")) or 0)
            if total > 200:
                stale = client.zrange(cls._k("incidents_idx"), 0, total - 201)
                if stale:
                    client.zrem(cls._k("incidents_idx"), *stale)
                    client.hdel(cls._k("incidents_map"), *stale)
        except Exception:
            pass

    @classmethod
    def list_incidents_redis(cls) -> Optional[List[Dict[str, Any]]]:
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            ids = list(client.zrevrange(cls._k("incidents_idx"), 0, 199) or [])
            if not ids:
                return []
            raw_vals = client.hmget(cls._k("incidents_map"), ids)
            results: List[Dict[str, Any]] = []
            for raw in raw_vals:
                if raw:
                    try:
                        results.append(json.loads(raw))
                    except Exception:
                        continue
            return results
        except Exception:
            return None

    @classmethod
    def upsert_threat_actor_redis(cls, actor_dict: Dict[str, Any]) -> None:
        client = cls.get_redis_client()
        if client is None:
            return
        try:
            ip = str(actor_dict["ip"])
            client.hset(cls._k("actors_map"), ip, json.dumps(actor_dict, default=str))
        except Exception:
            pass

    @classmethod
    def list_threat_actors_redis(cls) -> Optional[List[Dict[str, Any]]]:
        client = cls.get_redis_client()
        if client is None:
            return None
        try:
            raw_map = client.hgetall(cls._k("actors_map")) or {}
            out: List[Dict[str, Any]] = []
            for raw in raw_map.values():
                try:
                    out.append(json.loads(raw))
                except Exception:
                    continue
            return out
        except Exception:
            return None

    @classmethod
    def reset_redis_state(cls) -> None:
        client = cls.get_redis_client()
        if client is None:
            return
        try:
            keys = list(client.scan_iter(match=f"{cls._prefix}*"))
            if keys:
                client.delete(*keys)
        except Exception:
            pass

    # ------------------------------------------------------------------
    # Async PostgreSQL/SQLite Database Persistence Bridge
    # ------------------------------------------------------------------

    @classmethod
    def schedule_async(cls, coro: Coroutine[Any, Any, Any]) -> None:
        """Schedule DB persistence safely in runtime loops; explicit async handlers handle test DB writes."""
        if settings.APP_ENV.lower() == "test":
            coro.close()
            return
        try:
            loop = asyncio.get_running_loop()
            loop.create_task(coro)
        except RuntimeError:
            # No running event loop (e.g. pure synchronous script): avoid unawaited coroutine warning
            coro.close()

    @classmethod
    async def persist_quarantine_async(
        cls,
        ip_address: str,
        reason: str,
        quarantined_by: str,
        expires_at: Optional[datetime],
        is_active: bool = True,
    ) -> None:
        from sqlalchemy import select
        from app.db.database import async_session_factory
        from app.models.security import SecurityIpQuarantine

        try:
            async with async_session_factory() as db:
                row = (
                    await db.execute(
                        select(SecurityIpQuarantine).where(SecurityIpQuarantine.ip_address == ip_address)
                    )
                ).scalar_one_or_none()
                now_dt = _utc_now()
                if row is None:
                    row = SecurityIpQuarantine(
                        ip_address=ip_address,
                        reason=reason[:300],
                        quarantined_by=quarantined_by[:120],
                        is_active=is_active,
                        expires_at=expires_at,
                        created_at=now_dt,
                        updated_at=now_dt,
                    )
                    db.add(row)
                else:
                    row.reason = reason[:300]
                    row.quarantined_by = quarantined_by[:120]
                    row.is_active = is_active
                    row.expires_at = expires_at
                    row.updated_at = now_dt
                await db.commit()
        except Exception as exc:
            logger.debug("Failed persisting quarantine for %s: %s", ip_address, exc)

    @classmethod
    async def persist_incident_async(cls, incident_dict: Dict[str, Any]) -> None:
        from sqlalchemy import select
        from app.db.database import async_session_factory
        from app.models.security import SecurityIncidentRecord

        try:
            async with async_session_factory() as db:
                inc_id = str(incident_dict["id"])
                row = (
                    await db.execute(
                        select(SecurityIncidentRecord).where(SecurityIncidentRecord.id == inc_id)
                    )
                ).scalar_one_or_none()
                flow_json = json.dumps(incident_dict.get("attack_flow", []), default=str)
                now_dt = _utc_now()
                if row is None:
                    detected_raw = incident_dict.get("detected_at")
                    if isinstance(detected_raw, str):
                        try:
                            detected_dt = datetime.fromisoformat(detected_raw.replace("Z", "+00:00"))
                        except Exception:
                            detected_dt = now_dt
                    elif isinstance(detected_raw, datetime):
                        detected_dt = detected_raw
                    else:
                        detected_dt = now_dt
                    row = SecurityIncidentRecord(
                        id=inc_id,
                        title=str(incident_dict.get("title", "Security Incident"))[:240],
                        severity=str(incident_dict.get("severity", "HIGH"))[:20],
                        threat_type=str(incident_dict.get("threat_type", "ANOMALY"))[:64],
                        source_ip=str(incident_dict.get("source_ip", "0.0.0.0"))[:64],
                        location_hint=(str(incident_dict.get("location_hint") or ""))[:240] or None,
                        target_endpoint=str(incident_dict.get("target_endpoint", "/"))[:240],
                        status=str(incident_dict.get("status", "CONTAINED"))[:32],
                        is_quarantined=bool(incident_dict.get("is_quarantined", False)),
                        threat_score=float(incident_dict.get("threat_score", 0.0)),
                        attack_flow_json=flow_json,
                        detected_at=detected_dt,
                        updated_at=now_dt,
                    )
                    db.add(row)
                else:
                    row.status = str(incident_dict.get("status", row.status))[:32]
                    row.is_quarantined = bool(incident_dict.get("is_quarantined", row.is_quarantined))
                    row.attack_flow_json = flow_json
                    row.updated_at = now_dt
                await db.commit()
        except Exception as exc:
            logger.debug("Failed persisting security incident: %s", exc)

    @classmethod
    async def load_persisted_quarantines_async(cls) -> List[Tuple[str, Optional[float]]]:
        """Load active non-expired IP quarantines from DB for startup warming / fallback."""
        from sqlalchemy import or_, select
        from app.db.database import async_session_factory
        from app.models.security import SecurityIpQuarantine

        now_dt = _utc_now()
        results: List[Tuple[str, Optional[float]]] = []
        try:
            async with async_session_factory() as db:
                rows = (
                    await db.execute(
                        select(SecurityIpQuarantine).where(
                            SecurityIpQuarantine.is_active.is_(True),
                            or_(
                                SecurityIpQuarantine.expires_at.is_(None),
                                SecurityIpQuarantine.expires_at > now_dt,
                            ),
                        )
                    )
                ).scalars().all()
                for r in rows:
                    ttl_rem: Optional[int] = None
                    exp_ts: Optional[float] = None
                    if r.expires_at is not None:
                        exp_aware = (
                            r.expires_at
                            if r.expires_at.tzinfo is not None
                            else r.expires_at.replace(tzinfo=timezone.utc)
                        )
                        ttl_rem = max(1, int((exp_aware - now_dt).total_seconds()))
                        exp_ts = exp_aware.timestamp()
                    cls.set_quarantined_redis(r.ip_address, ttl_seconds=ttl_rem)
                    results.append((r.ip_address, exp_ts))
        except Exception as exc:
            logger.debug("Quarantine warmup skipped: %s", exc)
        return results
