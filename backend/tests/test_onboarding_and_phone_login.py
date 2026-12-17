from datetime import datetime, timedelta
import io
from pathlib import Path
from unittest.mock import AsyncMock, patch
import uuid
from PIL import Image
from httpx import ASGITransport, AsyncClient
import pytest
from sqlalchemy import select
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User
from app.services.service_verification_service import DeliveryResult


def _make_png_bytes() -> bytes:
    buf = io.BytesIO()
    img = Image.new("RGB", (64, 64), color=(18, 120, 210))
    img.save(buf, format="PNG")
    return buf.getvalue()


@pytest.mark.asyncio
async def test_onboarding_region_avatar_and_weekly_username_cooldown():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        unique_id = uuid.uuid4().hex[:8]
        email = f"onboard_{unique_id}@anitrack.local"
        username = f"onboard_{unique_id}"

        res_reg = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": "AnimePassword123!"},
        )
        assert res_reg.status_code == 201
        data = res_reg.json()
        assert data["user"]["profile_completed"] is False
        token = data["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # Completing onboarding without region fails cleanly
        res_no_region = await client.patch(
            "/api/v1/auth/me",
            json={"profile_completed": True},
            headers=headers,
        )
        assert res_no_region.status_code == 400

        # Upload profile picture directly
        png_bytes = _make_png_bytes()
        res_avatar = await client.post(
            "/api/v1/auth/me/avatar",
            files={"file": ("avatar.png", png_bytes, "image/png")},
            headers=headers,
        )
        assert res_avatar.status_code == 200
        avatar_url = res_avatar.json()["avatar_url"]
        assert avatar_url and "/media/uploads/" in avatar_url
        uploaded_name = Path(avatar_url).name
        uploaded_path = Path(__file__).resolve().parents[1] / "media" / "uploads" / uploaded_name

        try:
            # Completing onboarding allows initial username pick + region
            first_handle = f"chosen_{unique_id}"
            res_onboard = await client.patch(
                "/api/v1/auth/me",
                json={
                    "username": first_handle,
                    "country_code": "in",
                    "profile_completed": True,
                },
                headers=headers,
            )
            assert res_onboard.status_code == 200
            user_after = res_onboard.json()
            assert user_after["profile_completed"] is True
            assert user_after["country_code"] == "IN"
            assert user_after["username"] == first_handle
            assert user_after["username_next_change_at"] is not None

            # Subsequent /auth/me requests (cache warm + cache hit) must keep
            # profile_completed=True and username cooldown intact.
            for _ in range(2):
                res_me = await client.get("/api/v1/auth/me", headers=headers)
                assert res_me.status_code == 200
                me_data = res_me.json()
                assert me_data["profile_completed"] is True
                assert me_data["country_code"] == "IN"
                assert me_data["username_next_change_at"] is not None

            # Subsequent username change within 7 days is rejected with 429
            res_cooldown = await client.patch(
                "/api/v1/auth/me",
                json={"username": f"blocked_{unique_id}"},
                headers=headers,
            )
            assert res_cooldown.status_code == 429

            # Backdate username_updated_at > 7 days and verify change succeeds
            async with async_session_factory() as db:
                row = (
                    await db.execute(select(User).where(User.email == email))
                ).scalar_one()
                row.username_updated_at = datetime.utcnow() - timedelta(days=8)
                await db.commit()

            second_handle = f"weekly_{unique_id}"
            res_after_week = await client.patch(
                "/api/v1/auth/me",
                json={"username": second_handle},
                headers=headers,
            )
            assert res_after_week.status_code == 200
            assert res_after_week.json()["username"] == second_handle
        finally:
            if uploaded_path.exists():
                uploaded_path.unlink(missing_ok=True)


@pytest.mark.asyncio
async def test_phone_login_send_and_verify_otp_flow():
    captured_codes: list[str] = []

    async def fake_send_otp_sms(*, to_phone: str, code: str, expires_minutes: int, config: dict):
        captured_codes.append(code)
        return DeliveryResult(
            ok=True,
            delivery_status="simulated",
            channel="sms",
            provider="dev_console",
            latency_ms=1,
            message="Simulated SMS sent",
        )

    phone = f"+1555{int(uuid.uuid4().hex[:7], 16) % 10_000_000:07d}"

    with (
        patch(
            "app.services.admin_service.AdminService.get_auth_sms_raw_config",
            new=AsyncMock(
                return_value={
                    "enabled": True,
                    "allow_dev_simulation": True,
                    "otp_expire_minutes": 5,
                    "otp_resend_cooldown_seconds": 60,
                }
            ),
        ),
        patch(
            "app.services.sms_service.SMSService.send_otp_sms",
            side_effect=fake_send_otp_sms,
        ),
    ):
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res_send = await client.post(
                "/api/v1/auth/phone-login/send-otp",
                json={"phone_number": phone},
            )
            assert res_send.status_code == 200
            assert len(captured_codes) == 1

            # Wrong code rejected
            res_bad = await client.post(
                "/api/v1/auth/phone-login/verify-otp",
                json={"phone_number": phone, "code": "000000"},
            )
            assert res_bad.status_code == 400

            # Correct code signs in & auto-provisions verified phone user needing onboarding
            res_ok = await client.post(
                "/api/v1/auth/phone-login/verify-otp",
                json={"phone_number": phone, "code": captured_codes[0]},
            )
            assert res_ok.status_code == 200
            body = res_ok.json()
            assert body["requires_2fa"] is False
            assert body["access_token"]
            assert body["user"]["phone_verified"] is True
            assert body["user"]["is_verified"] is True
            assert body["user"]["profile_completed"] is False
