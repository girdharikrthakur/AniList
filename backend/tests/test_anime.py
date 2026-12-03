import pytest
from unittest.mock import AsyncMock
from httpx import ASGITransport, AsyncClient
from app.db.database import async_session_factory
from app.main import app
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.imdb_client import imdb_client

MOCK_ANILIST_PAYLOAD = {
    "id": 1535,
    "idMal": 1535,
    "title": {
        "romaji": "Death Note",
        "english": "Death Note",
        "native": "デスノート",
    },
    "description": "Light Yagami finds a notebook with supernatural powers.",
    "coverImage": {
        "large": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx1535-lawMgsuXDxIC.jpg",
        "medium": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/medium/bx1535-lawMgsuXDxIC.jpg",
    },
    "bannerImage": "https://s4.anilist.co/file/anilistcdn/media/anime/banner/1535-4r8eWht4jL1j.jpg",
    "status": "FINISHED",
    "format": "TV",
    "episodes": 37,
    "duration": 23,
    "season": "FALL",
    "seasonYear": 2006,
    "averageScore": 85,
    "popularity": 500000,
    "trending": 100,
    "genres": ["Mystery", "Psychological", "Supernatural", "Thriller"],
    "tags": [
        {"name": "Male Protagonist", "rank": 95, "isMediaSpoiler": False},
        {"name": "Anti-Hero", "rank": 90, "isMediaSpoiler": False},
    ],
    "characters": {
        "edges": [
            {
                "role": "MAIN",
                "node": {
                    "id": 80,
                    "name": {"full": "Light Yagami", "native": "夜神月"},
                    "image": {"large": "https://s4.anilist.co/char/80.jpg"},
                    "favourites": 95000,
                },
                "voiceActors": [
                    {
                        "id": 95,
                        "name": {"full": "Mamoru Miyano"},
                        "image": {"large": "https://s4.anilist.co/va/95.jpg"},
                        "languageV2": "Japanese",
                    }
                ],
            }
        ]
    },
    "studios": {
        "edges": [
            {
                "isMain": True,
                "node": {
                    "id": 11,
                    "name": "Madhouse",
                    "isAnimationStudio": True,
                },
            }
        ]
    },
    "externalLinks": [
        {
            "site": "Netflix",
            "url": "https://www.netflix.com/title/70204970",
            "color": "#E50914",
            "icon": "https://netflix.com/favicon.ico",
            "type": "streaming",
        }
    ],
}


def _mock_empty_external_sources(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(anilist_client, "get_airing_schedule", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))


@pytest.mark.asyncio
async def test_anime_browse_and_pagination(monkeypatch):
    _mock_empty_external_sources(monkeypatch)
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        res = await client.get("/api/v1/anime?page=1&per_page=10")
        assert res.status_code == 200
        data = res.json()
        assert "items" in data
        assert "total" in data
        assert "page" in data
        assert data["page"] == 1


@pytest.mark.asyncio
async def test_anime_detail_and_relations(monkeypatch):
    _mock_empty_external_sources(monkeypatch)
    # 1. Seed mock anime into database
    async with async_session_factory() as db:
        anime = await AnimeService.upsert_from_anilist(db, MOCK_ANILIST_PAYLOAD)
        anime_id = anime.id

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 2. Fetch anime detail by primary ID
        res = await client.get(f"/api/v1/anime/{anime_id}")
        assert res.status_code == 200
        data = res.json()
        assert data["title_romaji"].lower() == "death note"
        assert data["status"] == "FINISHED"
        assert data["episodes"] == 37
        assert "Mystery" in data["genres"]

        # Verify characters & voice actor relations
        assert len(data["characters"]) >= 1
        char_names = [c["name_full"] for c in data["characters"]]
        assert "Light Yagami" in char_names or "L Lawliet" in char_names
        all_vas = [va["name_full"] for c in data["characters"] for va in c.get("voice_actors", [])]
        assert len(all_vas) >= 1

        # Verify streaming links
        assert len(data["streaming_links"]) >= 1
        assert any(link["site"] == "Netflix" for link in data["streaming_links"])

        # Verify studios
        assert len(data["studios"]) >= 1
        assert data["studios"][0]["studio"]["name"] == "Madhouse"


@pytest.mark.asyncio
async def test_search_and_suggestions(monkeypatch):
    _mock_empty_external_sources(monkeypatch)
    # Ensure Death Note is in DB
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(db, MOCK_ANILIST_PAYLOAD)

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Search by title
        res = await client.get("/api/v1/search?q=Death")
        assert res.status_code == 200
        data = res.json()
        assert data["total"] >= 1
        assert any(item["title_romaji"].lower() == "death note" for item in data["items"])

        # 2. Search with genre filter
        res_genre = await client.get("/api/v1/search?q=Death&genre=Mystery")
        assert res_genre.status_code == 200
        assert res_genre.json()["total"] >= 1

        # 3. Autocomplete suggestions
        res_sugg = await client.get("/api/v1/search/suggestions?q=Dea")
        assert res_sugg.status_code == 200
        suggestions = res_sugg.json()
        assert len(suggestions) >= 1
        assert any(s["title_romaji"].lower() == "death note" for s in suggestions)

        # 4. Schedule endpoint
        res_sched = await client.get("/api/v1/anime/schedule?day_offset=0")
        assert res_sched.status_code == 200
        assert isinstance(res_sched.json(), list)


def test_watch_streaming_link_filtering():
    assert AnimeService.is_watch_streaming_link("Netflix", "https://www.netflix.com/title/123", "STREAMING") is True
    assert AnimeService.is_watch_streaming_link("Crunchyroll", "https://www.crunchyroll.com/series/123", "streaming") is True
    assert AnimeService.is_watch_streaming_link("Twitter", "https://twitter.com/anime", "SOCIAL") is False
    assert AnimeService.is_watch_streaming_link("Instagram", "https://instagram.com/anime", "SOCIAL") is False
    assert AnimeService.is_watch_streaming_link("Official Site", "https://example-anime.jp", "INFO") is False
    assert AnimeService.is_watch_streaming_link("Official Site", "https://example-anime.jp", "streaming") is False
    assert AnimeService.is_watch_streaming_link("X", "https://x.com/anime", None) is False


@pytest.mark.asyncio
async def test_genre_pagination_backfills_past_partial_local_page(monkeypatch):
    from app.services.anime_service import anilist_client

    async def fake_catalog_page(**kwargs):
        page = kwargs.get("page", 1)
        items = [
            {
                "id": 99000 + (page * 100) + idx,
                "idMal": 88000 + (page * 100) + idx,
                "title": {
                    "romaji": f"Sci-Fi Test {page}-{idx}",
                    "english": f"Sci-Fi Test {page}-{idx}",
                    "native": "テスト",
                },
                "coverImage": {"large": None, "medium": None},
                "status": "FINISHED",
                "format": "TV",
                "episodes": 12,
                "genres": ["Sci-Fi"],
                "popularity": 1000 - (page * 10 + idx),
            }
            for idx in range(5)
        ]
        return items, True

    monkeypatch.setattr(anilist_client, "get_catalog_page", fake_catalog_page)

    async with async_session_factory() as db:
        page_res = await AnimeService.list_anime(
            db=db,
            page=2,
            per_page=20,
            genre="Sci-Fi",
            sort="popularity",
        )
        assert page_res.has_next is True
        assert page_res.total >= 5


@pytest.mark.asyncio
async def test_anime_images_crud_and_gallery(monkeypatch):
    _mock_empty_external_sources(monkeypatch)
    from app.services.admin_service import AdminService
    from app.schemas.anime import AnimeImageCreate
    from app.models.anime import AnimeImage
    from sqlalchemy import select

    async with async_session_factory() as db:
        anime = await AnimeService.upsert_from_anilist(db, MOCK_ANILIST_PAYLOAD)
        assert anime is not None

        # 1. Add custom image
        custom_img = await AdminService.add_anime_image(
            db,
            anime.id,
            AnimeImageCreate(
                image_url="https://custom.cdn.net/screenshot_epic_01.png",
                image_type="screenshot",
                caption="L vs Light mind games",
                source="admin",
                is_custom=True,
            ),
        )
        assert custom_img.id is not None
        assert custom_img.is_custom is True
        assert custom_img.caption == "L vs Light mind games"

        # 2. List images via AdminService
        images = await AdminService.list_anime_images(db, anime.id)
        assert len(images) >= 1
        assert any(i.image_url == "https://custom.cdn.net/screenshot_epic_01.png" for i in images)

    # 3. Test public API endpoints via AsyncClient
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.get(f"/api/v1/anime/{anime.id}/images")
        assert res.status_code == 200
        data = res.json()
        assert len(data) >= 1
        assert data[0]["image_url"] == "https://custom.cdn.net/screenshot_epic_01.png"
        assert data[0]["is_custom"] is True

        # Test detail endpoint includes custom screenshot at front
        detail_res = await ac.get(f"/api/v1/anime/{anime.id}?bypass_cache=true")
        assert detail_res.status_code == 200
        detail_data = detail_res.json()
        assert "screenshots" in detail_data
        assert "https://custom.cdn.net/screenshot_epic_01.png" in detail_data["screenshots"]
        assert detail_data["screenshots"][0] == "https://custom.cdn.net/screenshot_epic_01.png"
        assert "gallery_images" in detail_data
        assert any(g["image_url"] == "https://custom.cdn.net/screenshot_epic_01.png" for g in detail_data["gallery_images"])

    # 4. Delete image via AdminService
    async with async_session_factory() as db:
        await AdminService.delete_anime_image(db, anime.id, custom_img.id)
        remaining = await AdminService.list_anime_images(db, anime.id)
        assert not any(i.id == custom_img.id for i in remaining)

