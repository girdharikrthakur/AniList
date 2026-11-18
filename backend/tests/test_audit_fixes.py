"""Regression tests covering RBAC hierarchy, uploads, community URLs, and schema bounds."""

import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_admin_rbac_hierarchy_and_role_guards():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            super_admin = User(
                email=f"sa_{uid}@anitrack.com",
                username=f"sa_{uid}",
                role="super_admin",
                is_active=True,
            )
            admin = User(
                email=f"adm_{uid}@anitrack.com",
                username=f"adm_{uid}",
                role="admin",
                is_active=True,
            )
            editor = User(
                email=f"ed_{uid}@anitrack.com",
                username=f"ed_{uid}",
                role="catalog_editor",
                is_active=True,
            )
            moderator = User(
                email=f"mod_{uid}@anitrack.com",
                username=f"mod_{uid}",
                role="moderator",
                is_active=True,
            )
            member = User(
                email=f"usr_{uid}@anitrack.com",
                username=f"usr_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([super_admin, admin, editor, moderator, member])
            await db.commit()
            for u in (super_admin, admin, editor, moderator, member):
                await db.refresh(u)

            sa_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(super_admin.id), 'role': 'super_admin'})}"
            }
            admin_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(admin.id), 'role': 'admin'})}"
            }
            editor_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(editor.id), 'role': 'catalog_editor'})}"
            }
            mod_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(moderator.id), 'role': 'moderator'})}"
            }

        # catalog_editor cannot list/manage users
        res_ed_users = await client.get("/api/v1/admin/users", headers=editor_headers)
        assert res_ed_users.status_code == 403

        # admin (without users:manage) cannot escalate roles or deactivate super_admin
        res_adm_role = await client.patch(
            f"/api/v1/admin/users/{member.id}/role",
            json={"role": "admin"},
            headers=admin_headers,
        )
        assert res_adm_role.status_code == 403

        res_adm_sa_status = await client.patch(
            f"/api/v1/admin/users/{super_admin.id}/status",
            json={"is_active": False},
            headers=admin_headers,
        )
        assert res_adm_sa_status.status_code == 403

        # moderator cannot suspend an admin
        res_mod_adm = await client.patch(
            f"/api/v1/admin/users/{admin.id}/status",
            json={"is_active": False},
            headers=mod_headers,
        )
        assert res_mod_adm.status_code == 403

        # admin CAN suspend regular member, and super_admin can restore
        res_adm_suspend = await client.patch(
            f"/api/v1/admin/users/{member.id}/status",
            json={"is_active": False},
            headers=admin_headers,
        )
        assert res_adm_suspend.status_code == 200
        assert res_adm_suspend.json()["is_active"] is False

        res_sa_restore = await client.patch(
            f"/api/v1/admin/users/{member.id}/status",
            json={"is_active": True},
            headers=sa_headers,
        )
        assert res_sa_restore.status_code == 200
        assert res_sa_restore.json()["is_active"] is True


@pytest.mark.asyncio
async def test_upload_magic_bytes_and_community_url_sanitization():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"up_{uid}@anitrack.com",
                username=f"up_{uid}",
                role="user",
                is_active=True,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(user.id), 'role': 'user'})}"
            }

        # Fake PNG with invalid magic bytes must be rejected
        res_bad_magic = await client.post(
            "/api/v1/uploads/images",
            headers=headers,
            files={"file": ("evil.png", b"<html><script>alert(1)</script></html>", "image/png")},
        )
        assert res_bad_magic.status_code == 400

        # Unsupported extension like .svg must be rejected
        res_svg = await client.post(
            "/api/v1/uploads/images",
            headers=headers,
            files={"file": ("icon.svg", b"<svg></svg>", "image/svg+xml")},
        )
        assert res_svg.status_code == 400

        # javascript: scheme in community post cover / rich block URLs must be rejected (422)
        res_xss_post = await client.post(
            "/api/v1/community/posts",
            headers=headers,
            json={
                "post_type": "social",
                "title": "Test",
                "summary": "Summary",
                "cover_image_url": "javascript:alert(1)",
                "blocks": [
                    {
                        "id": "b1",
                        "type": "image",
                        "url": "javascript:alert(2)",
                    }
                ],
                "is_published": True,
            },
        )
        assert res_xss_post.status_code == 422


@pytest.mark.asyncio
async def test_watchlist_validation_bounds_and_custom_anime_score_limits():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"wl_{uid}@anitrack.com",
                username=f"wl_{uid}",
                role="catalog_editor",
                is_active=True,
            )
            anime = Anime(
                title_romaji=f"Bound Test Anime {uid}",
                format="TV",
                status="FINISHED",
                episodes=12,
                source="custom",
                is_custom=True,
            )
            db.add_all([user, anime])
            await db.commit()
            await db.refresh(user)
            await db.refresh(anime)
            headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(user.id), 'role': 'catalog_editor'})}"
            }

        # Watchlist negative progress rejected
        res_neg = await client.post(
            "/api/v1/watchlist",
            headers=headers,
            json={"anime_id": anime.id, "status": "WATCHING", "progress": -1},
        )
        assert res_neg.status_code == 422

        # Watchlist progress above episode total clamped gracefully
        res_ok = await client.post(
            "/api/v1/watchlist",
            headers=headers,
            json={"anime_id": anime.id, "status": "COMPLETED", "progress": 99},
        )
        assert res_ok.status_code == 201
        assert res_ok.json()["progress"] == 12

        # Editorial curation priority 0 rejected by schema (must be >= 1)
        res_bad_prio = await client.post(
            "/api/v1/admin/curations",
            headers=headers,
            json={
                "surface": "hero",
                "slot_key": f"hero_{uid}",
                "anime_id": anime.id,
                "priority": 0,
                "is_active": True,
            },
        )
        assert res_bad_prio.status_code == 422
