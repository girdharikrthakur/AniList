import pytest
from app.db.database import async_session_factory
from app.models.anime import Anime
from app.services.anime_service import AnimeService
from sqlalchemy import select, func


@pytest.mark.asyncio
async def test_zero_duplication_cross_provider_sync():
    """Verify that syncing the same anime from Kitsu and then AniList merges in-place with 0 duplicates."""
    async with async_session_factory() as db:
        # Step 1: Ingest mock Kitsu item (no AniList ID, no MAL ID, slightly varied punctuation)
        kitsu_data = {
            "title_romaji": "Boku no Hero Academia: You're Next",
            "title_english": "My Hero Academia: You're Next",
            "season_year": 2024,
            "format": "MOVIE",
            "description": "Deku and class 1-A face Dark Might.",
            "source": "kitsu",
        }
        item_kitsu = await AnimeService.upsert_from_provider(db, kitsu_data, commit=True)
        initial_id = item_kitsu.id
        assert initial_id is not None
        assert item_kitsu.anilist_id is None

        # Step 2: Now sync from AniList with an AniList ID and title variation
        anilist_payload = {
            "id": 169542,
            "idMal": 55850,
            "title": {
                "romaji": "Boku no Hero Academia the Movie: You're Next",
                "english": "My Hero Academia the Movie: You're Next",
                "native": "僕のヒーローアカデミア THE MOVIE ユアネクスト",
            },
            "description": "Deku and class 1-A face Dark Might in this thrilling movie.",
            "coverImage": {"large": "https://example.com/cover.jpg", "medium": "https://example.com/cover_m.jpg"},
            "bannerImage": "https://example.com/banner.jpg",
            "status": "FINISHED",
            "format": "MOVIE",
            "episodes": 1,
            "duration": 110,
            "season": "SUMMER",
            "seasonYear": 2024,
            "averageScore": 78,
            "popularity": 120000,
            "genres": ["Action", "Super Power"],
            "tags": [],
        }
        item_anilist = await AnimeService.upsert_from_anilist(db, anilist_payload, commit=True)

        # Step 3: Verify the record was merged IN-PLACE and NOT duplicated
        assert item_anilist.id == initial_id, f"Expected ID {initial_id}, but got duplicated row {item_anilist.id}"
        assert item_anilist.anilist_id == 169542
        assert item_anilist.mal_id == 55850
        assert item_anilist.title_native == "僕のヒーローアカデミア THE MOVIE ユアネクスト"

        # Verify exact row count by title
        count_res = await db.execute(
            select(func.count(Anime.id)).where(Anime.anilist_id == 169542)
        )
        assert count_res.scalar() == 1


@pytest.mark.asyncio
async def test_resolve_existing_anime_punctuation_tolerance():
    """Verify that title canonicalization handles colons, hyphens, and whitespace variations."""
    async with async_session_factory() as db:
        # Seed an item with colon
        seed_data = {
            "title_romaji": "Blue Lock: Episode Nagi",
            "season_year": 2024,
            "format": "MOVIE",
            "source": "kitsu",
        }
        seeded = await AnimeService.upsert_from_provider(db, seed_data, commit=True)
        assert seeded.id is not None

        # Check matching with hyphen instead of colon
        matched = await AnimeService.resolve_existing_anime(
            db,
            title_romaji="Blue Lock - Episode Nagi",
            season_year=2024,
            format="MOVIE",
        )
        assert matched is not None
        assert matched.id == seeded.id
