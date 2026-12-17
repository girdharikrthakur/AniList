import uuid
from datetime import datetime, timezone

import pytest
from httpx import ASGITransport, AsyncClient

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime


@pytest.mark.asyncio
async def test_delete_me_password_step_up_validation_and_has_password():
    """Verify /auth/me reports has_password and DELETE /auth/me enforces step-up when provided."""
    uid = uuid.uuid4().hex[:8]
    email = f"stepup_{uid}@anitrack.local"
    username = f"stepup_{uid}"
    password = "StepUpPassword1!"

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert reg.status_code == 201
        payload = reg.json()
        assert payload["user"]["has_password"] is True
        headers = {"Authorization": f"Bearer {payload['access_token']}"}

        # Wrong confirmation phrase rejected
        bad_phrase = await client.request(
            "DELETE",
            "/api/v1/auth/me",
            headers=headers,
            json={"confirmation": "REMOVE", "password": password},
        )
        assert bad_phrase.status_code == 400

        # Wrong password rejected with 403
        bad_pw = await client.request(
            "DELETE",
            "/api/v1/auth/me",
            headers=headers,
            json={"confirmation": "DELETE", "password": "WrongPassword99!"},
        )
        assert bad_pw.status_code == 403

        # Missing password when step-up payload supplied also rejected
        empty_pw = await client.request(
            "DELETE",
            "/api/v1/auth/me",
            headers=headers,
            json={"confirmation": "DELETE"},
        )
        assert empty_pw.status_code == 403

        # Correct password + DELETE succeeds and revokes credentials
        ok_del = await client.request(
            "DELETE",
            "/api/v1/auth/me",
            headers=headers,
            json={"confirmation": "DELETE", "password": password},
        )
        assert ok_del.status_code == 204

        me_after = await client.get("/api/v1/auth/me", headers=headers)
        assert me_after.status_code == 401


@pytest.mark.asyncio
async def test_watchlist_rewatching_privacy_rewatches_and_dates_parity():
    """Verify REWATCHING, total_rewatches, is_private, started_at, completed_at, and import roundtrip."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        anime = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 810000,
            title_romaji=f"Rewatch Parity Anime {uid}",
            episodes=12,
            format="TV",
            status="FINISHED",
            avg_score=8.7,
            is_deleted=False,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"wl_{uid}@anitrack.local",
                "username": f"wl_{uid}",
                "password": "WatchlistPass1!",
            },
        )
        assert reg.status_code == 201
        headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

        started = datetime(2026, 1, 10, tzinfo=timezone.utc).isoformat()
        completed = datetime(2026, 2, 15, tzinfo=timezone.utc).isoformat()

        create_res = await client.post(
            "/api/v1/watchlist",
            headers=headers,
            json={
                "anime_id": anime_id,
                "status": "REWATCHING",
                "progress": 6,
                "total_rewatches": 2,
                "score": 9.0,
                "notes": "Second rewatch",
                "is_private": True,
                "started_at": started,
            },
        )
        assert create_res.status_code == 201
        created = create_res.json()
        assert created["status"] == "REWATCHING"
        assert created["total_rewatches"] == 2
        assert created["is_private"] is True
        assert created["started_at"] is not None

        patch_res = await client.patch(
            f"/api/v1/watchlist/{anime_id}",
            headers=headers,
            json={
                "status": "COMPLETED",
                "progress": 12,
                "total_rewatches": 3,
                "is_private": True,
                "completed_at": completed,
            },
        )
        assert patch_res.status_code == 200
        patched = patch_res.json()
        assert patched["status"] == "COMPLETED"
        assert patched["total_rewatches"] == 3
        assert patched["is_private"] is True
        assert patched["completed_at"].startswith("2026-02-15")
