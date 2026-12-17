import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


ALL_GRANULAR_FLAG_KEYS = [
    # Core
    "maintenance_mode",
    # Pages
    "page_schedule_enabled",
    "page_tournaments_enabled",
    "page_tier_list_enabled",
    "page_compare_enabled",
    "page_watch_party_enabled",
    # Discover sections
    "section_spotlight_enabled",
    "section_hall_of_fame_enabled",
    "section_recommendations_enabled",
    "section_trending_enabled",
    "section_seasonal_enabled",
    "section_top_rated_enabled",
    # Detail features
    "feature_binge_planner_enabled",
    "feature_franchise_graph_enabled",
    "feature_theme_vault_enabled",
    "feature_manga_bridge_enabled",
    "feature_creator_studio_enabled",
    "feature_journey_receipt_enabled",
    "feature_calendar_sync_enabled",
    "feature_launch_ad_enabled",
    # Detail sections
    "detail_section_trailer_enabled",
    "detail_section_ratings_enabled",
    "detail_section_audio_tracks_enabled",
    "detail_section_specs_enabled",
    "detail_section_alt_titles_enabled",
    "detail_section_synopsis_enabled",
    "detail_section_tags_enabled",
    "detail_section_gallery_enabled",
    "detail_section_streaming_enabled",
    "detail_section_characters_enabled",
    "detail_section_episode_guide_enabled",
    "detail_section_staff_enabled",
    "detail_section_recommendations_enabled",
    "detail_section_social_links_enabled",
]


@pytest.mark.asyncio
async def test_granular_flag_bulk_toggle_and_public_reflection():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"admin_{uid}@anitrack.com",
            username=f"admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        regular = User(
            email=f"user_{uid}@anitrack.com",
            username=f"user_{uid}",
            role="user",
            is_active=True,
        )
        db.add_all([admin, regular])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(regular)

        admin_token = create_access_token({"sub": str(admin.id), "role": "super_admin"})
        user_token = create_access_token({"sub": str(regular.id), "role": "user"})

    admin_headers = {"Authorization": f"Bearer {admin_token}"}
    user_headers = {"Authorization": f"Bearer {user_token}"}

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Unauthenticated or regular user cannot mutate flags (RBAC check)
        unauth_res = await client.post(
            "/api/v1/admin/settings/bulk",
            json={"settings": {"feature_launch_ad_enabled": True}},
        )
        assert unauth_res.status_code in (401, 403)

        forbidden_res = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=user_headers,
            json={"settings": {"feature_launch_ad_enabled": True}},
        )
        assert forbidden_res.status_code == 403

        # 2. Toggle ALL flags to false
        all_false_payload = {k: False for k in ALL_GRANULAR_FLAG_KEYS}
        bulk_res = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": all_false_payload},
        )
        assert bulk_res.status_code == 200, bulk_res.text

        # 3. Verify public endpoint reflects all false
        pub_res = await client.get("/api/v1/system/flags")
        assert pub_res.status_code == 200
        flags = pub_res.json()["flags"]
        for key in ALL_GRANULAR_FLAG_KEYS:
            assert flags.get(key) is False, f"Flag {key} must be False"

        # 4. Toggle ALL flags to true
        all_true_payload = {k: True for k in ALL_GRANULAR_FLAG_KEYS}
        # Keep maintenance_mode false so normal operation works
        all_true_payload["maintenance_mode"] = False
        revert_res = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": all_true_payload},
        )
        assert revert_res.status_code == 200

        # 5. Verify public endpoint reflects all true
        pub_res2 = await client.get("/api/v1/system/flags")
        flags2 = pub_res2.json()["flags"]
        for key in ALL_GRANULAR_FLAG_KEYS:
            expected = False if key == "maintenance_mode" else True
            assert flags2.get(key) == expected, f"Flag {key} must be {expected}"
