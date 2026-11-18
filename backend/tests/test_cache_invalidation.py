import pytest
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.services.sync_version_service import SyncVersionService


@pytest.mark.asyncio
async def test_cache_service_prefix_deletion():
    # 1. Populate multiple parameterized keys
    await cache_service.set_raw("catalog:discover_bundle:FALL:2024", '{"bundle": 1}', ttl_seconds=120)
    await cache_service.set_raw("catalog:trending:1:15", '{"trending": 1}', ttl_seconds=120)
    await cache_service.set_raw("catalog:featured", '{"featured": 1}', ttl_seconds=120)
    await cache_service.set_raw("community:posts:page_1", '{"posts": 1}', ttl_seconds=120)

    assert await cache_service.get_raw("catalog:discover_bundle:FALL:2024") is not None
    assert await cache_service.get_raw("catalog:trending:1:15") is not None
    assert await cache_service.get_raw("catalog:featured") is not None
    assert await cache_service.get_raw("community:posts:page_1") is not None

    # 2. Evict prefix "catalog:"
    await cache_service.delete_prefix("catalog:")

    # 3. Assert catalog keys are gone while community key remains
    assert await cache_service.get_raw("catalog:discover_bundle:FALL:2024") is None
    assert await cache_service.get_raw("catalog:trending:1:15") is None
    assert await cache_service.get_raw("catalog:featured") is None
    assert await cache_service.get_raw("community:posts:page_1") is not None


@pytest.mark.asyncio
async def test_sync_version_service_bump_purges_catalog_cache():
    await cache_service.set_raw("catalog:discover_bundle:WINTER:2025", '{"data": "stale"}', ttl_seconds=120)
    await cache_service.set_raw("catalog:top_by_year:2024", '{"top": []}', ttl_seconds=120)

    async with async_session_factory() as db:
        await SyncVersionService.bump_domains(db, ["catalog"])

    assert await cache_service.get_raw("catalog:discover_bundle:WINTER:2025") is None
    assert await cache_service.get_raw("catalog:top_by_year:2024") is None
