import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.community import FeedPost
from app.models.rating import AnimeRating
from app.models.user import User


@pytest.mark.asyncio
async def test_admin_create_user_custom_permissions_and_bulk_actions():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            super_admin = User(
                email=f"sa_{uid}@anitrack.local",
                username=f"sa_{uid}",
                role="super_admin",
                is_active=True,
                is_verified=True,
            )
            mod_user = User(
                email=f"mod_{uid}@anitrack.local",
                username=f"mod_{uid}",
                role="moderator",
                is_active=True,
                is_verified=True,
            )
            db.add_all([super_admin, mod_user])
            await db.commit()
            await db.refresh(super_admin)
            await db.refresh(mod_user)
            sa_token = create_access_token({"sub": str(super_admin.id), "role": "super_admin"})
            mod_token = create_access_token({"sub": str(mod_user.id), "role": "moderator"})

        sa_headers = {"Authorization": f"Bearer {sa_token}"}
        mod_headers = {"Authorization": f"Bearer {mod_token}"}

        # 1. Permission catalog is exposed
        res_catalog = await client.get("/api/v1/admin/permissions", headers=sa_headers)
        assert res_catalog.status_code == 200
        cat_data = res_catalog.json()
        assert any(p["key"] == "catalog:write" for p in cat_data["permissions"])
        assert "catalog_editor" in cat_data["role_defaults"]

        # 2. Non-privileged user cannot create accounts
        res_denied = await client.post(
            "/api/v1/admin/users",
            json={
                "email": f"blocked_{uid}@anitrack.local",
                "username": f"blocked_{uid}",
                "password": "StrongPassword123!",
                "role": "user",
            },
            headers=mod_headers,
        )
        assert res_denied.status_code == 403

        # 3. Super Admin creates a standard user with custom delegated permission (catalog:write)
        res_created = await client.post(
            "/api/v1/admin/users",
            json={
                "email": f"delegated_{uid}@anitrack.local",
                "username": f"delegated_{uid}",
                "password": "StrongPassword123!",
                "role": "user",
                "is_active": True,
                "is_verified": True,
                "permissions": ["catalog:write", "posts:publish"],
            },
            headers=sa_headers,
        )
        assert res_created.status_code == 201
        delegated = res_created.json()
        assert delegated["has_custom_permissions"] is True
        assert set(delegated["permissions"]) == {"catalog:write", "posts:publish"}

        # 4. Delegated user can log in and exercise granted catalog:write without catalog_editor role
        res_login = await client.post(
            "/api/v1/auth/login",
            json={"email": f"delegated_{uid}@anitrack.local", "password": "StrongPassword123!"},
        )
        assert res_login.status_code == 200
        delegated_token = res_login.json()["access_token"]
        delegated_headers = {"Authorization": f"Bearer {delegated_token}"}

        res_anime = await client.post(
            "/api/v1/admin/anime",
            json={"title_romaji": f"Delegated Title {uid}", "format": "TV", "status": "FINISHED"},
            headers=delegated_headers,
        )
        assert res_anime.status_code == 201
        anime_a_id = res_anime.json()["id"]

        res_anime_b = await client.post(
            "/api/v1/admin/anime",
            json={"title_romaji": f"Delegated Title B {uid}", "format": "MOVIE", "status": "FINISHED"},
            headers=sa_headers,
        )
        assert res_anime_b.status_code == 201
        anime_b_id = res_anime_b.json()["id"]

        # 5. Revoking custom permissions takes effect immediately
        res_revoke = await client.patch(
            f"/api/v1/admin/users/{delegated['id']}/permissions",
            json={"permissions": []},
            headers=sa_headers,
        )
        assert res_revoke.status_code == 200
        assert res_revoke.json()["permissions"] == []

        res_now_denied = await client.post(
            "/api/v1/admin/anime",
            json={"title_romaji": f"Blocked {uid}", "format": "TV", "status": "FINISHED"},
            headers=delegated_headers,
        )
        assert res_now_denied.status_code == 403

        # 6. Bulk delete posts, ratings, curations, and anime
        async with async_session_factory() as db:
            p1 = FeedPost(author_id=super_admin.id, title=f"Bulk P1 {uid}", body="Post 1")
            p2 = FeedPost(author_id=super_admin.id, title=f"Bulk P2 {uid}", body="Post 2")
            r1 = AnimeRating(user_id=super_admin.id, anime_id=anime_a_id, rating=9)
            r2 = AnimeRating(user_id=mod_user.id, anime_id=anime_b_id, rating=8)
            db.add_all([p1, p2, r1, r2])
            await db.commit()
            post_ids = [p1.id, p2.id]
            rating_ids = [r1.id, r2.id]

        res_cur1 = await client.post(
            "/api/v1/admin/curations",
            json={"surface": "collection", "slot_key": f"slot_{uid}", "anime_id": anime_a_id, "priority": 1},
            headers=sa_headers,
        )
        res_cur2 = await client.post(
            "/api/v1/admin/curations",
            json={"surface": "collection", "slot_key": f"slot_{uid}", "anime_id": anime_b_id, "priority": 2},
            headers=sa_headers,
        )
        assert res_cur1.status_code == 201 and res_cur2.status_code == 201
        cur_ids = [res_cur1.json()["id"], res_cur2.json()["id"]]

        res_bdel_posts = await client.post(
            "/api/v1/admin/community/posts/bulk-delete",
            json={"ids": post_ids},
            headers=sa_headers,
        )
        assert res_bdel_posts.status_code == 200
        assert res_bdel_posts.json()["deleted_count"] == 2

        res_bdel_ratings = await client.post(
            "/api/v1/admin/ratings/bulk-delete",
            json={"ids": rating_ids},
            headers=sa_headers,
        )
        assert res_bdel_ratings.status_code == 200
        assert res_bdel_ratings.json()["deleted_count"] == 2

        res_bdel_cur = await client.post(
            "/api/v1/admin/curations/bulk-delete",
            json={"ids": cur_ids},
            headers=sa_headers,
        )
        assert res_bdel_cur.status_code == 200
        assert res_bdel_cur.json()["deleted_count"] == 2

        res_bdel_anime = await client.post(
            "/api/v1/admin/anime/bulk-delete",
            json={"ids": [anime_a_id, anime_b_id]},
            headers=sa_headers,
        )
        assert res_bdel_anime.status_code == 200
        assert res_bdel_anime.json()["deleted_count"] == 2

        # 7. Bulk user action protects self & applies safely
        res_bulk_user = await client.post(
            "/api/v1/admin/users/bulk-action",
            json={"ids": [super_admin.id, delegated["id"]], "action": "delete"},
            headers=sa_headers,
        )
        assert res_bulk_user.status_code == 200
        assert res_bulk_user.json()["affected_count"] == 1
        assert res_bulk_user.json()["skipped_count"] == 1

        # 8. Self-permission modification & privilege escalation blocks
        # 8a. Self cannot modify their own permissions
        res_self_perm = await client.patch(
            f"/api/v1/admin/users/{super_admin.id}/permissions",
            json={"permissions": ["catalog:write"]},
            headers=sa_headers,
        )
        assert res_self_perm.status_code == 400
        assert "Cannot modify your own active account permissions" in res_self_perm.json()["detail"]

        # 8b. Non-super_admin cannot promote another account to super_admin
        # Give mod_user the users:manage permission via super_admin
        await client.patch(
            f"/api/v1/admin/users/{mod_user.id}/permissions",
            json={"permissions": ["users:manage"]},
            headers=sa_headers,
        )
        res_escalate = await client.patch(
            f"/api/v1/admin/users/{mod_user.id}/role",
            json={"role": "super_admin"},
            headers=mod_headers,
        )
        assert res_escalate.status_code in (400, 403)
