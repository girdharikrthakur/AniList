"""Tests for staff-only session caps, unlimited regular multi-device sessions,
token-family replay isolation, security event logging, and misuse guardrails.
"""

from __future__ import annotations

import json
import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.jwt import create_access_token
from app.auth.session_meta import SessionClientInfo
from app.config import settings
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.user import AuthSecurityEvent, RefreshToken, User
from app.services.auth_service import AuthService


@pytest.mark.asyncio
async def test_regular_user_allows_unlimited_devices_with_metadata():
    """Regular users can maintain 12+ simultaneous device logins with tracked metadata."""
    uid = uuid.uuid4().hex[:8]
    email = f"multi_{uid}@anitrack.local"
    password = "StrongPassword123!"
    prev_rl = settings.RATE_LIMIT_ENABLED
    settings.RATE_LIMIT_ENABLED = False
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            reg = await client.post(
                "/api/v1/auth/register",
                json={"email": email, "username": f"multi_{uid}", "password": password},
                headers={"User-Agent": "Mozilla/5.0 (Linux; Android 14) Chrome/120.0", "X-Device-Name": "Pixel 8"},
            )
            assert reg.status_code == 201, reg.text
            tokens = [reg.json()]

            for i in range(11):
                res = await client.post(
                    "/api/v1/auth/login",
                    json={"email": email, "password": password},
                    headers={
                        "User-Agent": f"Mozilla/5.0 (Windows NT 10.0) Chrome/12{i % 9}.0",
                        "X-Device-Name": f"Device-{i + 2}",
                    },
                )
                assert res.status_code == 200, res.text
                tokens.append(res.json())

            hdr = {"Authorization": f"Bearer {tokens[-1]['access_token']}"}
            sess_res = await client.get("/api/v1/auth/sessions", headers=hdr)
            assert sess_res.status_code == 200
            data = sess_res.json()
            assert data["total"] == 12
            assert data["is_staff_capped"] is False
            assert data["max_concurrent_sessions"] is None
            assert sum(1 for s in data["sessions"] if s["is_current"]) == 1
            fams = {s["family_id"] for s in data["sessions"]}
            assert len(fams) == 12

            evt_res = await client.get("/api/v1/auth/security-events", headers=hdr)
            assert evt_res.status_code == 200
            assert evt_res.json()["total"] >= 12
    finally:
        settings.RATE_LIMIT_ENABLED = prev_rl


@pytest.mark.asyncio
async def test_staff_session_cap_enforced_by_distinct_family_with_eviction_log():
    """Staff roles enforce admin_max_concurrent_sessions across families, not rotations."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        staff = User(
            email=f"staff_{uid}@anitrack.local",
            username=f"staff_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        db.add(staff)
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "admin_max_concurrent_sessions"))
        ).scalar_one_or_none()
        old_val = row.value_json if row else None
        if not row:
            row = SystemSetting(
                key="admin_max_concurrent_sessions",
                value_json="3",
                description="Staff concurrent cap",
                updated_by="test",
            )
            db.add(row)
        else:
            row.value_json = "3"
        await db.commit()
        await db.refresh(staff)

        try:
            t1 = await AuthService.issue_tokens(db, staff, device_info=SessionClientInfo(device_name="Admin-1", device_type="windows"))
            t2 = await AuthService.issue_tokens(db, staff, device_info=SessionClientInfo(device_name="Admin-2", device_type="android"))
            t3 = await AuthService.issue_tokens(db, staff, device_info=SessionClientInfo(device_name="Admin-3", device_type="web"))

            # Rotate t2: must keep 3 active families (no eviction)
            t2_rot = await AuthService.refresh_access_token(db, t2.refresh_token)
            assert t2_rot.refresh_token
            active = await AuthService.list_active_sessions(db, staff)
            assert active.total == 3
            assert active.is_staff_capped is True
            assert active.max_concurrent_sessions == 3

            # 4th distinct device evicts oldest (Admin-1) and logs session_evicted
            await AuthService.issue_tokens(db, staff, device_info=SessionClientInfo(device_name="Admin-4", device_type="macos"))
            active_after = await AuthService.list_active_sessions(db, staff)
            assert active_after.total == 3
            assert all(s.device_name != "Admin-1" for s in active_after.sessions)

            evts = await AuthService.list_security_events(db, user_id=staff.id)
            assert any(e.event_type == "session_evicted" and e.severity == "warning" for e in evts.events)
        finally:
            if old_val is None:
                await db.delete(row)
            else:
                row.value_json = old_val
            await db.commit()


@pytest.mark.asyncio
async def test_replay_outside_grace_isolates_only_compromised_family():
    """Replaying a rotated token outside grace revokes Device A family while Device B stays alive."""
    uid = uuid.uuid4().hex[:8]
    email = f"fam_{uid}@anitrack.local"
    password = "StrongPassword123!"
    prev_rl = settings.RATE_LIMIT_ENABLED
    settings.RATE_LIMIT_ENABLED = False
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            r_a = await client.post(
                "/api/v1/auth/register",
                json={"email": email, "username": f"fam_{uid}", "password": password},
                headers={"X-Device-Name": "Device A"},
            )
            assert r_a.status_code == 201
            tok_a1 = r_a.json()["refresh_token"]

            r_b = await client.post(
                "/api/v1/auth/login",
                json={"email": email, "password": password},
                headers={"X-Device-Name": "Device B"},
            )
            assert r_b.status_code == 200
            tok_b = r_b.json()["refresh_token"]

            r_a2 = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok_a1})
            assert r_a2.status_code == 200
            tok_a2 = r_a2.json()["refresh_token"]

            # Expire grace window on Device A's rotated token
            async with async_session_factory() as db:
                user_row = (await db.execute(select(User).where(User.email == email))).scalar_one()
                rev_rows = (
                    await db.execute(select(RefreshToken).where(RefreshToken.user_id == user_row.id, RefreshToken.revoked.is_(True)))
                ).scalars().all()
                for row in rev_rows:
                    await cache_service.delete(f"rt_grace:{row.id}")

            # Replay old tok_a1 -> revokes Device A family (tok_a2 -> 401)
            r_rep = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok_a1})
            assert r_rep.status_code == 401
            r_a2_after = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok_a2})
            assert r_a2_after.status_code == 401

            # Device B remains completely unaffected!
            r_b_after = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok_b})
            assert r_b_after.status_code == 200

            hdr_b = {"Authorization": f"Bearer {r_b_after.json()['access_token']}"}
            evts = (await client.get("/api/v1/auth/security-events", headers=hdr_b)).json()["events"]
            assert any(e["event_type"] == "reuse_detected_family_revoked" and e["severity"] == "critical" for e in evts)
    finally:
        settings.RATE_LIMIT_ENABLED = prev_rl


@pytest.mark.asyncio
async def test_session_idor_immediate_jwt_revocation_metadata_scrub_and_admin_endpoints():
    """Verify IDOR isolation, immediate sid invalidation, secret scrubbing, and admin controls."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user_a = User(email=f"sa_{uid}@t.local", username=f"sa_{uid}", hashed_password="pw", role="user", is_active=True, is_verified=True)
        user_b = User(email=f"sb_{uid}@t.local", username=f"sb_{uid}", hashed_password="pw", role="user", is_active=True, is_verified=True)
        admin = User(email=f"adm_{uid}@t.local", username=f"adm_{uid}", hashed_password="pw", role="super_admin", is_active=True, is_verified=True)
        db.add_all([user_a, user_b, admin])
        await db.commit()
        for u in (user_a, user_b, admin):
            await db.refresh(u)

        ta1 = await AuthService.issue_tokens(db, user_a, device_info=SessionClientInfo(device_name="A-Phone"))
        ta2 = await AuthService.issue_tokens(db, user_a, device_info=SessionClientInfo(device_name="A-Desktop"))
        tb1 = await AuthService.issue_tokens(db, user_b, device_info=SessionClientInfo(device_name="B-Laptop"))
        tadm = await AuthService.issue_tokens(db, admin, device_info=SessionClientInfo(device_name="Admin-Desk"))

        # Scrub test: sensitive keys must be dropped from metadata_json
        await AuthService.record_security_event(
            db,
            user_id=user_a.id,
            event_type="login_success",
            metadata={"safe_note": "ok", "access_token": "SECRET123", "password": "pw!", "api_key": "k-999"},
            commit=True,
        )
        evt_row = (
            await db.execute(
                select(AuthSecurityEvent)
                .where(AuthSecurityEvent.user_id == user_a.id, AuthSecurityEvent.metadata_json.is_not(None))
                .order_by(AuthSecurityEvent.id.desc())
                .limit(1)
            )
        ).scalar_one()
        parsed = json.loads(evt_row.metadata_json or "{}")
        assert parsed.get("safe_note") == "ok"
        assert "access_token" not in parsed
        assert "password" not in parsed
        assert "api_key" not in parsed

        sess_b_id = (await AuthService.list_active_sessions(db, user_b)).sessions[0].id
        sess_a_rows = (await AuthService.list_active_sessions(db, user_a)).sessions
        target_a_id = next(s.id for s in sess_a_rows if s.device_name == "A-Phone")

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        hdr_a2 = {"Authorization": f"Bearer {ta2.access_token}"}
        hdr_a1 = {"Authorization": f"Bearer {ta1.access_token}"}
        hdr_adm = {"Authorization": f"Bearer {tadm.access_token}"}

        # IDOR: User A cannot revoke User B's session
        r_idor = await client.delete(f"/api/v1/auth/sessions/{sess_b_id}", headers=hdr_a2)
        assert r_idor.status_code == 404

        # User A revokes A-Phone -> A-Phone JWT sid is immediately rejected (401)
        r_rev = await client.delete(f"/api/v1/auth/sessions/{target_a_id}", headers=hdr_a2)
        assert r_rev.status_code == 200
        assert (await client.get("/api/v1/auth/me", headers=hdr_a1)).status_code == 401
        assert (await client.get("/api/v1/auth/me", headers=hdr_a2)).status_code == 200

        # Admin RBAC: unauth 401, regular user 403, super_admin 200
        assert (await client.get(f"/api/v1/admin/users/{user_b.id}/sessions")).status_code == 401
        assert (await client.get(f"/api/v1/admin/users/{user_b.id}/sessions", headers=hdr_a2)).status_code == 403
        r_adm_get = await client.get(f"/api/v1/admin/users/{user_b.id}/sessions", headers=hdr_adm)
        assert r_adm_get.status_code == 200
        assert r_adm_get.json()["total"] == 1
        assert r_adm_get.json()["is_staff_capped"] is False

        r_adm_del = await client.delete(f"/api/v1/admin/users/{user_b.id}/sessions", headers=hdr_adm)
        assert r_adm_del.status_code == 200
        assert r_adm_del.json()["revoked_count"] == 1
        assert (await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {tb1.access_token}"})).status_code == 401


@pytest.mark.asyncio
async def test_login_velocity_guardrail_blocks_11th_rapid_login():
    """Per-account velocity limit (10 new logins / 10m) rejects 11th login with 429 and alerts."""
    uid = uuid.uuid4().hex[:8]
    email = f"vel_{uid}@anitrack.local"
    password = "StrongPassword123!"
    prev_rl = settings.RATE_LIMIT_ENABLED
    settings.RATE_LIMIT_ENABLED = True
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            reg = await client.post(
                "/api/v1/auth/register",
                json={"email": email, "username": f"vel_{uid}", "password": password},
            )
            assert reg.status_code == 201
            # Clear IP rate limiter so we isolate the per-account velocity limiter
            for i in range(10):
                cache_service.clear_local_rate_limits()
                res = await client.post("/api/v1/auth/login", json={"email": email, "password": password})
                assert res.status_code == 200, f"Login {i + 1} failed: {res.text}"

            cache_service.clear_local_rate_limits()
            res_11 = await client.post("/api/v1/auth/login", json={"email": email, "password": password})
            assert res_11.status_code == 429
    finally:
        settings.RATE_LIMIT_ENABLED = prev_rl
