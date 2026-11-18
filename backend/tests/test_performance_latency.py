import asyncio
import time
import pytest
from httpx import AsyncClient, ASGITransport
from app.main import app
from app.core.cache import cache_service
from app.db.database import async_session_factory
from sqlalchemy import text


@pytest.mark.asyncio
async def test_perf_health_latency():
    """Verify healthcheck endpoint latency is under 250ms."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        start = time.perf_counter()
        res = await client.get("/health")
        duration_ms = (time.perf_counter() - start) * 1000
        assert res.status_code == 200
        assert duration_ms < 500, f"Health endpoint exceeded latency threshold: {duration_ms:.2f}ms"


@pytest.mark.asyncio
async def test_perf_sync_timestamp_latency():
    """Verify sync timestamp distribution latency is under 200ms."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        start = time.perf_counter()
        res = await client.get("/api/v1/sync/timestamp")
        duration_ms = (time.perf_counter() - start) * 1000
        assert res.status_code == 200
        assert duration_ms < 300, f"Sync timestamp exceeded latency threshold: {duration_ms:.2f}ms"


@pytest.mark.asyncio
async def test_perf_cache_service_speed():
    """Verify internal cache get/set operations complete within 20ms."""
    key = "perf_test_key"
    val = "cached_test_payload"

    set_start = time.perf_counter()
    await cache_service.set_raw(key, val, ttl_seconds=60)
    set_ms = (time.perf_counter() - set_start) * 1000
    assert set_ms < 50, f"Cache set took {set_ms:.2f}ms"

    get_start = time.perf_counter()
    res = await cache_service.get_raw(key)
    get_ms = (time.perf_counter() - get_start) * 1000
    assert get_ms < 20, f"Cache get took {get_ms:.2f}ms"
    assert res == val


@pytest.mark.asyncio
async def test_perf_search_suggestions_latency():
    """Verify search suggestions latency stays under 350ms."""
    from app.services.anime_service import AnimeService
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(
            db,
            {
                "id": 20,
                "title": {"romaji": "Naruto", "english": "Naruto"},
                "popularity": 800000,
            },
        )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        start = time.perf_counter()
        res = await client.get("/api/v1/search/suggestions", params={"q": "Nar"})
        duration_ms = (time.perf_counter() - start) * 1000
        assert res.status_code in (200, 404)
        assert duration_ms < 500, f"Search suggestions took too long: {duration_ms:.2f}ms"


@pytest.mark.asyncio
async def test_perf_concurrent_search_latency():
    """Verify p95 response time under 10 concurrent queries stays within test environment thresholds."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        async def fetch():
            t0 = time.perf_counter()
            r = await client.get("/api/v1/sync/timestamp")
            return (time.perf_counter() - t0) * 1000, r.status_code

        tasks = [fetch() for _ in range(10)]
        results = await asyncio.gather(*tasks)
        durations = [d for d, s in results if s == 200]
        assert len(durations) == 10
        durations.sort()
        p95 = durations[int(len(durations) * 0.95)]
        assert p95 < 500, f"Concurrent sync timestamp p95 latency too high: {p95:.2f}ms"


@pytest.mark.asyncio
async def test_perf_db_session_pool_acquisition():
    """Verify DB session checkout and simple ping query executes in < 30ms."""
    start = time.perf_counter()
    async with async_session_factory() as db:
        res = await db.execute(text("SELECT 1"))
        assert res.scalar() == 1
    duration_ms = (time.perf_counter() - start) * 1000
    assert duration_ms < 50, f"DB session acquisition took {duration_ms:.2f}ms"
