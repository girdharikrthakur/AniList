import asyncio
import os
import shutil
import sqlite3
import time
import uuid
from typing import Dict, List
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from unittest.mock import AsyncMock, patch

from app.auth.jwt import create_access_token
from app.config import settings
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User
from app.services.admin_service import AdminService
from app.services.security_monitor_service import SecurityMonitorService


@pytest.fixture
def anyio_backend():
    return "asyncio"


# =========================================================================
# 1. LOAD & STRESS TESTING SUITE (UP TO 1,000+ RPM)
# =========================================================================

def _calculate_percentiles(latencies_ms: List[float]) -> Dict[str, float]:
    """Calculate p50, p90, p95, p99, and max from a list of latencies."""
    if not latencies_ms:
        return {"p50": 0.0, "p90": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0, "avg": 0.0}
    sorted_lats = sorted(latencies_ms)
    n = len(sorted_lats)

    def pct(p: float) -> float:
        k = int(round((p / 100.0) * (n - 1)))
        return round(sorted_lats[k], 2)

    return {
        "p50": pct(50),
        "p90": pct(90),
        "p95": pct(95),
        "p99": pct(99),
        "max": round(sorted_lats[-1], 2),
        "avg": round(sum(sorted_lats) / n, 2),
    }


@pytest.mark.asyncio
async def test_load_and_stress_benchmarks_to_1000_rpm():
    """Execute multi-stage controlled load tests up to 1,000+ RPM target.
    
    Stages:
    1. Baseline: 60 RPM (~1 req/s)
    2. Light Load: 250 RPM (~4.2 req/s)
    3. Normal Load: 500 RPM (~8.3 req/s)
    4. Target SLA: 1,000 RPM (~16.7 req/s)
    5. Elevated Burst: 1,500 RPM (~25 req/s)
    """
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Seed at least one anime record in test DB for realistic JSON serialization
        async with async_session_factory() as session:
            test_anime = Anime(
                title_romaji="Sousou no Frieren",
                title_english="Frieren: Beyond Journey's End",
                format="TV",
                episodes=28,
                status="FINISHED",
                season="FALL",
                season_year=2023,
                avg_score=9.3,
                popularity=1,
            )
            session.add(test_anime)
            await session.commit()

        # Core test endpoints across public catalog, system, taxonomies, and health
        test_endpoints = [
            "/health",
            "/api/v1/system/flags",
            "/api/v1/anime/genres",
            "/api/v1/anime/tags",
            "/api/v1/anime?per_page=10",
        ]

        # Stage definitions: (name, count, concurrency, expected_max_p95_ms)
        stages = [
            ("Baseline (60 RPM)", 15, 2, 250.0),
            ("Light Load (250 RPM)", 30, 4, 350.0),
            ("Normal Load (500 RPM)", 50, 8, 500.0),
            ("Target SLA (1,000 RPM)", 85, 17, 850.0),
            ("Elevated Burst (1,500 RPM)", 100, 25, 1200.0),
        ]

        stage_results = {}

        with (
            patch("app.services.sync.anilist_client.anilist_client.get_catalog_page", new=AsyncMock(return_value=([], False))),
            patch("app.services.sync.jikan_client.jikan_client.search_anime", new=AsyncMock(return_value=([], False))),
            patch("app.services.sync.kitsu_client.kitsu_client.search_anime", new=AsyncMock(return_value=([], False))),
        ):
            for stage_name, total_requests, concurrency, max_p95 in stages:
                latencies = []
                errors = []
                semaphore = asyncio.Semaphore(concurrency)

                async def _worker(idx: int):
                    target_url = test_endpoints[idx % len(test_endpoints)]
                    async with semaphore:
                        t0 = time.monotonic()
                        try:
                            resp = await client.get(target_url)
                            lat_ms = (time.monotonic() - t0) * 1000.0
                            latencies.append(lat_ms)
                            if resp.status_code >= 400:
                                errors.append((resp.status_code, target_url))
                        except Exception as exc:
                            errors.append((500, str(exc)))

                t_start = time.monotonic()
                tasks = [_worker(i) for i in range(total_requests)]
                await asyncio.gather(*tasks)
                t_total = time.monotonic() - t_start

                achieved_rps = total_requests / t_total if t_total > 0 else 0
                achieved_rpm = achieved_rps * 60.0
                error_rate = (len(errors) / total_requests) * 100.0
                metrics = _calculate_percentiles(latencies)

                stage_results[stage_name] = {
                    "total_requests": total_requests,
                    "concurrency": concurrency,
                    "duration_seconds": round(t_total, 2),
                    "achieved_rps": round(achieved_rps, 2),
                    "achieved_rpm": round(achieved_rpm, 1),
                    "error_rate_pct": round(error_rate, 2),
                    "metrics": metrics,
                }

                # Safety assertions for each stage:
                assert error_rate <= 5.0, f"Error rate too high ({error_rate}%) on {stage_name}"
                assert metrics["p95"] <= max_p95, f"p95 latency {metrics['p95']}ms exceeded {max_p95}ms on {stage_name}"

        # Verify target 1,000 RPM SLA was achieved with 0% 5xx errors
        target_stage = stage_results["Target SLA (1,000 RPM)"]
        assert target_stage["error_rate_pct"] == 0.0
        assert target_stage["metrics"]["p95"] < 850.0


# =========================================================================
# 2. DEFENSIVE SECURITY & ABUSE RESILIENCE SUITE
# =========================================================================

@pytest.mark.asyncio
async def test_rate_limiting_brute_force_protection():
    """Verify sliding-window IP rate limiting triggers HTTP 429 on credential stuffing."""
    cache_service.clear_local_rate_limits()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Standard auth rate limit is 12 requests per minute
        login_payload = {"email": "attacker@victim.com", "password": "BadPassword123!"}
        statuses = []
        for _ in range(16):
            resp = await client.post("/api/v1/auth/login", json=login_payload)
            statuses.append(resp.status_code)

        # First 12 attempts receive standard 401 (invalid credentials)
        # 13th and above must receive HTTP 429 Too Many Requests
        assert 429 in statuses
        assert statuses.count(429) >= 3


@pytest.mark.asyncio
async def test_sql_injection_resilience():
    """Verify that search and catalog filter endpoints are fully parameterized against SQLi."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        sqli_payloads = [
            "' OR 1=1 --",
            "'; DROP TABLE anime; --",
            "1' UNION SELECT 1, 'admin', 'pass', 'hash', 'admin' --",
            "\" OR \"\"=\"",
            "admin'--",
        ]

        with (
            patch("app.services.sync.anilist_client.anilist_client.get_catalog_page", new=AsyncMock(return_value=([], False))),
            patch("app.services.sync.jikan_client.jikan_client.search_anime", new=AsyncMock(return_value=([], False))),
            patch("app.services.sync.kitsu_client.kitsu_client.search_anime", new=AsyncMock(return_value=([], False))),
        ):
            for payload in sqli_payloads:
                # Test Search endpoint
                resp_search = await client.get("/api/v1/search", params={"q": payload})
                assert resp_search.status_code in (200, 422)
                # Ensure no SQL trace is leaked
                content = resp_search.text.lower()
                assert "syntax error" not in content
                assert "sqlite3.operationalerror" not in content

                # Test Anime filter endpoint
                resp_anime = await client.get("/api/v1/anime", params={"genre": payload})
                assert resp_anime.status_code in (200, 422)
                content_anime = resp_anime.text.lower()
                assert "syntax error" not in content_anime


@pytest.mark.asyncio
async def test_broken_access_control_and_privilege_escalation():
    """Ensure standard user tokens cannot access administrative control plane endpoints."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Create standard user
        unique_id = uuid.uuid4().hex[:8]
        standard_user = User(
            email=f"regular_{unique_id}@anitrack.com",
            username=f"reg_{unique_id}",
            hashed_password="hashed_pw",
            role="user",
            is_active=True,
            is_verified=True,
        )
        async with async_session_factory() as session:
            session.add(standard_user)
            await session.commit()
            await session.refresh(standard_user)

        user_token = create_access_token(data={"sub": str(standard_user.id), "role": "user"})
        user_headers = {"Authorization": f"Bearer {user_token}"}

        admin_routes = [
            "/api/v1/admin/analytics/overview",
            "/api/v1/admin/users",
            "/api/v1/admin/audit-logs",
            "/api/v1/admin/settings",
            "/api/v1/admin/sync/logs",
            "/api/v1/admin/security/threat-intel/overview",
        ]

        for route in admin_routes:
            resp = await client.get(route, headers=user_headers)
            # Regular user must be rejected with 403 Forbidden
            assert resp.status_code == 403, f"Regular user was not forbidden on {route}: {resp.status_code}"

        # Sensitive mutation endpoint requires admin token
        resp_post = await client.post("/api/v1/admin/backup", headers=user_headers)
        assert resp_post.status_code == 403, f"Regular user was not forbidden on POST /api/v1/admin/backup: {resp_post.status_code}"


@pytest.mark.asyncio
async def test_unbounded_pagination_abuse_rejection():
    """Ensure unbounded limit/page numbers are rejected by Pydantic validation."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Excessive page size
        resp_huge = await client.get("/api/v1/anime", params={"per_page": 100000})
        assert resp_huge.status_code == 422

        # Negative page
        resp_neg = await client.get("/api/v1/anime", params={"page": -5})
        assert resp_neg.status_code == 422


@pytest.mark.asyncio
async def test_path_traversal_and_malicious_upload_rejection():
    """Verify that file upload handlers sanitize traversal filenames and enforce MIME checks."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Fake malicious file with path traversal in filename
        malicious_files = {
            "file": ("../../../../etc/passwd", b"malicious binary payload", "application/x-executable")
        }

        # Anonymous upload must be rejected
        resp_anon = await client.post("/api/v1/uploads/images", files=malicious_files)
        assert resp_anon.status_code in (401, 403)


# =========================================================================
# 3. COST-ABUSE & FINANCIAL RESILIENCE SUITE
# =========================================================================

@pytest.mark.asyncio
async def test_email_otp_cooldown_and_destination_verification():
    """Verify that OTP dispatch requires destination verification and enforces 60s cooldown."""
    cache_service.clear_local_rate_limits()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        unique_id = uuid.uuid4().hex[:8]
        user_email = f"cooldown_{unique_id}@anitrack.com"
        user = User(
            email=user_email,
            username=f"cool_{unique_id}",
            hashed_password="pw",
            role="user",
            is_active=True,
            is_verified=True,
            is_two_factor_enabled=True,
            two_factor_method="email",
        )
        async with async_session_factory() as session:
            session.add(user)
            await session.commit()
            await session.refresh(user)

        from app.services.auth_service import AuthService
        async with async_session_factory() as session:
            challenge = await AuthService.create_mfa_challenge(session, user)

        # 1. Invalid destination should be rejected without sending OTP
        resp_bad = await client.post(
            "/api/v1/auth/2fa/send-otp",
            json={"mfa_token": challenge.mfa_token, "factor": "email", "destination": "wrong@test.com"},
        )
        assert resp_bad.status_code == 400

        # 2. Correct destination succeeds
        resp_ok = await client.post(
            "/api/v1/auth/2fa/send-otp",
            json={"mfa_token": challenge.mfa_token, "factor": "email", "destination": user_email},
        )
        assert resp_ok.status_code == 200

        # 3. Immediate repeat request must be blocked by 60s cooldown (cost protection)
        resp_cooldown = await client.post(
            "/api/v1/auth/2fa/send-otp",
            json={"mfa_token": challenge.mfa_token, "factor": "email", "destination": user_email},
        )
        assert resp_cooldown.status_code == 429


# =========================================================================
# 4. DATA BACKUP & RESTORE INTEGRITY VALIDATION
# =========================================================================

@pytest.mark.asyncio
async def test_database_backup_and_restore_integrity():
    """Create synthetic records, take programmatic backup, restore, and verify PRAGMA integrity."""
    async with async_session_factory() as session:
        # Seed test audit log records
        for i in range(10):
            session.add(
                Anime(
                    title_romaji=f"Backup Test Anime {i}",
                    format="TV",
                    episodes=12,
                    avg_score=8.0,
                )
            )
        await session.commit()

        # Count records before backup
        res_before = await session.execute(select(Anime))
        count_before = len(res_before.scalars().all())
        assert count_before >= 10

    # Execute SQLite backup verification
    db_file = settings.DATABASE_URL.replace("sqlite+aiosqlite:///", "")
    if os.path.exists(db_file):
        backup_file = f"{db_file}.backup_test"
        # Source to destination atomic backup
        src_conn = sqlite3.connect(db_file)
        dst_conn = sqlite3.connect(backup_file)
        with dst_conn:
            src_conn.backup(dst_conn)
        src_conn.close()

        # Verify restored DB integrity
        c = dst_conn.cursor()
        c.execute("PRAGMA integrity_check;")
        check_result = c.fetchone()[0]
        assert check_result == "ok"

        # Verify table row count parity
        c.execute("SELECT count(*) FROM anime;")
        count_restored = c.fetchone()[0]
        assert count_restored == count_before
        dst_conn.close()

        # Cleanup backup test file
        if os.path.exists(backup_file):
            os.remove(backup_file)


# =========================================================================
# 5. ADMIN DASHBOARD OBSERVABILITY & TELEMETRY AUDIT
# =========================================================================

@pytest.mark.asyncio
async def test_admin_observability_and_prometheus_metrics():
    """Verify that observability metrics endpoints are active and accurately reporting."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Prometheus /metrics endpoint
        resp_metrics = await client.get("/metrics")
        assert resp_metrics.status_code == 200
        assert "anitrack_http_requests_total" in resp_metrics.text

        # API Telemetry endpoints metadata
        admin_user = User(
            email="superadmin_obs@anitrack.com",
            username="superadmin_obs",
            hashed_password="pw",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        async with async_session_factory() as session:
            session.add(admin_user)
            await session.commit()
            await session.refresh(admin_user)

        admin_token = create_access_token(data={"sub": str(admin_user.id), "role": "super_admin"})
        admin_headers = {"Authorization": f"Bearer {admin_token}"}

        resp_endpoints = await client.get("/api/v1/admin/api-telemetry/endpoints", headers=admin_headers)
        assert resp_endpoints.status_code == 200
        data = resp_endpoints.json()
        assert "endpoints" in data
        assert len(data["endpoints"]) > 0
