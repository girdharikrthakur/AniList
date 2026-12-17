from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime, AnimeGenre
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.fixture(autouse=True)
def _stub_upcoming_external(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_catalog", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))


@pytest.mark.asyncio
async def test_upcoming_bundle_endpoint():
    # 1. Seed sample upcoming anime into test DB
    seeded_ids = []
    async with async_session_factory() as db:
        a_scheduled = Anime(
            title_romaji="Scheduled Anime 2026",
            title_english="Scheduled Anime 2026",
            status="NOT_YET_RELEASED",
            season="WINTER",
            season_year=2026,
            popularity=5000,
            format="TV",
        )
        a_prod = Anime(
            title_romaji="Epic Sequel Season 2",
            title_english="Epic Sequel Season 2",
            status="NOT_YET_RELEASED",
            season_year=None,
            popularity=16000,
            format="TV",
        )
        a_announced = Anime(
            title_romaji="Brand New Mystery Original",
            title_english="Brand New Mystery Original",
            status="NOT_YET_RELEASED",
            season_year=None,
            popularity=500,
            format="TV",
        )
        a_movie = Anime(
            title_romaji="Theatrical Movie Feature",
            title_english="Theatrical Movie Feature",
            status="NOT_YET_RELEASED",
            season_year=None,
            popularity=8000,
            format="MOVIE",
        )
        db.add_all([a_scheduled, a_prod, a_announced, a_movie])
        await db.commit()
        seeded_ids = [a_scheduled.id, a_prod.id, a_announced.id, a_movie.id]

    try:
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res = await client.get("/api/v1/anime/upcoming")
            assert res.status_code == 200
            data = res.json()
            assert "hero_slides" in data
            assert "rails" in data
            assert "total_upcoming" in data
            assert data["total_upcoming"] >= 4
            assert len(data["rails"]) >= 3

            # Check rails and tags
            rail_ids = {r["id"] for r in data["rails"]}
            assert "most_anticipated" in rail_ids

            all_tags = []
            for rail in data["rails"]:
                for it in rail["items"]:
                    assert it.get("release_tag") is not None
                    assert it.get("release_status") in [
                        "scheduled",
                        "in_production",
                        "just_announced",
                    ]
                    all_tags.append(it.get("release_tag"))

            assert any("2026" in t for t in all_tags)
            assert any(t == "In Production" for t in all_tags)
            assert any(t == "Just Announced" for t in all_tags)
    finally:
        async with async_session_factory() as db:
            for s_id in seeded_ids:
                item = (await db.execute(select(Anime).where(Anime.id == s_id))).scalar_one_or_none()
                if item:
                    await db.delete(item)
            await db.commit()


@pytest.mark.asyncio
async def test_upcoming_release_tag_computation():
    # 1. Anime with release year & season
    a1 = Anime(
        title_romaji="Test Scheduled",
        status="NOT_YET_RELEASED",
        season="SPRING",
        season_year=2026,
    )
    tag1, status1 = AnimeService._compute_upcoming_release_tag(a1)
    assert tag1 == "Spring 2026"
    assert status1 == "scheduled"

    # 2. Anime with release year only
    a2 = Anime(
        title_romaji="Test Scheduled Year",
        status="NOT_YET_RELEASED",
        season_year=2027,
    )
    tag2, status2 = AnimeService._compute_upcoming_release_tag(a2)
    assert tag2 == "2027"
    assert status2 == "scheduled"

    # 3. Anime in production (sequel / movie format)
    a3 = Anime(
        title_romaji="Test Sequel Season 3",
        status="NOT_YET_RELEASED",
        season_year=None,
    )
    tag3, status3 = AnimeService._compute_upcoming_release_tag(a3)
    assert tag3 == "In Production"
    assert status3 == "in_production"

    # 4. Brand new announcement without year
    a4 = Anime(
        title_romaji="New Brand Original Anime",
        status="NOT_YET_RELEASED",
        season_year=None,
        popularity=1000,
        format="TV",
    )
    tag4, status4 = AnimeService._compute_upcoming_release_tag(a4)
    assert tag4 == "Just Announced"
    assert status4 == "just_announced"


@pytest.mark.asyncio
async def test_upcoming_unknown_title_fallback():
    from app.services.anime_service import _pick_valid_title

    assert _pick_valid_title("Unknown", "   ", "Dandadan 3rd Season") == "Dandadan 3rd Season"
    assert _pick_valid_title("unknown", "n/a", None) == "TBA Release"

    seeded_id = None
    async with async_session_factory() as db:
        broken_row = Anime(
            title_romaji="Unknown",
            title_english=None,
            title_native="ダンダダン 第3期",
            status="NOT_YET_RELEASED",
            popularity=999999,
            format="TV",
        )
        db.add(broken_row)
        await db.commit()
        seeded_id = broken_row.id

    try:
        async with async_session_factory() as db:
            bundle = await AnimeService.get_upcoming_bundle(db=db, force_refresh=False)
            matching_slides = [s for s in bundle.hero_slides if s.id == seeded_id]
            assert matching_slides
            assert matching_slides[0].title == "ダンダダン 第3期"
            assert matching_slides[0].title.lower() != "unknown"
    finally:
        if seeded_id is not None:
            async with async_session_factory() as db:
                row = (await db.execute(select(Anime).where(Anime.id == seeded_id))).scalar_one_or_none()
                if row:
                    await db.delete(row)
                await db.commit()


@pytest.mark.asyncio
async def test_upcoming_filter_18_plus_and_list_item_sanitization():
    adult_item = Anime(
        id=99001,
        title_romaji="Unknown",
        title_english=None,
        title_native="アダルトテスト",
        status="NOT_YET_RELEASED",
        popularity=50000,
        format="TV",
        genres=[AnimeGenre(genre="Hentai")],
    )
    sanitized = AnimeService._to_list_item(adult_item)
    assert sanitized.title_romaji == "アダルトテスト"
    assert sanitized.title_romaji.lower() != "unknown"
    assert sanitized.genres == ["Hentai"]

    seeded_ids = []
    async with async_session_factory() as db:
        adult_db = Anime(
            title_romaji="Adult Restricted Upcoming",
            title_english="Adult Restricted Upcoming",
            status="NOT_YET_RELEASED",
            popularity=25000,
            format="TV",
            genres=[AnimeGenre(genre="Hentai")],
        )
        safe_db = Anime(
            title_romaji="All Ages Upcoming",
            title_english="All Ages Upcoming",
            status="NOT_YET_RELEASED",
            popularity=24000,
            format="TV",
            genres=[AnimeGenre(genre="Action")],
        )
        db.add_all([adult_db, safe_db])
        await db.commit()
        seeded_ids = [adult_db.id, safe_db.id]

    try:
        from app.core.cache import cache_service

        try:
            await cache_service.delete("catalog:upcoming_bundle:f18=True")
            await cache_service.delete("catalog:upcoming_bundle:f18=False")
            await cache_service.delete("catalog:upcoming_bundle")
        except Exception:
            pass

        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            filtered_res = await client.get(
                "/api/v1/anime/upcoming",
                params={"filter_18_plus": True, "force_refresh": False},
            )
            assert filtered_res.status_code == 200
            filtered_data = filtered_res.json()
            filtered_ids = {
                item["id"]
                for rail in filtered_data["rails"]
                for item in rail["items"]
            }
            assert seeded_ids[0] not in filtered_ids
            assert seeded_ids[1] in filtered_ids

            unfiltered_res = await client.get(
                "/api/v1/anime/upcoming",
                params={"filter_18_plus": False, "force_refresh": False},
            )
            assert unfiltered_res.status_code == 200
            unfiltered_data = unfiltered_res.json()
            unfiltered_ids = {
                item["id"]
                for rail in unfiltered_data["rails"]
                for item in rail["items"]
            }
            assert seeded_ids[0] in unfiltered_ids
            assert seeded_ids[1] in unfiltered_ids
    finally:
        async with async_session_factory() as db:
            for s_id in seeded_ids:
                row = (await db.execute(select(Anime).where(Anime.id == s_id))).scalar_one_or_none()
                if row:
                    await db.delete(row)
                await db.commit()


@pytest.mark.asyncio
async def test_upcoming_bundle_excludes_soft_deleted_anime():
    seeded_ids = []
    async with async_session_factory() as db:
        deleted_upcoming = Anime(
            title_romaji="Deleted Upcoming Anime",
            title_english="Deleted Upcoming Anime",
            status="NOT_YET_RELEASED",
            season="SUMMER",
            season_year=2027,
            popularity=99999,
            format="TV",
            is_deleted=True,
        )
        active_upcoming = Anime(
            title_romaji="Active Upcoming Anime",
            title_english="Active Upcoming Anime",
            status="NOT_YET_RELEASED",
            season="SUMMER",
            season_year=2027,
            popularity=50000,
            format="TV",
            is_deleted=False,
        )
        db.add_all([deleted_upcoming, active_upcoming])
        await db.commit()
        seeded_ids = [deleted_upcoming.id, active_upcoming.id]

    try:
        from app.core.cache import cache_service

        await cache_service.delete("catalog:upcoming_bundle:f18=True")
        await cache_service.delete("catalog:upcoming_bundle:f18=False")

        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res = await client.get(
                "/api/v1/anime/upcoming",
                params={"filter_18_plus": True, "force_refresh": False},
            )
            assert res.status_code == 200
            data = res.json()
            returned_ids = {
                item["id"]
                for rail in data["rails"]
                for item in rail["items"]
            }
            assert seeded_ids[0] not in returned_ids
            assert seeded_ids[1] in returned_ids
    finally:
        async with async_session_factory() as db:
            for s_id in seeded_ids:
                row = (await db.execute(select(Anime).where(Anime.id == s_id))).scalar_one_or_none()
                if row:
                    await db.delete(row)
                await db.commit()
