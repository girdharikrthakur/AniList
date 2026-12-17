import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_sync_timestamp_tracks_catalog_community_and_user_changes():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin_user = User(
                email=f"tsadmin_{uid}@anitrack.com",
                username=f"tsadmin_{uid}",
                role="super_admin",
                is_active=True,
            )
            user_a = User(
                email=f"tsa_{uid}@anitrack.com",
                username=f"tsa_{uid}",
                role="user",
                is_active=True,
            )
            user_b = User(
                email=f"tsb_{uid}@anitrack.com",
                username=f"tsb_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([admin_user, user_a, user_b])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(user_a)
            await db.refresh(user_b)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})
            token_a = create_access_token({"sub": str(user_a.id), "role": "user"})
            token_b = create_access_token({"sub": str(user_b.id), "role": "user"})

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        headers_a = {"Authorization": f"Bearer {token_a}"}
        headers_b = {"Authorization": f"Bearer {token_b}"}

        # 1. Baseline read twice -> identical timestamps
        r1 = await client.get("/api/v1/sync/timestamp")
        assert r1.status_code == 200
        d1 = r1.json()
        assert d1["db_timestamp"]
        assert d1["domains"]["catalog"]
        assert d1["domains"]["community"]
        assert d1["domains"]["user"] is None
        assert r1.headers.get("X-Data-Timestamp") == d1["db_timestamp"]

        r2 = await client.get("/api/v1/sync/timestamp")
        assert r2.status_code == 200
        assert r2.json()["db_timestamp"] == d1["db_timestamp"]

        # 2. Community post mutation advances community & db_timestamp, not catalog
        post_res = await client.post(
            "/api/v1/community/posts",
            headers=headers_a,
            json={
                "post_type": "social",
                "title": f"Timestamp Test {uid}",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Hello sync"}],
            },
        )
        assert post_res.status_code == 201
        post_id = post_res.json()["id"]

        r3 = await client.get("/api/v1/sync/timestamp")
        assert r3.status_code == 200
        d3 = r3.json()
        assert d3["db_timestamp"] > d1["db_timestamp"]
        assert d3["domains"]["community"] > d1["domains"]["community"]
        assert d3["domains"]["catalog"] == d1["domains"]["catalog"]

        # 3. Deleting post also bumps community & db_timestamp
        del_res = await client.delete(f"/api/v1/community/posts/{post_id}", headers=headers_a)
        assert del_res.status_code == 204

        r4 = await client.get("/api/v1/sync/timestamp")
        d4 = r4.json()
        assert d4["domains"]["community"] > d3["domains"]["community"]
        assert d4["db_timestamp"] > d3["db_timestamp"]

        # 4. Catalog mutation via admin anime creation advances catalog & db_timestamp
        anime_res = await client.post(
            "/api/v1/admin/anime",
            headers=admin_headers,
            json={
                "title_romaji": f"Sync Probe {uid}",
                "format": "TV",
                "status": "RELEASING",
                "episodes": 12,
                "genres": ["Action"],
            },
        )
        assert anime_res.status_code == 201
        anime_id = anime_res.json()["id"]

        r5 = await client.get("/api/v1/sync/timestamp")
        d5 = r5.json()
        assert d5["domains"]["catalog"] > d4["domains"]["catalog"]
        assert d5["db_timestamp"] > d4["db_timestamp"]

        # 5. User A watchlist update bumps User A's timestamp without bumping User B's
        r_b_before = (await client.get("/api/v1/sync/timestamp", headers=headers_b)).json()
        wl_res = await client.post(
            "/api/v1/watchlist",
            headers=headers_a,
            json={"anime_id": anime_id, "status": "WATCHING", "progress": 1},
        )
        assert wl_res.status_code in (200, 201)

        r_a_after = (await client.get("/api/v1/sync/timestamp", headers=headers_a)).json()
        r_b_after = (await client.get("/api/v1/sync/timestamp", headers=headers_b)).json()

        assert r_a_after["domains"]["user"] is not None
        assert r_a_after["db_timestamp"] >= r_a_after["domains"]["user"]
        assert r_a_after["db_timestamp"] > d5["db_timestamp"]
        assert r_b_after["domains"]["user"] == r_b_before["domains"]["user"]

        # Cleanup created anime
        await client.delete(f"/api/v1/admin/anime/{anime_id}", headers=admin_headers)


@pytest.mark.asyncio
async def test_sync_version_tracks_anime_image_and_audio_track_mutations():
    from app.models.anime import AnimeImage
    from app.models.audio_track import AnimeAudioTrack
    from app.services.sync_version_service import SyncVersionService

    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        anime = Anime(title_romaji=f"TrackSync {uid}", format="TV", status="FINISHED", is_custom=True)
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        ts0 = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]

        async with async_session_factory() as db:
            img = AnimeImage(
                anime_id=anime_id,
                image_url="https://cdn.example.com/still1.jpg",
                image_type="screenshot",
                source="admin",
            )
            db.add(img)
            await db.commit()
        await SyncVersionService._flush_pending_async() if hasattr(SyncVersionService, "_flush_pending_async") else None

        ts1 = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]
        assert ts1 > ts0

        async with async_session_factory() as db:
            track = AnimeAudioTrack(
                anime_id=anime_id,
                language="Hindi",
                dub_status="COMPLETE",
                platform="Crunchyroll",
            )
            db.add(track)
            await db.commit()

        ts2 = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]
        assert ts2 > ts1

        # Passive image URL cache rewrites marking _skip_sync_domains={"catalog"} must not bump catalog ts
        async with async_session_factory() as db:
            row = await db.get(Anime, anime_id)
            assert row is not None
            row.cover_image_large = "/media/cached/covers/test.jpg"
            db.info["_skip_sync_domains"] = {"catalog"}
            await db.commit()

        ts3 = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]
        assert ts3 == ts2

        async with async_session_factory() as db:
            row = await db.get(Anime, anime_id)
            if row:
                await db.delete(row)
                await db.commit()
