import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_admin_hall_of_fame_curation_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"hof_admin_{uid}@anitrack.com",
                username=f"hof_admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            normal_user = User(
                email=f"hof_user_{uid}@anitrack.com",
                username=f"hof_user_{uid}",
                role="user",
                is_active=True,
            )
            sample_anime = Anime(
                title_romaji=f"HoF Champion {uid}",
                title_english="Hall of Fame Champion",
                season_year=2024,
                season="FALL",
                status="FINISHED",
                format="TV",
                avg_score=9.5,
                popularity=50000,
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

        # 1. Normal user cannot access Hall of Fame admin management
        res_forbidden = await client.get("/api/v1/admin/hall-of-fame?era=2024", headers=normal_headers)
        assert res_forbidden.status_code == 403

        # 2. Admin can fetch Hall of Fame slots
        res_get = await client.get("/api/v1/admin/hall-of-fame?era=2024", headers=admin_headers)
        assert res_get.status_code == 200
        data = res_get.json()
        assert data["era"] == "2024"
        assert len(data["slots"]) == 3
        assert "available_eras" in data

        # 3. Pin our anime to Slot #1
        res_pin = await client.post(
            "/api/v1/admin/hall-of-fame/slot",
            json={
                "anime_id": sample_anime.id,
                "era": "2024",
                "rank": 1,
                "custom_title": "Curator Gold Choice",
            },
            headers=admin_headers,
        )
        assert res_pin.status_code == 200
        pin_data = res_pin.json()
        slot_1 = next(s for s in pin_data["slots"] if s["rank"] == 1)
        assert slot_1["is_pinned"] is True
        assert slot_1["anime"]["id"] == sample_anime.id
        assert slot_1["custom_title"] == "Curator Gold Choice"
        curation_id = slot_1["curation_id"]
        assert curation_id is not None

        # 4. Revert Slot #1 back to algorithmic
        res_revert = await client.delete(
            f"/api/v1/admin/hall-of-fame/slot/{curation_id}",
            headers=admin_headers,
        )
        assert res_revert.status_code == 200
        revert_data = res_revert.json()
        reverted_slot_1 = next(s for s in revert_data["slots"] if s["rank"] == 1)
        # Verify it is no longer pinned
        assert reverted_slot_1["is_pinned"] is False
        assert reverted_slot_1["curation_id"] is None
