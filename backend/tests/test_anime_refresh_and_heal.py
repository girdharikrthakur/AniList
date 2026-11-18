from datetime import datetime
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, or_, select

from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.episode import Episode
from app.services.sync.anilist_client import anilist_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


def _stub_external_apis(monkeypatch, *, anilist_payload=None, kitsu_info=None):
    calls = {"anilist_detail": 0, "anilist_search": 0}

    async def fake_get_by_id(anilist_id: int):
        calls["anilist_detail"] += 1
        return anilist_payload

    async def fake_search(query: str, page: int = 1, per_page: int = 20):
        calls["anilist_search"] += 1
        return [anilist_payload] if anilist_payload else []

    async def fake_rel_airing(anilist_id: int):
        return {}

    async def fake_imdb(title: str, year=None):
        return {"imdb_id": "tt9991111", "imdb_rating": 8.7, "imdb_votes": "12K", "stills": []}

    async def fake_kitsu_info(title: str):
        return kitsu_info

    async def fake_kitsu_shots(title: str):
        return []

    async def fake_jikan_pics(mal_id: int):
        return []

    async def fake_jikan_rels(mal_id: int):
        return []

    async def fake_jikan_themes(mal_id: int):
        return {"openings": [], "endings": []}

    monkeypatch.setattr(anilist_client, "get_anime_by_id", fake_get_by_id)
    monkeypatch.setattr(anilist_client, "search", fake_search)
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", fake_rel_airing)
    monkeypatch.setattr(imdb_client, "get_imdb_details", fake_imdb)
    monkeypatch.setattr(kitsu_client, "get_anime_info", fake_kitsu_info)
    monkeypatch.setattr(kitsu_client, "get_screenshots", fake_kitsu_shots)
    monkeypatch.setattr(jikan_client, "get_pictures", fake_jikan_pics)
    monkeypatch.setattr(jikan_client, "get_relations", fake_jikan_rels)
    monkeypatch.setattr(jikan_client, "get_themes", fake_jikan_themes)
    return calls


@pytest.mark.asyncio
async def test_client_refresh_no_admin_required_and_respects_cooldown(monkeypatch):
    payload = {
        "id": 777101,
        "idMal": 666101,
        "title": {"romaji": "Refreshable Quest", "english": "Refreshable Quest", "native": "テスト"},
        "description": "Synced description for Refreshable Quest.",
        "coverImage": {
            "large": "https://cdn.example.com/refresh_large.jpg",
            "medium": "https://cdn.example.com/refresh_med.jpg",
        },
        "bannerImage": "https://cdn.example.com/refresh_banner.jpg",
        "status": "FINISHED",
        "format": "TV",
        "episodes": 12,
        "duration": 24,
        "season": "SPRING",
        "seasonYear": 2024,
        "averageScore": 84,
        "popularity": 10000,
        "trending": 50,
        "genres": ["Action", "Adventure"],
        "tags": [{"name": "Ensemble Cast", "rank": 80, "isMediaSpoiler": False}],
        "characters": {
            "edges": [
                {
                    "role": "MAIN",
                    "node": {
                        "id": 91001,
                        "name": {"full": "Hero One", "native": "ヒーロー1"},
                        "image": {"large": "https://cdn.example.com/c1.jpg"},
                        "favourites": 500,
                    },
                    "voiceActors": [],
                },
                {
                    "role": "MAIN",
                    "node": {
                        "id": 91002,
                        "name": {"full": "Hero Two", "native": "ヒーロー2"},
                        "image": {"large": "https://cdn.example.com/c2.jpg"},
                        "favourites": 400,
                    },
                    "voiceActors": [],
                },
            ]
        },
        "studios": {
            "edges": [
                {"isMain": True, "node": {"id": 9101, "name": "Studio Refresh", "isAnimationStudio": True}}
            ]
        },
        "externalLinks": [],
    }
    calls = _stub_external_apis(monkeypatch, anilist_payload=payload)

    async with async_session_factory() as db:
        await db.execute(delete(Anime).where(or_(Anime.anilist_id == 777101, Anime.title_romaji == "Refreshable Quest")))
        await db.commit()
        anime = Anime(
            anilist_id=777101,
            mal_id=666101,
            title_romaji="Refreshable Quest",
            source="anilist",
            is_custom=False,
            fetched_at=datetime.utcnow(),
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    await cache_service.delete(f"anime_refresh_cd:{anime_id}", f"anime_ext:{anime_id}")

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Guest client (no auth header) can trigger POST /{id}/refresh
        r1 = await client.post(f"/api/v1/anime/{anime_id}/refresh")
        assert r1.status_code == 200
        d1 = r1.json()
        assert d1["description"] == "Synced description for Refreshable Quest."
        assert d1["banner_image"] == "https://cdn.example.com/refresh_banner.jpg"
        assert "Action" in d1["genres"]
        assert len(d1["characters"]) == 2
        assert calls["anilist_detail"] == 1

        # Second immediate refresh within cooldown returns 200 without re-hitting AniList
        r2 = await client.get(f"/api/v1/anime/{anime_id}?force_refresh=true")
        assert r2.status_code == 200
        assert calls["anilist_detail"] == 1

        # Non-admin regular user can also refresh after cooldown expires
        await cache_service.delete(f"anime_refresh_cd:{anime_id}")
        import uuid
        uid = uuid.uuid4().hex[:8]
        reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"refresh_{uid}@example.com",
                "username": f"user_{uid}",
                "password": "StrongPassword123!",
            },
        )
        assert reg.status_code in (200, 201)
        token = reg.json()["access_token"]
        r3 = await client.get(
            f"/api/v1/anime/{anime_id}?force_refresh=true",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert r3.status_code == 200
        assert calls["anilist_detail"] == 2


@pytest.mark.asyncio
async def test_jikan_record_without_anilist_id_auto_heals_metadata(monkeypatch):
    resolved_payload = {
        "id": 777202,
        "idMal": 666202,
        "title": {"romaji": "Healed Echoes", "english": "Healed Echoes", "native": "エコー"},
        "description": "Resolved automatically via AniList search + detail.",
        "coverImage": {
            "large": "https://cdn.example.com/healed_cover.jpg",
            "medium": "https://cdn.example.com/healed_med.jpg",
        },
        "bannerImage": None,
        "status": "FINISHED",
        "format": "TV",
        "episodes": 24,
        "duration": 24,
        "season": "FALL",
        "seasonYear": 2023,
        "averageScore": 88,
        "popularity": 20000,
        "trending": 10,
        "genres": ["Drama", "Sci-Fi"],
        "tags": [],
        "characters": {
            "edges": [
                {
                    "role": "MAIN",
                    "node": {
                        "id": 92001,
                        "name": {"full": "Lead A", "native": "リードA"},
                        "image": {"large": "https://cdn.example.com/la.jpg"},
                        "favourites": 100,
                    },
                    "voiceActors": [],
                },
                {
                    "role": "SUPPORTING",
                    "node": {
                        "id": 92002,
                        "name": {"full": "Lead B", "native": "リードB"},
                        "image": {"large": "https://cdn.example.com/lb.jpg"},
                        "favourites": 90,
                    },
                    "voiceActors": [],
                },
            ]
        },
        "studios": {
            "edges": [
                {"isMain": True, "node": {"id": 9201, "name": "Studio Heal", "isAnimationStudio": True}}
            ]
        },
        "externalLinks": [],
    }
    calls = _stub_external_apis(
        monkeypatch,
        anilist_payload=resolved_payload,
        kitsu_info={"cover_image": "https://cdn.example.com/kitsu_banner.jpg"},
    )

    async with async_session_factory() as db:
        await db.execute(delete(Anime).where(or_(Anime.anilist_id == 777202, Anime.title_romaji == "Healed Echoes")))
        await db.commit()
        anime = Anime(
            anilist_id=None,
            mal_id=666202,
            title_romaji="Healed Echoes",
            source="jikan",
            is_custom=False,
            fetched_at=datetime.utcnow(),
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    await cache_service.delete(f"anime_refresh_cd:{anime_id}", f"anime_ext:{anime_id}")

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(f"/api/v1/anime/{anime_id}")
        assert res.status_code == 200
        body = res.json()
        assert body["anilist_id"] == 777202
        assert body["description"] == "Resolved automatically via AniList search + detail."
        assert body["banner_image"] == "https://cdn.example.com/kitsu_banner.jpg"
        assert "Sci-Fi" in body["genres"]
        assert len(body["studios"]) >= 1
        assert calls["anilist_search"] >= 1
        assert calls["anilist_detail"] >= 1


@pytest.mark.asyncio
async def test_partial_placeholder_episodes_auto_heal(monkeypatch):
    async with async_session_factory() as db:
        await db.execute(delete(Anime).where(or_(Anime.anilist_id == 777303, Anime.title_romaji == "Partial Episodes Anime")))
        await db.commit()
        anime = Anime(
            anilist_id=777303,
            mal_id=666303,
            title_romaji="Partial Episodes Anime",
            title_english="Partial Episodes Anime",
            source="anilist",
            is_custom=False,
            fetched_at=datetime.utcnow(),
        )
        db.add(anime)
        await db.flush()
        db.add_all([
            Episode(anime_id=anime.id, number=1, title="Episode 1", thumbnail_url=None),
            Episode(
                anime_id=anime.id,
                number=2,
                title="Actual Second Title",
                thumbnail_url="https://cdn.example.com/ep2.jpg",
            ),
        ])
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    async def fake_jikan_eps(mal_id: int, page: int = 1):
        return [
            {"mal_id": 1, "title": "Pilot Awakening", "filler": False, "recap": False},
            {"mal_id": 2, "title": "Actual Second Title", "filler": True, "recap": False},
        ]

    async def fake_kitsu_eps(title: str, limit: int = 50, **kwargs):
        return [
            {
                "number": 1,
                "title": "Pilot Awakening",
                "synopsis": "Episode one full synopsis.",
                "thumbnail_url": "https://cdn.example.com/ep1.jpg",
                "air_date": "2024-01-01",
            },
        ]

    monkeypatch.setattr(jikan_client, "get_episodes", fake_jikan_eps)
    monkeypatch.setattr(kitsu_client, "get_episodes_data", fake_kitsu_eps)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(f"/api/v1/anime/{anime_id}/episodes?page=1&per_page=50")
        assert res.status_code == 200
        eps = res.json()
        assert len(eps) == 2
        assert eps[0]["title"] == "Pilot Awakening"
        assert eps[0]["thumbnail_url"] == "https://cdn.example.com/ep1.jpg"
        assert eps[0]["synopsis"] == "Episode one full synopsis."
        assert eps[1]["is_filler"] is True

    async with async_session_factory() as db:
        row = (
            await db.execute(
                select(Episode).where(Episode.anime_id == anime_id, Episode.number == 1)
            )
        ).scalar_one()
        assert row.title == "Pilot Awakening"


def test_circuit_breaker_ignores_404_and_400():
    from app.services.sync.http_pool import CircuitBreaker

    breaker = CircuitBreaker(name="test_service", failure_threshold=3, reset_timeout_s=5.0)
    assert not breaker.is_open

    # 404 and 400 responses must never count toward failure threshold
    for _ in range(10):
        breaker.record_failure(status_code=404)
        breaker.record_failure(status_code=400)
    assert not breaker.is_open
    assert breaker._failures == 0

    # 5xx responses count toward failures
    breaker.record_failure(status_code=500)
    breaker.record_failure(status_code=502)
    assert not breaker.is_open
    breaker.record_failure(status_code=503)
    assert breaker.is_open

    # Reset
    breaker.record_success()
    assert not breaker.is_open

    # 429 trips immediately
    breaker.record_failure(status_code=429)
    assert breaker.is_open


@pytest.mark.asyncio
async def test_on_demand_sync_supports_unseeded_anilist_ids(monkeypatch):
    calls = {"called": False}

    async def fake_get_by_id(anilist_id: int):
        calls["called"] = True
        return {
            "id": anilist_id,
            "idMal": 55555,
            "title": {"romaji": "On Demand Anime", "english": "On Demand Anime"},
            "description": "Synced on-demand for unseeded AniList ID.",
            "coverImage": {"large": "https://cdn.example.com/169931.jpg", "medium": None},
            "status": "FINISHED",
            "format": "TV",
            "episodes": 12,
            "duration": 24,
            "season": "FALL",
            "seasonYear": 2024,
            "genres": ["Action", "Sci-Fi"],
        }

    monkeypatch.setattr(anilist_client, "get_anime_by_id", fake_get_by_id)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/anime/169931")
        assert res.status_code == 200
        assert calls["called"] is True
        data = res.json()
        assert data["title_romaji"] == "On Demand Anime"


@pytest.mark.asyncio
async def test_episodes_endpoint_returns_404_when_anime_missing():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/anime/99988877/episodes")
        assert res.status_code == 404
        assert "not found" in res.json()["detail"].lower()

