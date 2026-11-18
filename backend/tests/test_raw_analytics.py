import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.analytics import BehaviorEvent
from app.models.user import User
from app.services.analytics_service import AnalyticsService


@pytest.mark.asyncio
async def test_raw_behavior_events_and_device_stats():
    async with async_session_factory() as db:
        user = User(
            username="telemetry_test_user",
            email="telemetry@example.com",
            hashed_password="fakehashedpassword",
            role="super_admin",
            is_active=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        ev1 = BehaviorEvent(
            user_id=user.id,
            session_id="sess_12345",
            device_id="dev_pixel8",
            event_name="anime_detail_view",
            category="discovery",
            screen="AnimeDetailScreen",
            duration_ms=45000,
            device_class="mobile",
            platform="android",
            properties_json='{"device_model": "Pixel 8 Pro", "screen_res": "1080x2400", "network": "wifi", "battery": 88}',
        )
        ev2 = BehaviorEvent(
            user_id=user.id,
            session_id="sess_12345",
            device_id="dev_pixel8",
            event_name="search_query",
            category="search",
            screen="SearchScreen",
            duration_ms=5000,
            device_class="mobile",
            platform="android",
            properties_json='{"query": "frieren", "results_count": 12, "debounce_ms": 300}',
        )
        ev3 = BehaviorEvent(
            user_id=None,
            session_id="sess_guest99",
            device_id="dev_macbook",
            event_name="homepage_shelf_scroll",
            category="navigation",
            screen="HomeScreen",
            duration_ms=12000,
            device_class="desktop",
            platform="web",
            properties_json='{"viewport": "1920x1080", "shelf_id": "podium_shelf", "theme": "dark"}',
        )
        db.add_all([ev1, ev2, ev3])
        await db.commit()

        # Test direct service methods
        res_all = await AnalyticsService.get_raw_behavior_events(db, page=1, per_page=10)
        assert res_all.total >= 3
        assert len(res_all.items) >= 3

        res_search = await AnalyticsService.get_raw_behavior_events(db, category="search")
        assert any(e.event_name == "search_query" for e in res_search.items)

        res_mobile = await AnalyticsService.get_raw_behavior_events(db, device_class="mobile")
        assert all(e.device_class == "mobile" for e in res_mobile.items)

        stats = await AnalyticsService.get_device_and_environment_stats(db, window_days=30)
        assert stats.total_events_sample >= 3
        assert "mobile" in stats.device_breakdown
        assert stats.device_breakdown["mobile"] >= 2
        assert "android" in stats.platform_breakdown
        assert len(stats.hourly_distribution) == 24

        token = create_access_token({"sub": str(user.id), "role": "super_admin"})

    # Test HTTP Endpoints
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = {"Authorization": f"Bearer {token}"}

        resp_raw = await client.get("/api/v1/admin/analytics/raw-events?page=1&per_page=10", headers=headers)
        assert resp_raw.status_code == 200
        data_raw = resp_raw.json()
        assert "total" in data_raw
        assert "items" in data_raw
        assert len(data_raw["items"]) >= 3

        resp_stats = await client.get("/api/v1/admin/analytics/device-stats?window_days=30", headers=headers)
        assert resp_stats.status_code == 200
        data_stats = resp_stats.json()
        assert "device_breakdown" in data_stats
        assert "platform_breakdown" in data_stats
        assert "hourly_distribution" in data_stats
