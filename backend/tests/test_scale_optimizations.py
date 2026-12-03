import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_discover_bundle_and_cache_headers(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(anilist_client, "get_catalog", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_trending", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_seasonal", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    async with async_session_factory() as db:
        anime = Anime(
            title_romaji=f"ScaleBundle_{uuid.uuid4().hex[:6]}",
            format="TV",
            status="FINISHED",
            season="FALL",
            season_year=2024,
            avg_score=8.9,
            popularity=50000,
            trending=900,
            source="custom",
            is_custom=True,
        )
        db.add(anime)
        await db.commit()

        await cache_service.delete_prefix("catalog:discover_bundle:")

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        res = await client.get("/api/v1/anime/discover-bundle?season=FALL&year=2024")
        assert res.status_code == 200
        body = res.json()
        assert "featured" in body
        assert "trending" in body
        assert "seasonal" in body
        assert "top_rated" in body
        assert "podium_2026" in body
        assert isinstance(body["podium_2026"], list)
        assert "upcoming_preview" in body
        assert isinstance(body["upcoming_preview"], list)
        assert "public_flags" in body
        assert isinstance(body["public_flags"], dict)
        assert "maintenance_mode" in body["public_flags"]
        assert "max-age=60" in (res.headers.get("cache-control") or "")
        assert res.headers.get("etag")


@pytest.mark.asyncio
async def test_prometheus_metrics_and_auth_rate_limit():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        m_res = await client.get("/metrics")
        assert m_res.status_code == 200
        assert "anitrack_http_requests_total" in m_res.text
        assert "anitrack_cache_events_total" in m_res.text

    # Verify sliding-window rate limiter enforces thresholds cleanly
    key = f"rl:test:{uuid.uuid4().hex[:8]}"
    for _ in range(3):
        allowed, _, _ = await cache_service.check_rate_limit(key, limit=3, window_seconds=30)
        assert allowed is True
    blocked, remaining, retry_after = await cache_service.check_rate_limit(
        key, limit=3, window_seconds=30
    )
    assert blocked is False
    assert remaining == 0
    assert retry_after >= 1


@pytest.mark.asyncio
async def test_watchlist_optional_pagination_and_user_auth_cache():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"wlpage_{uid}@anitrack.com",
            username=f"wlpage_{uid}",
            role="user",
            is_active=True,
        )
        animes = [
            Anime(
                title_romaji=f"WLScale_{uid}_{i}",
                format="TV",
                status="FINISHED",
                popularity=1000 + i,
                source="custom",
                is_custom=True,
            )
            for i in range(3)
        ]
        db.add(user)
        db.add_all(animes)
        await db.commit()
        await db.refresh(user)
        for a in animes:
            await db.refresh(a)

        token = create_access_token({"sub": str(user.id), "role": "user"})
        headers = {"Authorization": f"Bearer {token}"}

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        for a in animes:
            add_res = await client.post(
                "/api/v1/watchlist",
                headers=headers,
                json={"anime_id": a.id, "status": "WATCHING", "progress": 2},
            )
            assert add_res.status_code == 201

        paged = await client.get("/api/v1/watchlist?limit=2&offset=0", headers=headers)
        assert paged.status_code == 200
        data = paged.json()
        assert len(data["items"]) == 2
        assert data["total"] == 3
        assert data["by_status"]["WATCHING"] == 3
        assert data["episodes_watched"] == 6
