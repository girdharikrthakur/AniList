from datetime import datetime, timedelta
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from app.config import settings
from app.db.database import async_session_factory
from app.main import app
from app.models.user import EmailOTP, User
from app.services.email_service import EmailService


@pytest.mark.asyncio
async def test_auth_lifecycle():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        test_email = f"user_{unique_id}@anitrack.com"
        test_username = f"user_{unique_id}"

        # 1. Register new user
        reg_payload = {
            "email": test_email,
            "username": test_username,
            "password": "AnimePassword123!",
        }
        res_reg = await client.post("/api/v1/auth/register", json=reg_payload)
        assert res_reg.status_code == 201
        reg_data = res_reg.json()
        assert "access_token" in reg_data
        assert "refresh_token" in reg_data
        assert reg_data["user"]["email"] == test_email
        assert reg_data["user"]["username"] == test_username

        access_token = reg_data["access_token"]
        refresh_token = reg_data["refresh_token"]

        # 2. Duplicate registration should fail
        res_dup = await client.post("/api/v1/auth/register", json=reg_payload)
        assert res_dup.status_code == 409

        # 3. Login with credentials
        login_payload = {
            "email": test_email,
            "password": "AnimePassword123!",
        }
        res_login = await client.post("/api/v1/auth/login", json=login_payload)
        assert res_login.status_code == 200
        login_data = res_login.json()
        assert "access_token" in login_data
        assert "refresh_token" in login_data

        # 4. Login with wrong password should fail
        bad_login = {
            "email": test_email,
            "password": "WrongPassword!",
        }
        res_bad = await client.post("/api/v1/auth/login", json=bad_login)
        assert res_bad.status_code == 401

        # 5. Access protected /me endpoint
        headers = {"Authorization": f"Bearer {access_token}"}
        res_me = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me.status_code == 200
        assert res_me.json()["username"] == test_username

        # 6. Rotate refresh token
        res_refresh = await client.post(
            "/api/v1/auth/refresh", json={"refresh_token": refresh_token}
        )
        assert res_refresh.status_code == 200
        new_token_data = res_refresh.json()
        assert "access_token" in new_token_data
        new_access_token = new_token_data["access_token"]
        new_refresh_token = new_token_data["refresh_token"]

        # 7. Old refresh token should now be rejected (token rotation)
        res_old_refresh = await client.post(
            "/api/v1/auth/refresh", json={"refresh_token": refresh_token}
        )
        assert res_old_refresh.status_code == 401

        # 8. Update profile
        update_headers = {"Authorization": f"Bearer {new_access_token}"}
        res_update = await client.patch(
            "/api/v1/auth/me",
            json={"avatar_url": "https://anitrack.app/avatar.png"},
            headers=update_headers,
        )
        assert res_update.status_code == 200
        assert res_update.json()["avatar_url"] == "https://anitrack.app/avatar.png"

        # 9. Change password
        res_pw = await client.post(
            "/api/v1/auth/change-password",
            json={
                "current_password": "AnimePassword123!",
                "new_password": "SuperAnimePassword456!",
            },
            headers=update_headers,
        )
        assert res_pw.status_code == 200

        # 10. Login with new password
        res_new_login = await client.post(
            "/api/v1/auth/login",
            json={
                "email": test_email,
                "password": "SuperAnimePassword456!",
            },
        )
        assert res_new_login.status_code == 200

        # 11. Logout (revokes refresh token)
        res_logout = await client.post(
            "/api/v1/auth/logout",
            json={"refresh_token": new_refresh_token},
            headers=update_headers,
        )
        assert res_logout.status_code == 204


@pytest.mark.asyncio
async def test_local_domain_email_auth_and_validation():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        local_email = f"admin_{unique_id}@anitrack.local"
        username = f"admin_{unique_id}"
        password = "AdminPassword123!"

        res_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": local_email, "username": username, "password": password},
        )
        assert res_reg.status_code == 201
        assert res_reg.json()["user"]["email"] == local_email

        res_login = await client.post(
            "/api/v1/auth/login",
            json={"email": local_email, "password": password},
        )
        assert res_login.status_code == 200
        token = res_login.json()["access_token"]
        assert res_login.json()["user"]["email"] == local_email

        res_me = await client.get(
            "/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"}
        )
        assert res_me.status_code == 200
        assert res_me.json()["email"] == local_email

        res_invalid = await client.post(
            "/api/v1/auth/login",
            json={"email": "not-an-email", "password": password},
        )
        assert res_invalid.status_code == 422


@pytest.mark.asyncio
async def test_email_otp_verification_flow(monkeypatch):
    sent_codes: list[dict] = []

    async def fake_send_otp_email(*, to_email: str, username: str, code: str, expires_minutes: int, **kwargs):
        sent_codes.append(
            {
                "to_email": to_email,
                "username": username,
                "code": code,
                "expires_minutes": expires_minutes,
            }
        )

    monkeypatch.setattr(EmailService, "send_otp_email", fake_send_otp_email)

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        email = f"otp_{unique_id}@anitrack.com"
        username = f"otp_{unique_id}"

        # 1. Register triggers initial OTP email
        res_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": "AnimePassword123!"},
        )
        assert res_reg.status_code == 201
        reg_data = res_reg.json()
        assert reg_data["user"]["is_verified"] is False
        assert len(sent_codes) == 1
        first_code = sent_codes[-1]["code"]
        assert len(first_code) == 6 and first_code.isdigit()

        headers = {"Authorization": f"Bearer {reg_data['access_token']}"}

        # 2. Immediate resend hits cooldown (429)
        res_cooldown = await client.post("/api/v1/auth/email/send-otp", headers=headers)
        assert res_cooldown.status_code == 429
        assert "Retry-After" in res_cooldown.headers

        # 3. Wrong code increments attempts and eventually locks (429)
        wrong_code = "000000" if first_code != "000000" else "999999"
        for attempt in range(settings.OTP_MAX_ATTEMPTS - 1):
            res_wrong = await client.post(
                "/api/v1/auth/email/verify-otp",
                json={"code": wrong_code},
                headers=headers,
            )
            assert res_wrong.status_code == 400
            assert "remaining" in res_wrong.json()["detail"]

        res_locked = await client.post(
            "/api/v1/auth/email/verify-otp",
            json={"code": wrong_code},
            headers=headers,
        )
        assert res_locked.status_code == 429

        # 4. Backdate prior OTP created_at past cooldown and request a fresh code
        async with async_session_factory() as db:
            user_row = (await db.execute(select(User).where(User.email == email))).scalar_one()
            otp_row = (
                await db.execute(
                    select(EmailOTP)
                    .where(EmailOTP.user_id == user_row.id)
                    .order_by(EmailOTP.id.desc())
                    .limit(1)
                )
            ).scalar_one()
            otp_row.created_at = datetime.utcnow() - timedelta(
                seconds=settings.OTP_RESEND_COOLDOWN_SECONDS + 5
            )
            await db.commit()

        res_resend = await client.post("/api/v1/auth/email/send-otp", headers=headers)
        assert res_resend.status_code == 200
        assert len(sent_codes) == 2
        second_code = sent_codes[-1]["code"]

        # 5. Force expiry check
        async with async_session_factory() as db:
            otp_row = (
                await db.execute(
                    select(EmailOTP)
                    .where(EmailOTP.email == email)
                    .order_by(EmailOTP.id.desc())
                    .limit(1)
                )
            ).scalar_one()
            otp_row.expires_at = datetime.utcnow() - timedelta(minutes=1)
            otp_row.created_at = datetime.utcnow() - timedelta(
                seconds=settings.OTP_RESEND_COOLDOWN_SECONDS + 5
            )
            await db.commit()

        res_expired = await client.post(
            "/api/v1/auth/email/verify-otp",
            json={"code": second_code},
            headers=headers,
        )
        assert res_expired.status_code == 400
        assert "expired" in res_expired.json()["detail"].lower()

        # 6. Request fresh OTP and verify successfully
        res_resend_ok = await client.post("/api/v1/auth/email/send-otp", headers=headers)
        assert res_resend_ok.status_code == 200
        third_code = sent_codes[-1]["code"]

        res_verify = await client.post(
            "/api/v1/auth/email/verify-otp",
            json={"code": third_code},
            headers=headers,
        )
        assert res_verify.status_code == 200
        assert res_verify.json()["is_verified"] is True

        res_me = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me.status_code == 200
        assert res_me.json()["is_verified"] is True

        # 7. Resend after already verified returns 400
        res_after = await client.post("/api/v1/auth/email/send-otp", headers=headers)
        assert res_after.status_code == 400


@pytest.mark.asyncio
async def test_user_preferences_persistence_and_cloud_sync():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        res_reg = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"prefs_{unique_id}@anitrack.com",
                "username": f"prefs_{unique_id}",
                "password": "AnimePassword123!",
            },
        )
        assert res_reg.status_code == 201
        token = res_reg.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        res_get_default = await client.get("/api/v1/auth/preferences", headers=headers)
        assert res_get_default.status_code == 200
        default_body = res_get_default.json()
        assert default_body["preferences"]["theme_mode"] == "dark"
        assert default_body["updated_at"] is None

        res_patch = await client.patch(
            "/api/v1/auth/preferences",
            json={
                "theme_mode": "light",
                "theme_preset_id": "cyan",
                "oled_mode": False,
                "font_family_id": "outfit",
                "title_language": "English",
                "preferred_streaming": "Netflix",
                "auto_play_trailers": True,
                "skip_filler_enabled": True,
                "taste_seed_axes": ["Psychological", "Worldbuilding", "Classics", "Wholesome"],
            },
            headers=headers,
        )
        assert res_patch.status_code == 200, res_patch.text
        updated = res_patch.json()
        assert updated["preferences"]["theme_mode"] == "light"
        assert updated["preferences"]["theme_preset_id"] == "cyan"
        assert updated["preferences"]["font_family_id"] == "outfit"
        assert updated["preferences"]["title_language"] == "English"
        assert updated["preferences"]["auto_play_trailers"] is True
        assert updated["preferences"]["taste_seed_axes"] == [
            "Psychological",
            "Worldbuilding",
            "Classics",
        ]
        assert updated["updated_at"] is not None

        res_me = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me.status_code == 200
        assert res_me.json()["preferences"]["theme_mode"] == "light"
        assert res_me.json()["preferences"]["theme_preset_id"] == "cyan"


@pytest.mark.asyncio
async def test_availability_checks():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        registered_email = f"avail_{unique_id}@anitrack.com"
        registered_username = f"avail_user_{unique_id}"

        # Check before registration -> should be available
        res_u_before = await client.get(
            "/api/v1/auth/check-username", params={"username": registered_username}
        )
        assert res_u_before.status_code == 200
        assert res_u_before.json()["available"] is True

        res_e_before = await client.get(
            "/api/v1/auth/check-email", params={"email": registered_email}
        )
        assert res_e_before.status_code == 200
        assert res_e_before.json()["available"] is True

        # Register user
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={
                "email": registered_email,
                "username": registered_username,
                "password": "Password123!",
            },
        )
        assert reg_res.status_code == 201

        # Check after registration -> should be unavailable (exact & case variations)
        res_u_after = await client.get(
            "/api/v1/auth/check-username", params={"username": registered_username}
        )
        assert res_u_after.status_code == 200
        assert res_u_after.json()["available"] is False
        assert "already taken" in res_u_after.json()["message"].lower()

        # Case-insensitive username check
        res_u_case = await client.get(
            "/api/v1/auth/check-username", params={"username": registered_username.upper()}
        )
        assert res_u_case.status_code == 200
        assert res_u_case.json()["available"] is False

        # Email after registration -> unavailable
        res_e_after = await client.get(
            "/api/v1/auth/check-email", params={"email": registered_email}
        )
        assert res_e_after.status_code == 200
        assert res_e_after.json()["available"] is False
        assert "already in use" in res_e_after.json()["message"].lower()

        # Invalid formats
        res_u_short = await client.get(
            "/api/v1/auth/check-username", params={"username": "ab"}
        )
        assert res_u_short.status_code == 200
        assert res_u_short.json()["available"] is False

        res_u_spaces = await client.get(
            "/api/v1/auth/check-username", params={"username": "bad user name"}
        )
        assert res_u_spaces.status_code == 200
        assert res_u_spaces.json()["available"] is False

        res_e_invalid = await client.get(
            "/api/v1/auth/check-email", params={"email": "not-an-email"}
        )
        assert res_e_invalid.status_code == 200
        assert res_e_invalid.json()["available"] is False
