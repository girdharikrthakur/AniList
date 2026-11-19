import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_editorial_curations_lifecycle():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"curator_admin_{uid}@anitrack.com",
                username=f"curator_admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            normal_user = User(
                email=f"curator_user_{uid}@anitrack.com",
                username=f"curator_user_{uid}",
                role="user",
                is_active=True,
            )
            sample_anime = Anime(
                title_romaji=f"Curated Spotlight Anime {uid}",
                title_english="Spotlight Hero Anime",
                season_year=2026,
                season="WINTER",
                status="RELEASING",
                format="TV",
                avg_score=8.8,
                popularity=42000,
            )
            db.add_all([admin_user, normal_user, sample_anime])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(normal_user)
            await db.refresh(sample_anime)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})
            normal_token = create_access_token({"sub": str(normal_user.id), "role": "user"})

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        normal_headers = {"Authorization": f"Bearer {normal_token}"}

        # 1. Non-admin cannot create curation
        res_unauth = await client.post(
            "/api/v1/admin/curations",
            json={
                "surface": "hero",
                "slot_key": "hero_1",
                "anime_id": sample_anime.id,
                "priority": 1,
            },
            headers=normal_headers,
        )
        assert res_unauth.status_code == 403

        # 2. Admin creates curation
        res_create = await client.post(
            "/api/v1/admin/curations",
            json={
                "surface": "hero",
                "slot_key": "hero_1",
                "anime_id": sample_anime.id,
                "priority": 1,
                "custom_title": "Top Pick of the Season",
                "custom_subtitle": "Experience the legendary adventure.",
                "custom_banner": "https://example.com/banner.jpg",
                "is_active": True,
            },
            headers=admin_headers,
        )
        assert res_create.status_code == 201
        cur_data = res_create.json()
        assert cur_data["slot_key"] == "hero_1"
        assert cur_data["custom_title"] == "Top Pick of the Season"
        cur_id = cur_data["id"]

        # 3. List curations
        res_list = await client.get("/api/v1/admin/curations?surface=hero", headers=admin_headers)
        assert res_list.status_code == 200
        cur_list = res_list.json()
        assert any(c["id"] == cur_id for c in cur_list)

        # 4. Patch/Update curation (edit title, priority, toggle active)
        res_patch = await client.patch(
            f"/api/v1/admin/curations/{cur_id}",
            json={
                "custom_title": "Updated Blockbuster Title",
                "priority": 5,
                "is_active": False,
            },
            headers=admin_headers,
        )
        assert res_patch.status_code == 200
        patched = res_patch.json()
        assert patched["custom_title"] == "Updated Blockbuster Title"
        assert patched["priority"] == 5
        assert patched["is_active"] is False

        # 5. Delete curation
        res_del = await client.delete(f"/api/v1/admin/curations/{cur_id}", headers=admin_headers)
        assert res_del.status_code == 204

        # 6. Verify deleted
        res_check = await client.get(f"/api/v1/admin/curations?surface=hero", headers=admin_headers)
        assert res_check.status_code == 200
        assert not any(c["id"] == cur_id for c in res_check.json())
