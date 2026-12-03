import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_public_feature_flags_endpoint():
    """Verify that unauthenticated users can fetch public system feature flags."""
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        resp = await client.get("/api/v1/system/flags")
        assert resp.status_code == 200
        data = resp.json()
        assert "flags" in data
        assert "updated_at" in data
        flags = data["flags"]
        assert "maintenance_mode" in flags
        assert flags["maintenance_mode"] is False
        assert "page_feed_enabled" in flags
        assert flags["page_feed_enabled"] is True
        assert "feature_manga_bridge_enabled" in flags
        assert flags["feature_manga_bridge_enabled"] is True


@pytest.mark.asyncio
async def test_admin_settings_bulk_update_and_categories():
    """Verify admin listing includes categories and bulk updates work with auditing."""
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_{uid}@anitrack.com",
                username=f"admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)
            admin_token = create_access_token(
                {"sub": str(admin_user.id), "role": "super_admin"}
            )
        admin_headers = {"Authorization": f"Bearer {admin_token}"}

        # 1. List settings
        list_resp = await client.get("/api/v1/admin/settings", headers=admin_headers)
        assert list_resp.status_code == 200
        items = list_resp.json()
        categories = {item["category"] for item in items}
        assert "core" in categories
        assert "pages" in categories
        assert "discover_sections" in categories
        assert "detail_features" in categories

        # 2. Bulk update flags
        bulk_payload = {
            "settings": {
                "page_feed_enabled": False,
                "feature_manga_bridge_enabled": False,
            }
        }
        update_resp = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json=bulk_payload,
        )
        assert update_resp.status_code == 200

        # 3. Verify public flags reflect the updates
        public_resp = await client.get("/api/v1/system/flags")
        assert public_resp.status_code == 200
        flags = public_resp.json()["flags"]
        assert flags["page_feed_enabled"] is False
        assert flags["feature_manga_bridge_enabled"] is False

        # 4. Revert bulk update
        revert_payload = {
            "settings": {
                "page_feed_enabled": True,
                "feature_manga_bridge_enabled": True,
            }
        }
        revert_resp = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json=revert_payload,
        )
        assert revert_resp.status_code == 200

        # 5. Verify sensitive infra/credential keys never leak via public /system/flags
        #    while runtime operations keys appear in /admin/settings.
        admin_keys = {item["key"] for item in items}
        for op_key in (
            "rate_limit_enabled",
            "jikan_enabled",
            "sync_airing_hours",
            "sync_finished_days",
            "max_daily_llm_tokens",
            "max_daily_email_dispatches",
        ):
            assert op_key in admin_keys

        pub_after = await client.get("/api/v1/system/flags")
        assert pub_after.status_code == 200
        pub_flags = pub_after.json()["flags"]
        for private_key in (
            "storage_config",
            "auth_email_config",
            "auth_oauth_config",
            "redis_config",
            "content_studio_settings",
            "discord_webhook_url",
            "telegram_bot_token",
            "telegram_channel_id",
            "admin_max_concurrent_sessions",
            "rate_limit_enabled",
        ):
            assert private_key not in pub_flags
