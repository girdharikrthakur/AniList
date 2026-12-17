import pytest
from app.services.storage.local_provider import LocalStorageProvider
from app.services.storage.s3_provider import S3StorageProvider
from app.services.storage.manager import is_already_cached, DEFAULT_STORAGE_CONFIG
from app.services.admin_service import mask_secret


def test_mask_secret():
    assert mask_secret("") == ""
    assert mask_secret(None) == ""
    assert mask_secret("123") == "••••"
    assert mask_secret("my_secret_token_1234") == "••••••••1234"


def test_is_already_cached():
    # Source URLs
    assert not is_already_cached("https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx123.jpg")
    assert not is_already_cached("https://cdn.myanimelist.net/images/anime/123.jpg")
    assert not is_already_cached("https://media.kitsu.app/anime/poster_images/123/large.jpg")
    assert not is_already_cached(None)

    # Cached URLs
    assert is_already_cached("https://pub-abc123def456.r2.dev/covers/123_large.jpg")
    assert is_already_cached("https://123456.r2.cloudflarestorage.com/my-bucket/covers/123_large.jpg")
    assert is_already_cached("/media/cached/covers/123_large.jpg")
    assert is_already_cached("media/cached/covers/123_large.jpg")
    assert is_already_cached("http://localhost:8000/media/cached/covers/123_large.jpg")
    assert is_already_cached("https://cdn.anitrack.app/covers/123_large.jpg", public_base_url="https://cdn.anitrack.app")


def test_normalize_media_url_and_schemas():
    from app.schemas.anime import normalize_media_url, AnimeListItem
    from app.schemas.admin import AdminAnimeRow

    # Relative paths expanded
    assert normalize_media_url("/media/cached/covers/875_large.jpg") == "http://localhost:8000/media/cached/covers/875_large.jpg"
    assert normalize_media_url("media/cached/covers/875_large.jpg") == "http://localhost:8000/media/cached/covers/875_large.jpg"

    # Absolute URLs untouched
    assert normalize_media_url("https://s4.anilist.co/cover.jpg") == "https://s4.anilist.co/cover.jpg"
    assert normalize_media_url(None) is None

    # Schema validators
    item = AnimeListItem(
        id=875,
        title_romaji="HeroAca",
        cover_image_large="/media/cached/covers/875_large.jpg",
        banner_image="/media/cached/banners/875.jpg",
    )
    assert item.cover_image_large == "http://localhost:8000/media/cached/covers/875_large.jpg"
    assert item.banner_image == "http://localhost:8000/media/cached/banners/875.jpg"

    row = AdminAnimeRow(
        id=875,
        title_romaji="HeroAca",
        cover_image_large="/media/cached/covers/875_large.jpg",
    )
    assert row.cover_image_large == "http://localhost:8000/media/cached/covers/875_large.jpg"


def test_local_storage_provider_lifecycle(tmp_path):
    provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")

    # 1. Test diagnostics
    diag = provider.test_connection()
    assert diag.success is True
    assert diag.checks["write_permission"] is True
    assert diag.checks["read_permission"] is True
    assert diag.checks["delete_permission"] is True
    assert diag.latency_ms is not None

    # 2. Upload
    test_key = "covers/test_anime_1.jpg"
    test_bytes = b"fake-jpeg-bytes-anitrack"
    url = provider.upload_bytes(test_key, test_bytes, "image/jpeg")
    assert url == "/media/cached/covers/test_anime_1.jpg"

    # 3. Head & Download
    meta = provider.head_object(test_key)
    assert meta is not None
    assert meta["content_length"] == len(test_bytes)

    downloaded = provider.download_bytes(test_key)
    assert downloaded == test_bytes

    # 4. Delete
    deleted = provider.delete_object(test_key)
    assert deleted is True
    assert provider.head_object(test_key) is None
    assert provider.download_bytes(test_key) is None


def test_s3_storage_provider_r2_endpoint_resolution():
    provider = S3StorageProvider(
        bucket_name="anitrack-media",
        account_id="cf_account_12345",
        access_key_id="key123",
        secret_access_key="sec123",
        public_base_url="https://cdn.anitrack.app",
        provider_name="r2",
    )
    assert provider.endpoint_url == "https://cf_account_12345.r2.cloudflarestorage.com"
    assert provider.get_public_url("covers/anime_1.jpg") == "https://cdn.anitrack.app/covers/anime_1.jpg"

    # Custom endpoint (e.g. MinIO / Wasabi)
    provider_minio = S3StorageProvider(
        bucket_name="my-bucket",
        endpoint_url="http://localhost:9000",
        access_key_id="minioadmin",
        secret_access_key="minioadmin",
        provider_name="s3",
    )
    assert provider_minio.endpoint_url == "http://localhost:9000"


def test_s3_storage_provider_missing_credentials_fails_gracefully():
    provider = S3StorageProvider(
        bucket_name="",
        access_key_id="",
        secret_access_key="",
        provider_name="r2",
    )
    diag = provider.test_connection()
    assert diag.success is False
    assert "required" in diag.message.lower()


def test_cache_audit_schemas():
    from app.schemas.admin import (
        AnimeArtworkCacheStatus,
        AnimeCategoryCacheCount,
        AnimeDynamicMetrics,
        AnimeCacheAuditStatus,
    )

    audit = AnimeCacheAuditStatus(
        anime_id=875,
        title="My Hero Academia Season 4",
        artwork=AnimeArtworkCacheStatus(
            cover_large_cached=True,
            cover_medium_cached=False,
            banner_cached=True,
            cover_large_url="http://localhost:8000/media/cached/covers/875_large.jpg",
            cover_medium_url="https://s4.anilist.co/cover.jpg",
            banner_url="http://localhost:8000/media/cached/banners/875.jpg",
        ),
        screenshots=AnimeCategoryCacheCount(total_cached=34, expected=34, is_cached=True),
        episodes=AnimeCategoryCacheCount(total_cached=25, expected=25, is_cached=True),
        characters=AnimeCategoryCacheCount(total_cached=12, expected=12, is_cached=True),
        relations=AnimeCategoryCacheCount(total_cached=4, expected=4, is_cached=True),
        streaming=AnimeCategoryCacheCount(total_cached=3, expected=3, is_cached=True),
        dynamic_metrics=AnimeDynamicMetrics(
            avg_score=7.8,
            popularity=120000,
            trending=12,
            imdb_rating=8.2,
            imdb_votes="45,000",
            status="FINISHED",
            next_airing_episode=None,
        ),
        is_fully_cached=False,
    )

    assert audit.anime_id == 875
    assert audit.artwork.cover_large_cached is True
    assert audit.screenshots.is_cached is True
    assert audit.characters.total_cached == 12
    assert audit.dynamic_metrics.imdb_rating == 8.2
    assert audit.is_fully_cached is False


@pytest.mark.asyncio
async def test_storage_backfill_worker_state():
    from app.services.storage.manager import StorageBackfillWorker

    worker = StorageBackfillWorker.get_instance()
    status = worker.get_status()
    assert "is_running" in status
    assert "status" in status
    assert "percent_complete" in status
    assert "rpm_limit" in status

    # Stop test
    worker.stop()
    assert worker.is_running is False
    assert worker.status == "STOPPED"


@pytest.mark.asyncio
async def test_filter_18_plus_query_exclusion():
    from app.db.database import async_session_factory
    from app.services.anime_service import AnimeService

    async with async_session_factory() as db:
        # Test list_anime with filter_18_plus=True
        clean_res = await AnimeService.list_anime(db, page=1, per_page=50, filter_18_plus=True)
        for item in clean_res.items:
            lower_genres = [g.lower() for g in item.genres]
            assert "hentai" not in lower_genres
            assert "erotica" not in lower_genres


@pytest.mark.asyncio
async def test_cache_image_asset_negative_caches_404_urls(tmp_path, monkeypatch):
    import httpx
    from unittest.mock import AsyncMock
    from app.services.storage import manager

    manager.clear_dead_image_url_cache()
    monkeypatch.setattr(manager, "is_safe_external_url", lambda url: True)
    provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")
    dead_url = "https://s4.anilist.co/file/anilistcdn/character/large/b999999-oldhash.png"

    mock_client = AsyncMock(spec=httpx.AsyncClient)
    mock_client.get = AsyncMock(return_value=httpx.Response(404, content=b"Not Found"))

    try:
        first = await manager.cache_image_asset(dead_url, "characters/999999.jpg", provider, mock_client)
        second = await manager.cache_image_asset(dead_url, "characters/999999.jpg", provider, mock_client)
        assert first is None
        assert second is None
        assert mock_client.get.await_count == 1
    finally:
        manager.clear_dead_image_url_cache()


@pytest.mark.asyncio
async def test_upsert_refreshes_stale_external_character_and_va_images():
    from sqlalchemy import select
    from app.db.database import async_session_factory
    from app.models.character import Character, VoiceActor
    from app.services.anime_service import AnimeService

    stale_payload = {
        "id": 999881234,
        "title": {"romaji": "Cache Refresh Test Anime", "english": "Cache Refresh Test Anime"},
        "coverImage": {"large": "https://s4.anilist.co/cover.jpg", "medium": "https://s4.anilist.co/cover_m.jpg"},
        "characters": {
            "edges": [
                {
                    "role": "MAIN",
                    "node": {
                        "id": 881001,
                        "name": {"full": "Stale Hash Char"},
                        "image": {"large": "https://s4.anilist.co/file/anilistcdn/character/large/b881001-oldhash.png"},
                    },
                    "voiceActors": [
                        {
                            "name": {"full": "Test Seiyuu"},
                            "languageV2": "Japanese",
                            "image": {"large": "https://s4.anilist.co/file/anilistcdn/staff/large/n1-oldhash.png"},
                        }
                    ],
                },
                {
                    "role": "SUPPORTING",
                    "node": {
                        "id": 881002,
                        "name": {"full": "Cached Local Char"},
                        "image": {"large": "/media/cached/characters/881002.jpg"},
                    },
                    "voiceActors": [],
                },
            ]
        },
    }
    refreshed_payload = {
        "id": 999881234,
        "title": {"romaji": "Cache Refresh Test Anime", "english": "Cache Refresh Test Anime"},
        "coverImage": {"large": "https://s4.anilist.co/cover.jpg", "medium": "https://s4.anilist.co/cover_m.jpg"},
        "characters": {
            "edges": [
                {
                    "role": "MAIN",
                    "node": {
                        "id": 881001,
                        "name": {"full": "Stale Hash Char"},
                        "image": {"large": "https://s4.anilist.co/file/anilistcdn/character/large/b881001-newhash.png"},
                    },
                    "voiceActors": [
                        {
                            "name": {"full": "Test Seiyuu"},
                            "languageV2": "Japanese",
                            "image": {"large": "https://s4.anilist.co/file/anilistcdn/staff/large/n1-newhash.png"},
                        }
                    ],
                },
                {
                    "role": "SUPPORTING",
                    "node": {
                        "id": 881002,
                        "name": {"full": "Cached Local Char"},
                        "image": {"large": "https://s4.anilist.co/file/anilistcdn/character/large/b881002-new.png"},
                    },
                    "voiceActors": [],
                },
            ]
        },
    }

    async with async_session_factory() as db:
        anime = await AnimeService.upsert_from_anilist(db, stale_payload, commit=False)
        await AnimeService.upsert_from_anilist(db, refreshed_payload, commit=False)
        chars = (
            await db.execute(select(Character).where(Character.anime_id == anime.id))
        ).scalars().all()
        by_cid = {c.anilist_char_id: c for c in chars}
        assert by_cid[881001].image_url == "https://s4.anilist.co/file/anilistcdn/character/large/b881001-newhash.png"
        assert by_cid[881002].image_url == "/media/cached/characters/881002.jpg"
        va = (
            await db.execute(select(VoiceActor).where(VoiceActor.character_id == by_cid[881001].id))
        ).scalar_one()
        assert va.image_url == "https://s4.anilist.co/file/anilistcdn/staff/large/n1-newhash.png"
        await db.rollback()


@pytest.mark.asyncio
async def test_cache_image_asset_ssrf_redirect_and_format_and_size_guards(tmp_path, monkeypatch):
    import httpx
    from unittest.mock import AsyncMock
    from app.services.storage import manager

    manager.clear_dead_image_url_cache()
    provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")

    # 1. Per-hop redirect SSRF block (even if initial URL is public)
    def fake_safe_url(u: str) -> bool:
        return "127.0.0.1" not in u and "localhost" not in u

    monkeypatch.setattr(manager, "is_safe_external_url", fake_safe_url)
    redirect_client = AsyncMock(spec=httpx.AsyncClient)
    redirect_client.get = AsyncMock(
        return_value=httpx.Response(
            302,
            headers={"location": "http://127.0.0.1/latest/meta-data/"},
        )
    )
    assert (
        await manager.cache_image_asset(
            "https://cdn.example.com/cover.jpg",
            "covers/1_large_a.jpg",
            provider,
            redirect_client,
        )
        is None
    )

    # 2. Reject HTML payload masquerading as 200 OK image
    html_client = AsyncMock(spec=httpx.AsyncClient)
    html_client.get = AsyncMock(
        return_value=httpx.Response(
            200,
            content=b"<!DOCTYPE html><html><body>Access denied</body></html>" * 5,
            headers={"content-type": "text/html"},
        )
    )
    assert (
        await manager.cache_image_asset(
            "https://cdn.example.com/html.jpg",
            "covers/1_large_b.jpg",
            provider,
            html_client,
        )
        is None
    )

    # 3. Reject oversized Content-Length > 15MB
    oversized_client = AsyncMock(spec=httpx.AsyncClient)
    oversized_client.get = AsyncMock(
        return_value=httpx.Response(
            200,
            content=b"\xff\xd8\xff\xe0" + b"a" * 200,
            headers={"content-length": str(manager.MAX_IMAGE_DOWNLOAD_BYTES + 1)},
        )
    )
    assert (
        await manager.cache_image_asset(
            "https://cdn.example.com/huge.jpg",
            "covers/1_large_c.jpg",
            provider,
            oversized_client,
        )
        is None
    )

    # 4. Accept valid JPEG with versioned key and clean up with delete_cached_asset
    valid_jpeg = b"\xff\xd8\xff\xe0" + (b"\x00" * 160)
    ok_client = AsyncMock(spec=httpx.AsyncClient)
    ok_client.get = AsyncMock(
        return_value=httpx.Response(
            200,
            content=valid_jpeg,
            headers={"content-type": "image/jpeg"},
        )
    )
    key = manager.build_versioned_object_key("covers", "42_large", "https://cdn.example.com/v2.jpg")
    cached_url = await manager.cache_image_asset(
        "https://cdn.example.com/v2.jpg",
        key,
        provider,
        ok_client,
    )
    assert cached_url is not None and cached_url.endswith(key)
    assert provider.head_object(key) is not None
    assert manager.delete_cached_asset(cached_url, provider, public_base_url="/media/cached") is True
    assert provider.head_object(key) is None
    assert manager.delete_cached_asset("https://s4.anilist.co/external.jpg", provider) is False

