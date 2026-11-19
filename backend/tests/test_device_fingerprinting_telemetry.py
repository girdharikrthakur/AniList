import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_device_fingerprinting_and_fleet_telemetry():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"fleetadmin_{uid}@anitrack.com",
                username=f"fleetadmin_{uid}",
                role="admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)

        token = create_access_token({"sub": str(admin_user.id), "role": "admin"})
        auth_headers = {"Authorization": f"Bearer {token}"}

        guest_fp = f"fp_guest_{uid}"
        auth_fp = f"fp_auth_{uid}"

        # 1. Ingest guest device events (unauthenticated)
        guest_payload = {
            "session_id": f"sess_guest_{uid}",
            "device_id": guest_fp,
            "anonymous_id": f"anon_{uid}",
            "os": "windows",
            "app_version": "2.0.0",
            "device_fingerprint": guest_fp,
            "hardware": {
                "device_model": "Custom Gaming Rig PC",
                "cpu_cores": 16,
                "total_ram": "32.0 GB",
                "viewport_resolution": "2560x1440",
                "device_pixel_ratio": 1.25,
                "refresh_rate_hz": 144.0,
            },
            "events": [
                {
                    "event_name": "app_open",
                    "category": "engagement",
                    "screen": "/home",
                    "properties": {"source": "direct_launch"},
                },
                {
                    "event_name": "catalog_scroll",
                    "category": "engagement",
                    "screen": "/catalog",
                    "properties": {"depth": 50},
                },
            ],
        }

        res_guest = await client.post("/api/v1/analytics/events", json=guest_payload)
        assert res_guest.status_code == 202
        assert res_guest.json()["accepted"] == 2

        # 2. Ingest authenticated device events
        auth_payload = {
            "session_id": f"sess_auth_{uid}",
            "device_id": auth_fp,
            "anonymous_id": f"anon_auth_{uid}",
            "os": "android",
            "app_version": "2.0.0",
            "device_fingerprint": auth_fp,
            "hardware": {
                "device_model": "Google Pixel 8 Pro",
                "cpu_cores": 8,
                "total_ram": "12.0 GB",
                "viewport_resolution": "1344x2992",
                "device_pixel_ratio": 2.8,
                "refresh_rate_hz": 120.0,
            },
            "events": [
                {
                    "event_name": "user_profile_view",
                    "category": "engagement",
                    "screen": "/profile",
                    "properties": {"view_mode": "detailed"},
                }
            ],
        }

        res_auth = await client.post(
            "/api/v1/analytics/events",
            json=auth_payload,
            headers=auth_headers,
        )
        assert res_auth.status_code == 202
        assert res_auth.json()["accepted"] == 1

        # 3. Query Device Telemetry Analytics
        res_telemetry = await client.get(
            "/api/v1/admin/analytics/telemetry?days=7",
            headers=auth_headers,
        )
        assert res_telemetry.status_code == 200
        data = res_telemetry.json()

        assert data["total_unique_devices"] >= 2
        assert data["total_guest_devices"] >= 1
        assert data["total_authenticated_devices"] >= 1

        fleet = {item["fingerprint"]: item for item in data.get("device_fleet", [])}
        assert guest_fp in fleet
        assert auth_fp in fleet

        guest_item = fleet[guest_fp]
        assert guest_item["is_guest"] is True
        assert guest_item["user_count"] == 0
        assert guest_item["device_model"] == "Custom Gaming Rig PC"
        assert guest_item["cpu_cores"] == 16
        assert guest_item["total_ram"] == "32.0 GB"
        assert guest_item["viewport_resolution"] == "2560x1440"
        assert guest_item["event_count"] >= 2

        auth_item = fleet[auth_fp]
        assert auth_item["is_guest"] is False
        assert auth_item["user_count"] >= 1
        assert auth_item["device_model"] == "Google Pixel 8 Pro"
        assert auth_item["cpu_cores"] == 8
