import pytest
from unittest.mock import AsyncMock, MagicMock, patch
from app.services.sync.catalog_reverify_service import CatalogReverifyService
from app.models.anime import Anime


@pytest.mark.asyncio
async def test_catalog_reverify_initial_status():
    service = CatalogReverifyService()
    status = service.get_status()
    assert status["is_running"] is False
    assert status["mode"] == "full"
    assert status["scanned_count"] == 0
    assert status["healed_count"] == 0
    assert status["banners_recovered"] == 0
    assert status["percent_complete"] == 0.0


@pytest.mark.asyncio
async def test_catalog_reverify_start_and_stop():
    service = CatalogReverifyService()
    
    with patch.object(service, "_worker_loop", new_callable=AsyncMock) as mock_loop:
        res = await service.start(mode="banners_only", max_rpm=80)
        assert res["status"] == "started"
        assert service.is_running is True
        assert service.mode == "banners_only"
        assert service.rpm == 80

        # Starting again while running should indicate already_running
        res_already = await service.start(mode="full")
        assert res_already["status"] == "already_running"

        # Stop signal
        stop_res = await service.stop()
        assert stop_res["status"] == "stopping"
        assert service.should_stop is True


@pytest.mark.asyncio
async def test_catalog_reverify_harvest_banner_kitsu():
    service = CatalogReverifyService()
    anime = Anime(id=1, title_romaji="Attack on Titan", mal_id=16498)
    mock_provider = MagicMock()
    mock_http = AsyncMock()

    # Mock Kitsu returning cover_image
    kitsu_info = {
        "cover_image": "https://media.kitsu.io/anime/cover_images/1/original.jpg",
    }

    with patch("app.services.sync.catalog_reverify_service.kitsu_client.get_anime_info", new_callable=AsyncMock) as mock_kitsu, \
         patch("app.services.sync.catalog_reverify_service.cache_image_asset", new_callable=AsyncMock) as mock_cache:
        
        mock_kitsu.return_value = kitsu_info
        mock_cache.return_value = "/media/cached/banners/1_harvested.jpg"

        url = await service._harvest_banner(anime=anime, provider=mock_provider, http_client=mock_http)
        assert url == "/media/cached/banners/1_harvested.jpg"
        mock_cache.assert_called_once()


@pytest.mark.asyncio
async def test_catalog_reverify_harvest_banner_jikan_fallback():
    service = CatalogReverifyService()
    anime = Anime(id=2, title_romaji="Cowboy Bebop", mal_id=1)
    mock_provider = MagicMock()
    mock_http = AsyncMock()

    # Kitsu returns None, Jikan returns picture URL
    with patch("app.services.sync.catalog_reverify_service.kitsu_client.get_anime_info", new_callable=AsyncMock) as mock_kitsu_info, \
         patch("app.services.sync.catalog_reverify_service.kitsu_client.get_screenshots", new_callable=AsyncMock) as mock_kitsu_shots, \
         patch("app.services.sync.catalog_reverify_service.jikan_client.get_pictures", new_callable=AsyncMock) as mock_jikan, \
         patch("app.services.sync.catalog_reverify_service.cache_image_asset", new_callable=AsyncMock) as mock_cache:
        
        mock_kitsu_info.return_value = None
        mock_kitsu_shots.return_value = []
        mock_jikan.return_value = ["https://cdn.myanimelist.net/images/anime/10/47347l.jpg"]
        mock_cache.return_value = "/media/cached/banners/2_harvested.jpg"

        url = await service._harvest_banner(anime=anime, provider=mock_provider, http_client=mock_http)
        assert url == "/media/cached/banners/2_harvested.jpg"
