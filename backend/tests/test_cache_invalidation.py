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


@pytest.mark.asyncio
async def test_etag_invalidates_after_catalog_change_and_supports_rfc_headers():
    import uuid
    from httpx import ASGITransport, AsyncClient
    from sqlalchemy import delete
    from app.main import app
    from app.models.anime import Anime, AnimeGenre

    uid = uuid.uuid4().hex[:8]
    test_genre = f"EtagGenre_{uid}"
    anime_id = None

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            r1 = await client.get("/api/v1/anime/genres")
            assert r1.status_code == 200
            etag1 = r1.headers["etag"]

            # Exact, weak, and comma-separated If-None-Match must return 304 while content unchanged
            r_304 = await client.get("/api/v1/anime/genres", headers={"if-none-match": etag1})
            assert r_304.status_code == 304
            r_weak = await client.get("/api/v1/anime/genres", headers={"if-none-match": f'"old", W/{etag1}'})
            assert r_weak.status_code == 304

            # Mutate catalog DB & bump catalog domain -> ETag MUST change and client must NOT receive stale 304
            async with async_session_factory() as db:
                anime = Anime(
                    title_romaji=f"ETag Invalidator {uid}",
                    is_deleted=False,
                )
                db.add(anime)
                await db.flush()
                anime_id = anime.id
                db.add(AnimeGenre(anime_id=anime.id, genre=test_genre))
                await db.commit()
                await SyncVersionService.bump_domains(db, ["catalog"])

            r2 = await client.get("/api/v1/anime/genres", headers={"if-none-match": etag1})
            assert r2.status_code == 200
            assert r2.headers["etag"] != etag1
            assert any(item["genre"] == test_genre for item in r2.json())
    finally:
        async with async_session_factory() as db:
            if anime_id:
                await db.execute(delete(AnimeGenre).where(AnimeGenre.anime_id == anime_id))
                await db.execute(delete(Anime).where(Anime.id == anime_id))
                await db.commit()
            await SyncVersionService.bump_domains(db, ["catalog"])


@pytest.mark.asyncio
async def test_cache_service_prefix_isolation_and_dynamic_redis_sync(monkeypatch):
    import asyncio
    from fnmatch import fnmatch
    from app.config import settings
    from app.core.cache import CacheService

    class FakeRedis:
        def __init__(self):
            self.kv: dict[str, str] = {}
            self.ttls: dict[str, int] = {}

        async def ping(self):
            return True

        async def get(self, key: str):
            return self.kv.get(key)

        async def set(self, key: str, value: str, ex: int = 60, nx: bool = False):
            if nx and key in self.kv:
                return False
            self.kv[key] = value
            self.ttls[key] = ex
            return True

        async def delete(self, *keys: str):
            for k in keys:
                self.kv.pop(k, None)
                self.ttls.pop(k, None)

        async def scan(self, cursor: int, match: str = "*", count: int = 200):
            matched = [k for k in list(self.kv.keys()) if fnmatch(k, match)]
            return 0, matched

        async def eval(self, script: str, numkeys: int, key: str, ttl: int):
            val = int(self.kv.get(key, "0")) + 1
            self.kv[key] = str(val)
            self.ttls[key] = int(ttl)
            return [val, int(ttl)]

        async def aclose(self):
            return None

    fake_redis = FakeRedis()
    fake_redis.kv["other_env:catalog:keep"] = '{"keep": true}'

    svc = CacheService()
    svc._key_prefix = "anitrack:"
    svc._redis = fake_redis
    svc._redis_init_attempted = True

    # 1. Key prefix is applied in Redis and no stale duplicate is written into _local_store
    await svc.set_raw("catalog:sample", "v1", ttl_seconds=120)
    assert "anitrack:catalog:sample" in fake_redis.kv
    assert "anitrack:catalog:sample" not in svc._local_store
    assert await svc.get_raw("catalog:sample") == "v1"

    # 2. Sync invalidation reaches Redis even when settings.REDIS_URL is None
    monkeypatch.setattr(settings, "REDIS_URL", None)
    svc.delete_prefix_sync("catalog:")
    await asyncio.sleep(0)
    assert "anitrack:catalog:sample" not in fake_redis.kv
    assert "other_env:catalog:keep" in fake_redis.kv

    # 3. Atomic rate limit sets TTL on Redis with prefix
    allowed, remaining, ttl = await svc.check_rate_limit("login:1.2.3.4", limit=2, window_seconds=90)
    assert allowed is True
    assert remaining == 1
    assert ttl == 90
    assert fake_redis.ttls["anitrack:login:1.2.3.4"] == 90

    # 4. reconfigure clears local fallback store
    svc._local_store["anitrack:stale"] = (9999999999.0, "old")
    svc._redis = None
    await svc.reconfigure(redis_url=None, enabled=False, key_prefix="v2:")
    assert svc._local_store == {}


@pytest.mark.asyncio
async def test_singleflight_eviction_preserves_locked_entries_and_search_purge():
    import asyncio
    import uuid
    from sqlalchemy import delete
    from app.core.cache import CacheService
    from app.models.anime import Anime
    from app.services.admin_service import AdminService
    from app.services.search_service import SearchService

    svc = CacheService()
    # Fill 4097 idle locks + 1 held lock
    for i in range(4097):
        svc._singleflight_locks[f"k:{i}"] = asyncio.Lock()
    active_lock = asyncio.Lock()
    await active_lock.acquire()
    svc._singleflight_locks["anitrack:active"] = active_lock

    async def _factory():
        return {"ok": True}

    res = await svc.get_or_set_singleflight("active_trigger", 60, _factory)
    assert res == {"ok": True}
    assert "anitrack:active" in svc._singleflight_locks
    active_lock.release()

    # Verify featured prefix & search keys are under catalog: and deleted anime excluded from quick index
    uid = uuid.uuid4().hex[:8]
    deleted_id = None
    try:
        await cache_service.set_raw("catalog:featured:f18_True", "[]", ttl_seconds=60)
        await cache_service.set_raw("catalog:search_cache:test", "{}", ttl_seconds=60)
        await cache_service.set_raw("catalog:sugg_cache:test:5", "[]", ttl_seconds=60)
        async with async_session_factory() as db:
            deleted_anime = Anime(
                title_romaji=f"DeletedQuickIndex {uid}",
                popularity=999999999,
                is_deleted=True,
            )
            db.add(deleted_anime)
            await db.commit()
            await db.refresh(deleted_anime)
            deleted_id = deleted_anime.id

            await AdminService._invalidate_curation_caches(db)
            assert await cache_service.get_raw("catalog:featured:f18_True") is None
            assert await cache_service.get_raw("catalog:search_cache:test") is None
            assert await cache_service.get_raw("catalog:sugg_cache:test:5") is None

            await cache_service.delete("catalog:quick_search_index")
            qi = await SearchService.get_quick_index(db, limit=100)
            assert not any(item.id == deleted_id for item in qi.items)
    finally:
        if deleted_id:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id == deleted_id))
                await db.commit()


@pytest.mark.asyncio
async def test_public_anime_routes_return_304_when_if_none_match_matches():
    import uuid as _uuid
    from httpx import ASGITransport as _ASGITransport, AsyncClient as _AsyncClient
    from sqlalchemy import delete as _delete
    from app.main import app as _app
    from app.models.anime import Anime as _Anime

    uid = _uuid.uuid4().hex[:8]
    anime_id = None
    async with async_session_factory() as db:
        anime = _Anime(
            title_romaji=f"ETag Probe {uid}",
            title_english=f"ETag Probe {uid}",
            format="TV",
            status="FINISHED",
            popularity=5000,
            is_custom=True,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    try:
        async with _AsyncClient(transport=_ASGITransport(app=_app), base_url="http://test") as client:
            bundle_res = await client.get("/api/v1/anime/discover-bundle")
            assert bundle_res.status_code == 200
            bundle_etag = bundle_res.headers.get("etag")
            assert bundle_etag
            bundle_304 = await client.get(
                "/api/v1/anime/discover-bundle",
                headers={"If-None-Match": bundle_etag},
            )
            assert bundle_304.status_code == 304

            detail_res = await client.get(f"/api/v1/anime/{anime_id}")
            assert detail_res.status_code == 200
            detail_etag = detail_res.headers.get("etag")
            assert detail_etag
            detail_304 = await client.get(
                f"/api/v1/anime/{anime_id}",
                headers={"If-None-Match": detail_etag},
            )
            assert detail_304.status_code == 304
    finally:
        if anime_id:
            async with async_session_factory() as db:
                await db.execute(_delete(_Anime).where(_Anime.id == anime_id))
                await db.commit()
