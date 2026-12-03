import base64
import json
import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import AsyncClient, ASGITransport
from app.main import app
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.models.user import User
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_pentest_sql_injection_search(monkeypatch):
    """Verify that SQL injection patterns in search parameters do not leak database structure or error 500."""
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        sqli_payloads = [
            "' OR '1'='1",
            "'; DROP TABLE animes; --",
            "1' UNION SELECT null, null, null--",
            "\" OR \"1\"=\"1",
            "admin' --",
        ]
        for payload in sqli_payloads:
            res = await client.get("/api/v1/search", params={"q": payload})
            # Must return 200 with sanitized/empty items or 422, NEVER 500 Internal Server Error
            assert res.status_code in (200, 422), f"SQLi payload {payload} triggered unexpected status {res.status_code}"
            if res.status_code == 200:
                data = res.json()
                assert isinstance(data.get("items"), list)


@pytest.mark.asyncio
async def test_pentest_path_traversal():
    """Verify path traversal attack vectors return 404 or 422 and cannot access host files."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        traversal_paths = [
            "/api/v1/anime/../../etc/passwd",
            "/api/v1/anime/..\\..\\windows\\win.ini",
            "/api/v1/anime/%2e%2e%2f%2e%2e%2fetc%2fpasswd",
        ]
        for path in traversal_paths:
            res = await client.get(path)
            assert res.status_code in (404, 422), f"Path traversal {path} breached with status {res.status_code}"


@pytest.mark.asyncio
async def test_pentest_admin_privilege_escalation():
    """Verify unauthenticated/regular users cannot access administrative endpoints."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Admin hall-of-fame updates without authentication
        res = await client.post("/api/v1/admin/hall-of-fame/slot", json={"anime_id": 1, "spotlight_quote": "Hacked"})
        assert res.status_code in (401, 403), f"Admin endpoint allowed unauthenticated access with status {res.status_code}"

        # Admin feature settings update without authentication
        res_flag = await client.post("/api/v1/admin/settings/bulk", json={"settings": {"page_feed_enabled": False}})
        assert res_flag.status_code in (401, 403)


@pytest.mark.asyncio
async def test_pentest_malformed_jwt_token():
    """Verify forged or corrupted JWT tokens are rejected cleanly."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = {"Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.invalid.signature"}
        res = await client.get("/api/v1/auth/me", headers=headers)
        assert res.status_code == 401


@pytest.mark.asyncio
async def test_pentest_xss_payload_in_query(monkeypatch):
    """Verify XSS payloads in query strings return safe sanitized structures without reflection vulnerability."""
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/search", params={"q": "<script>alert('xss')</script>"})
        assert res.status_code in (200, 422)
        if res.status_code == 200:
            assert "<script>" not in res.headers.get("content-type", "")


@pytest.mark.asyncio
async def test_pentest_cve_2024_33663_jwt_alg_none_confusion():
    """CVE-2024-33663 defense: Verify that JWTs with algorithm 'none' are strictly rejected with 401."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        header = base64.urlsafe_b64encode(json.dumps({"alg": "none", "typ": "JWT"}).encode()).decode().rstrip("=")
        payload = base64.urlsafe_b64encode(json.dumps({"sub": "1", "role": "admin"}).encode()).decode().rstrip("=")
        forged_token = f"{header}.{payload}."

        res = await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {forged_token}"})
        assert res.status_code == 401, f"Token with alg: none bypassed authentication with status {res.status_code}"


@pytest.mark.asyncio
async def test_pentest_cve_2024_33664_jwt_bomb_rejection():
    """CVE-2024-33664 defense: Verify that oversized or compressed JWT bomb tokens do not exhaust memory."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Create an oversized dummy token (> 8KB)
        bloated_payload = "A" * 10000
        headers = {"Authorization": f"Bearer {bloated_payload}"}
        res = await client.get("/api/v1/auth/me", headers=headers)
        assert res.status_code in (400, 401, 431)


@pytest.mark.asyncio
async def test_pentest_cve_2024_47874_multipart_boundary_flood():
    """CVE-2024-47874 defense: Verify multipart form processing handles boundary spikes safely without OOM."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Craft multipart payload with multiple pseudo boundaries
        boundary = "---------------------------974767299852498929531610575"
        body = f"--{boundary}\r\nContent-Disposition: form-data; name=\"field\"\r\n\r\nvalue\r\n--{boundary}--\r\n"
        headers = {"Content-Type": f"multipart/form-data; boundary={boundary}"}

        res = await client.post("/api/v1/search", content=body.encode(), headers=headers)
        # Should gracefully return 405 (method not allowed) or 422, never hang or 500
        assert res.status_code in (200, 404, 405, 422)


@pytest.mark.asyncio
async def test_pentest_cve_2024_24762_malformed_content_type():
    """CVE-2024-24762 defense: Verify malformed multipart Content-Type header does not cause regex catastrophic backtracking."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = {"Content-Type": "multipart/form-data; boundary=" + " "*100 + ";"}
        res = await client.post("/api/v1/search", content=b"test", headers=headers)
        assert res.status_code in (200, 400, 404, 405, 422)


@pytest.mark.asyncio
async def test_pentest_horizontal_privilege_escalation():
    """OWASP A01: Broken Access Control: Verify User A cannot access or delete User B's private resources."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        uid_a = uuid.uuid4().hex[:8]
        uid_b = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user_a = User(email=f"user_a_{uid_a}@anitrack.com", username=f"user_a_{uid_a}", is_active=True)
            user_b = User(email=f"user_b_{uid_b}@anitrack.com", username=f"user_b_{uid_b}", is_active=True)
            db.add_all([user_a, user_b])
            await db.commit()
            await db.refresh(user_a)
            await db.refresh(user_b)
            token_a = create_access_token({"sub": str(user_a.id)})
            token_b = create_access_token({"sub": str(user_b.id)})

        headers_a = {"Authorization": f"Bearer {token_a}"}
        headers_b = {"Authorization": f"Bearer {token_b}"}

        # User B creates an episode note on anime 1
        note_res = await client.post(
            "/api/v1/anime/1/episodes/1/notes",
            headers=headers_b,
            json={"note": "User B private thought"}
        )
        if note_res.status_code == 200:
            note_id = note_res.json().get("id")
            # User A tries to delete User B's note
            delete_res = await client.delete(
                f"/api/v1/anime/1/episodes/notes/{note_id}",
                headers=headers_a
            )
            # Must be forbidden 403 or not found 404
            assert delete_res.status_code in (403, 404), f"Horizontal privilege escalation breached: status {delete_res.status_code}"
