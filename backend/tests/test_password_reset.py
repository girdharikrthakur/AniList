from unittest.mock import AsyncMock
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from app.auth.password import hash_password_async
from app.db.database import async_session_factory
from app.main import app
from app.models.user import EmailOTP, User


@pytest.mark.asyncio
async def test_password_reset_flow(monkeypatch):
    monkeypatch.setattr(
        "app.services.email_service.EmailService.send_password_reset_email",
        AsyncMock(return_value=None),
    )
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        test_email = f"reset_user_{uid}@example.com"
        initial_pw = "OldPassword123!"
        new_pw = "NewSecurePassword456!"

        # 1. Create a test user
        async with async_session_factory() as db:
            user = User(
                email=test_email,
                username=f"user_{uid}",
                hashed_password=await hash_password_async(initial_pw),
                is_active=True,
                is_verified=False,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            user_id = user.id

        # 1b. Issue pre-reset session token
        res_pre_login = await client.post(
            "/api/v1/auth/login",
            json={"email": test_email, "password": initial_pw},
        )
        assert res_pre_login.status_code == 200
        pre_reset_access_token = res_pre_login.json()["access_token"]
        assert (
            await client.get(
                "/api/v1/auth/me",
                headers={"Authorization": f"Bearer {pre_reset_access_token}"},
            )
        ).status_code == 200

        # 2. Anti-enumeration: request for non-existent email still returns 200
        res_nonexistent = await client.post(
            "/api/v1/auth/password-reset/request",
            json={"email": "nobody_exists_12345@example.com"},
        )
        assert res_nonexistent.status_code == 200
        assert "If an account exists" in res_nonexistent.json()["message"]

        # 3. Request password reset for real user
        res_req = await client.post(
            "/api/v1/auth/password-reset/request",
            json={"email": test_email},
        )
        assert res_req.status_code == 200
        assert "If an account exists" in res_req.json()["message"]

        # 4. Immediate re-request should trigger cooldown rate limit (HTTP 429)
        res_cooldown = await client.post(
            "/api/v1/auth/password-reset/request",
            json={"email": test_email},
        )
        assert res_cooldown.status_code == 429
        assert "Please wait" in res_cooldown.json()["detail"]

        # 5. Inspect database to retrieve the generated OTP record
        async with async_session_factory() as db:
            otp_stmt = (
                select(EmailOTP)
                .where(
                    EmailOTP.user_id == user_id,
                    EmailOTP.purpose == "password_reset",
                    EmailOTP.consumed_at.is_(None),
                )
                .order_by(EmailOTP.id.desc())
            )
            otp_record = (await db.execute(otp_stmt)).scalar_one_or_none()
            assert otp_record is not None
            # Extract code by checking hashes against 000000-999999 or by testing known candidate
            from app.services.auth_service import _hash_otp
            found_code = None
            for candidate in range(1_000_000):
                c_str = f"{candidate:06d}"
                if _hash_otp(user_id, test_email, "password_reset", c_str) == otp_record.code_hash:
                    found_code = c_str
                    break
            assert found_code is not None

        # 6. Try invalid code -> 400 Bad Request
        res_invalid = await client.post(
            "/api/v1/auth/password-reset/confirm",
            json={"email": test_email, "code": "000000" if found_code != "000000" else "111111", "new_password": new_pw},
        )
        assert res_invalid.status_code == 400
        assert "Invalid reset code" in res_invalid.json()["detail"]

        # 7. Try with valid code -> 200 OK
        res_confirm = await client.post(
            "/api/v1/auth/password-reset/confirm",
            json={"email": test_email, "code": found_code, "new_password": new_pw},
        )
        assert res_confirm.status_code == 200
        assert "successfully reset" in res_confirm.json()["message"]

        # 8. Try reusing the same consumed code -> 400
        res_reuse = await client.post(
            "/api/v1/auth/password-reset/confirm",
            json={"email": test_email, "code": found_code, "new_password": new_pw},
        )
        assert res_reuse.status_code == 400

        # 9. Verify old password no longer works
        res_old_login = await client.post(
            "/api/v1/auth/login",
            json={"email": test_email, "password": initial_pw},
        )
        assert res_old_login.status_code == 401

        # 10. Verify pre-reset access token can no longer access /auth/me (immediate revocation)
        res_stale_me = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {pre_reset_access_token}"},
        )
        assert res_stale_me.status_code == 401

        # 11. Verify new password logs in successfully
        res_new_login = await client.post(
            "/api/v1/auth/login",
            json={"email": test_email, "password": new_pw},
        )
        assert res_new_login.status_code == 200
        data = res_new_login.json()
        assert "access_token" in data
        assert data["user"]["email"] == test_email
        assert data["user"]["is_verified"] is True

        # New token after reset works cleanly
        res_new_me = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {data['access_token']}"},
        )
        assert res_new_me.status_code == 200
