import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.source_log import ExternalSourceLog
from app.models.user import User
from app.services.admin_service import AdminService
from app.services.sync.http_pool import http_pool
from app.services.sync.source_logger import SourceLogger


@pytest.mark.asyncio
async def test_source_logger_service_and_endpoints():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        # 1. Create a super_admin user
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_src_{uid}@anitrack.com",
                username=f"admin_src_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {admin_token}"}

        # 2. Record source events directly via SourceLogger
        await SourceLogger.record(
            source="anilist",
            action="get_anime_by_id",
            status="SUCCESS",
            http_status=200,
            latency_ms=124.5,
            item_identifier="anilist:167152",
            request_meta={"title": "Frieren"},
        )

        await SourceLogger.record(
            source="imdb",
            action="omdb_query",
            status="SUCCESS",
            http_status=200,
            latency_ms=88.2,
            item_identifier="Frieren: Beyond Journey's End",
            request_meta={"imdb_id": "tt12345", "rating": 8.9},
        )

        await SourceLogger.record(
            source="jikan",
            action="get_episodes",
            status="RATE_LIMITED",
            http_status=429,
            latency_ms=45.0,
            item_identifier="mal:52991",
            error_message="Jikan 3 req/sec rate limit exceeded",
        )

        await SourceLogger.record(
            source="kitsu",
            action="get_screenshots",
            status="FAILED",
            http_status=500,
            latency_ms=310.2,
            item_identifier="Frieren",
            error_message="Kitsu API 500 Internal Server Error",
        )

        SourceLogger.log_local_query(
            action="db_anime_detail",
            item_identifier="anime:167152",
            latency_ms=1.5,
            request_meta={"title": "Frieren", "source": "local_sqlite"},
        )
        import asyncio
        await asyncio.sleep(0.05)

        # 3. Test AdminService.get_source_logs
        async with async_session_factory() as db:
            all_logs = await AdminService.get_source_logs(db, page=1, page_size=20)
            assert all_logs.total >= 5

            local_logs = await AdminService.get_source_logs(db, source="local_db")
            assert any(item.source == "local_db" and item.item_identifier == "anime:167152" for item in local_logs.items)

            anilist_logs = await AdminService.get_source_logs(db, source="anilist")
            assert any(item.source == "anilist" and item.item_identifier == "anilist:167152" for item in anilist_logs.items)

            error_logs = await AdminService.get_source_logs(db, status="ERRORS")
            assert any(item.source == "kitsu" and item.status == "FAILED" for item in error_logs.items)

            rate_limited_logs = await AdminService.get_source_logs(db, status="RATE_LIMITED")
            assert any(item.source == "jikan" and item.status == "RATE_LIMITED" for item in rate_limited_logs.items)

            search_logs = await AdminService.get_source_logs(db, search="Frieren")
            assert len(search_logs.items) >= 2

            # 4. Test AdminService.get_sources_health
            health = await AdminService.get_sources_health(db)
            assert len(health.sources) == 6
            source_names = [s.name for s in health.sources]
            assert "local_db" in source_names
            assert "anilist" in source_names
            assert "imdb" in source_names
            assert "jikan" in source_names
            assert "kitsu" in source_names
            assert "background_sync" in source_names

            # 5. Test Breaker trip and manual reset
            breaker = http_pool.breaker("imdb")
            for _ in range(breaker.failure_threshold):
                breaker.record_failure()
            assert breaker.is_open is True

            # Check health reflects CIRCUIT_OPEN
            health_tripped = await AdminService.get_sources_health(db)
            imdb_health = next(s for s in health_tripped.sources if s.name == "imdb")
            assert imdb_health.status == "CIRCUIT_OPEN"
            assert imdb_health.is_open is True

            # Reset breaker
            reset_result = await AdminService.reset_source_breaker("imdb", db=db, actor=admin_user)
            assert reset_result is True
            assert breaker.is_open is False

        # 6. Test HTTP API endpoints
        resp = await client.get("/api/v1/admin/source-logs?page=1&page_size=10", headers=headers)
        assert resp.status_code == 200
        data = resp.json()
        assert "items" in data
        assert "total" in data
        assert data["total"] >= 4

        resp = await client.get("/api/v1/admin/sources/health", headers=headers)
        assert resp.status_code == 200
        health_data = resp.json()
        assert "sources" in health_data
        assert len(health_data["sources"]) == 6

        resp = await client.post("/api/v1/admin/sources/anilist/reset-breaker", headers=headers)
        assert resp.status_code == 200
        assert resp.json()["success"] is True
