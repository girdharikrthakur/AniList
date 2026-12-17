import asyncio
from datetime import datetime, timedelta
import json
import time
import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, select

from app.auth.jwt import create_access_token
from app.core.time_utils import ensure_utc, utc_now
from app.dependencies import invalidate_user_auth_cache
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime, AnimeGenre, AnimeImage, AnimeIntegrityAudit, AnimeStudio, Studio
from app.models.character import Character
from app.models.episode import Episode
from app.models.user import User
from app.services.storage.local_provider import LocalStorageProvider
from app.services.sync import catalog_integrity_service as integrity_mod
from app.services.sync import online_fetch_service as fetch_mod
from app.services.sync.catalog_integrity_service import CatalogIntegrityService, catalog_integrity_service
from app.services.sync.online_fetch_service import FetchResult, FetchScope, anime_online_fetch_service
from app.services.sync.request_manager import RequestPriority, upstream_request_manager

_VALID_JPEG_BYTES = b"\xff\xd8\xff\xe0" + (b"ANITRACK_JPEG_PAYLOAD_" * 16)


@pytest.mark.asyncio
async def test_integrity_audit_detects_missing_db_legacy_relations_and_corrupt_storage(
    tmp_path,
    monkeypatch,
):
    local_provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")
    uid = uuid.uuid4().hex[:8]
    created_ids = []
    studio_ids = []

    async def _fake_storage_config(_db):
        return {
            "provider": "local",
            "enabled": True,
            "public_base_url": "/media/cached",
            "auto_cache_on_sync": True,
        }

    monkeypatch.setattr(integrity_mod, "get_storage_config", _fake_storage_config)
    monkeypatch.setattr(integrity_mod, "create_storage_provider", lambda _cfg: local_provider)

    # Write 0-byte corrupted file and valid JPEG files
    corrupted_cover = tmp_path / "covers" / "broken_large.jpg"
    corrupted_cover.parent.mkdir(parents=True, exist_ok=True)
    corrupted_cover.write_bytes(b"")  # 0 bytes!

    healthy_cover_url = local_provider.upload_bytes("covers/healthy_large.jpg", _VALID_JPEG_BYTES)
    healthy_med_url = local_provider.upload_bytes("covers/healthy_med.jpg", _VALID_JPEG_BYTES)
    healthy_banner_url = local_provider.upload_bytes("banners/healthy_banner.jpg", _VALID_JPEG_BYTES)
    still_urls = [
        local_provider.upload_bytes(f"stills/healthy_{i}.jpg", _VALID_JPEG_BYTES)
        for i in range(3)
    ]
    ep_thumb_url = local_provider.upload_bytes("episodes/healthy_ep1.jpg", _VALID_JPEG_BYTES)

    try:
        async with async_session_factory() as db:
            # 1. Broken anime: missing description/original_source, legacy relations, 0-byte cover, missing banner
            broken = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Broken Storage {uid}",
                format="TV",
                status="FINISHED",
                episodes=1,
                description="",
                original_source=None,
                cover_image_large="/media/cached/covers/broken_large.jpg",
                banner_image="/media/cached/banners/nonexistent.jpg",
                relations_json=json.dumps([{"id": 1001, "relation": "SEQUEL", "title": "S2", "type": "TV"}]),
            )
            # 2. Healthy anime: complete DB metadata + verified storage objects
            healthy = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Healthy Complete {uid}",
                description="Full verified synopsis.",
                original_source="MANGA",
                format="TV",
                status="FINISHED",
                episodes=1,
                cover_image_large=healthy_cover_url,
                cover_image_medium=healthy_med_url,
                banner_image=healthy_banner_url,
                imdb_rating=8.8,
                themes_json=json.dumps({"openings": ["OP 1"], "endings": ["ED 1"]}),
                trailer_url="https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                manga_source_type="Manga",
                manga_start_chapter="61",
                manga_verification_source="mangaupdates",
                relations_json=json.dumps(
                    [
                        {
                            "id": 2002,
                            "relation": "ADAPTATION",
                            "media_type": "MANGA",
                            "title": "Healthy Manga",
                            "type": "MANGA",
                        }
                    ]
                ),
            )
            studio = Studio(name=f"AuditStudio_{uid}", is_animation_studio=True)
            db.add_all([broken, healthy, studio])
            await db.commit()
            await db.refresh(broken)
            await db.refresh(healthy)
            await db.refresh(studio)
            created_ids = [broken.id, healthy.id]
            studio_ids = [studio.id]

            db.add(AnimeGenre(anime_id=healthy.id, genre="Adventure"))
            db.add(AnimeStudio(anime_id=healthy.id, studio_id=studio.id, is_main=True))
            db.add(Episode(anime_id=healthy.id, number=1, title="Premiere", thumbnail_url=ep_thumb_url))
            for idx in range(4):
                db.add(
                    Character(
                        anime_id=healthy.id,
                        anilist_char_id=900000 + idx,
                        name_full=f"Char {idx}",
                        role="MAIN",
                    )
                )
            for url in still_urls:
                db.add(AnimeImage(anime_id=healthy.id, image_url=url, image_type="screenshot", source="kitsu"))
            await db.commit()

            broken_audit = await catalog_integrity_service.audit_anime(
                db, broken.id, verify_storage=True, persist=True
            )
            assert broken_audit["integrity_status"] == "NEEDS_REPAIR"
            assert broken_audit["db_verified"] is False
            assert broken_audit["storage_verified"] is False
            assert "description" in broken_audit["missing_fields"]
            assert "original_source" in broken_audit["missing_fields"]
            assert "relations_legacy_schema" in broken_audit["missing_fields"]
            reasons = {item["reason"] for item in broken_audit["broken_assets"]}
            assert "zero_byte_object" in reasons
            assert "missing_object" in reasons

            healthy_audit = await catalog_integrity_service.audit_anime(
                db, healthy.id, verify_storage=True, persist=True
            )
            assert healthy_audit["integrity_status"] == "HEALTHY"
            assert healthy_audit["db_verified"] is True
            assert healthy_audit["storage_verified"] is True
            assert healthy_audit["completeness_score"] == 100.0
            assert healthy_audit["broken_assets"] == []
            assert healthy_audit["missing_fields"] == []

            persisted_rows = (
                await db.execute(
                    select(AnimeIntegrityAudit).where(AnimeIntegrityAudit.anime_id.in_(created_ids))
                )
            ).scalars().all()
            assert {r.anime_id: r.status for r in persisted_rows} == {
                broken.id: "NEEDS_REPAIR",
                healthy.id: "HEALTHY",
            }
    finally:
        async with async_session_factory() as db:
            if created_ids:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
            if studio_ids:
                await db.execute(delete(Studio).where(Studio.id.in_(studio_ids)))
            await db.commit()


@pytest.mark.asyncio
async def test_online_fetch_service_ingests_all_sources_respects_priority_and_caches_storage(
    tmp_path,
    monkeypatch,
):
    local_provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")
    uid = uuid.uuid4().hex[:8]
    created_ids = []
    recorded_priorities = []

    async def _fake_storage_config(_db):
        return {
            "provider": "local",
            "enabled": True,
            "public_base_url": "/media/cached",
            "auto_cache_on_sync": True,
        }

    monkeypatch.setattr(fetch_mod, "get_storage_config", _fake_storage_config)
    monkeypatch.setattr(fetch_mod, "create_storage_provider", lambda _cfg: local_provider)
    monkeypatch.setattr(integrity_mod, "get_storage_config", _fake_storage_config)
    monkeypatch.setattr(integrity_mod, "create_storage_provider", lambda _cfg: local_provider)

    async def _fake_get_anime_by_id(al_id: int, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("anilist_detail", int(priority)))
        return {
            "id": al_id,
            "idMal": 52991,
            "title": {
                "romaji": f"Frieren Test {uid}",
                "english": "Frieren Test",
                "native": "葬送のフリーレン",
            },
            "description": "Synced description across all online providers.",
            "coverImage": {
                "extraLarge": "https://s4.anilist.co/file/anilistcdn/cover.jpg",
                "large": "https://s4.anilist.co/file/anilistcdn/cover.jpg",
                "medium": "https://s4.anilist.co/file/anilistcdn/cover_med.jpg",
            },
            "bannerImage": "https://s4.anilist.co/file/anilistcdn/banner.jpg",
            "status": "FINISHED",
            "format": "TV",
            "episodes": 1,
            "source": "MANGA",
            "genres": ["Adventure", "Fantasy"],
            "studios": {"edges": [{"isMain": True, "node": {"name": f"Madhouse_{uid}", "isAnimationStudio": True}}]},
            "characters": {"edges": []},
        }

    async def _fake_get_relations_and_airing(al_id: int, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("anilist_relations", int(priority)))
        return {
            "id": al_id,
            "source": "MANGA",
            "relations": {
                "edges": [
                    {
                        "relationType": "ADAPTATION",
                        "node": {
                            "id": 118586,
                            "type": "MANGA",
                            "format": "MANGA",
                            "status": "RELEASING",
                            "title": {"romaji": "Sousou no Frieren", "english": "Frieren"},
                            "coverImage": {"large": "https://s4.anilist.co/file/manga.jpg"},
                            "seasonYear": 2020,
                        },
                    }
                ]
            },
        }

    async def _fake_kitsu_info(title: str, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("kitsu_info", int(priority)))
        return {"age_rating": "PG", "age_rating_guide": "Teens 13+", "youtube_video_id": "abc123xyz"}

    async def _fake_kitsu_shots(title: str, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("kitsu_shots", int(priority)))
        return [
            "https://media.kitsu.io/shot1.jpg",
            "https://media.kitsu.io/shot2.jpg",
            "https://media.kitsu.io/shot3.jpg",
        ]

    async def _fake_kitsu_eps(title: str, limit: int = 50, alt_titles=None, expected_episodes=None, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("kitsu_episodes", int(priority)))
        return [
            {
                "number": 1,
                "title": "The Journey's End",
                "synopsis": "Episode 1 synopsis.",
                "thumbnail_url": "https://media.kitsu.io/ep1.jpg",
            }
        ]

    async def _fake_jikan_eps(mal_id: int, page: int = 1, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("jikan_episodes", int(priority)))
        return [{"mal_id": 1, "title": "The Journey's End", "filler": False, "recap": False}]

    async def _fake_jikan_pics(mal_id: int, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("jikan_pictures", int(priority)))
        return ["https://cdn.myanimelist.net/images/anime/10/1.jpg"]

    async def _fake_jikan_themes(mal_id: int, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("jikan_themes", int(priority)))
        return {"openings": ["Yusha by YOASOBI"], "endings": ["Anytime Anywhere by milet"]}

    async def _fake_jikan_rels(mal_id: int, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("jikan_relations", int(priority)))
        return []

    async def _fake_imdb(title: str, year=None, priority: int = RequestPriority.INTERACTIVE):
        recorded_priorities.append(("imdb", int(priority)))
        return {"imdb_id": "tt22248376", "imdb_rating": 8.9, "imdb_votes": "45,000", "stills": []}

    async def _fake_mangaupdates(**kwargs):
        recorded_priorities.append(("mangaupdates", int(kwargs["priority"])))
        return {
            "manga_source_type": "Manga",
            "manga_start_chapter": "61",
            "manga_start_volume": "7",
            "manga_adapted_range": "Vol. 1, Ch. 1 - Vol. 7, Ch. 60",
            "manga_read_url": "https://www.mangaupdates.com/series/frieren",
            "manga_verification_source": "mangaupdates",
        }

    async def _fake_cache_image_asset(source_url: str, object_key: str, provider, http_client=None, delay_ms: int = 0, priority=None):
        recorded_priorities.append(("media_cdn", int(priority if priority is not None else -1)))
        return provider.upload_bytes(object_key, _VALID_JPEG_BYTES, content_type="image/jpeg")

    monkeypatch.setattr(fetch_mod.anilist_client, "get_anime_by_id", _fake_get_anime_by_id)
    monkeypatch.setattr(fetch_mod.anilist_client, "get_relations_and_airing", _fake_get_relations_and_airing)
    monkeypatch.setattr(fetch_mod.kitsu_client, "get_anime_info", _fake_kitsu_info)
    monkeypatch.setattr(fetch_mod.kitsu_client, "get_screenshots", _fake_kitsu_shots)
    monkeypatch.setattr(fetch_mod.kitsu_client, "get_episodes_data", _fake_kitsu_eps)
    monkeypatch.setattr(fetch_mod.jikan_client, "get_episodes", _fake_jikan_eps)
    monkeypatch.setattr(fetch_mod.jikan_client, "get_pictures", _fake_jikan_pics)
    monkeypatch.setattr(fetch_mod.jikan_client, "get_themes", _fake_jikan_themes)
    monkeypatch.setattr(fetch_mod.jikan_client, "get_relations", _fake_jikan_rels)
    monkeypatch.setattr(fetch_mod.imdb_client, "get_imdb_details", _fake_imdb)
    monkeypatch.setattr(fetch_mod.mangaupdates_client, "fetch_continuation_for_anime", _fake_mangaupdates)
    monkeypatch.setattr(fetch_mod, "cache_image_asset", _fake_cache_image_asset)
    monkeypatch.setattr(type(fetch_mod.jikan_client), "is_enabled", property(lambda _self: True))

    from app.services import anime_service as anime_svc_mod

    monkeypatch.setattr(anime_svc_mod.jikan_client, "get_episodes", _fake_jikan_eps)
    monkeypatch.setattr(anime_svc_mod.kitsu_client, "get_episodes_data", _fake_kitsu_eps)
    monkeypatch.setattr(type(anime_svc_mod.jikan_client), "is_enabled", property(lambda _self: True))

    al_id = int(uuid.uuid4().int % 800_000_000) + 100_000_000
    try:
        async with async_session_factory() as db:
            target = Anime(
                anilist_id=al_id,
                mal_id=52991,
                title_romaji=f"Frieren Test {uid}",
                format="TV",
                status="FINISHED",
                episodes=1,
            )
            admin_locked = Anime(
                anilist_id=al_id + 1,
                mal_id=52992,
                title_romaji=f"Admin Locked {uid}",
                format="TV",
                status="FINISHED",
                episodes=1,
                manga_start_chapter="999",
                manga_verification_source="admin_verified",
            )
            db.add_all([target, admin_locked])
            await db.commit()
            await db.refresh(target)
            await db.refresh(admin_locked)
            created_ids = [target.id, admin_locked.id]

        res = await anime_online_fetch_service.fetch_and_ingest_anime(
            None,
            anime_id=target.id,
            scopes=FetchScope.ALL,
            cache_media=True,
            force_refresh=True,
            priority=RequestPriority.BACKGROUND,
        )
        assert res.status == "FETCHED"
        assert set(res.sources_used) >= {"anilist", "kitsu", "imdb", "jikan", "mangaupdates"}
        assert res.media_cached_count >= 5
        assert recorded_priorities
        assert all(prio == int(RequestPriority.BACKGROUND) for _, prio in recorded_priorities)

        async with async_session_factory() as db:
            refreshed = (await db.execute(select(Anime).where(Anime.id == target.id))).scalars().first()
            assert refreshed is not None
            assert refreshed.original_source == "MANGA"
            assert refreshed.manga_start_chapter == "61"
            assert refreshed.imdb_rating == 8.9
            assert refreshed.cover_image_large.startswith("/media/cached/")
            assert refreshed.banner_image.startswith("/media/cached/")
            rels = json.loads(refreshed.relations_json)
            assert any(r.get("media_type") == "MANGA" for r in rels)

            # Verify storage + DB integrity confirms cached objects exist physically
            audit = await catalog_integrity_service.audit_anime(db, target.id, verify_storage=True, persist=True)
            assert audit["storage_verified"] is True
            assert audit["broken_assets"] == []

            # Admin-verified continuation must never be overwritten
            locked_res = await anime_online_fetch_service.fetch_and_ingest_anime(
                db,
                anime_id=admin_locked.id,
                scopes=frozenset({FetchScope.CONTINUATION}),
                cache_media=False,
                priority=RequestPriority.BACKGROUND,
            )
            assert locked_res.anime_id == admin_locked.id
            locked_after = (await db.execute(select(Anime).where(Anime.id == admin_locked.id))).scalars().first()
            assert locked_after.manga_start_chapter == "999"
            assert locked_after.manga_verification_source == "admin_verified"
    finally:
        async with async_session_factory() as db:
            if created_ids:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
            await db.execute(delete(Studio).where(Studio.name == f"Madhouse_{uid}"))
            await db.commit()


@pytest.mark.asyncio
async def test_verify_only_zero_external_calls_and_congestion_backoff(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    created_ids = []

    async def _fail_if_called(*args, **kwargs):
        raise AssertionError("External fetch must not execute in verify_only or while congested")

    monkeypatch.setattr(anime_online_fetch_service, "fetch_and_ingest_anime", _fail_if_called)

    try:
        async with async_session_factory() as db:
            item = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Verify Only {uid}",
                format="TV",
                status="FINISHED",
                episodes=12,
            )
            db.add(item)
            await db.commit()
            await db.refresh(item)
            created_ids = [item.id]

        # 1. verify_only runs DB + storage checks without touching online fetch service
        await catalog_integrity_service._process_candidate(item.id, mode="verify_only")

        async with async_session_factory() as db:
            row = (
                await db.execute(select(AnimeIntegrityAudit).where(AnimeIntegrityAudit.anime_id == item.id))
            ).scalars().first()
            assert row is not None
            assert row.status == "NEEDS_REPAIR"
            assert row.consecutive_failures == 0

        # 2. Congested primary upstream backs off cleanly without invoking fetch_and_ingest_anime
        monkeypatch.setattr(
            upstream_request_manager,
            "is_source_congested",
            lambda source, max_queue_depth=4: source == "anilist",
        )
        await catalog_integrity_service._process_candidate(item.id, mode="full")

        async with async_session_factory() as db:
            deferred_row = (
                await db.execute(select(AnimeIntegrityAudit).where(AnimeIntegrityAudit.anime_id == item.id))
            ).scalars().first()
            assert deferred_row is not None
            assert deferred_row.last_error == "deferred_anilist_congested"
            assert deferred_row.consecutive_failures == 1
            assert deferred_row.next_retry_at is not None
            assert ensure_utc(deferred_row.next_retry_at) > utc_now() - timedelta(seconds=5)

        # 3. Verify background rate-limit fail-fast guard & metrics visibility
        limiter = upstream_request_manager._limiters["anilist"]
        old_pause = limiter.paused_until
        try:
            limiter.paused_until = time.monotonic() + 20.0
            with pytest.raises(RuntimeError, match="rate-limit paused"):
                await upstream_request_manager.execute(
                    "anilist",
                    _fail_if_called,
                    priority=RequestPriority.BACKGROUND,
                    action_name="bg_test",
                )
            metrics = upstream_request_manager.get_metrics()
            assert "media_cdn" in metrics
            assert metrics["anilist"]["is_paused"] is True
            assert "circuit_state" in metrics["anilist"]
        finally:
            limiter.paused_until = old_pause
    finally:
        if created_ids:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
                await db.commit()


@pytest.mark.asyncio
async def test_admin_integrity_and_online_fetch_endpoints(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    created_anime_ids = []
    admin_id = None

    async def _fake_fetch(*args, **kwargs):
        return fetch_mod.FetchResult(
            anime_id=kwargs["anime_id"],
            status="FETCHED",
            sources_used=["anilist", "mangaupdates"],
            scopes_applied=["metadata", "continuation"],
            media_cached_count=2,
            errors=[],
            duration_ms=12.5,
        )

    monkeypatch.setattr(anime_online_fetch_service, "fetch_and_ingest_anime", _fake_fetch)

    try:
        async with async_session_factory() as db:
            admin = User(
                email=f"int_admin_{uid}@anitrack.com",
                username=f"int_admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Integrity Endpoint {uid}",
                format="TV",
                status="FINISHED",
                episodes=1,
            )
            db.add_all([admin, anime])
            await db.commit()
            await db.refresh(admin)
            await db.refresh(anime)
            admin_id = admin.id
            created_anime_ids = [anime.id]
            token = create_access_token({"sub": str(admin.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {token}"}
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            summary_res = await client.get("/api/v1/admin/catalog/integrity/summary", headers=headers)
            assert summary_res.status_code == 200
            summary = summary_res.json()
            assert "total_active_anime" in summary
            assert "rate_limits" in summary
            assert "media_cdn" in summary["rate_limits"]

            single_res = await client.get(
                f"/api/v1/admin/catalog/integrity/anime/{created_anime_ids[0]}",
                headers=headers,
            )
            assert single_res.status_code == 200
            body = single_res.json()
            assert body["integrity_status"] == "NEEDS_REPAIR"
            assert isinstance(body["completeness_score"], float)

            bad_scope = await client.post(
                f"/api/v1/admin/catalog/fetch/{created_anime_ids[0]}",
                json={"scopes": ["unknown_scope"]},
                headers=headers,
            )
            assert bad_scope.status_code == 400

            good_fetch = await client.post(
                f"/api/v1/admin/catalog/fetch/{created_anime_ids[0]}",
                json={"scopes": ["metadata", "continuation"], "cache_media": False},
                headers=headers,
            )
            assert good_fetch.status_code == 200
            fetch_body = good_fetch.json()
            assert fetch_body["status"] == "FETCHED"
            assert fetch_body["sources_used"] == ["anilist", "mangaupdates"]
    finally:
        if admin_id is not None:
            await invalidate_user_auth_cache(admin_id)
        async with async_session_factory() as db:
            if created_anime_ids:
                await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            if admin_id is not None:
                await db.execute(delete(User).where(User.id == admin_id))
            await db.commit()


@pytest.mark.asyncio
async def test_integrity_sweep_stop_cancels_mid_item_and_exposes_stop_requested(monkeypatch):
    """Calling stop() signals stop_requested immediately, aborts mid-asset loops via stop_check, and resets is_running."""
    svc = CatalogIntegrityService()
    item_entered = asyncio.Event()
    saw_stop_check_flip = False

    async def _slow_cancellable_fetch(
        _db,
        *,
        anime_id=None,
        stop_check=None,
        **_kwargs,
    ):
        nonlocal saw_stop_check_flip
        item_entered.set()
        for _ in range(100):
            if stop_check and stop_check():
                saw_stop_check_flip = True
                break
            await asyncio.sleep(0.02)
        return FetchResult(anime_id=anime_id, status="PARTIAL", sources_used=["anilist"])

    uid = uuid.uuid4().hex[:8]
    created_id = None
    try:
        async with async_session_factory() as db:
            anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Stop Test {uid}",
                format="TV",
                status="FINISHED",
                episodes=1,
            )
            db.add(anime)
            await db.commit()
            await db.refresh(anime)
            created_id = anime.id

        monkeypatch.setattr(anime_online_fetch_service, "fetch_and_ingest_anime", _slow_cancellable_fetch)

        start_res = await svc.start(mode="full", max_rpm=45, target_ids=[created_id])
        assert start_res["status"] == "started"

        await asyncio.wait_for(item_entered.wait(), timeout=5.0)
        stop_res = await svc.stop()
        assert stop_res["status"] == "stopping"
        assert stop_res["progress"]["stop_requested"] is True
        assert svc.get_status()["stop_requested"] is True

        for _ in range(60):
            if not svc.get_status()["is_running"]:
                break
            await asyncio.sleep(0.05)

        final_status = svc.get_status()
        assert final_status["is_running"] is False
        assert final_status["stop_requested"] is False
        assert saw_stop_check_flip is True
    finally:
        if created_id is not None:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id == created_id))
                await db.commit()


@pytest.mark.asyncio
async def test_online_fetch_cache_media_assets_stops_between_assets(tmp_path, monkeypatch):
    """_cache_media_assets checks stop_check before each cover/banner/character/VA/still/episode download."""
    local_provider = LocalStorageProvider(base_dir=tmp_path, public_base_url="/media/cached")
    uid = uuid.uuid4().hex[:8]
    created_id = None
    stopped = False
    download_calls = []

    async def _fake_storage_config(_db):
        return {
            "provider": "local",
            "enabled": True,
            "public_base_url": "/media/cached",
            "auto_cache_on_sync": True,
        }

    async def _fake_cache_image(source_url, object_key, provider, http_client=None, priority=None):
        nonlocal stopped
        download_calls.append(source_url)
        stopped = True
        return f"/media/cached/{object_key}"

    monkeypatch.setattr(fetch_mod, "get_storage_config", _fake_storage_config)
    monkeypatch.setattr(fetch_mod, "create_storage_provider", lambda _cfg: local_provider)
    monkeypatch.setattr(fetch_mod, "cache_image_asset", _fake_cache_image)

    try:
        async with async_session_factory() as db:
            anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Stop Assets {uid}",
                format="TV",
                status="FINISHED",
                cover_image_large="https://example.invalid/cover-l.jpg",
                cover_image_medium="https://example.invalid/cover-m.jpg",
                banner_image="https://example.invalid/banner.jpg",
            )
            db.add(anime)
            await db.flush()
            db.add(
                Character(
                    anime_id=anime.id,
                    name_full="Char One",
                    image_url="https://example.invalid/char1.jpg",
                )
            )
            await db.commit()
            created_id = anime.id

            cached = await anime_online_fetch_service._cache_media_assets(
                db,
                created_id,
                fresh_cover_large=None,
                fresh_cover_medium=None,
                fresh_banner=None,
                priority=RequestPriority.BACKGROUND,
                stop_check=lambda: stopped,
            )
            assert cached == 1
            assert len(download_calls) == 1
    finally:
        if created_id is not None:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id == created_id))
                await db.commit()


@pytest.mark.asyncio
async def test_full_mode_rechecks_healthy_while_heal_missing_skips():
    uid = uuid.uuid4().hex[:8]
    created_ids: list[int] = []
    try:
        async with async_session_factory() as db:
            healthy_anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Healthy Title {uid}",
                format="TV",
                status="FINISHED",
            )
            broken_anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Broken Title {uid}",
                format="TV",
                status="FINISHED",
            )
            db.add_all([healthy_anime, broken_anime])
            await db.flush()
            created_ids = [healthy_anime.id, broken_anime.id]

            now = datetime.utcnow()
            db.add_all(
                [
                    AnimeIntegrityAudit(
                        anime_id=healthy_anime.id,
                        status="HEALTHY",
                        completeness_score=100.0,
                        storage_verified=True,
                        last_audited_at=now,
                    ),
                    AnimeIntegrityAudit(
                        anime_id=broken_anime.id,
                        status="NEEDS_REPAIR",
                        completeness_score=40.0,
                        storage_verified=False,
                        last_audited_at=now,
                    ),
                ]
            )
            await db.commit()

        heal_ids = await catalog_integrity_service._select_candidate_ids(
            mode="heal_missing",
            target_ids=None,
            limit=5000,
        )
        full_ids = await catalog_integrity_service._select_candidate_ids(
            mode="full",
            target_ids=None,
            limit=5000,
        )

        assert broken_anime.id in heal_ids
        assert healthy_anime.id not in heal_ids
        assert broken_anime.id in full_ids
        assert healthy_anime.id in full_ids
    finally:
        if created_ids:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
                await db.commit()
