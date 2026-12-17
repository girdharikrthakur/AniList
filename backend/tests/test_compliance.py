import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.main import app


@pytest.mark.asyncio
async def test_security_headers_and_health():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Liveness health check with truthful process & cache state
        res = await client.get("/health")
        assert res.status_code == 200
        data = res.json()
        assert data["status"] == "healthy"
        assert data["components"]["process"] == "alive"
        assert data["components"]["cache"] in {"redis", "in_memory_fallback", "disabled", "degraded"}

        # 2. Security headers presence
        assert res.headers.get("x-content-type-options") == "nosniff"
        assert res.headers.get("x-frame-options") == "DENY"
        assert res.headers.get("referrer-policy") == "strict-origin-when-cross-origin"
        assert "geolocation=()" in res.headers.get("permissions-policy", "")

        # 3. Readiness check (DB + migrations + cache readiness)
        res_ready = await client.get("/ready")
        assert res_ready.status_code == 200
        ready_data = res_ready.json()
        assert ready_data["status"] == "ready"
        assert ready_data["checks"]["database"] == "ok"


@pytest.mark.asyncio
async def test_gdpr_data_export_and_erasure():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        test_email = f"gdpr_{unique_id}@anitrack.com"
        test_username = f"gdpr_{unique_id}"

        # 1. Register test user
        reg_payload = {
            "email": test_email,
            "username": test_username,
            "password": "GdprPassword123!",
        }
        res_reg = await client.post("/api/v1/auth/register", json=reg_payload)
        assert res_reg.status_code == 201
        token = res_reg.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # 2. Export user data (GDPR Right to Portability)
        res_export = await client.get("/api/v1/auth/me/export", headers=headers)
        assert res_export.status_code == 200
        export_data = res_export.json()
        assert export_data["format"] in (
            "AniTrack GDPR User Archive v1.0",
            "AniTrack GDPR User Archive v1.1",
        )
        assert export_data["profile"]["email"] == test_email
        assert "watchlist" in export_data
        assert "ratings" in export_data
        assert "episode_notes" in export_data

        # 3. Delete user account (GDPR Right to Erasure)
        res_del = await client.delete("/api/v1/auth/me", headers=headers)
        assert res_del.status_code == 204

        # 4. Verify account no longer exists
        res_me = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me.status_code == 401
