import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime


@pytest.mark.asyncio
async def test_watchlist_lifecycle():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Register a test user
        uid = uuid.uuid4().hex[:8]
        user_reg = {
            "email": f"wl_{uid}@anitrack.com",
            "username": f"wl_{uid}",
            "password": "Password123!",
        }
        res_auth = await client.post("/api/v1/auth/register", json=user_reg)
        assert res_auth.status_code == 201
        token = res_auth.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # 2. Ensure a test anime exists
        async with async_session_factory() as db:
            anime = Anime(
                title_romaji=f"Test Anime {uid}",
                status="FINISHED",
                episodes=12,
                format="TV",
            )
            anime.genres = []
            anime.tags = []
            anime.characters = []
            anime.streaming_links = []
            anime.studios = []
            anime.episodes_list = []
            db.add(anime)
            await db.commit()
            await db.refresh(anime)
            anime_id = anime.id

        # 3. Add to watchlist
        add_payload = {
            "anime_id": anime_id,
            "status": "WATCHING",
            "progress": 3,
            "score": 9.0,
            "notes": "Really enjoying this one!",
        }
        res_add = await client.post("/api/v1/watchlist", json=add_payload, headers=headers)
        assert res_add.status_code == 201
        add_data = res_add.json()
        assert add_data["anime_id"] == anime_id
        assert add_data["status"] == "WATCHING"
        assert add_data["progress"] == 3
        assert add_data["score"] == 9.0

        # 4. Fetch watchlist
        res_get = await client.get("/api/v1/watchlist", headers=headers)
        assert res_get.status_code == 200
        wl_data = res_get.json()
        assert wl_data["total"] == 1
        assert wl_data["by_status"]["WATCHING"] == 1
        assert wl_data["mean_score"] == 9.0
        assert wl_data["episodes_watched"] == 3

        # 5. Update progress (+1 ep) and change status
        update_payload = {
            "progress": 4,
            "score": 9.5,
        }
        res_patch = await client.patch(f"/api/v1/watchlist/{anime_id}", json=update_payload, headers=headers)
        assert res_patch.status_code == 200
        patch_data = res_patch.json()
        assert patch_data["progress"] == 4
        assert patch_data["score"] == 9.5

        # 6. Fetch stats
        res_stats = await client.get("/api/v1/watchlist/stats", headers=headers)
        assert res_stats.status_code == 200
        stats_data = res_stats.json()
        assert stats_data["total_anime"] == 1
        assert stats_data["total_episodes"] == 4
        assert stats_data["mean_score"] == 9.5
        assert stats_data["by_format"]["TV"] == 1
        assert "days_watched" in stats_data
        assert "hours_watched" in stats_data
        assert stats_data["hours_watched"] >= 0.0

        # 6b. Import Watchlist
        import_payload = {
            "source": "AniList",
            "items": [
                {
                    "anime_id": anime_id,
                    "status": "COMPLETED",
                    "progress": 12,
                    "score": 10.0,
                    "notes": "Imported masterpiece",
                }
            ],
        }
        res_import = await client.post("/api/v1/watchlist/import", json=import_payload, headers=headers)
        assert res_import.status_code == 200
        import_res = res_import.json()
        assert import_res["imported_count"] == 1
        assert import_res["failed_count"] == 0

        # Verify updated progress
        res_after_import = await client.get("/api/v1/watchlist", headers=headers)
        assert res_after_import.status_code == 200
        assert res_after_import.json()["by_status"]["COMPLETED"] == 1

        # 7. Delete from watchlist
        res_del = await client.delete(f"/api/v1/watchlist/{anime_id}", headers=headers)
        assert res_del.status_code == 204

        # 8. Verify empty
        res_empty = await client.get("/api/v1/watchlist", headers=headers)
        assert res_empty.status_code == 200
        assert res_empty.json()["total"] == 0


@pytest.mark.asyncio
async def test_watchlist_caps_progress_to_available_episodes():
    import json
    import time

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        res_auth = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"wl_avail_{uid}@anitrack.com",
                "username": f"wl_avail_{uid}",
                "password": "Password123!",
            },
        )
        assert res_auth.status_code == 201
        headers = {"Authorization": f"Bearer {res_auth.json()['access_token']}"}

        future_ts = int(time.time()) + 3600 * 24
        async with async_session_factory() as db:
            airing_anime = Anime(
                title_romaji=f"Airing Anime {uid}",
                status="RELEASING",
                episodes=24,
                next_airing_episode_json=json.dumps({"episode": 8, "airingAt": future_ts}),
                format="TV",
            )
            airing_anime.genres = []
            airing_anime.tags = []
            airing_anime.characters = []
            airing_anime.streaming_links = []
            airing_anime.studios = []
            airing_anime.episodes_list = []
            db.add(airing_anime)
            await db.commit()
            await db.refresh(airing_anime)
            anime_id = airing_anime.id

        res_add = await client.post(
            "/api/v1/watchlist",
            json={"anime_id": anime_id, "status": "WATCHING", "progress": 12},
            headers=headers,
        )
        assert res_add.status_code == 201
        data = res_add.json()
        assert data["anime"]["episodes"] == 24
        assert data["anime"]["available_episodes"] == 7
        assert data["progress"] == 7
        assert data["status"] == "WATCHING"
