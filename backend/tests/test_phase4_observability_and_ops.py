"""Phase 4 verification gates: CI, health/readiness probes, observability, distributed Redis state, backups & deployment hardening."""
from __future__ import annotations

import asyncio
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import shutil
import threading
import uuid
import yaml

import pytest
from fastapi import HTTPException
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, text

from app.auth.jwt import create_access_token
from app.config import settings
from app.core.cache import cache_service
from app.core.logging_config import UTCJsonFormatter, setup_logging
from app.core.metrics import metrics_registry
from app.core.observability import request_id_ctx, sanitize_request_id, sentry_before_send
import app.db.database as db_mod
from app.main import app
from app.models.security import SecurityIpQuarantine
from app.models.user import User
from app.services.backup_service import BackupService
from app.services.security_distributed_store import SecurityDistributedStore
from app.services.security_monitor_service import SecurityMonitorService
from app.services.watch_party_ws_manager import WatchPartyConnectionManager


class _FakeSyncPipeline:
    def __init__(self, redis_client: "_FakeSyncRedis") -> None:
        self._r = redis_client
        self._ops: list = []

    def incr(self, key: str):
        self._ops.append(("incr", key))
        return self

    def expire(self, key: str, ttl: int, nx: bool = False):
        self._ops.append(("expire", key, ttl, nx))
        return self

    def execute(self):
        out = []
        for op in self._ops:
            if op[0] == "incr":
                out.append(self._r.incr(op[1]))
            elif op[0] == "expire":
                out.append(self._r.expire(op[1], op[2], nx=op[3]))
        return out


class _FakeSyncRedis:
    """Thread-safe in-memory sync Redis test double simulating cross-worker shared state."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._kv: dict[str, str] = {}
        self._sets: dict[str, set[str]] = {}
        self._hashes: dict[str, dict[str, str]] = {}
        self._zsets: dict[str, dict[str, float]] = {}
        self._exp: dict[str, float] = {}

    def _evict_if_expired(self, key: str) -> None:
        import time

        exp = self._exp.get(key)
        if exp is not None and time.monotonic() >= exp:
            self._kv.pop(key, None)
            self._exp.pop(key, None)

    def ping(self) -> bool:
        return True

    def get(self, key: str):
        with self._lock:
            self._evict_if_expired(key)
            return self._kv.get(key)

    def set(self, key: str, val: str, ex: int | None = None) -> bool:
        import time

        with self._lock:
            self._kv[key] = str(val)
            if ex is not None:
                self._exp[key] = time.monotonic() + int(ex)
            else:
                self._exp.pop(key, None)
            return True

    def incr(self, key: str) -> int:
        with self._lock:
            self._evict_if_expired(key)
            cur = int(self._kv.get(key, "0")) + 1
            self._kv[key] = str(cur)
            return cur

    def expire(self, key: str, ttl: int, nx: bool = False) -> bool:
        import time

        with self._lock:
            if nx and key in self._exp:
                return False
            self._exp[key] = time.monotonic() + int(ttl)
            return True

    def pipeline(self) -> _FakeSyncPipeline:
        return _FakeSyncPipeline(self)

    def sadd(self, key: str, member: str) -> int:
        with self._lock:
            s = self._sets.setdefault(key, set())
            before = len(s)
            s.add(member)
            return len(s) - before

    def srem(self, key: str, member: str) -> int:
        with self._lock:
            s = self._sets.get(key, set())
            if member in s:
                s.remove(member)
                return 1
            return 0

    def smembers(self, key: str) -> set[str]:
        with self._lock:
            return set(self._sets.get(key, set()))

    def hset(self, key: str, field: str, val: str) -> int:
        with self._lock:
            h = self._hashes.setdefault(key, {})
            is_new = field not in h
            h[field] = str(val)
            return 1 if is_new else 0

    def hgetall(self, key: str) -> dict[str, str]:
        with self._lock:
            return dict(self._hashes.get(key, {}))

    def hmget(self, key: str, fields: list[str]) -> list[str | None]:
        with self._lock:
            h = self._hashes.get(key, {})
            return [h.get(f) for f in fields]

    def hdel(self, key: str, *fields: str) -> int:
        with self._lock:
            h = self._hashes.get(key, {})
            n = 0
            for f in fields:
                if f in h:
                    del h[f]
                    n += 1
            return n

    def zadd(self, key: str, mapping: dict[str, float]) -> int:
        with self._lock:
            z = self._zsets.setdefault(key, {})
            added = 0
            for k, v in mapping.items():
                if k not in z:
                    added += 1
                z[k] = float(v)
            return added

    def zcard(self, key: str) -> int:
        with self._lock:
            return len(self._zsets.get(key, {}))

    def zrange(self, key: str, start: int, stop: int) -> list[str]:
        with self._lock:
            items = sorted(self._zsets.get(key, {}).items(), key=lambda kv: kv[1])
            end = None if stop == -1 else stop + 1
            return [k for k, _ in items[start:end]]

    def zrevrange(self, key: str, start: int, stop: int) -> list[str]:
        with self._lock:
            items = sorted(self._zsets.get(key, {}).items(), key=lambda kv: kv[1], reverse=True)
            end = None if stop == -1 else stop + 1
            return [k for k, _ in items[start:end]]

    def zrem(self, key: str, *members: str) -> int:
        with self._lock:
            z = self._zsets.get(key, {})
            n = 0
            for m in members:
                if m in z:
                    del z[m]
                    n += 1
            return n

    def scan_iter(self, match: str = "*"):
        prefix = match.rstrip("*")
        with self._lock:
            keys = set(self._kv) | set(self._sets) | set(self._hashes) | set(self._zsets)
            return [k for k in keys if k.startswith(prefix)]

    def delete(self, *keys: str) -> int:
        with self._lock:
            n = 0
            for k in keys:
                self._kv.pop(k, None)
                self._sets.pop(k, None)
                self._hashes.pop(k, None)
                self._zsets.pop(k, None)
                self._exp.pop(k, None)
                n += 1
            return n

    def close(self) -> None:
        return None


@pytest.mark.asyncio
async def test_health_truthfulness_and_ready_503_fault_injection(monkeypatch):
    """Verify /health stays lightweight with truthful cache state and /ready returns 503 on DB, Redis, or migration faults."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Baseline healthy local fallback
        resp = await client.get("/health")
        assert resp.status_code == 200
        hdata = resp.json()
        assert hdata["status"] == "healthy"
        assert hdata["components"]["cache"] == "in_memory_fallback"

        ready_ok = await client.get("/ready")
        assert ready_ok.status_code == 200
        assert ready_ok.json()["traffic_enabled"] is True

        # 2. Fault injection: unreachable configured Redis -> /health degraded (still 200), /ready 503
        monkeypatch.setattr(cache_service, "_redis_url", "redis://127.0.0.1:59999/0")
        monkeypatch.setattr(cache_service, "_redis", None)
        h_deg = await client.get("/health")
        assert h_deg.status_code == 200
        assert h_deg.json()["components"]["cache"] == "degraded"

        r_red = await client.get("/ready")
        assert r_red.status_code == 503
        assert r_red.json()["traffic_enabled"] is False
        assert r_red.json()["checks"]["redis"] == "unreachable"

        monkeypatch.setattr(cache_service, "_redis_url", None)

        # 3. Fault injection: lagging alembic_version table -> /ready returns 503 behind_head
        async with db_mod.async_engine.begin() as conn:
            await conn.execute(text("CREATE TABLE IF NOT EXISTS alembic_version (version_num VARCHAR(32) NOT NULL)"))
            await conn.execute(text("DELETE FROM alembic_version"))
            await conn.execute(text("INSERT INTO alembic_version (version_num) VALUES ('0000_stale_rev')"))
        try:
            r_mig = await client.get("/ready")
            assert r_mig.status_code == 503
            assert r_mig.json()["checks"]["migrations"] == "behind_head"
        finally:
            async with db_mod.async_engine.begin() as conn:
                await conn.execute(text("DROP TABLE IF EXISTS alembic_version"))

        # 4. Fault injection: primary DB down -> /ready returns 503
        class _BrokenSessionCtx:
            async def __aenter__(self):
                raise RuntimeError("Simulated DB outage")

            async def __aexit__(self, *args):
                return False

        monkeypatch.setattr(db_mod, "async_session_factory", lambda: _BrokenSessionCtx())
        r_db = await client.get("/ready")
        assert r_db.status_code == 503
        assert r_db.json()["checks"]["database"] == "unreachable"


@pytest.mark.asyncio
async def test_observability_request_id_json_logging_scrubbing_and_prometheus(monkeypatch):
    """Verify sanitized X-Request-ID, UTC JSON logs, PII/auth scrubbing, no fake X-Cache, and bounded route histograms."""
    SecurityMonitorService.reset_state()
    metrics_registry.reset()
    setup_logging()

    # Capture structured JSON log output via UTCJsonFormatter directly with ContextVar active
    log_stream = io.StringIO()
    import logging

    test_logger = logging.getLogger("anitrack.phase4_test")
    handler = logging.StreamHandler(log_stream)
    handler.setFormatter(UTCJsonFormatter())
    test_logger.setLevel(logging.INFO)
    test_logger.addHandler(handler)
    tok = request_id_ctx.set("req_corr_1234")
    try:
        test_logger.info("Auth attempt Authorization: Bearer topsecret.jwt.token password=MySecret99")
    finally:
        request_id_ctx.reset(tok)
        test_logger.removeHandler(handler)

    log_json = json.loads(log_stream.getvalue().strip())
    assert log_json["timestamp"].endswith("Z")
    assert log_json["request_id"] == "req_corr_1234"
    assert "topsecret.jwt.token" not in log_json["message"]
    assert "MySecret99" not in log_json["message"]

    # Validate X-Request-ID injection rejection
    assert sanitize_request_id("bad\r\ninjection") != "bad\r\ninjection"
    assert sanitize_request_id("req_valid_123") == "req_valid_123"

    # Verify Sentry before_send scrubs secrets
    scrubbed_event = sentry_before_send(
        {
            "request": {
                "headers": {"authorization": "Bearer super_secret_tok", "cookie": "sid=abc", "user-agent": "AniTrack"},
                "data": {"username": "alice", "password": "MyPassword!1", "token": "secret123"},
            }
        }
    )
    assert scrubbed_event["request"]["headers"]["authorization"] == "[REDACTED]"
    assert scrubbed_event["request"]["headers"]["cookie"] == "[REDACTED]"
    assert scrubbed_event["request"]["headers"]["user-agent"] == "AniTrack"
    assert scrubbed_event["request"]["data"]["password"] == "[REDACTED]"
    assert scrubbed_event["request"]["data"]["token"] == "[REDACTED]"
    assert scrubbed_event["request"]["data"]["username"] == "alice"

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Request with malformed X-Request-ID & secret credentials
        resp = await client.post(
            "/api/v1/auth/login?token=qs_super_secret",
            headers={
                "X-Request-ID": "bad\nrequest id",
                "Authorization": "Bearer secret_header_jwt",
                "Cookie": "session=secret_cookie_val",
                "X-Metrics-Token": "secret_metrics_tok",
            },
            json={"email": "nobody@anitrack.local", "password": "SuperSecretLoginPass123!"},
        )
        assert "bad\nrequest id" != resp.headers.get("X-Request-ID")
        assert sanitize_request_id(resp.headers.get("X-Request-ID")) == resp.headers.get("X-Request-ID")
        # Middleware must never forge X-Cache: HIT
        assert "x-cache" not in {k.lower() for k in resp.headers.keys()}

        # Verify query buffer & incident evidence never leak secrets
        with SecurityMonitorService._lock:
            buf_items = list(SecurityMonitorService._query_buffer)
        assert buf_items
        latest = buf_items[-1]
        assert latest.query_params.get("token") == "[REDACTED]"

        # 2. Hit dynamic anime route & arbitrary 404 route to test Prometheus cardinality bounds
        await client.get("/api/v1/anime/not-an-id")
        await client.get("/api/v1/totally-unknown-probe/random-id-987654321")

        metrics_resp = await client.get("/metrics")
        assert metrics_resp.status_code == 200
        prom_text = metrics_resp.text
        assert "anitrack_http_request_duration_ms_bucket{" in prom_text
        assert "anitrack_http_request_duration_ms_count{" in prom_text
        assert "anitrack_http_request_duration_ms_sum{" in prom_text
        assert 'route="/api/v1/anime/{id}"' in prom_text
        assert 'route="/{unmatched}"' in prom_text
        assert "totally-unknown-probe" not in prom_text

    # Verify prometheus_client multiprocess collector mode executes cleanly when PROMETHEUS_MULTIPROC_DIR is set
    import tempfile
    from app.core.metrics import MetricsRegistry

    mp_dir = tempfile.mkdtemp(prefix="anitrack_prom_mp_")
    try:
        monkeypatch.setenv("PROMETHEUS_MULTIPROC_DIR", mp_dir)
        mp_reg = MetricsRegistry()
        mp_reg.inc_in_flight()
        mp_reg.record("GET", "/api/v1/anime/{anime_id}", 200, 18.4)
        mp_reg.dec_in_flight()
        mp_out = mp_reg.render_prometheus()
        assert "anitrack_http_requests_total" in mp_out
        assert "anitrack_http_request_duration_ms_bucket" in mp_out
    finally:
        shutil.rmtree(mp_dir, ignore_errors=True)


@pytest.mark.asyncio
async def test_multi_worker_ip_quarantine_redis_and_db_persistence():
    """Verify IP quarantine propagates across simulated separate worker processes via Redis + DB recovery."""
    fake_redis = _FakeSyncRedis()
    SecurityMonitorService.reset_state()
    SecurityDistributedStore.set_test_redis_client(fake_redis)
    target_ip = "185.190.140.77"
    try:
        # Worker 1 quarantines hostile IP
        q_res = await SecurityMonitorService.quarantine_ip_async(
            target_ip, reason="Simulated multi-worker quarantine", ttl_seconds=300, quarantined_by="sec_admin"
        )
        assert q_res.is_quarantined is True

        # Simulate Worker 2 (fresh in-memory sets, sharing only Redis)
        with SecurityMonitorService._lock:
            SecurityMonitorService._quarantined_ips.clear()
            SecurityMonitorService._quarantined_ips_ttl.clear()

        assert SecurityMonitorService.is_ip_quarantined(target_ip) is True

        # Middleware blocks request from quarantined IP cleanly with X-Request-ID
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            blocked = await client.get("/api/v1/anime", headers={"X-Real-IP": target_ip})
            assert blocked.status_code == 403
            assert blocked.headers.get("X-Request-ID")

        # Worker 2 unquarantines IP -> Worker 1 must immediately see it lifted
        await SecurityMonitorService.unquarantine_ip_async(target_ip, actor_name="sec_admin")
        assert SecurityMonitorService.is_ip_quarantined(target_ip) is False

        # Test startup DB warmup if Redis were empty after restart
        await SecurityMonitorService.quarantine_ip_async(target_ip, reason="Restart persistence test", ttl_seconds=600)
        fake_redis.delete("anitrack:sec:q:" + target_ip)
        with SecurityMonitorService._lock:
            SecurityMonitorService._quarantined_ips.clear()
        await SecurityMonitorService.warm_distributed_state()
        assert SecurityMonitorService.is_ip_quarantined(target_ip) is True
    finally:
        SecurityMonitorService.reset_state()
        SecurityDistributedStore.set_test_redis_client(None)
        async with db_mod.async_session_factory() as db:
            await db.execute(delete(SecurityIpQuarantine).where(SecurityIpQuarantine.ip_address == target_ip))
            await db.commit()


class _FakeAsyncBroker:
    """In-memory async Redis + Pub/Sub test double shared by two WatchPartyConnectionManager workers."""

    def __init__(self) -> None:
        self.hashes: dict[str, dict[str, str]] = {}
        self.subscribers: list[WatchPartyConnectionManager] = []

    async def hset(self, key: str, field: str, value: str):
        self.hashes.setdefault(key, {})[field] = value

    async def hget(self, key: str, field: str):
        return self.hashes.get(key, {}).get(field)

    async def hgetall(self, key: str):
        return dict(self.hashes.get(key, {}))

    async def hdel(self, key: str, *fields: str):
        h = self.hashes.get(key, {})
        for f in fields:
            h.pop(f, None)

    async def expire(self, _key: str, _ttl: int):
        return True

    async def delete(self, key: str):
        self.hashes.pop(key, None)

    async def publish(self, _channel: str, raw_json: str):
        event = json.loads(raw_json)
        for sub in list(self.subscribers):
            await sub.handle_pubsub_event(event)


class _DummyWebSocket:
    def __init__(self) -> None:
        self.messages: list[dict] = []
        self.closed_code: int | None = None

    async def send_text(self, text: str) -> None:
        self.messages.append(json.loads(text))

    async def close(self, code: int = 1000, reason: str = "") -> None:
        self.closed_code = code


@pytest.mark.asyncio
async def test_watch_party_cross_worker_pubsub_fanout():
    """Verify Watch Party WS broadcasts, presence, and evictions cross worker boundaries via Redis Pub/Sub."""
    broker = _FakeAsyncBroker()
    worker_a = WatchPartyConnectionManager(redis_getter=lambda: broker)
    worker_b = WatchPartyConnectionManager(redis_getter=lambda: broker)
    broker.subscribers.extend([worker_a, worker_b])

    ws_a = _DummyWebSocket()
    ws_b = _DummyWebSocket()

    await worker_a.register("room_p4", 101, "alice", ws_a)  # type: ignore[arg-type]
    await worker_b.register("room_p4", 202, "bob", ws_b)  # type: ignore[arg-type]

    assert await worker_a.active_count("room_p4") == 2
    assert await worker_b.active_count("room_p4") == 2

    await worker_a.broadcast("room_p4", {"type": "chat", "text": "cross-worker hello"})
    assert any(m.get("text") == "cross-worker hello" for m in ws_b.messages)

    await worker_a.evict_user("room_p4", "bob", reason="Mod test")
    assert ws_b.closed_code == 1008
    assert any(m.get("type") == "evicted" for m in ws_b.messages)


@pytest.mark.asyncio
async def test_sqlite_and_postgres_backup_and_restore_drill(monkeypatch):
    """Verify SQLite online backup, pruning, non-destructive temp-DB restore verification, and Postgres pg_dump safety."""
    uid = uuid.uuid4().hex[:8]
    bdir = BackupService.backup_dir()
    created_files: list[Path] = []
    try:
        # 1. Create super_admin user for admin backup endpoints
        async with db_mod.async_session_factory() as db:
            admin_user = User(
                email=f"backup_admin_{uid}@anitrack.com",
                username=f"backup_adm_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)
            token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {token}"}
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            create_resp = await client.post("/api/v1/admin/backups/create", headers=headers)
            assert create_resp.status_code == 200
            snap = create_resp.json()
            assert snap["engine"] == "sqlite"
            assert snap["integrity"] == "ok"
            assert snap["restore_verified"] is True
            assert len(snap["sha256"]) == 64
            snap_path = (bdir / snap["filename"]).resolve()
            created_files.append(snap_path)
            assert snap_path.exists()

            # Verify restore endpoint
            verify_resp = await client.post(
                f"/api/v1/admin/backups/verify-restore?filename={snap['filename']}",
                headers=headers,
            )
            assert verify_resp.status_code == 200
            vdata = verify_resp.json()
            assert vdata["verified"] is True
            assert "users" in vdata["tables_checked"]

            # Traversal guard on download & verify-restore
            bad_verify = await client.post(
                "/api/v1/admin/backups/verify-restore?filename=../anitrack.db",
                headers=headers,
            )
            assert bad_verify.status_code == 400

            dl_resp = await client.get(
                f"/api/v1/admin/backups/{snap['filename']}/download",
                headers=headers,
            )
            assert dl_resp.status_code == 200
            assert len(dl_resp.content) == snap["size_bytes"]

        # 2. Verify PostgreSQL pg_dump & temp-DB pg_restore argument safety (PGPASSWORD via env, zero shell)
        captured_calls: list[tuple[list[str], dict]] = []

        class _MockProc:
            def __init__(self, rc: int = 0, out: bytes = b"123; 0 0 TABLE public users\n", err: bytes = b""):
                self.returncode = rc
                self._out = out
                self._err = err

            async def communicate(self):
                return self._out, self._err

        async def _fake_exec(*cmd, **kwargs):
            argv = [str(c) for c in cmd]
            captured_calls.append((argv, dict(kwargs.get("env") or {})))
            if argv[0] == "pg_dump":
                out_idx = argv.index("--file") + 1
                Path(argv[out_idx]).write_bytes(b"PGDMP_TEST_PAYLOAD")
            return _MockProc(0)

        monkeypatch.setattr(shutil, "which", lambda name: f"/usr/bin/{name}")
        monkeypatch.setattr(asyncio, "create_subprocess_exec", _fake_exec)

        pg_url = "postgresql+asyncpg://anitrack:UltraSecretPgPass!@pg.internal:5432/anitrack_prod"
        pg_snap = await BackupService.create_postgres_dump(db_url=pg_url)
        pg_path = Path(pg_snap["path"])
        created_files.append(pg_path)
        assert pg_snap["engine"] == "postgresql"
        assert pg_path.exists()

        dump_argv, dump_env = captured_calls[0]
        assert dump_argv[0] == "pg_dump"
        assert "UltraSecretPgPass!" not in " ".join(dump_argv)
        assert dump_env.get("PGPASSWORD") == "UltraSecretPgPass!"

        pg_verify = await BackupService.verify_postgres_restore(pg_path, db_url=pg_url, restore_to_temp_db=True)
        assert pg_verify["verified"] is True
        assert pg_verify["temp_db_restored"] is True
        # Ensure CREATE DATABASE + pg_restore + DROP DATABASE ran in sequence
        cmds_run = [c[0][0] for c in captured_calls[1:]]
        assert cmds_run == ["pg_restore", "psql", "pg_restore", "psql"]
    finally:
        for p in created_files:
            p.unlink(missing_ok=True)


def test_deployment_configs_and_ci_workflow_hardening():
    """Verify Dockerfile, docker-compose.yml, infra/nginx.conf, and .github/workflows/ci.yml hardening invariants."""
    repo_root = Path(__file__).resolve().parents[2]

    # 1. CI workflow structure
    ci_path = repo_root / ".github" / "workflows" / "ci.yml"
    assert ci_path.is_file()
    ci_yaml = yaml.safe_load(ci_path.read_text(encoding="utf-8"))
    expected_jobs = {
        "backend-sqlite-and-migrations",
        "backend-postgres-and-redis",
        "flutter-verify",
        "admin-web-verify",
        "browser-extension-verify",
        "security-and-config-audit",
    }
    assert expected_jobs.issubset(set(ci_yaml["jobs"].keys()))

    # 2. Dockerfiles use non-root appuser & postgresql-client & owned /app/media
    for df_path in (repo_root / "Dockerfile", repo_root / "backend" / "Dockerfile"):
        df_text = df_path.read_text(encoding="utf-8")
        assert "USER appuser" in df_text
        assert "postgresql-client" in df_text
        assert "/app/media" in df_text

    # 3. Compose keeps postgres/redis/backend internal & runs dedicated migrate job
    compose_yaml = yaml.safe_load((repo_root / "docker-compose.yml").read_text(encoding="utf-8"))
    services = compose_yaml["services"]
    assert "migrate" in services
    assert "ports" not in services["postgres"]
    assert "ports" not in services["redis"]
    assert "ports" not in services["backend"]
    assert any("--requirepass" in str(part) for part in services["redis"]["command"])
    assert "service_completed_successfully" in str(services["backend"]["depends_on"])

    # 4. Nginx disables autoindex/emergency logs & permits >=60m uploads
    nginx_text = (repo_root / "infra" / "nginx.conf").read_text(encoding="utf-8")
    tls_script = (repo_root / "infra" / "40-anitrack-tls.sh").read_text(encoding="utf-8")
    assert "client_max_body_size 60m;" in nginx_text
    assert "server_tokens off;" in nginx_text
    assert "autoindex off;" in tls_script
    assert "return 404;" in tls_script
    assert "ssl_protocols TLSv1.2 TLSv1.3;" in tls_script
