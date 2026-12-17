import asyncio
import io
import uuid
from datetime import datetime, timedelta
import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from sqlalchemy import select

from app.auth.crypto import (
    generate_recovery_codes,
    hash_recovery_code,
    normalize_recovery_code,
    verify_recovery_code,
)
from app.auth.jwt import create_access_token, create_mfa_token, decode_access_token
from app.config import settings
from app.core.cache import cache_service
from app.core.network import extract_client_ip
from app.db.database import async_session_factory
from app.main import app
from app.models.user import RefreshToken, User
from app.schemas.admin import AdminUserCreateRequest
from app.services.admin_service import AdminService
from app.services.auth_service import AuthService
from app.services.search_service import SearchService


@pytest.mark.asyncio
async def test_sec_01_vertical_privilege_escalation_prevented():
    """SEC-01: An admin cannot create a super_admin or equal-ranked admin account."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        admin_actor = User(
            email=f"admin_{uid}@anitrack.local",
            username=f"admin_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        super_actor = User(
            email=f"super_{uid}@anitrack.local",
            username=f"super_{uid}",
            hashed_password="pw",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        db.add_all([admin_actor, super_actor])
        await db.commit()
        await db.refresh(admin_actor)
        await db.refresh(super_actor)

        # 1. Admin attempting to create super_admin must fail with HTTP 403
        data_sa = AdminUserCreateRequest(
            email=f"escalated_sa_{uid}@anitrack.local",
            username=f"escalated_sa_{uid}",
            password="SecurePassword123!",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        with pytest.raises(Exception) as exc_info:
            await AdminService.create_user(db, data_sa, actor=admin_actor)
        assert exc_info.value.status_code == 403
        assert "super administrator" in str(exc_info.value.detail).lower()

        # 2. Admin attempting to create peer admin must fail with HTTP 403
        data_peer = AdminUserCreateRequest(
            email=f"peer_admin_{uid}@anitrack.local",
            username=f"peer_admin_{uid}",
            password="SecurePassword123!",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        with pytest.raises(Exception) as exc_info_peer:
            await AdminService.create_user(db, data_peer, actor=admin_actor)
        assert exc_info_peer.value.status_code == 403

        # 3. Super admin can create admin successfully
        created_by_sa = await AdminService.create_user(db, data_peer, actor=super_actor)
        assert created_by_sa.role == "admin"


@pytest.mark.asyncio
async def test_sec_02_arbitrary_permission_delegation_prevented():
    """SEC-02: Non-super_admin actors cannot grant permissions they do not possess."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        admin_actor = User(
            email=f"delegator_{uid}@anitrack.local",
            username=f"delegator_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        target_mod = User(
            email=f"target_mod_{uid}@anitrack.local",
            username=f"target_mod_{uid}",
            hashed_password="pw",
            role="moderator",
            is_active=True,
            is_verified=True,
        )
        db.add_all([admin_actor, target_mod])
        await db.commit()
        await db.refresh(admin_actor)
        await db.refresh(target_mod)

        # 1. Admin attempts to delegate a real permission they do not possess ('backups:create') -> 403 Forbidden
        with pytest.raises(Exception) as exc_info:
            await AdminService.update_user_permissions(
                db,
                user_id=target_mod.id,
                permissions=["backups:create"],
                actor=admin_actor,
            )
        assert exc_info.value.status_code == 403
        assert "cannot grant permissions" in str(exc_info.value.detail).lower()

        # 2. Invalid permission keys outside the catalog must fail with 400 Bad Request
        with pytest.raises(Exception) as exc_info_invalid:
            await AdminService.update_user_permissions(
                db,
                user_id=target_mod.id,
                permissions=["system:critical_override"],
                actor=admin_actor,
            )
        assert exc_info_invalid.value.status_code == 400
        assert "invalid permission keys" in str(exc_info_invalid.value.detail).lower()


@pytest.mark.asyncio
async def test_sec_03_bulk_action_role_hierarchy_enforced():
    """SEC-03: An admin cannot suspend or delete a super_admin or peer admin in bulk."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        admin_actor = User(
            email=f"bulk_admin_{uid}@anitrack.local",
            username=f"bulk_admin_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        peer_admin = User(
            email=f"peer_{uid}@anitrack.local",
            username=f"peer_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        super_admin = User(
            email=f"super_bulk_{uid}@anitrack.local",
            username=f"super_bulk_{uid}",
            hashed_password="pw",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        subordinate_user = User(
            email=f"user_sub_{uid}@anitrack.local",
            username=f"user_sub_{uid}",
            hashed_password="pw",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([admin_actor, peer_admin, super_admin, subordinate_user])
        await db.commit()
        await db.refresh(admin_actor)
        await db.refresh(peer_admin)
        await db.refresh(super_admin)
        await db.refresh(subordinate_user)

        res = await AdminService.bulk_user_action(
            db,
            user_ids=[peer_admin.id, super_admin.id, subordinate_user.id],
            action="suspend",
            actor=admin_actor,
        )
        # Peer admin and super admin must be skipped; only subordinate user suspended
        assert res.affected_count == 1
        assert res.skipped_count == 2


@pytest.mark.asyncio
async def test_sec_04_auth_cache_eviction_on_mutation():
    """SEC-04: Role, status, or permission mutation immediately evicts user auth cache."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        actor = User(
            email=f"sa_cache_{uid}@anitrack.local",
            username=f"sa_cache_{uid}",
            hashed_password="pw",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        target = User(
            email=f"target_cache_{uid}@anitrack.local",
            username=f"target_cache_{uid}",
            hashed_password="pw",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([actor, target])
        await db.commit()
        await db.refresh(actor)
        await db.refresh(target)

        # Prime the user cache
        from app.dependencies import _user_cache_key
        cache_key = _user_cache_key(target.id)
        await cache_service.set_json(cache_key, {"id": target.id, "role": "user"}, ttl_seconds=180)
        assert await cache_service.get_json(cache_key) is not None

        # Mutate role
        await AdminService.update_user_role(db, target.id, "moderator", actor=actor)
        # Verify cache is immediately evicted
        assert await cache_service.get_json(cache_key) is None


@pytest.mark.asyncio
async def test_sec_05_admin_session_cache_zeroed_on_revocation():
    """SEC-05: Invalidate admin fast session cache key immediately upon token revocation."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        admin = User(
            email=f"admin_revoke_{uid}@anitrack.local",
            username=f"admin_revoke_{uid}",
            hashed_password="pw",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        db.add(admin)
        await db.commit()
        await db.refresh(admin)

        tokens = await AuthService.issue_tokens(db, admin)
        res = await db.execute(
            select(RefreshToken).where(RefreshToken.user_id == admin.id, RefreshToken.revoked.is_(False))
        )
        ref_record = res.scalar_one()

        cache_key = f"admin_session_valid:{admin.id}:{ref_record.id}"
        # Cache must be "1" upon issue
        assert await cache_service.get_raw(cache_key) == "1"

        # Revoke all tokens
        await AuthService.revoke_all_user_tokens(db, admin.id)
        # Fast cache key must be set to "0" immediately
        assert await cache_service.get_raw(cache_key) == "0"


def test_sec_06_recovery_code_entropy_and_hmac():
    """SEC-06: Recovery codes generate 64-bit entropy with HMAC-SHA256 peppered verification."""
    plain_codes, hashed_codes = generate_recovery_codes(5)
    assert len(plain_codes) == 5
    for plain, hashed in zip(plain_codes, hashed_codes):
        # Format: XXXX-XXXX-XXXX-XXXX (19 chars total with 3 hyphens)
        parts = plain.split("-")
        assert len(parts) == 4
        assert all(len(p) == 4 for p in parts)
        # Verification passes
        assert verify_recovery_code(plain, hashed) is True
        assert verify_recovery_code("WRONG-CODE-0000-0000", hashed) is False


@pytest.mark.asyncio
async def test_sec_08_image_upload_sanitization():
    """SEC-08: Uploads are sanitized and re-encoded using Pillow, stripping foreign payloads."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:8]
        user = User(
            email=f"uploader_{uid}@anitrack.local",
            username=f"uploader_{uid}",
            hashed_password="pw",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        user_token = create_access_token({"sub": str(user.id), "role": "user"})

        # Create a valid minimal PNG with appended polyglot trailing data
        img = Image.new("RGBA", (100, 100), color=(255, 0, 0, 255))
        buf = io.BytesIO()
        img.save(buf, format="PNG")
        clean_png = buf.getvalue()
        polyglot_payload = clean_png + b"<?php echo 'POLYGLOT_ATTACK'; ?>\x00\xff"

        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            res = await client.post(
                "/api/v1/uploads/images",
                headers={"Authorization": f"Bearer {user_token}"},
                files={"file": ("test_polyglot.png", polyglot_payload, "image/png")},
            )
            assert res.status_code == 201
            data = res.json()
            assert "url" in data
            assert "filename" in data

            # Verify the saved image was re-encoded and the trailing payload was stripped
            from app.api.uploads import UPLOADS_DIR
            saved_file = UPLOADS_DIR / data["filename"]
            assert saved_file.exists()
            saved_bytes = saved_file.read_bytes()
            assert b"POLYGLOT_ATTACK" not in saved_bytes
            assert saved_file.stat().st_size < len(polyglot_payload)


@pytest.mark.asyncio
async def test_sec_10_totp_replay_atomic_set_nx():
    """SEC-10: Atomic set_nx prevents concurrent replay race conditions."""
    key = f"totp_replay_test:{uuid.uuid4().hex}"
    # First claim succeeds
    first = await cache_service.set_nx(key, "1", ttl_seconds=60)
    assert first is True

    # Immediate second claim within TTL fails
    second = await cache_service.set_nx(key, "1", ttl_seconds=60)
    assert second is False


def test_vuln_01_rate_limit_trusted_proxy_check():
    """VULN-01: Rate limit IP extraction rejects untrusted client X-Forwarded-For spoofing."""
    class MockRequest:
        def __init__(self, host: str, xff: str = ""):
            self.headers = {"x-forwarded-for": xff} if xff else {}
            self.client = type("Client", (), {"host": host})()

    # Direct connection from untrusted IP spoofing X-Forwarded-For
    untrusted_req = MockRequest(host="203.0.113.5", xff="198.51.100.22")
    # Must use direct host, NOT spoofed X-Forwarded-For
    extracted = extract_client_ip(untrusted_req)
    assert extracted == "203.0.113.5"

    # Connection from trusted local reverse proxy (127.0.0.1)
    trusted_req = MockRequest(host="127.0.0.1", xff="198.51.100.22")
    # Must accept forwarded client IP
    extracted_trusted = extract_client_ip(trusted_req)
    assert extracted_trusted == "198.51.100.22"


def test_mfa_challenge_token_rejected_as_access_token():
    """MFA challenge tokens must never be accepted by decode_access_token."""
    mfa_token, _ = create_mfa_token(user_id=999, allowed_methods=["totp"])
    assert decode_access_token(mfa_token) is None
    access_token = create_access_token({"sub": "999"})
    assert decode_access_token(access_token)["sub"] == "999"


@pytest.mark.asyncio
async def test_vuln_02_and_03_security_headers_and_cache_control():
    """VULN-02 & VULN-03: Gateway enforces CSP and sensitive route Cache-Control: no-store."""
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        # Check health endpoint for CSP
        res = await client.get("/health")
        assert res.status_code == 200
        assert "Content-Security-Policy" in res.headers
        assert "default-src 'self'" in res.headers["Content-Security-Policy"]

        # Check sensitive auth route for Cache-Control
        res_auth = await client.get("/api/v1/auth/me")
        assert "Cache-Control" in res_auth.headers
        assert "no-store" in res_auth.headers["Cache-Control"]
        assert res_auth.headers.get("Pragma") == "no-cache"


@pytest.mark.asyncio
async def test_phase1_admin_redaction_encryption_ssrf_and_rbac():
    """Verify Phase 1 security remediations: secret redaction/encryption, SSRF block, RBAC fail-closed."""
    from sqlalchemy import delete, select
    from app.models.admin import SystemSetting
    from app.services.admin_service import AdminService

    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"p1admin_{uid}@anitrack.com",
            username=f"p1admin_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        normal = User(
            email=f"p1user_{uid}@anitrack.com",
            username=f"p1user_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([admin, normal])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(normal)

        admin_tok = create_access_token({"sub": str(admin.id), "role": "super_admin"})
        normal_tok = create_access_token({"sub": str(normal.id), "role": "user"})

    admin_hdrs = {"Authorization": f"Bearer {admin_tok}"}
    normal_hdrs = {"Authorization": f"Bearer {normal_tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Normal user rejected on admin endpoints (require_admin / settings:read)
        r_forbid = await client.get("/api/v1/admin/settings", headers=normal_hdrs)
        assert r_forbid.status_code == 403
        r_admin_only = await client.get("/api/v1/admin/audit-logs", headers=normal_hdrs)
        assert r_admin_only.status_code == 403

        # 2. Public system flags never leak auth_sms_config
        r_flags = await client.get("/api/v1/system/flags")
        assert r_flags.status_code == 200
        assert "auth_sms_config" not in r_flags.json()["flags"]

        # 3. Updating discord_webhook_url encrypts at rest and redacts in API listing
        try:
            secret_url = "https://discord.com/api/webhooks/123456789/super_secret_token_9876"
            r_upd = await client.patch(
                "/api/v1/admin/settings/discord_webhook_url",
                json={"value": secret_url, "description": "test"},
                headers=admin_hdrs,
            )
            assert r_upd.status_code == 200
            assert "super_secret_token" not in str(r_upd.json().get("value", ""))

            r_list = await client.get("/api/v1/admin/settings", headers=admin_hdrs)
            assert r_list.status_code == 200
            discord_row = next(x for x in r_list.json() if x["key"] == "discord_webhook_url")
            assert "super_secret_token" not in str(discord_row["value"])

            async with async_session_factory() as db:
                raw_row = (
                    await db.execute(select(SystemSetting).where(SystemSetting.key == "discord_webhook_url"))
                ).scalar_one()
                assert "enc:" in raw_row.value_json
                assert "super_secret_token" not in raw_row.value_json
        finally:
            async with async_session_factory() as db:
                await db.execute(delete(SystemSetting).where(SystemSetting.key == "discord_webhook_url"))
                await db.commit()

        # 4. SSRF protection on Content Studio LLM test endpoint
        for bad_url in ("http://10.0.0.1:8080/v1", "http://169.254.169.254/latest/meta-data"):
            r_ssrf = await client.post(
                "/api/v1/content-studio/settings/test-llm",
                json={"provider": "openai", "endpoint": bad_url},
                headers=admin_hdrs,
            )
            assert r_ssrf.status_code == 400


@pytest.mark.asyncio
async def test_phase1_maintenance_mode_and_refresh_reuse():
    """Verify maintenance_mode restricts public mutations while allowing auth/admin, and refresh reuse revokes chain."""
    from sqlalchemy import delete
    from app.models.admin import SystemSetting
    from app.core.cache import cache_service

    uid = uuid.uuid4().hex[:8]
    email = f"p1maint_{uid}@anitrack.com"
    username = f"p1maint_{uid}"
    password = "AnimePassword123!"

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Register + verify user via DB
        r_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert r_reg.status_code == 201
        tok1 = r_reg.json()["refresh_token"]

        async with async_session_factory() as db:
            res = await db.execute(select(User).where(User.email == email))
            u = res.scalar_one()
            u.is_verified = True
            admin = User(
                email=f"p1madmin_{uid}@anitrack.com",
                username=f"p1madmin_{uid}",
                role="super_admin",
                is_active=True,
                is_verified=True,
            )
            db.add(admin)
            await db.commit()
            await db.refresh(admin)
            admin_tok = create_access_token({"sub": str(admin.id), "role": "super_admin"})

        # Refresh token rotation grace window protects concurrent retries while post-grace replay wipes family
        r_rot = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok1})
        assert r_rot.status_code == 200
        tok2 = r_rot.json()["refresh_token"]

        # Within 15s grace window, old token is rejected (401) without wiping newly rotated tok2
        r_grace_replay = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok1})
        assert r_grace_replay.status_code == 401
        r_tok2_ok = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok2})
        assert r_tok2_ok.status_code == 200
        tok3 = r_tok2_ok.json()["refresh_token"]

        # Simulate grace-window expiry on tok1 and verify theft-replay cascade revokes active tok3
        async with async_session_factory() as db:
            rev_rows = (
                await db.execute(
                    select(RefreshToken).where(
                        RefreshToken.user_id == u.id,
                        RefreshToken.revoked.is_(True),
                    )
                )
            ).scalars().all()
            for row in rev_rows:
                await cache_service.delete(f"rt_grace:{row.id}")

        r_replay = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok1})
        assert r_replay.status_code == 401
        r_tok3 = await client.post("/api/v1/auth/refresh", json={"refresh_token": tok3})
        assert r_tok3.status_code == 401

        # Toggle maintenance_mode on and off cleanly
        admin_hdrs = {"Authorization": f"Bearer {admin_tok}"}
        try:
            r_on = await client.patch(
                "/api/v1/admin/settings/maintenance_mode",
                json={"value": True},
                headers=admin_hdrs,
            )
            assert r_on.status_code == 200
            await cache_service.delete("sys:maintenance_mode")

            r_login = await client.post(
                "/api/v1/auth/login",
                json={"email": email, "password": password},
            )
            assert r_login.status_code == 200
            user_hdrs = {"Authorization": f"Bearer {r_login.json()['access_token']}"}

            r_mut = await client.post(
                "/api/v1/community/posts",
                json={"title": "Test", "content": "Blocked in maintenance"},
                headers=user_hdrs,
            )
            assert r_mut.status_code == 503
        finally:
            await client.patch(
                "/api/v1/admin/settings/maintenance_mode",
                json={"value": False},
                headers=admin_hdrs,
            )
            await cache_service.delete("sys:maintenance_mode")
