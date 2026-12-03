from datetime import datetime, timedelta
import json
import uuid
import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.crypto import encrypt_setting_secret
from app.config import settings
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import OAuthAccount, User
from app.models.watchlist import Watchlist
from app.services.sync.http_pool import http_pool


@pytest.mark.asyncio
async def test_two_way_anilist_watchlist_sync_and_conflict_resolution(monkeypatch):
    al_user_id = 77000 + int(uuid.uuid4().hex[:4], 16)
    al_token = f"al_sync_tok_{uuid.uuid4().hex}"
    al_media_1 = 9100001
    al_media_2 = 9100002

    remote_state = {
        al_media_1: {
            "id": 5001,
            "mediaId": al_media_1,
            "status": "CURRENT",
            "progress": 4,
            "score": 8.0,
            "repeat": 0,
            "notes": "Great episode 4",
            "private": False,
            "updatedAt": 1733000100,
            "startedAt": {"year": 2026, "month": 1, "day": 10},
            "completedAt": {"year": None, "month": None, "day": None},
            "media": {
                "id": al_media_1,
                "idMal": 991001,
                "title": {"romaji": "Phase2 Test Anime 1", "english": "Phase 2 Anime One", "native": None},
                "format": "TV",
                "status": "RELEASING",
                "episodes": 24,
                "duration": 24,
                "season": "WINTER",
                "seasonYear": 2026,
                "averageScore": 84,
                "popularity": 50000,
                "genres": ["Action", "Fantasy"],
            },
        },
        al_media_2: {
            "id": 5002,
            "mediaId": al_media_2,
            "status": "PLANNING",
            "progress": 0,
            "score": 0,
            "repeat": 0,
            "notes": None,
            "private": False,
            "updatedAt": 1733000050,
            "startedAt": None,
            "completedAt": None,
            "media": {
                "id": al_media_2,
                "idMal": 991002,
                "title": {"romaji": "Phase2 Test Anime 2", "english": "Phase 2 Anime Two", "native": None},
                "format": "TV",
                "status": "FINISHED",
                "episodes": 12,
                "duration": 24,
                "season": "FALL",
                "seasonYear": 2025,
                "averageScore": 79,
                "popularity": 20000,
                "genres": ["Slice of Life"],
            },
        },
    }
    remote_mutations = []
    fail_save = {"flag": False}

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.headers.get("Authorization") == f"Bearer {al_token}"
        body = json.loads(request.content.decode("utf-8"))
        q = body.get("query", "")
        v = body.get("variables", {})

        if "MediaListCollection" in q:
            return httpx.Response(
                200,
                json={
                    "data": {
                        "MediaListCollection": {
                            "hasNextChunk": False,
                            "lists": [
                                {"name": "Watching", "status": "CURRENT", "entries": [remote_state[al_media_1]]},
                                {"name": "Planning", "status": "PLANNING", "entries": [remote_state[al_media_2]]},
                            ],
                        }
                    }
                },
            )
        if "SaveMediaListEntry" in q:
            if fail_save["flag"]:
                return httpx.Response(503, json={"errors": [{"message": "Upstream unavailable"}]})
            mid = v["mediaId"]
            remote_mutations.append(v)
            entry = remote_state.setdefault(mid, {"id": 5999, "mediaId": mid})
            entry["progress"] = v.get("progress", entry.get("progress", 0))
            entry["status"] = v.get("status", entry.get("status", "CURRENT"))
            if "score" in v:
                entry["score"] = v["score"]
            entry["updatedAt"] = int(entry.get("updatedAt", 1733000100)) + 100
            return httpx.Response(200, json={"data": {"SaveMediaListEntry": entry}})
        if "MediaList(" in q:
            mid = v["mediaId"]
            return httpx.Response(200, json={"data": {"MediaList": remote_state.get(mid)}})
        if "DeleteMediaListEntry" in q:
            return httpx.Response(200, json={"data": {"DeleteMediaListEntry": {"deleted": True}}})
        raise AssertionError(f"Unexpected query: {q}")

    pool_client = httpx.AsyncClient(transport=httpx.MockTransport(handler), timeout=10.0)
    monkeypatch.setattr(http_pool, "get_client", lambda name, timeout=15.0: pool_client)

    user_id = None
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 1. Create test user & link encrypted AniList OAuth account
            uid = uuid.uuid4().hex[:8]
            reg = await client.post(
                "/api/v1/auth/register",
                json={"email": f"sync_{uid}@anitrack.com", "username": f"sync_{uid}", "password": "Password123!"},
            )
            assert reg.status_code == 201
            user_id = reg.json()["user"]["id"]
            headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

            async with async_session_factory() as db:
                db.add(
                    OAuthAccount(
                        user_id=user_id,
                        provider="anilist",
                        provider_user_id=str(al_user_id),
                        access_token=encrypt_setting_secret(al_token),
                        expires_at=datetime.utcnow() + timedelta(days=30),
                    )
                )
                await db.commit()

            # 2. Pull AniList MediaListCollection -> populates local watchlist
            sync1 = await client.post("/api/v1/watchlist/sync/anilist", headers=headers)
            assert sync1.status_code == 200
            s1 = sync1.json()
            assert s1["pulled_count"] == 2
            assert s1["created_local"] == 2
            assert s1["conflicts"] == []

            wl_res = await client.get("/api/v1/watchlist", headers=headers)
            assert wl_res.status_code == 200
            items = wl_res.json()["items"]
            assert len(items) == 2
            item1 = next(x for x in items if x["anime"]["anilist_id"] == al_media_1)
            local_anime1_id = item1["anime_id"]
            assert item1["progress"] == 4
            assert item1["status"] == "WATCHING"
            assert item1["sync_status"] == "SYNCED"

            # 3. Local +1 update automatically pushes SaveMediaListEntry to AniList
            patch_res = await client.patch(
                f"/api/v1/watchlist/{local_anime1_id}",
                json={"progress": 5},
                headers=headers,
            )
            assert patch_res.status_code == 200
            assert patch_res.json()["progress"] == 5
            assert patch_res.json()["sync_status"] == "SYNCED"
            assert remote_mutations[-1]["progress"] == 5
            assert remote_state[al_media_1]["progress"] == 5

            # 4. Simulate external change on AniList (user updates progress to 9 on anilist.co)
            remote_state[al_media_1]["progress"] = 9
            remote_state[al_media_1]["updatedAt"] += 500
            sync2 = await client.post("/api/v1/watchlist/sync/anilist", headers=headers)
            assert sync2.status_code == 200
            assert sync2.json()["updated_local"] >= 1

            wl_res2 = await client.get("/api/v1/watchlist", headers=headers)
            item1_after = next(x for x in wl_res2.json()["items"] if x["anime_id"] == local_anime1_id)
            assert item1_after["progress"] == 9

            # 5. Simulate offline local edit while AniList Save fails -> marks PENDING_PUSH,
            #    plus concurrent external AniList edit -> triggers CONFLICT & resolution!
            fail_save["flag"] = True
            patch_offline = await client.patch(
                f"/api/v1/watchlist/{local_anime1_id}",
                json={"progress": 10},
                headers=headers,
            )
            assert patch_offline.status_code == 200
            assert patch_offline.json()["sync_status"] == "PENDING_PUSH"

            remote_state[al_media_1]["progress"] = 12
            remote_state[al_media_1]["updatedAt"] += 1000
            fail_save["flag"] = False

            sync_conflict = await client.post("/api/v1/watchlist/sync/anilist", headers=headers)
            assert sync_conflict.status_code == 200
            conflicts = sync_conflict.json()["conflicts"]
            assert len(conflicts) == 1
            assert conflicts[0]["anime_id"] == local_anime1_id
            assert conflicts[0]["local_progress"] == 10
            assert conflicts[0]["remote_progress"] == 12

            # Resolve conflict preferring AniList (progress=12)
            res_conf = await client.post(
                f"/api/v1/watchlist/{local_anime1_id}/resolve-conflict",
                json={"resolution": "use_anilist"},
                headers=headers,
            )
            assert res_conf.status_code == 200
            assert res_conf.json()["progress"] == 12
            assert res_conf.json()["sync_status"] == "SYNCED"

            # 6. Duplicate add by AniList ID fails cleanly with 409 rather than duplicating row
            dup_res = await client.post(
                "/api/v1/watchlist",
                json={"anime_id": al_media_1, "status": "WATCHING", "progress": 1},
                headers=headers,
            )
            assert dup_res.status_code == 409
    finally:
        await pool_client.aclose()
        if user_id:
            async with async_session_factory() as db:
                for al_m in (al_media_1, al_media_2):
                    a = (await db.execute(select(Anime).where(Anime.anilist_id == al_m))).scalar_one_or_none()
                    if a:
                        await db.delete(a)
                u = await db.get(User, user_id)
                if u:
                    await db.delete(u)
                await db.commit()
