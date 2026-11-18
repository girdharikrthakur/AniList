import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_guest_submit_ui_ux_report_success():
    """Guest user can submit a UI/UX report with environment diagnostics and receives ticket ID."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        payload = {
            "category": "ui_ux",
            "title": "Text collision in Upcoming Anime rails",
            "description": "Titles in the Just Announced section are colliding with the Theatrical Movies header.",
            "severity": "high",
            "platform": "windows",
            "app_version": "0.1.0",
            "os_version": "Windows 11 Build 22631",
            "screen_resolution": "1920x1080 (DPR: 1.0)",
            "active_route": "/upcoming",
            "target_type": "general",
            "reporter_email": "tester@example.com",
        }

        res = await client.post("/api/v1/reports", json=payload)
        assert res.status_code == 201
        data = res.json()
        assert "ticket_id" in data
        assert data["ticket_id"].startswith("REP-")
        assert data["category"] == "ui_ux"
        assert data["status"] == "open"
        assert data["severity"] == "high"

        # Query public ticket status
        ticket_id = data["ticket_id"]
        status_res = await client.get(f"/api/v1/reports/ticket/{ticket_id}")
        assert status_res.status_code == 200
        status_data = status_res.json()
        assert status_data["ticket_id"] == ticket_id
        assert status_data["status"] == "open"
        assert status_data["title"] == payload["title"]


@pytest.mark.asyncio
async def test_authenticated_data_error_report_with_target_and_screenshot():
    """Authenticated user submits catalog data correction with base64 PNG screenshot and target metadata."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"user_{uid}@example.com",
            username=f"user_{uid}",
            role="user",
            is_active=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)
        user_token = create_access_token({"sub": str(user.id), "role": "user"})

    # 1x1 valid PNG in base64
    tiny_png_b64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

    payload = {
        "category": "data_error",
        "title": "Missing Hindi Dub info for Frieren",
        "description": "Frieren Season 1 has Hindi audio on Crunchyroll, but it is not listed in AniTrack.",
        "severity": "medium",
        "target_type": "anime",
        "target_id": "101",
        "target_metadata": {"anime_title": "Frieren", "source": "Crunchyroll"},
        "platform": "windows",
        "app_version": "0.1.0",
        "screenshot_base64": tiny_png_b64,
        "diagnostics": {"recent_errors": []},
    }

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.post(
            "/api/v1/reports",
            json=payload,
            headers={"Authorization": f"Bearer {user_token}"},
        )
        assert res.status_code == 201
        data = res.json()
        assert data["reporter_id"] == user.id
        assert data["screenshot_url"] is not None
        assert data["screenshot_url"].startswith("/media/reports/screenshot_")

        # Check user can list their own reports
        my_res = await client.get(
            "/api/v1/reports/my",
            headers={"Authorization": f"Bearer {user_token}"},
        )
        assert my_res.status_code == 200
        my_reports = my_res.json()
        assert any(r["ticket_id"] == data["ticket_id"] for r in my_reports)


@pytest.mark.asyncio
async def test_report_validation_rejects_invalid_category():
    """Report schema rejects invalid categories and too short descriptions."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        bad_payload = {
            "category": "invalid_category",
            "title": "Bad",
            "description": "Short",
        }
        res = await client.post("/api/v1/reports", json=bad_payload)
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_admin_report_management_lifecycle():
    """Admin can list, filter, inspect, and update report resolution status."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin_user = User(
            email=f"admin_{uid}@anitrack.com",
            username=f"admin_{uid}",
            role="admin",
            is_active=True,
        )
        db.add(admin_user)
        await db.commit()
        await db.refresh(admin_user)
        admin_token = create_access_token({"sub": str(admin_user.id), "role": "admin"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Submit a bug report first
        payload = {
            "category": "bug",
            "title": "Search loading shimmer flicker",
            "description": "Screen blanking occurs when typing quickly into search bar.",
            "severity": "low",
            "platform": "windows",
            "app_version": "0.1.0",
        }
        create_res = await client.post("/api/v1/reports", json=payload)
        assert create_res.status_code == 201
        report_id = create_res.json()["id"]

        # Admin list reports
        list_res = await client.get(
            "/api/v1/admin/reports",
            params={"category": "bug", "status": "open"},
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert list_res.status_code == 200
        list_data = list_res.json()
        assert list_data["total"] >= 1
        assert any(r["id"] == report_id for r in list_data["items"])

        # Admin detail
        detail_res = await client.get(
            f"/api/v1/admin/reports/{report_id}",
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert detail_res.status_code == 200
        assert detail_res.json()["id"] == report_id

        # Admin update: mark as investigating with notes
        update_res = await client.patch(
            f"/api/v1/admin/reports/{report_id}",
            json={
                "status": "investigating",
                "admin_notes": "Identified as debounce flicker, implementing LRU cache.",
                "assigned_admin_id": admin_user.id,
            },
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert update_res.status_code == 200
        assert update_res.json()["status"] == "investigating"
        assert update_res.json()["admin_notes"] == "Identified as debounce flicker, implementing LRU cache."

        # Admin resolve
        resolve_res = await client.patch(
            f"/api/v1/admin/reports/{report_id}",
            json={
                "status": "resolved",
                "resolution_summary": "Resolved in v0.1.0 with in-memory instant indexing.",
            },
            headers={"Authorization": f"Bearer {admin_token}"},
        )
        assert resolve_res.status_code == 200
        assert resolve_res.json()["status"] == "resolved"
        assert resolve_res.json()["resolved_at"] is not None


@pytest.mark.asyncio
async def test_report_rate_limit_blocks_spam():
    """Submitting more than 5 reports within the window is blocked with HTTP 429."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        payload = {
            "category": "bug",
            "title": "Spam test bug",
            "description": "Repeated submissions should be throttled by rate limiter.",
            "severity": "low",
        }
        statuses = []
        for _ in range(6):
            res = await client.post("/api/v1/reports", json=payload)
            statuses.append(res.status_code)

        # First 5 should succeed (201), 6th must return 429 Too Many Requests
        assert 429 in statuses
        assert statuses[-1] == 429
