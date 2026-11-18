import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.services.anime_service import AnimeService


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
