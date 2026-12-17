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
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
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
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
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


@pytest.mark.asyncio
async def test_quick_index_and_suggestion_normalize_media_and_include_native_title():
    from app.core.cache import cache_service
    from app.services.search_service import _quick_index_cache_key

    async with async_session_factory() as db:
        anime = Anime(
            anilist_id=990512,
            title_romaji="Relative Quick Index Anime",
            title_english="Relative Quick Index",
            title_native="相対インデックス",
            cover_image_medium="/media/cached/covers/990512_m.jpg",
            cover_image_large="media/cached/covers/990512_l.jpg",
            status="FINISHED",
            format="TV",
            popularity=999999,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    await cache_service.delete(_quick_index_cache_key)
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res_qi = await client.get("/api/v1/search/quick-index", params={"limit": 100})
            assert res_qi.status_code == 200
            match = next((x for x in res_qi.json()["items"] if x["id"] == anime_id), None)
            assert match is not None
            assert match["title_native"] == "相対インデックス"
            assert match["cover_image_medium"] == "http://localhost:8000/media/cached/covers/990512_m.jpg"
            assert match["cover_image_large"] == "http://localhost:8000/media/cached/covers/990512_l.jpg"

            res_sugg = await client.get("/api/v1/search/suggestions", params={"q": "Relative Quick Index"})
            assert res_sugg.status_code == 200
            s_match = next((x for x in res_sugg.json() if x["id"] == anime_id), None)
            assert s_match is not None
            assert s_match["cover_image_medium"] == "http://localhost:8000/media/cached/covers/990512_m.jpg"
    finally:
        await cache_service.delete(_quick_index_cache_key)
        async with async_session_factory() as db:
            row = await db.get(Anime, anime_id)
            if row:
                await db.delete(row)
                await db.commit()


@pytest.mark.asyncio
async def test_search_deduplicates_duplicate_kitsu_and_anilist_entries(monkeypatch):
    """Cross-source duplicates sharing canonical romaji/year/format collapse to the richer AniList record."""
    from app.core.cache import cache_service
    from app.services.search_service import _quick_index_cache_key

    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    async with async_session_factory() as db:
        canonical = Anime(
            anilist_id=990777,
            mal_id=50777,
            title_romaji="Dedupe Test Paladin Season 2",
            title_english="Dedupe Test Paladin: Rust Mountains",
            status="FINISHED",
            format="TV",
            season_year=2023,
            popularity=20000,
        )
        orphan_dup = Anime(
            anilist_id=None,
            mal_id=None,
            source="kitsu",
            title_romaji="Dedupe Test Paladin: Season 2",
            title_english="Dedupe Test Paladin: Rust Mountain",
            status="FINISHED",
            format="TV",
            season_year=2023,
            popularity=25000,
        )
        db.add_all([canonical, orphan_dup])
        await db.commit()
        await db.refresh(canonical)
        await db.refresh(orphan_dup)
        canon_id, dup_id = canonical.id, orphan_dup.id

    await cache_service.delete(_quick_index_cache_key)
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.get("/api/v1/search", params={"q": "Dedupe Test Paladin", "per_page": 20})
            assert res.status_code == 200
            items = res.json()["items"]
            assert [i["id"] for i in items] == [canon_id]

            res_qi = await client.get("/api/v1/search/quick-index", params={"limit": 1200})
            assert res_qi.status_code == 200
            qi_matches = [i["id"] for i in res_qi.json()["items"] if i["id"] in (canon_id, dup_id)]
            assert qi_matches == [canon_id]
    finally:
        await cache_service.delete(_quick_index_cache_key)
        async with async_session_factory() as db:
            for row_id in (canon_id, dup_id):
                row = await db.get(Anime, row_id)
                if row:
                    await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_search_merges_fts_local_matches_with_newly_synced_online_results(monkeypatch):
    """When FTS5 matches partial local rows, newly synced online items are included, sorted, and counted."""
    from app.core.cache import cache_service

    created_ids = []
    async with async_session_factory() as db:
        local_ova = Anime(
            anilist_id=990811,
            title_romaji="Solaria OVA Local",
            title_english="Solaria OVA",
            status="FINISHED",
            format="OVA",
            popularity=5000,
            avg_score=7.4,
        )
        db.add(local_ova)
        await db.commit()
        await db.refresh(local_ova)
        created_ids.append(local_ova.id)

    monkeypatch.setattr(
        anilist_client,
        "get_catalog_page",
        AsyncMock(
            return_value=(
                [
                    {
                        "id": 990812,
                        "title": {"romaji": "Solaria Chronicles", "english": "Solaria Chronicles"},
                        "status": "FINISHED",
                        "format": "TV",
                        "averageScore": 89,
                        "popularity": 300000,
                        "genres": ["Fantasy"],
                    },
                    {
                        "id": 990813,
                        "title": {"romaji": "Solaria Zero", "english": "Solaria Zero"},
                        "status": "FINISHED",
                        "format": "TV",
                        "averageScore": 81,
                        "popularity": 120000,
                        "genres": ["Action"],
                    },
                ],
                False,
            )
        ),
    )
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    await cache_service.delete_prefix("catalog:search_cache:")
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.get("/api/v1/search", params={"q": "Solaria", "per_page": 20, "sort": "popularity"})
            assert res.status_code == 200
            body = res.json()
            titles = [item["title_romaji"] for item in body["items"]]
            assert titles == ["Solaria Chronicles", "Solaria Zero", "Solaria OVA Local"]
            assert body["total"] == 3
    finally:
        await cache_service.delete_prefix("catalog:search_cache:")
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.anilist_id.in_([990811, 990812, 990813])))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_search_negative_cache_isolated_by_filters_and_ignores_transient_errors(monkeypatch):
    """0-result filtered miss does not poison unfiltered queries, and upstream exceptions are never negative-cached."""
    from app.core.cache import cache_service

    await cache_service.delete_prefix("catalog:search_cache:")
    await cache_service.delete_prefix("search_miss:")

    # 1. Filtered query misses cleanly -> should NOT poison unfiltered query for same title
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        miss_res = await client.get("/api/v1/search", params={"q": "ScopedMissAlpha", "year": 2099})
        assert miss_res.status_code == 200
        assert miss_res.json()["total"] == 0

    monkeypatch.setattr(
        anilist_client,
        "get_catalog_page",
        AsyncMock(
            return_value=(
                [
                    {
                        "id": 990821,
                        "title": {"romaji": "ScopedMissAlpha", "english": "ScopedMissAlpha"},
                        "status": "FINISHED",
                        "format": "TV",
                        "seasonYear": 2024,
                        "averageScore": 84,
                        "popularity": 95000,
                        "genres": ["Action"],
                    }
                ],
                False,
            )
        ),
    )

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            hit_res = await client.get("/api/v1/search", params={"q": "ScopedMissAlpha"})
            assert hit_res.status_code == 200
            assert any(i["title_romaji"] == "ScopedMissAlpha" for i in hit_res.json()["items"])

        # 2. Transient upstream exception does NOT write negative cache
        monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(side_effect=RuntimeError("timeout")))
        monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(side_effect=RuntimeError("timeout")))
        monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(side_effect=RuntimeError("timeout")))

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            err_res = await client.get("/api/v1/search", params={"q": "TransientOutageBeta"})
            assert err_res.status_code == 200
            assert err_res.json()["total"] == 0

        monkeypatch.setattr(
            anilist_client,
            "get_catalog_page",
            AsyncMock(
                return_value=(
                    [
                        {
                            "id": 990822,
                            "title": {"romaji": "TransientOutageBeta", "english": "TransientOutageBeta"},
                            "status": "FINISHED",
                            "format": "TV",
                            "averageScore": 80,
                            "popularity": 50000,
                            "genres": ["Sci-Fi"],
                        }
                    ],
                    False,
                )
            ),
        )
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            recovered_res = await client.get("/api/v1/search", params={"q": "TransientOutageBeta"})
            assert recovered_res.status_code == 200
            assert any(i["title_romaji"] == "TransientOutageBeta" for i in recovered_res.json()["items"])
    finally:
        await cache_service.delete_prefix("catalog:search_cache:")
        await cache_service.delete_prefix("search_miss:")
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.anilist_id.in_([990821, 990822])))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_search_suggestions_supplements_partial_local_with_online(monkeypatch):
    """When local DB has fewer suggestions than limit in non-test mode, online results supplement up to limit."""
    from app.config import settings
    from app.core.cache import cache_service
    import app.services.anime_service as anime_service_mod

    await cache_service.delete_prefix("catalog:sugg_cache:")
    async with async_session_factory() as db:
        local_anime = Anime(
            anilist_id=990831,
            title_romaji="SupplementSync Local",
            title_english="SupplementSync Local",
            status="FINISHED",
            format="TV",
            popularity=50000,
        )
        db.add(local_anime)
        await db.commit()

    monkeypatch.setattr(anime_service_mod, "trigger_auto_cache", lambda _aid: None)
    monkeypatch.setattr(settings, "APP_ENV", "development")
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(
        anilist_client,
        "search",
        AsyncMock(
            return_value=[
                {
                    "id": 990832,
                    "title": {"romaji": "SupplementSync Online", "english": "SupplementSync Online"},
                    "status": "FINISHED",
                    "format": "TV",
                    "averageScore": 85,
                    "popularity": 120000,
                    "genres": ["Adventure"],
                }
            ]
        ),
    )

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.get("/api/v1/search/suggestions", params={"q": "SupplementSync", "limit": 5})
            assert res.status_code == 200
            titles = [s["title_romaji"] for s in res.json()]
            assert "SupplementSync Local" in titles
            assert "SupplementSync Online" in titles
    finally:
        await cache_service.delete_prefix("catalog:sugg_cache:")
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.anilist_id.in_([990831, 990832])))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_search_multi_word_typo_missing_words_and_circuit_probe(monkeypatch):
    """Multi-word typos, dropped words, singular/plural variations, and joined words recover top relevance."""
    import time
    from app.core.cache import cache_service
    from app.services.search_service import SearchService
    from app.services.sync.http_pool import CircuitBreaker

    await cache_service.delete_prefix("catalog:search_cache:")
    await cache_service.delete_prefix("catalog:sugg_cache:")
    await cache_service.delete_prefix("search_miss:")

    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    created_ids = []
    async with async_session_factory() as db:
        galactic = Anime(
            anilist_id=990901,
            title_romaji="Ginga Eiyuu Densetsu Test",
            title_english="Legend of the Galactic Heroes",
            status="FINISHED",
            format="OVA",
            popularity=180000,
            avg_score=9.0,
        )
        legendary = Anime(
            anilist_id=990902,
            title_romaji="Densetsu no Yuusha no Densetsu",
            title_english="The Legend of the Legendary Heroes",
            status="FINISHED",
            format="TV",
            popularity=60501,
            avg_score=7.5,
        )
        db.add_all([galactic, legendary])
        await db.commit()
        await db.refresh(galactic)
        await db.refresh(legendary)
        created_ids = [galactic.id, legendary.id]

    SearchService.invalidate_title_corpus()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            for q in (
                "the legend of the legendary hero",
                "legend of the legendary heros",
                "the legend of legndary hero",
                "legend legendary heroes",
                "thelegend of legendary hero",
            ):
                res = await client.get("/api/v1/search", params={"q": q, "per_page": 10})
                assert res.status_code == 200, f"Failed query={q}: {res.text}"
                items = res.json()["items"]
                assert len(items) >= 1, f"Expected match for '{q}'"
                assert items[0]["anilist_id"] == 990902, f"Expected #1 match for '{q}', got {items[0]}"

            sugg = await client.get("/api/v1/search/suggestions", params={"q": "legend of legndary"})
            assert sugg.status_code == 200
            assert any(item["anilist_id"] == 990902 for item in sugg.json())

            # Partial local match + online upsert commit does not trigger MissingGreenlet in non-test mode
            from app.config import settings as app_settings

            prev_env = app_settings.APP_ENV
            app_settings.APP_ENV = "development"
            monkeypatch.setattr(
                kitsu_client,
                "search_anime",
                AsyncMock(
                    return_value=(
                        [
                            {
                                "mal_id": 990903,
                                "title_romaji": "Densetsu Extra Sync Test",
                                "title_english": "Legend Extra Test",
                                "status": "FINISHED",
                                "format": "TV",
                                "popularity": 1000,
                                "source": "kitsu",
                                "genres": [],
                                "tags": [],
                            }
                        ],
                        False,
                    )
                ),
            )
            try:
                sugg_dev = await client.get(
                    "/api/v1/search/suggestions",
                    params={"q": "legend of legndary", "limit": 5},
                )
                assert sugg_dev.status_code == 200
                assert any(item["anilist_id"] == 990902 for item in sugg_dev.json())
            finally:
                app_settings.APP_ENV = prev_env
                async with async_session_factory() as cleanup_db:
                    extra_row = (
                        await cleanup_db.execute(select(Anime).where(Anime.mal_id == 990903))
                    ).scalar_one_or_none()
                    if extra_row:
                        await cleanup_db.delete(extra_row)
                        await cleanup_db.commit()

        # CircuitBreaker allows periodic interactive probe after 12s non-429 outage while gating background
        brk = CircuitBreaker("test_src", failure_threshold=2, reset_timeout_s=300.0)
        brk.record_failure(None)
        brk.record_failure(None)
        assert brk.is_open is True
        assert brk.should_block(is_interactive=False) is True
        assert brk.should_block(is_interactive=True) is True
        brk._opened_at = time.monotonic() - 15.0
        assert brk.should_block(is_interactive=True) is False
        # Cooldown throttles immediate duplicate probe
        assert brk.should_block(is_interactive=True) is True
        # Explicit HTTP 429 stays strictly blocked
        brk_429 = CircuitBreaker("test_429", failure_threshold=2, reset_timeout_s=120.0)
        brk_429.record_failure(429, cooldown_s=120.0)
        brk_429._opened_at = time.monotonic() - 30.0
        assert brk_429.should_block(is_interactive=True) is True
    finally:
        await cache_service.delete_prefix("catalog:search_cache:")
        await cache_service.delete_prefix("catalog:sugg_cache:")
        await cache_service.delete_prefix("search_miss:")
        SearchService.invalidate_title_corpus()
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.id.in_(created_ids)))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_search_hedges_slow_anilist_to_fast_fallback_and_aborts_on_disconnect(monkeypatch):
    """Slow primary AniList triggers parallel hedged fallback (<2s), and disconnected callers abort before remote calls."""
    import asyncio
    import time
    from app.core.cache import cache_service
    from app.services.search_service import SearchService

    await cache_service.delete_prefix("catalog:search_cache:")
    await cache_service.delete_prefix("search_miss:")

    remote_calls = {"anilist": 0, "kitsu": 0}

    async def slow_anilist(**kwargs):
        remote_calls["anilist"] += 1
        await asyncio.sleep(2.4)
        return [], False

    async def fast_kitsu(**kwargs):
        remote_calls["kitsu"] += 1
        return (
            [
                {
                    "mal_id": 990991,
                    "title_romaji": "Hedged Kitsu Express",
                    "title_english": "Hedged Kitsu Express",
                    "status": "FINISHED",
                    "format": "TV",
                    "avg_score": 8.0,
                    "popularity": 15000,
                    "source": "kitsu",
                    "genres": ["Sci-Fi"],
                    "tags": [],
                }
            ],
            False,
        )

    monkeypatch.setattr(anilist_client, "get_catalog_page", slow_anilist)
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", fast_kitsu)

    try:
        async with async_session_factory() as db:
            # 1. Disconnected caller aborts before dispatching any remote request
            async def already_disconnected() -> bool:
                return True

            aborted_res = await SearchService.search(
                db=db,
                query="Hedged Kitsu Express",
                is_disconnected=already_disconnected,
            )
            assert aborted_res.items == []
            assert remote_calls["anilist"] == 0
            assert remote_calls["kitsu"] == 0

            # 2. Active caller hedges slow AniList (~1.05s window) and resolves Kitsu well under 2.0s
            t0 = time.perf_counter()
            res = await SearchService.search(db=db, query="Hedged Kitsu Express", per_page=10)
            elapsed = time.perf_counter() - t0
            assert elapsed < 2.1, f"Hedged search took too long: {elapsed:.2f}s"
            assert any(i.title_romaji == "Hedged Kitsu Express" for i in res.items)
            assert remote_calls["kitsu"] >= 1
    finally:
        await cache_service.delete_prefix("catalog:search_cache:")
        await cache_service.delete_prefix("search_miss:")
        SearchService.invalidate_title_corpus()
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.mal_id == 990991))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()


@pytest.mark.asyncio
async def test_ssl_context_enforces_strict_verification_and_search_error_not_negative_cached(monkeypatch):
    """OS-augmented SSLContext keeps strict validation, and provider errors skip search_miss caching."""
    import ssl
    from app.core.cache import cache_service
    from app.services.search_service import SearchService
    from app.services.sync.http_pool import build_ssl_context

    ctx = build_ssl_context()
    assert isinstance(ctx, ssl.SSLContext)
    assert ctx.verify_mode == ssl.CERT_REQUIRED
    assert ctx.check_hostname is True

    await cache_service.delete_prefix("catalog:search_cache:")
    await cache_service.delete_prefix("search_miss:")

    calls = {"anilist": 0}

    async def failing_then_recovering_anilist(**kwargs):
        calls["anilist"] += 1
        if calls["anilist"] == 1:
            raise ssl.SSLCertVerificationError("certificate verify failed")
        return (
            [
                {
                    "id": 990992,
                    "idMal": 58473,
                    "title": {
                        "romaji": 'S-Rank Monster no "Behemoth" Dakedo',
                        "english": "Beheneko: The Elf-Girl's Cat is Secretly an S-Ranked Monster!",
                    },
                    "status": "FINISHED",
                    "format": "TV",
                    "averageScore": 68,
                    "popularity": 25000,
                    "genres": ["Action", "Comedy", "Ecchi", "Fantasy"],
                }
            ],
            False,
        )

    monkeypatch.setattr(anilist_client, "get_catalog_page", failing_then_recovering_anilist)
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(side_effect=RuntimeError("TLS error")))

    try:
        async with async_session_factory() as db:
            first = await SearchService.search(db=db, query="Beheneko", per_page=10)
            assert first.total == 0

            # Second query immediately retries upstream (not suppressed by 45s search_miss cache)
            second = await SearchService.search(db=db, query="Beheneko", per_page=10)
            assert any("Beheneko" in (i.title_english or "") for i in second.items)
            assert calls["anilist"] == 2
    finally:
        await cache_service.delete_prefix("catalog:search_cache:")
        await cache_service.delete_prefix("search_miss:")
        SearchService.invalidate_title_corpus()
        async with async_session_factory() as db:
            res = await db.execute(select(Anime).where(Anime.anilist_id == 990992))
            for row in res.scalars().all():
                await db.delete(row)
            await db.commit()




