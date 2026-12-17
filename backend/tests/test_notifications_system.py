from datetime import datetime, timezone
import json
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory, ensure_sqlite_fts5
from app.main import app
from app.models.anime import Anime, AnimeGenre
from app.models.user import User
from app.models.watchlist import Watchlist
from app.services.notification_service import NotificationService


@pytest.mark.asyncio
async def test_notifications_lifecycle_watchlist_interest_post_and_flags():
    await ensure_sqlite_fts5()
    uid = uuid.uuid4().hex[:8]
    now_ts = int(datetime.now(timezone.utc).timestamp())

    async with async_session_factory() as db:
        admin = User(
            email=f"notif_admin_{uid}@anitrack.com",
            username=f"notif_admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        viewer = User(
            email=f"notif_user_{uid}@anitrack.com",
            username=f"notif_user_{uid}",
            role="user",
            is_active=True,
            preferences_json='{"taste_seed_axes": ["mind_games"], "notify_watchlist_episodes": true, "notify_interests": true, "notify_blog_news": true}',
        )
        airing_anime = Anime(
            title_romaji=f"Airing Show {uid}",
            format="TV",
            status="RELEASING",
            avg_score=8.6,
            popularity=50000,
            trending=950,
            next_airing_episode_json=json.dumps({"episode": 5, "airingAt": now_ts + 600}),
        )
        interest_anime = Anime(
            title_romaji=f"Mind Games Pick {uid}",
            format="TV",
            status="FINISHED",
            avg_score=9.1,
            popularity=70000,
            trending=1200,
        )
        db.add_all([admin, viewer, airing_anime, interest_anime])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(viewer)
        await db.refresh(airing_anime)
        await db.refresh(interest_anime)

        db.add(AnimeGenre(anime_id=interest_anime.id, genre="Psychological"))
        db.add(Watchlist(user_id=viewer.id, anime_id=airing_anime.id, status="WATCHING", progress=4))
        await db.commit()

        admin_token = create_access_token({"sub": str(admin.id), "role": "super_admin"})
        viewer_token = create_access_token({"sub": str(viewer.id), "role": "user"})

    admin_headers = {"Authorization": f"Bearer {admin_token}"}
    viewer_headers = {"Authorization": f"Bearer {viewer_token}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Subscribe viewer explicitly to interest_anime bell + register Windows device
        sub_res = await client.put(
            f"/api/v1/notifications/subscriptions/{interest_anime.id}",
            json={"notify_episodes": True, "notify_premiere": True, "lead_minutes": 15},
            headers=viewer_headers,
        )
        assert sub_res.status_code == 200
        assert sub_res.json()["anime_id"] == interest_anime.id

        dev_res = await client.post(
            "/api/v1/notifications/devices",
            json={"platform": "windows", "push_token": f"win-aumid-{uid}", "device_name": "TestPC"},
            headers=viewer_headers,
        )
        assert dev_res.status_code == 200
        assert dev_res.json()["registered"] is True

        # 2. Dispatch watchlist & interest notifications via admin endpoint
        disp_res = await client.post("/api/v1/admin/notifications/dispatch", headers=admin_headers)
        assert disp_res.status_code == 200
        assert disp_res.json()["watchlist_created"] >= 1
        assert disp_res.json()["interest_created"] >= 1

        # 3. Publish an official news post -> notifies opted-in user
        post_res = await client.post(
            "/api/v1/community/posts",
            json={
                "post_type": "news",
                "status": "published",
                "title": f"Spring Season Preview {uid}",
                "body": "Major upcoming announcements.",
                "category_tag": "News",
                "notify_subscribers": True,
            },
            headers=admin_headers,
        )
        assert post_res.status_code == 201

        # 4. Verify viewer inbox contains watchlist, interest, and news entries
        inbox_res = await client.get("/api/v1/notifications", headers=viewer_headers)
        assert inbox_res.status_code == 200
        inbox = inbox_res.json()
        assert inbox["notifications_enabled"] is True
        categories = {item["category"] for item in inbox["items"]}
        assert "watchlist_airing" in categories
        assert "interest_match" in categories
        assert "blog_news" in categories

        # 5. Admin stats endpoint returns accurate breakdown
        stats_res = await client.get("/api/v1/admin/notifications/stats", headers=admin_headers)
        assert stats_res.status_code == 200
        assert stats_res.json()["total_notifications"] >= 3
        assert stats_res.json()["active_subscriptions"] >= 1
        assert stats_res.json()["registered_devices_by_platform"].get("windows", 0) >= 1

        # 6. Toggle master kill-switch flag OFF -> inbox disables cleanly and rejects subscriptions
        flag_off = await client.patch(
            "/api/v1/admin/settings/feature_notifications_enabled",
            json={"value": False},
            headers=admin_headers,
        )
        assert flag_off.status_code == 200

        disabled_inbox = await client.get("/api/v1/notifications", headers=viewer_headers)
        assert disabled_inbox.status_code == 200
        assert disabled_inbox.json()["notifications_enabled"] is False
        assert disabled_inbox.json()["items"] == []

        blocked_sub = await client.put(
            f"/api/v1/notifications/subscriptions/{airing_anime.id}",
            json={"notify_episodes": True, "notify_premiere": True, "lead_minutes": 15},
            headers=viewer_headers,
        )
        assert blocked_sub.status_code == 403

        # Restore flag back to True for clean test DB state
        restore = await client.patch(
            "/api/v1/admin/settings/feature_notifications_enabled",
            json={"value": True},
            headers=admin_headers,
        )
        assert restore.status_code == 200


@pytest.mark.asyncio
async def test_notifications_hydrate_missing_cover_and_route_from_anime():
    await ensure_sqlite_fts5()
    uid = uuid.uuid4().hex[:8]

    async with async_session_factory() as db:
        viewer = User(
            email=f"notif_cover_{uid}@anitrack.com",
            username=f"notif_cover_{uid}",
            role="user",
            is_active=True,
        )
        anime = Anime(
            title_romaji=f"Cover Hydration {uid}",
            format="TV",
            status="RELEASING",
            cover_image_medium="/media/covers/hydrated_cover.jpg",
        )
        db.add_all([viewer, anime])
        await db.commit()
        await db.refresh(viewer)
        await db.refresh(anime)

        await NotificationService._create_notification_if_new(
            db,
            user_id=viewer.id,
            category="interest_match",
            title=f"Picked for you: {anime.title_romaji}",
            body="Matches your Action profile.",
            dedupe_key=f"hydrate_test_{uid}",
            anime_id=anime.id,
            route=None,
            image_url=None,
        )
        await db.commit()
        token = create_access_token({"sub": str(viewer.id), "role": "user"})
        anime_id = anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(
            "/api/v1/notifications",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert res.status_code == 200
        items = res.json()["items"]
        assert len(items) == 1
        assert items[0]["anime_id"] == anime_id
        assert items[0]["image_url"] == "/media/covers/hydrated_cover.jpg"
        assert items[0]["route"] == f"/anime/{anime_id}"


@pytest.mark.asyncio
async def test_notifications_dispatch_emits_episode_drop_for_released_episodes():
    await ensure_sqlite_fts5()
    uid = uuid.uuid4().hex[:8]
    now_ts = int(datetime.now(timezone.utc).timestamp())

    async with async_session_factory() as db:
        viewer = User(
            email=f"notif_drop_{uid}@anitrack.com",
            username=f"notif_drop_{uid}",
            role="user",
            is_active=True,
            preferences_json='{"notify_watchlist_episodes": true}',
        )
        dropped_anime = Anime(
            title_romaji=f"Dropped Show {uid}",
            format="TV",
            status="RELEASING",
            next_airing_episode_json=json.dumps({"episode": 9, "airingAt": now_ts - 1200}),
        )
        db.add_all([viewer, dropped_anime])
        await db.commit()
        await db.refresh(viewer)
        await db.refresh(dropped_anime)

        db.add(Watchlist(user_id=viewer.id, anime_id=dropped_anime.id, status="WATCHING", progress=8))
        await db.commit()

        created = await NotificationService.dispatch_watchlist_and_schedule_reminders(db)
        assert created >= 1
        token = create_access_token({"sub": str(viewer.id), "role": "user"})
        target_anime_id = dropped_anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(
            "/api/v1/notifications",
            params={"category": "episode_drop"},
            headers={"Authorization": f"Bearer {token}"},
        )
        assert res.status_code == 200
        drops = res.json()["items"]
        assert any(
            item["anime_id"] == target_anime_id and item["category"] == "episode_drop"
            for item in drops
        )


@pytest.mark.asyncio
async def test_notifications_promote_rolled_over_episodes_and_prior_wl_reminders():
    await ensure_sqlite_fts5()
    uid = uuid.uuid4().hex[:8]
    now_ts = int(datetime.now(timezone.utc).timestamp())

    async with async_session_factory() as db:
        viewer = User(
            email=f"notif_roll_{uid}@anitrack.com",
            username=f"notif_roll_{uid}",
            role="user",
            is_active=True,
            preferences_json='{"notify_watchlist_episodes": true}',
        )
        rolled_anime = Anime(
            title_romaji=f"Rolled Weekly {uid}",
            format="TV",
            status="RELEASING",
            # Next episode is already Ep 11 (+6.5 days away) -> Ep 10 dropped ~12h ago
            next_airing_episode_json=json.dumps({"episode": 11, "airingAt": now_ts + (6 * 86400 + 43200)}),
        )
        prior_reminder_anime = Anime(
            title_romaji=f"Prior Reminder Show {uid}",
            format="TV",
            status="RELEASING",
            next_airing_episode_json=json.dumps({"episode": 10, "airingAt": now_ts + (4 * 86400)}),
        )
        db.add_all([viewer, rolled_anime, prior_reminder_anime])
        await db.commit()
        await db.refresh(viewer)
        await db.refresh(rolled_anime)
        await db.refresh(prior_reminder_anime)

        # Watchlist added 2 days ago before Ep 10 dropped
        wl = Watchlist(user_id=viewer.id, anime_id=rolled_anime.id, status="WATCHING", progress=9)
        db.add(wl)
        await db.flush()
        wl.created_at = datetime.utcfromtimestamp(now_ts - 2 * 86400)

        # Prior watchlist_airing reminder for Ep 9 (now rolled to Ep 10)
        await NotificationService._create_notification_if_new(
            db,
            user_id=viewer.id,
            category="watchlist_airing",
            title=f"Prior Reminder Show {uid} • Ep 9",
            body="Watchlist update: Episode 9 airs in 30m.",
            dedupe_key=f"wl_ep:{prior_reminder_anime.id}:9:{viewer.id}",
            anime_id=prior_reminder_anime.id,
        )
        await db.commit()

        created = await NotificationService.dispatch_watchlist_and_schedule_reminders(db)
        assert created >= 2
        token = create_access_token({"sub": str(viewer.id), "role": "user"})
        rolled_id = rolled_anime.id
        prior_id = prior_reminder_anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(
            "/api/v1/notifications",
            params={"category": "episode_drop"},
            headers={"Authorization": f"Bearer {token}"},
        )
        assert res.status_code == 200
        drops = res.json()["items"]
        keys = {d["dedupe_key"] for d in drops}
        assert f"ep_drop:{rolled_id}:10:{viewer.id}" in keys
        assert f"ep_drop:{prior_id}:9:{viewer.id}" in keys


@pytest.mark.asyncio
async def test_admin_broadcast_resolves_anilist_id_validates_target_and_serializes_utc():
    await ensure_sqlite_fts5()
    uid = uuid.uuid4().hex[:8]
    fake_anilist_id = 900000000 + int(uid[:6], 16) % 90000000

    async with async_session_factory() as db:
        admin = User(
            email=f"notif_bcast_adm_{uid}@anitrack.com",
            username=f"notif_bcast_adm_{uid}",
            role="super_admin",
            is_active=True,
        )
        target = User(
            email=f"notif_bcast_usr_{uid}@anitrack.com",
            username=f"notif_bcast_usr_{uid}",
            role="user",
            is_active=True,
        )
        anime = Anime(
            anilist_id=fake_anilist_id,
            title_romaji=f"Broadcast Target {uid}",
            format="TV",
            status="RELEASING",
        )
        db.add_all([admin, target, anime])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(target)
        await db.refresh(anime)

        admin_token = create_access_token({"sub": str(admin.id), "role": "super_admin"})
        target_token = create_access_token({"sub": str(target.id), "role": "user"})
        target_id = target.id
        anime_db_id = anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Invalid target_user_id -> 404 instead of FK 500
        bad_user = await client.post(
            "/api/v1/admin/notifications/broadcast",
            json={"category": "system", "title": "Bad Target", "body": "Testing missing user", "target_user_id": 999999991},
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert bad_user.status_code == 404

        # 2. Invalid anime_id -> 404 instead of FK 500
        bad_anime = await client.post(
            "/api/v1/admin/notifications/broadcast",
            json={"category": "episode_drop", "title": "Bad Anime", "body": "Testing missing anime", "anime_id": 999999991, "target_user_id": target_id},
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert bad_anime.status_code == 404

        # 3. AniList ID resolves cleanly to internal anime.id and sets explicit UTC 'Z'
        ok_res = await client.post(
            "/api/v1/admin/notifications/broadcast",
            json={
                "category": "episode_drop",
                "title": f"Ep Dropped {uid}",
                "body": "Fresh episode is available now.",
                "anime_id": fake_anilist_id,
                "target_user_id": target_id,
            },
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert ok_res.status_code == 200
        assert ok_res.json()["sent_count"] == 1

        inbox = await client.get(
            "/api/v1/notifications",
            headers={"Authorization": f"Bearer {target_token}"},
        )
        assert inbox.status_code == 200
        items = inbox.json()["items"]
        assert len(items) == 1
        assert items[0]["anime_id"] == anime_db_id
        assert items[0]["category"] == "episode_drop"
        assert items[0]["created_at"].endswith("Z")
