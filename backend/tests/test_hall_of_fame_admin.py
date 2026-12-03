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


@pytest.mark.asyncio
async def test_hall_of_fame_override_does_not_shift_down():
    """Verify that overriding Slot #1 replaces it without shifting Natural #1 into Slot #2, and reverting restores default."""
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"hof_test_{uid}@anitrack.com",
                username=f"hof_test_{uid}",
                role="super_admin",
                is_active=True,
            )
            anime_1 = Anime(
                title_romaji=f"Natural Champion {uid}",
                title_english="Natural Champion",
                season_year=2025,
                season="WINTER",
                status="FINISHED",
                format="TV",
                avg_score=9.8,
                popularity=90000,
            )
            anime_2 = Anime(
                title_romaji=f"Natural RunnerUp {uid}",
                title_english="Natural RunnerUp",
                season_year=2025,
                season="WINTER",
                status="FINISHED",
                format="TV",
                avg_score=9.5,
                popularity=80000,
            )
            anime_3 = Anime(
                title_romaji=f"Natural Bronze {uid}",
                title_english="Natural Bronze",
                season_year=2025,
                season="WINTER",
                status="FINISHED",
                format="TV",
                avg_score=9.2,
                popularity=70000,
            )
            override_anime = Anime(
                title_romaji=f"Curator Override {uid}",
                title_english="Curator Override",
                season_year=2025,
                season="WINTER",
                status="FINISHED",
                format="TV",
                avg_score=8.5,
                popularity=40000,
            )
            db.add_all([admin_user, anime_1, anime_2, anime_3, override_anime])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(anime_1)
            await db.refresh(anime_2)
            await db.refresh(anime_3)
            await db.refresh(override_anime)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {admin_token}"}

        # 1. Fetch initial natural podium for 2025
        res_initial = await client.get("/api/v1/admin/hall-of-fame?era=2025", headers=headers)
        assert res_initial.status_code == 200
        slots_init = {s["rank"]: s for s in res_initial.json()["slots"]}
        assert slots_init[1]["anime"]["id"] == anime_1.id
        assert slots_init[2]["anime"]["id"] == anime_2.id
        assert slots_init[3]["anime"]["id"] == anime_3.id
        assert not slots_init[1]["is_pinned"]

        # 2. Override Slot #1 with override_anime
        res_pin = await client.post(
            "/api/v1/admin/hall-of-fame/slot",
            json={
                "anime_id": override_anime.id,
                "era": "2025",
                "rank": 1,
                "custom_title": "Editor Choice",
            },
            headers=headers,
        )
        assert res_pin.status_code == 200
        slots_pinned = {s["rank"]: s for s in res_pin.json()["slots"]}

        # Slot #1 is replaced by override_anime
        assert slots_pinned[1]["is_pinned"] is True
        assert slots_pinned[1]["anime"]["id"] == override_anime.id
        # Slot #1 shows anime_1 as its default_anime
        assert slots_pinned[1]["default_anime"]["id"] == anime_1.id

        # CRITICAL: Slot #2 MUST STAY at Natural #2 (anime_2)! It must NOT shift into anime_1!
        assert slots_pinned[2]["anime"]["id"] == anime_2.id
        assert slots_pinned[2]["is_pinned"] is False

        # CRITICAL: Slot #3 MUST STAY at Natural #3 (anime_3)! It must NOT shift into anime_2!
        assert slots_pinned[3]["anime"]["id"] == anime_3.id
        assert slots_pinned[3]["is_pinned"] is False

        # 3. Verify user-facing public Discover API reflects the exact same non-shifting order
        res_public = await client.get("/api/v1/anime/top-by-year?year=2025")
        assert res_public.status_code == 200
        public_podium = res_public.json()["podium"]
        assert len(public_podium) == 3
        assert public_podium[0]["id"] == override_anime.id
        assert public_podium[1]["id"] == anime_2.id
        assert public_podium[2]["id"] == anime_3.id

        # 4. Revert Slot #1
        curation_id = slots_pinned[1]["curation_id"]
        res_revert = await client.delete(
            f"/api/v1/admin/hall-of-fame/slot/{curation_id}",
            headers=headers,
        )
        assert res_revert.status_code == 200
        slots_reverted = {s["rank"]: s for s in res_revert.json()["slots"]}

        # Slot #1 is cleanly restored to Natural #1 (anime_1)
        assert slots_reverted[1]["is_pinned"] is False
        assert slots_reverted[1]["anime"]["id"] == anime_1.id
        assert slots_reverted[2]["anime"]["id"] == anime_2.id
        assert slots_reverted[3]["anime"]["id"] == anime_3.id
