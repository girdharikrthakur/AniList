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

        # 10. Verify pre-change access token is immediately revoked and login with new password works
        res_old_me = await client.get("/api/v1/auth/me", headers=update_headers)
        assert res_old_me.status_code == 401

        res_new_login = await client.post(
            "/api/v1/auth/login",
            json={
                "email": test_email,
                "password": "SuperAnimePassword456!",
            },
        )
        assert res_new_login.status_code == 200
        new_login_data = res_new_login.json()
        post_change_headers = {
            "Authorization": f"Bearer {new_login_data['access_token']}"
        }

        # 11. Logout (revokes post-change refresh token)
        res_logout = await client.post(
            "/api/v1/auth/logout",
            json={"refresh_token": new_login_data["refresh_token"]},
            headers=post_change_headers,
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
                "app_locale": "ja",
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
        assert updated["preferences"]["app_locale"] == "ja"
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
        assert res_me.json()["preferences"]["app_locale"] == "ja"

        # Workspace & Theme Studio preferences persistence + hex normalization
        res_studio = await client.patch(
            "/api/v1/auth/preferences",
            json={
                "custom_theme_enabled": True,
                "custom_accent_hex": "#06b6d4",
                "custom_secondary_hex": "#ffd600",
                "custom_background_hex": "#0a0a0a",
                "custom_foreground_hex": "#1e1e1e",
                "custom_text_hex": "#ffffff",
                "custom_border_hex": "#334155",
                "custom_shadow_hex": "#80ff4800",
                "high_contrast_mode": True,
                "density_mode": "compact",
                "corner_style": "sharp",
                "shadow_mode": "elevated",
                "font_family_id": "noto_sans_jp",
                "font_weight_step": 2,
                "content_width_mode": "full",
                "default_launch_route": "/social",
                "tabular_numerals": True,
                "reduced_motion": True,
            },
            headers=headers,
        )
        assert res_studio.status_code == 200, res_studio.text
        studio_prefs = res_studio.json()["preferences"]
        assert studio_prefs["custom_theme_enabled"] is True
        assert studio_prefs["custom_accent_hex"] == "#06B6D4"
        assert studio_prefs["custom_secondary_hex"] == "#FFD600"
        assert studio_prefs["custom_background_hex"] == "#0A0A0A"
        assert studio_prefs["custom_foreground_hex"] == "#1E1E1E"
        assert studio_prefs["custom_text_hex"] == "#FFFFFF"
        assert studio_prefs["custom_border_hex"] == "#334155"
        assert studio_prefs["custom_shadow_hex"] == "#80FF4800"
        assert studio_prefs["high_contrast_mode"] is True
        assert studio_prefs["density_mode"] == "compact"
        assert studio_prefs["corner_style"] == "sharp"
        assert studio_prefs["shadow_mode"] == "elevated"
        assert studio_prefs["font_family_id"] == "noto_sans_jp"
        assert studio_prefs["font_weight_step"] == 2
        assert studio_prefs["content_width_mode"] == "full"
        assert studio_prefs["default_launch_route"] == "/social"
        assert studio_prefs["tabular_numerals"] is True
        assert studio_prefs["reduced_motion"] is True

        # Confirm persisted via subsequent GET /preferences
        res_get_after = await client.get("/api/v1/auth/preferences", headers=headers)
        assert res_get_after.status_code == 200
        after_prefs = res_get_after.json()["preferences"]
        assert after_prefs["custom_background_hex"] == "#0A0A0A"
        assert after_prefs["custom_foreground_hex"] == "#1E1E1E"
        assert after_prefs["shadow_mode"] == "elevated"
        assert after_prefs["font_weight_step"] == 2

        # Reject invalid hex color or launch route cleanly
        res_bad_hex = await client.patch(
            "/api/v1/auth/preferences",
            json={"custom_accent_hex": "not-a-hex"},
            headers=headers,
        )
        assert res_bad_hex.status_code == 422

        # Clearing custom_accent_hex back to None works
        res_clear_hex = await client.patch(
            "/api/v1/auth/preferences",
            json={"custom_accent_hex": None},
            headers=headers,
        )
        assert res_clear_hex.status_code == 200
        assert res_clear_hex.json()["preferences"]["custom_accent_hex"] is None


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


@pytest.mark.asyncio
async def test_auth_me_handles_cached_user_without_phone_verified():
    from app.core.cache import cache_service
    from app.dependencies import _hydrate_cached_user, _serialize_user_auth, _user_cache_key

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        email = f"cache_{unique_id}@anitrack.com"
        username = f"cache_{unique_id}"
        password = "AnimePassword123!"

        res_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert res_reg.status_code == 201
        reg_data = res_reg.json()
        user_id = reg_data["user"]["id"]
        token = reg_data["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # Inject a legacy cached auth projection missing phone_verified & country_code
        async with async_session_factory() as db:
            db_user = (await db.execute(select(User).where(User.id == user_id))).scalar_one()
            serialized = _serialize_user_auth(db_user)
            assert "phone_verified" in serialized
            legacy_cached = dict(serialized)
            legacy_cached.pop("phone_verified", None)
            legacy_cached.pop("country_code", None)

        hydrated_legacy = _hydrate_cached_user(legacy_cached)
        assert hydrated_legacy.phone_verified is False

        await cache_service.set_json(_user_cache_key(user_id), legacy_cached, ttl_seconds=60)
        res_me_legacy = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me_legacy.status_code == 200, res_me_legacy.text
        assert res_me_legacy.json()["phone_verified"] is False

        # Re-populate via normal cache path and verify subsequent /me hits stay valid
        await cache_service.delete(_user_cache_key(user_id))
        res_me_miss = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me_miss.status_code == 200
        res_me_hit = await client.get("/api/v1/auth/me", headers=headers)
        assert res_me_hit.status_code == 200
        assert res_me_hit.json()["phone_verified"] is False


@pytest.mark.asyncio
async def test_register_rejects_case_insensitive_username_and_space_padded_password():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        base_username = f"OtakuHero_{unique_id}"

        res_ok = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"case1_{unique_id}@anitrack.com",
                "username": base_username,
                "password": "ValidPassword1!",
            },
        )
        assert res_ok.status_code == 201, res_ok.text

        # Case-insensitive duplicate username must be rejected
        res_dup = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"case2_{unique_id}@anitrack.com",
                "username": base_username.lower(),
                "password": "ValidPassword1!",
            },
        )
        assert res_dup.status_code == 409
        assert "already exists" in res_dup.json()["detail"].lower()

        # Leading/trailing whitespace in password must be rejected (422) rather than stripped
        res_space_pw = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"space_{unique_id}@anitrack.com",
                "username": f"space_{unique_id}",
                "password": " ValidPassword1! ",
            },
        )
        assert res_space_pw.status_code == 422


@pytest.mark.asyncio
async def test_unverified_login_otp_and_change_password_revokes_access_token(monkeypatch):
    from unittest.mock import AsyncMock
    from app.services.auth_service import _hash_otp

    monkeypatch.setattr(
        "app.services.admin_service.AdminService.get_auth_email_raw_config",
        AsyncMock(
            return_value={
                "require_verification_to_login": True,
                "allow_dev_simulation": True,
                "provider": "smtp",
            }
        ),
    )

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        email = f"verifygate_{unique_id}@anitrack.com"
        username = f"vgate_{unique_id}"
        password = "OldPassword123!"
        new_password = "NewPassword456!"

        res_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert res_reg.status_code == 201, res_reg.text
        user_id = res_reg.json()["user"]["id"]

        # Login must fail with 403 while email is unverified
        res_login_blocked = await client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        assert res_login_blocked.status_code == 403
        assert "verification is required" in res_login_blocked.json()["detail"].lower()

        # Immediate resend hits cooldown (429), then after cooldown window resend succeeds
        res_resend_cooldown = await client.post(
            "/api/v1/auth/email/resend-unverified",
            json={"email": email, "password": password},
        )
        assert res_resend_cooldown.status_code == 429

        async with async_session_factory() as db:
            prev_otps = (
                await db.execute(
                    select(EmailOTP).where(
                        EmailOTP.user_id == user_id,
                        EmailOTP.purpose == "email_verification",
                    )
                )
            ).scalars().all()
            for row in prev_otps:
                row.created_at = datetime.utcnow() - timedelta(minutes=2)
            await db.commit()

        # Pre-login resend OTP works with credentials once cooldown elapsed
        res_resend = await client.post(
            "/api/v1/auth/email/resend-unverified",
            json={"email": email, "password": password},
        )
        assert res_resend.status_code == 200, res_resend.text

        # Find the active email_verification OTP hash
        async with async_session_factory() as db:
            otp_stmt = (
                select(EmailOTP)
                .where(
                    EmailOTP.user_id == user_id,
                    EmailOTP.purpose == "email_verification",
                    EmailOTP.consumed_at.is_(None),
                )
                .order_by(EmailOTP.id.desc())
            )
            otp_record = (await db.execute(otp_stmt)).scalar_one()
            found_code = None
            for candidate in range(1_000_000):
                c_str = f"{candidate:06d}"
                if _hash_otp(user_id, email, "email_verification", c_str) == otp_record.code_hash:
                    found_code = c_str
                    break
            assert found_code is not None

        # Pre-login verify-unverified verifies the user and returns active tokens
        res_verify = await client.post(
            "/api/v1/auth/email/verify-unverified",
            json={"email": email, "password": password, "code": found_code},
        )
        assert res_verify.status_code == 200, res_verify.text
        tokens = res_verify.json()
        assert tokens["user"]["is_verified"] is True
        old_access = tokens["access_token"]
        headers = {"Authorization": f"Bearer {old_access}"}

        # Token works before password change
        assert (await client.get("/api/v1/auth/me", headers=headers)).status_code == 200

        # Password change revokes old access tokens immediately
        res_change = await client.post(
            "/api/v1/auth/change-password",
            headers=headers,
            json={"current_password": password, "new_password": new_password},
        )
        assert res_change.status_code == 200, res_change.text

        res_old_me = await client.get("/api/v1/auth/me", headers=headers)
        assert res_old_me.status_code == 401


@pytest.mark.asyncio
async def test_avatar_upload_constraints_history_and_violation_cleanup():
    """Verify avatar min/max resolution, format, history tracking, and deletion on violation."""
    import io
    from PIL import Image
    from app.api.uploads import UPLOADS_DIR

    def _make_img_bytes(w: int, h: int, fmt: str = "PNG") -> bytes:
        buf = io.BytesIO()
        Image.new("RGB", (w, h), (40, 120, 200)).save(buf, format=fmt)
        return buf.getvalue()

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        uid = uuid.uuid4().hex[:8]
        email = f"avatar_{uid}@example.com"
        password = "StrongPassword123!"
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": f"av_{uid}", "password": password},
        )
        assert reg_res.status_code == 201, reg_res.text
        token = reg_res.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
        before_files = {p.name for p in UPLOADS_DIR.iterdir() if p.is_file()}

        # 1. Undersized (< 128x128) is rejected, leaves no file on disk, keeps avatar_url None
        small_res = await client.post(
            "/api/v1/auth/me/avatar",
            headers=headers,
            files={"file": ("tiny.png", _make_img_bytes(64, 64, "PNG"), "image/png")},
        )
        assert small_res.status_code == 400
        assert "128x128" in small_res.json()["detail"]
        assert {p.name for p in UPLOADS_DIR.iterdir() if p.is_file()} == before_files

        # 2. Oversized (> 2048x2048) is rejected and deleted/not saved
        huge_res = await client.post(
            "/api/v1/auth/me/avatar",
            headers=headers,
            files={"file": ("huge.png", _make_img_bytes(2200, 2200, "PNG"), "image/png")},
        )
        assert huge_res.status_code == 400
        assert "2048x2048" in huge_res.json()["detail"]
        assert {p.name for p in UPLOADS_DIR.iterdir() if p.is_file()} == before_files

        # 3. Unsupported extension (.gif) is rejected and leaves no file on disk
        gif_res = await client.post(
            "/api/v1/auth/me/avatar",
            headers=headers,
            files={"file": ("anim.gif", _make_img_bytes(256, 256, "GIF"), "image/gif")},
        )
        assert gif_res.status_code == 400
        assert {p.name for p in UPLOADS_DIR.iterdir() if p.is_file()} == before_files

        me_after_invalid = await client.get("/api/v1/auth/me", headers=headers)
        assert me_after_invalid.status_code == 200
        assert me_after_invalid.json()["avatar_url"] is None
        assert me_after_invalid.json()["avatar_history"] == []

        # 4. Valid 256x256 PNG succeeds, sets avatar_url, and records avatar_history
        ok_res = await client.post(
            "/api/v1/auth/me/avatar",
            headers=headers,
            files={"file": ("photo1.png", _make_img_bytes(256, 256, "PNG"), "image/png")},
        )
        assert ok_res.status_code == 200, ok_res.text
        first_url = ok_res.json()["avatar_url"]
        assert first_url and "/media/uploads/" in first_url
        assert ok_res.json()["avatar_history"] == [first_url]

        # 5. Preset emblem does not overwrite custom upload history
        emblem_res = await client.post(
            "/api/v1/auth/me/avatar",
            headers=headers,
            files={"file": ("emblem_torii.png", _make_img_bytes(256, 256, "PNG"), "image/png")},
        )
        assert emblem_res.status_code == 200, emblem_res.text
        emblem_url = emblem_res.json()["avatar_url"]
        assert emblem_res.json()["avatar_history"] == [first_url]

        # 6. Deleting saved custom avatar removes it from history and disk
        del_res = await client.delete(
            "/api/v1/auth/me/avatars",
            headers=headers,
            params={"url": first_url},
        )
        assert del_res.status_code == 200, del_res.text
        assert del_res.json()["avatar_history"] == []

        # Cleanup generated test upload files
        await client.delete("/api/v1/auth/me/avatars", headers=headers, params={"url": emblem_url})
        first_file = UPLOADS_DIR / first_url.split("/media/uploads/")[-1]
        assert not first_file.exists()


@pytest.mark.asyncio
async def test_external_oauth_401_isolated_and_refresh_bucket_decoupled(monkeypatch):
    """External AniList OAuth 401s carry X-Auth-Scope: external_oauth and CORS exposure without tripping client logout."""
    from fastapi import HTTPException
    from app.api.auth import _auth_rate_limit, _refresh_rate_limit
    from app.services.auth_service import AuthService

    assert _auth_rate_limit is not _refresh_rate_limit

    uid = uuid.uuid4().hex[:8]
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={
                "email": f"oauthscope_{uid}@anitrack.local",
                "username": f"oauthscope_{uid}",
                "password": "AnimePassword123!",
            },
        )
        assert reg_res.status_code == 201
        tok = reg_res.json()["access_token"]
        user_id = reg_res.json()["user"]["id"]

        async with async_session_factory() as db:
            with pytest.raises(HTTPException) as exc_info:
                await AuthService.get_anilist_access_token(db, user_id)
            assert exc_info.value.status_code == 401
            assert (exc_info.value.headers or {}).get("X-Auth-Scope") == "external_oauth"

        sync_res = await client.post(
            "/api/v1/watchlist/sync/anilist",
            headers={
                "Authorization": f"Bearer {tok}",
                "Origin": "http://localhost:8080",
            },
        )
        assert sync_res.status_code == 401
        assert sync_res.headers.get("x-auth-scope") == "external_oauth"
        exposed = sync_res.headers.get("access-control-expose-headers", "")
        assert "x-auth-scope" in exposed.lower()

        # Verify AniTrack session JWT still works right after external OAuth 401
        me_res = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {tok}"},
        )
        assert me_res.status_code == 200
