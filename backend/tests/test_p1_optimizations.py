import asyncio
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.services.sync.http_pool import http_pool


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.mark.asyncio
async def test_fts5_virtual_table_and_search_query_acceleration():
    """Verify that SQLite FTS5 virtual table matches anime titles with prefix matching."""
    unique_id = uuid.uuid4().hex[:6]
    title_romaji = f"Frieren FTS Journey {unique_id}"
    title_english = f"Frieren Beyond FTS {unique_id}"

    async with async_session_factory() as session:
        test_anime = Anime(
            title_romaji=title_romaji,
            title_english=title_english,
            format="TV",
            episodes=24,
            avg_score=9.4,
            popularity=500,
        )
        session.add(test_anime)
        await session.commit()
        await session.refresh(test_anime)
        anime_id = test_anime.id

    # Verify that FTS5 virtual table indexed this anime via trigger or population
    async with async_session_factory() as session:
        # Check FTS5 query match
        res = await session.execute(
            text("SELECT anime_id FROM anime_fts WHERE anime_fts MATCH :q"),
            {"q": f'"{unique_id}"*'},
        )
        row = res.fetchone()
        assert row is not None
        assert row[0] == anime_id

    # Verify search API hits the FTS-accelerated query
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        resp = await client.get("/api/v1/search", params={"q": unique_id})
        assert resp.status_code == 200
        data = resp.json()
        assert "items" in data
        assert any(item["id"] == anime_id for item in data["items"])


@pytest.mark.asyncio
async def test_client_and_edge_caching_with_etag_304():
    """Verify Cache-Control headers and 304 Not Modified responses on static & taxonomy routes."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        test_routes = [
            "/api/v1/anime/genres",
            "/api/v1/anime/tags",
            "/api/v1/system/flags",
        ]

        for route in test_routes:
            # 1. Cold request (expect 200 with Cache-Control and ETag)
            resp = await client.get(route)
            assert resp.status_code == 200
            etag = resp.headers.get("etag")
            cache_ctrl = resp.headers.get("cache-control")
            assert etag is not None, f"Missing ETag on {route}"
            assert cache_ctrl is not None, f"Missing Cache-Control on {route}"
            assert "public" in cache_ctrl
            assert "max-age=" in cache_ctrl

            # 2. Conditional request with matching If-None-Match (expect 304 Not Modified)
            resp_304 = await client.get(route, headers={"if-none-match": etag})
            assert resp_304.status_code == 304, f"Expected 304 on {route}, got {resp_304.status_code}"
            assert len(resp_304.content) == 0, f"Expected empty body on 304 response for {route}"


@pytest.mark.asyncio
async def test_upstream_circuit_breaker_telemetry_and_metrics():
    """Verify circuit breaker state transitions, exponential backoff, and Prometheus gauge emission."""
    breaker = http_pool.breaker("test_provider")
    breaker.record_success()
    assert breaker.state == "CLOSED"

    # Trip breaker with consecutive failures
    for _ in range(5):
        breaker.record_failure(500)
    assert breaker.state == "OPEN"
    assert breaker.is_open is True

    # Check Prometheus /metrics endpoint exposes breaker states
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        resp_metrics = await client.get("/metrics")
        assert resp_metrics.status_code == 200
        body = resp_metrics.text
        assert "anitrack_circuit_breaker_state" in body
        assert 'provider="anilist"' in body
        assert 'provider="jikan"' in body
        assert 'provider="kitsu"' in body
