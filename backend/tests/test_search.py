from unittest.mock import AsyncMock

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime, AnimeTag
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_search_partial_local_enriches_from_anilist_and_forwards_filters(monkeypatch):
    """When local DB has partial matches (< per_page), SearchService still queries AniList with all filters."""
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(
            db,
            {
                "id": 990001,
                "title": {"romaji": "Frieren OVA Special", "english": "Frieren Extra"},
                "status": "FINISHED",
                "format": "TV",
                "season": "FALL",
                "seasonYear": 2023,
                "averageScore": 85,
                "popularity": 5000,
                "genres": ["Adventure", "Fantasy"],
                "tags": [{"name": "Magic", "rank": 90, "isMediaSpoiler": False}],
            },
        )

    captured_kwargs = {}

    async def fake_get_catalog_page(**kwargs):
        captured_kwargs.update(kwargs)
        return (
            [
                {
                    "id": 990002,
                    "idMal": 52991,
                    "title": {"romaji": "Sousou no Frieren", "english": "Frieren: Beyond Journey's End"},
                    "status": "FINISHED",
                    "format": "TV",
                    "season": "FALL",
                    "seasonYear": 2023,
                    "averageScore": 91,
                    "popularity": 400000,
                    "genres": ["Adventure", "Fantasy"],
                },
                # Bad payload without 'id' should be isolated by savepoint without aborting the batch
                {"title": {"romaji": "Broken Entry"}},
            ],
            True,
        )

    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(side_effect=fake_get_catalog_page))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(
            "/api/v1/search",
            params={
                "q": "Frieren",
                "genres": "Adventure,Fantasy",
                "tag": "Magic",
                "season": "FALL",
                "min_score": 8.0,
                "per_page": 20,
            },
        )
        assert res.status_code == 200
        body = res.json()
        titles = [item["title_romaji"] for item in body["items"]]
        assert "Sousou no Frieren" in titles
        assert body["has_next"] is True

    assert captured_kwargs["search"] == "Frieren"
    assert captured_kwargs["genres"] == ["Adventure", "Fantasy"]
    assert captured_kwargs["tag"] == "Magic"
    assert captured_kwargs["season"] == "FALL"
    assert captured_kwargs["min_score"] == 8.0
    assert captured_kwargs["sort"] == ["SEARCH_MATCH"]


@pytest.mark.asyncio
async def test_search_preserves_anilist_synonym_match_not_in_sql_ilike(monkeypatch):
    """Synonym/abbreviation queries like 'SnK' preserve AniList matches even if SQL ILIKE doesn't match the title."""
    monkeypatch.setattr(
        anilist_client,
        "get_catalog_page",
        AsyncMock(
            return_value=(
                [
                    {
                        "id": 990003,
                        "idMal": 16498,
                        "title": {"romaji": "Shingeki no Kyojin", "english": "Attack on Titan"},
                        "status": "FINISHED",
                        "format": "TV",
                        "averageScore": 85,
                        "popularity": 800000,
                        "genres": ["Action"],
                    }
                ],
                False,
            )
        ),
    )
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/search", params={"q": "SnK"})
        assert res.status_code == 200
        body = res.json()
        assert body["total"] >= 1
        assert any(item["title_romaji"] == "Shingeki no Kyojin" for item in body["items"])


@pytest.mark.asyncio
async def test_search_cascades_to_jikan_and_kitsu_when_upstream_fails(monkeypatch):
    """Search cascades AniList -> Jikan -> Kitsu and upserts provider results without duplicates."""
    # 1. AniList fails -> Jikan succeeds
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(side_effect=RuntimeError("AniList 429")))
    monkeypatch.setattr(
        jikan_client,
        "search_anime",
        AsyncMock(
            return_value=(
                [
                    {
                        "mal_id": 990101,
                        "title_romaji": "Jikan Fallback Show",
                        "title_english": "Jikan Fallback",
                        "status": "FINISHED",
                        "format": "TV",
                        "avg_score": 7.9,
                        "popularity": 12000,
                        "source": "jikan",
                        "genres": ["Action"],
                        "tags": [],
                    }
                ],
                False,
            )
        ),
    )
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res_jikan = await client.get("/api/v1/search", params={"q": "Jikan Fallback"})
        assert res_jikan.status_code == 200
        assert any(i["title_romaji"] == "Jikan Fallback Show" for i in res_jikan.json()["items"])

    # 2. AniList & Jikan empty -> Kitsu succeeds
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(
        kitsu_client,
        "search_anime",
        AsyncMock(
            return_value=(
                [
                    {
                        "mal_id": None,
                        "title_romaji": "Kitsu Fallback Odyssey",
                        "title_english": "Kitsu Odyssey",
                        "status": "FINISHED",
                        "format": "MOVIE",
                        "avg_score": 8.1,
                        "popularity": 9000,
                        "source": "kitsu",
                        "genres": [],
                        "tags": [],
                    }
                ],
                False,
            )
        ),
    )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res_kitsu = await client.get("/api/v1/search", params={"q": "Kitsu Fallback"})
        assert res_kitsu.status_code == 200
        assert any(i["title_romaji"] == "Kitsu Fallback Odyssey" for i in res_kitsu.json()["items"])

    async with async_session_factory() as db:
        res = await db.execute(select(Anime).where(Anime.title_romaji == "Kitsu Fallback Odyssey"))
        assert res.scalar_one_or_none() is not None


@pytest.mark.asyncio
async def test_search_suggestions_falls_back_to_jikan_when_local_and_anilist_empty(monkeypatch):
    """Autocomplete suggestions supplement empty local/AniList results from Jikan."""
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(
        jikan_client,
        "search_anime",
        AsyncMock(
            return_value=(
                [
                    {
                        "mal_id": 990202,
                        "title_romaji": "Zoku Fallback Suggestion",
                        "title_english": "Zoku Suggestion",
                        "status": "FINISHED",
                        "format": "TV",
                        "avg_score": 8.2,
                        "popularity": 15000,
                        "source": "jikan",
                        "genres": [],
                        "tags": [],
                    }
                ],
                False,
            )
        ),
    )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/search/suggestions", params={"q": "Zoku Fallback", "limit": 5})
        assert res.status_code == 200
        titles = [s["title_romaji"] for s in res.json()]
        assert "Zoku Fallback Suggestion" in titles


@pytest.mark.asyncio
async def test_search_discovery_returns_live_db_metadata():
    """Search discovery endpoint returns live genres, tags, and trending terms from DB."""
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(
            db,
            {
                "id": 990301,
                "title": {"romaji": "Steins;Gate", "english": "Steins;Gate"},
                "status": "FINISHED",
                "format": "TV",
                "averageScore": 90,
                "popularity": 500000,
                "genres": ["Sci-Fi", "Thriller"],
                "tags": [{"name": "Time Manipulation", "rank": 95, "isMediaSpoiler": False}],
            },
        )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/search/discovery")
        assert res.status_code == 200
        body = res.json()
        assert "Sci-Fi" in body["genres"]
        assert len(body["popular_tags"]) > 0
        assert len(body["trending_terms"]) > 0
        if len(body["popular_tags"]) < 24:
            assert "Time Manipulation" in body["popular_tags"]
        else:
            async with async_session_factory() as db:
                tag_rows = (await db.execute(select(AnimeTag.name).distinct())).scalars().all()
                assert set(body["popular_tags"]).issubset(set(tag_rows))


@pytest.mark.asyncio
async def test_search_resolves_genre_typos_localized_genres_and_title_typos(monkeypatch):
    """Search recovers from genre typos ('advanture'), localized genres ('アドベンチャー'), and title typos ('Frieran')."""
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(
            db,
            {
                "id": 990401,
                "title": {"romaji": "Sousou no Frieren", "english": "Frieren: Beyond Journey's End"},
                "status": "FINISHED",
                "format": "TV",
                "averageScore": 91,
                "popularity": 450000,
                "genres": ["Adventure", "Fantasy"],
                "tags": [],
            },
        )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Typo in genre ("advanture" -> "Adventure")
        res_typo = await client.get("/api/v1/search", params={"q": "advanture"})
        assert res_typo.status_code == 200
        assert any(i["title_romaji"] == "Sousou no Frieren" for i in res_typo.json()["items"])

        # Localized Japanese genre ("アドベンチャー" -> "Adventure")
        res_ja = await client.get("/api/v1/search", params={"q": "アドベンチャー"})
        assert res_ja.status_code == 200
        assert any(i["title_romaji"] == "Sousou no Frieren" for i in res_ja.json()["items"])

        # Typo in title ("Frieran" -> "Frieren")
        res_title = await client.get("/api/v1/search", params={"q": "Frieran"})
        assert res_title.status_code == 200
        assert any(i["title_romaji"] == "Sousou no Frieren" for i in res_title.json()["items"])


@pytest.mark.asyncio
async def test_search_accepts_long_titles_up_to_200_and_rejects_excessive_queries(monkeypatch):
    """Long light-novel anime titles (>60 chars) succeed up to 200 chars; >200 chars fail validation cleanly."""
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    long_title = "Full Clearing Another World under a Goddess with Zero Believers"
    assert len(long_title) == 63

    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(
            db,
            {
                "id": 990499,
                "title": {"romaji": long_title, "english": long_title},
                "status": "NOT_YET_RELEASED",
                "format": "TV",
                "popularity": 12000,
                "genres": ["Fantasy"],
                "tags": [],
            },
        )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/search", params={"q": long_title})
        assert res.status_code == 200
        assert any(i["title_romaji"] == long_title for i in res.json()["items"])

        res_sugg = await client.get("/api/v1/search/suggestions", params={"q": long_title})
        assert res_sugg.status_code == 200
        assert any(s["title_romaji"] == long_title for s in res_sugg.json())

        res_too_long = await client.get("/api/v1/search", params={"q": "a" * 201})
        assert res_too_long.status_code == 422

