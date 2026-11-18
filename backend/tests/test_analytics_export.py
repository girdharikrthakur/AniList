import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_analytics_export_endpoints():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # Create admin user with analytics:read permission
        async with async_session_factory() as db:
            admin_user = User(
                email="export_admin@test.local",
                username="export_admin",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)
            token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {token}"}

        # 1. Test CSV export
        res_csv = await client.get("/api/v1/admin/analytics/export?format=csv", headers=headers)
        assert res_csv.status_code == 200
        assert res_csv.headers["content-type"].startswith("text/csv")
        assert "attachment;" in res_csv.headers["content-disposition"]
        assert "ANITRACK ENTERPRISE ANALYTICS EXPORT" in res_csv.text
        assert "EXECUTIVE KPI OVERVIEW" in res_csv.text

        # 2. Test JSON export
        res_json = await client.get("/api/v1/admin/analytics/export?format=json", headers=headers)
        assert res_json.status_code == 200
        data = res_json.json()
        assert "summary" in data
        assert "cohorts" in data
        assert "dau" in data["summary"]
