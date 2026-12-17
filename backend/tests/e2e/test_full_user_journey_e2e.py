"""Full-stack End-to-End (E2E) user journey test suite.

Exercises a complete user lifecycle over HTTP against the isolated test database:
- Register -> /auth/me -> Login -> Refresh rotation -> Discover/New Episodes
- Watchlist CRUD (Create -> Read -> Update -> Delete)
- Community Social Post (Create -> Feed verify -> Like -> Edit -> Delete)
- Logout & refresh-token revocation check
- Invalid input recovery without corrupting authenticated session state
"""

from __future__ import annotations

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime


@pytest.mark.asyncio
async def test_e2e_full_authenticated_user_journey():
    """Complete happy-path journey across auth, discovery, watchlist, community, and logout."""
    uid = uuid.uuid4().hex[:8]
    email = f"e2e_{uid}@anitrack.com"
    username = f"e2e_{uid}"
    password = "StrongPassword123!"

    async with async_session_factory() as db:
        anime = Anime(
            anilist_id=-(int(uid[:6], 16) % 900000 + 10000),
            title_romaji=f"E2E Journey Anime {uid}",
            title_english=f"E2E Journey Anime {uid}",
            status="FINISHED",
            format="TV",
            episodes=12,
            avg_score=8.4,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)
        anime_id = anime.id

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 1. Register
            reg_res = await client.post(
                "/api/v1/auth/register",
                json={"email": email, "username": username, "password": password},
            )
            assert reg_res.status_code == 201, reg_res.text
            reg_data = reg_res.json()
            assert reg_data["access_token"]
            assert reg_data["refresh_token"]

            # 2. Verify /auth/me
            auth_headers = {"Authorization": f"Bearer {reg_data['access_token']}"}
            me_res = await client.get("/api/v1/auth/me", headers=auth_headers)
            assert me_res.status_code == 200
            assert me_res.json()["username"] == username

            # 3. Login on second session (verify multi-session works cleanly)
            login_res = await client.post(
                "/api/v1/auth/login",
                json={"email": email, "password": password},
            )
            assert login_res.status_code == 200, login_res.text
            login_data = login_res.json()
            access_token = login_data["access_token"]
            refresh_token = login_data["refresh_token"]

            # 4. Refresh rotation issues a fresh token pair
            ref_res = await client.post(
                "/api/v1/auth/refresh",
                json={"refresh_token": refresh_token},
            )
            assert ref_res.status_code == 200, ref_res.text
            rotated = ref_res.json()
            access_token = rotated["access_token"]
            refresh_token = rotated["refresh_token"]
            headers = {"Authorization": f"Bearer {access_token}"}

            # 5. Discovery / New Episodes endpoint reachable
            ep_res = await client.get("/api/v1/anime/new-episodes", params={"page": 1, "per_page": 10})
            assert ep_res.status_code == 200
            assert "items" in ep_res.json()

            # 6. Watchlist CRUD lifecycle
            wl_add = await client.post(
                "/api/v1/watchlist",
                headers=headers,
                json={"anime_id": anime_id, "status": "WATCHING", "progress": 2, "score": 8.5},
            )
            assert wl_add.status_code == 201, wl_add.text

            wl_list = await client.get("/api/v1/watchlist", headers=headers)
            assert wl_list.status_code == 200
            assert wl_list.json()["total"] == 1

            wl_patch = await client.patch(
                f"/api/v1/watchlist/{anime_id}",
                headers=headers,
                json={"progress": 12, "status": "COMPLETED", "score": 9.0},
            )
            assert wl_patch.status_code == 200
            assert wl_patch.json()["status"] == "COMPLETED"
            assert wl_patch.json()["progress"] == 12

            # 7. Community social post lifecycle
            post_res = await client.post(
                "/api/v1/community/posts",
                headers=headers,
                json={
                    "post_type": "social",
                    "status": "published",
                    "title": f"E2E Review {uid}",
                    "category_tag": "Discussion",
                    "content_blocks": [
                        {"id": "b1", "type": "paragraph", "text": "Great finale pacing."},
                    ],
                },
            )
            assert post_res.status_code == 201, post_res.text
            post_id = post_res.json()["id"]

            feed_res = await client.get("/api/v1/community/posts", params={"post_type": "social"}, headers=headers)
            assert feed_res.status_code == 200
            assert any(item["id"] == post_id for item in feed_res.json()["items"])

            like_res = await client.post(
                f"/api/v1/community/posts/{post_id}/interact",
                headers=headers,
                json={"kind": "like", "reaction_type": "fire"},
            )
            assert like_res.status_code == 200
            assert like_res.json()["viewer_liked"] is True

            edit_res = await client.patch(
                f"/api/v1/community/posts/{post_id}",
                headers=headers,
                json={"title": f"E2E Review Edited {uid}"},
            )
            assert edit_res.status_code == 200
            assert edit_res.json()["title"] == f"E2E Review Edited {uid}"

            del_post = await client.delete(f"/api/v1/community/posts/{post_id}", headers=headers)
            assert del_post.status_code in (200, 204)

            # 8. Clean up watchlist entry
            wl_del = await client.delete(f"/api/v1/watchlist/{anime_id}", headers=headers)
            assert wl_del.status_code == 204

            # 9. Logout revokes refresh token
            out_res = await client.post(
                "/api/v1/auth/logout",
                headers=headers,
                json={"refresh_token": refresh_token},
            )
            assert out_res.status_code == 204

            post_logout_ref = await client.post(
                "/api/v1/auth/refresh",
                json={"refresh_token": refresh_token},
            )
            assert post_logout_ref.status_code == 401
    finally:
        async with async_session_factory() as db:
            await db.execute(delete(Anime).where(Anime.id == anime_id))
            await db.commit()


@pytest.mark.asyncio
async def test_e2e_validation_error_recovery_preserves_session():
    """Invalid payloads return 422 cleanly without invalidating the authenticated session."""
    uid = uuid.uuid4().hex[:8]
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"e2e_rec_{uid}@anitrack.com",
                "username": f"e2e_rec_{uid}",
                "password": "StrongPassword123!",
            },
        )
        assert reg.status_code == 201
        headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

        # Malformed watchlist payload
        bad_wl = await client.post(
            "/api/v1/watchlist",
            headers=headers,
            json={"anime_id": "not-an-int", "status": "WATCHING"},
        )
        assert bad_wl.status_code == 422

        # Session stays valid immediately afterward
        me_res = await client.get("/api/v1/auth/me", headers=headers)
        assert me_res.status_code == 200
        assert me_res.json()["username"] == f"e2e_rec_{uid}"
