import uuid
from datetime import datetime, timedelta
import pytest
from httpx import ASGITransport, AsyncClient
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.episode import Episode
from app.services.anime_service import AnimeService, CACHE_TTL_WEEKLY


def test_weekly_cache_staleness_logic():
    now = datetime.utcnow()

    # 1. Anime fetched 3 days ago (< 7 days) -> Not stale
    fresh_anime = Anime(
        id=101,
        title_romaji="Fresh Series",
        cover_image_large="http://img.example.com/cover.jpg",
        fetched_at=now - timedelta(days=3),
        is_custom=False,
    )
    assert AnimeService._is_cache_stale(fresh_anime) is False

    # 2. Anime fetched 8 days ago (>= 7 days) -> Stale
    stale_anime = Anime(
        id=102,
        title_romaji="Stale Series",
        cover_image_large="http://img.example.com/cover.jpg",
        fetched_at=now - timedelta(days=8),
        is_custom=False,
    )
    assert AnimeService._is_cache_stale(stale_anime) is True

    # 3. Anime never fetched (None) -> Stale
    unfetched_anime = Anime(
        id=103,
        title_romaji="Unfetched Series",
        cover_image_large="http://img.example.com/cover.jpg",
        fetched_at=None,
        is_custom=False,
    )
    assert AnimeService._is_cache_stale(unfetched_anime) is True

    # 4. Custom anime (user created) -> Never stale
    custom_anime = Anime(
        id=104,
        title_romaji="Custom Series",
        cover_image_large="http://img.example.com/cover.jpg",
        fetched_at=now - timedelta(days=30),
        is_custom=True,
    )
    assert AnimeService._is_cache_stale(custom_anime) is False


def test_anime_needs_enrichment_weekly_policy():
    now = datetime.utcnow()

    # Anime fetched 2 days ago (< 7 days) even if lacking banner or characters
    # must NOT trigger upstream enrichment (prevents rate limits)
    fresh_sparse_anime = Anime(
        id=201,
        title_romaji="Sparse But Fresh",
        cover_image_large="http://img.example.com/cover.jpg",
        banner_image=None,
        fetched_at=now - timedelta(days=2),
        is_custom=False,
    )
    fresh_sparse_anime.characters = []
    assert AnimeService._anime_needs_enrichment(fresh_sparse_anime) is False

    # Anime older than 7 days must trigger enrichment upon access
    stale_anime = Anime(
        id=202,
        title_romaji="Needs Weekly Refresh",
        cover_image_large="http://img.example.com/cover.jpg",
        fetched_at=now - timedelta(days=9),
        is_custom=False,
    )
    assert AnimeService._anime_needs_enrichment(stale_anime) is True


@pytest.mark.asyncio
async def test_get_anime_detail_served_from_db_cache():
    uid = uuid.uuid4().hex[:8]
    now = datetime.utcnow()

    async with async_session_factory() as db:
        anime = Anime(
            title_romaji=f"Cache Test {uid}",
            format="TV",
            status="FINISHED",
            cover_image_large="http://img.example.com/large.jpg",
            banner_image="http://img.example.com/banner.jpg",
            fetched_at=now - timedelta(days=2),
            is_custom=False,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # Request anime details - must be served directly from local DB with 0 upstream calls
        response = await client.get(f"/api/v1/anime/{anime_id}")
        assert response.status_code == 200
        assert response.headers.get("X-Cache") == "HIT"
        assert response.headers.get("X-Data-Source") == "local_db"
        assert response.headers.get("X-Upstream-Calls") == "0"
        data = response.json()
        assert data["id"] == anime_id
        assert data["title_romaji"] == f"Cache Test {uid}"


@pytest.mark.asyncio
async def test_finished_anime_episodes_never_refreshed():
    uid = uuid.uuid4().hex[:8]
    now = datetime.utcnow()

    async with async_session_factory() as db:
        # Anime that is FINISHED and was fetched 30 days ago, but already has episodes
        finished_anime = Anime(
            title_romaji=f"Finished Series {uid}",
            format="TV",
            status="FINISHED",
            cover_image_large="http://img.example.com/finished.jpg",
            fetched_at=now - timedelta(days=30),
            is_custom=False,
        )
        db.add(finished_anime)
        await db.commit()
        await db.refresh(finished_anime)

        ep1 = Episode(
            anime_id=finished_anime.id,
            number=1,
            title="Prologue",
            thumbnail_url="http://img.example.com/ep1.jpg",
        )
        db.add(ep1)
        await db.commit()
        anime_id = finished_anime.id

    async with async_session_factory() as db:
        # Calling get_episodes without force_refresh: should return DB episodes directly
        # and NOT hit external sources (needs_enrichment is False)
        episodes = await AnimeService.get_episodes(db, anime_id=anime_id, force_refresh=False)
        assert len(episodes) == 1
        assert episodes[0].number == 1
        assert episodes[0].title == "Prologue"


@pytest.mark.asyncio
async def test_weekly_fresh_placeholder_episode_not_refetched():
    uid = uuid.uuid4().hex[:8]
    now = datetime.utcnow()

    async with async_session_factory() as db:
        anime = Anime(
            title_romaji=f"Apothecary Cache {uid}",
            format="TV",
            status="RELEASING",
            cover_image_large="http://img.example.com/apothecary.jpg",
            fetched_at=now - timedelta(hours=1),
            is_custom=False,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)

        ep = Episode(
            anime_id=anime.id,
            number=1,
            title="Episode 1",
            thumbnail_url=None,
        )
        db.add(ep)
        await db.commit()
        anime_id = anime.id

    from unittest.mock import AsyncMock, patch
    with (
        patch("app.services.anime_service.kitsu_client.get_episodes_data", new_callable=AsyncMock) as mock_kitsu,
        patch("app.services.anime_service.jikan_client.get_episodes", new_callable=AsyncMock) as mock_jikan,
    ):
        async with async_session_factory() as db:
            episodes = await AnimeService.get_episodes(db, anime_id=anime_id, force_refresh=False)
        assert len(episodes) == 1
        assert mock_kitsu.await_count == 0
        assert mock_jikan.await_count == 0


@pytest.mark.asyncio
async def test_kitsu_episodes_singleflight_and_persistence(monkeypatch):
    import asyncio
    from types import SimpleNamespace
    from app.core.cache import cache_service
    from app.services.sync.kitsu_client import KitsuClient

    uid = uuid.uuid4().hex[:8]
    client = KitsuClient()
    key = f"kitsu:episodes:singleflight series {uid}"
    await cache_service.delete(key)

    network_calls = {"resolve": 0, "pages": 0}

    async def fake_get(url, params=None, headers=None, action="kitsu_get", item_identifier=None, priority=0):
        await asyncio.sleep(0.05)
        if action == "resolve_kitsu_id":
            network_calls["resolve"] += 1
            return SimpleNamespace(
                status_code=200,
                json=lambda: {
                    "data": [
                        {
                            "id": "9999",
                            "attributes": {
                                "canonicalTitle": f"Singleflight Series {uid}",
                                "episodeCount": 2,
                            },
                        }
                    ]
                },
            )
        network_calls["pages"] += 1
        offset = (params or {}).get("page[offset]", 0)
        if offset == 0:
            return SimpleNamespace(
                status_code=200,
                json=lambda: {
                    "data": [
                        {"attributes": {"number": 1, "canonicalTitle": "Ep One"}},
                        {"attributes": {"number": 2, "canonicalTitle": "Ep Two"}},
                    ]
                },
            )
        return SimpleNamespace(status_code=200, json=lambda: {"data": []})

    monkeypatch.setattr(client, "_get", fake_get)

    r1, r2 = await asyncio.gather(
        client.get_episodes_data(f"Singleflight Series {uid}", limit=50),
        client.get_episodes_data(f"Singleflight Series {uid}", limit=100),
    )
    assert len(r1) == 2
    assert len(r2) == 2
    assert network_calls["resolve"] == 1

    r3 = await client.get_episodes_data(f"Singleflight Series {uid}", limit=50)
    assert len(r3) == 2
    assert network_calls["resolve"] == 1
    await cache_service.delete(key)


@pytest.mark.asyncio
async def test_stale_anime_with_cover_still_runs_enrichment_and_hydrates_stored_next_airing(monkeypatch):
    import json as _json
    import time as _time
    from unittest.mock import AsyncMock
    from app.config import settings
    from app.services.sync.anilist_client import anilist_client

    uid = uuid.uuid4().hex[:8]
    now = datetime.utcnow()
    future_ts = int(_time.time()) + 3600

    async with async_session_factory() as db:
        anime = Anime(
            anilist_id=910000 + int(uid[:4], 16),
            title_romaji=f"Stale With Cover {uid}",
            format="TV",
            status="RELEASING",
            cover_image_large="https://cdn.example.com/valid-cover.jpg",
            fetched_at=now - timedelta(days=10),
            next_airing_episode_json=_json.dumps({"episode": 12, "airingAt": future_ts}),
            is_custom=False,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    called = {"count": 0}

    async def fake_relations_and_airing(anilist_id: int):
        called["count"] += 1
        return {}

    monkeypatch.setattr(settings, "APP_ENV", "production")
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", fake_relations_and_airing)

    try:
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res = await client.get(f"/api/v1/anime/{anime_id}")
            assert res.status_code == 200
            payload = res.json()
            assert called["count"] >= 1
            assert payload["next_airing_episode"] is not None
            assert payload["next_airing_episode"]["episode"] == 12
            assert payload["next_airing_episode"]["airing_at"] == future_ts
            assert payload["next_airing_episode"]["time_until_airing"] > 0
    finally:
        async with async_session_factory() as db:
            row = await db.get(Anime, anime_id)
            if row:
                await db.delete(row)
                await db.commit()

