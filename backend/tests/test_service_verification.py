import uuid
from unittest.mock import AsyncMock, patch

import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, select

from app.auth.password import hash_password_async
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.service_log import ServiceDeliveryLog
from app.models.user import User, UserSMSOTP
from app.schemas.admin import (
    AuthSecurityConfigPayload,
    AuthSecurityTestOAuthRequest,
    AuthSecurityTestSmsRequest,
    EmailAuthConfig,
    OAuthConfig,
    SmsAuthConfig,
)
from app.services.admin_service import AdminService
from app.services.sms_service import SMSService, normalize_phone_number


def _make_async_client_mock(*, post_resp=None, get_resp=None):
    client_inst = AsyncMock()
    if post_resp is not None:
        client_inst.post = AsyncMock(return_value=post_resp)
    if get_resp is not None:
        client_inst.get = AsyncMock(return_value=get_resp)
    cm = AsyncMock()
    cm.__aenter__ = AsyncMock(return_value=client_inst)
    cm.__aexit__ = AsyncMock(return_value=False)
    return lambda *args, **kwargs: cm


def test_normalize_phone_number():
    assert normalize_phone_number("+1 (555) 123-4567") == "+15551234567"
    assert normalize_phone_number("5551234567") == "+5551234567"
    assert normalize_phone_number("12345") == ""


@pytest.mark.asyncio
async def test_sms_gateway_strategies_and_strict_failure():
    # 1. Disabled SMS + strict simulation off -> fails explicitly
    res_strict = await SMSService.send_otp_sms(
        to_phone="+15551234567",
        code="123456",
        expires_minutes=5,
        config={"enabled": False, "allow_dev_simulation": False},
    )
    assert res_strict.ok is False
    assert res_strict.delivery_status == "failed"
    assert res_strict.error_code == "SMS_NOT_CONFIGURED"

    # 2. Dev console simulation -> explicit simulated status
    res_sim = await SMSService.send_otp_sms(
        to_phone="+15551234567",
        code="123456",
        expires_minutes=5,
        config={"enabled": False, "allow_dev_simulation": True},
    )
    assert res_sim.ok is True
    assert res_sim.delivery_status == "simulated"
    assert res_sim.provider == "console_dev"

    # 3. Twilio SMS mocked HTTP 201 + error HTTP 400
    fake_req = httpx.Request("POST", "https://api.twilio.com/test")
    ok_resp = httpx.Response(201, json={"sid": "SM123"}, request=fake_req)
    fail_resp = httpx.Response(400, json={"message": "Unverified destination"}, request=fake_req)

    with patch("app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(post_resp=ok_resp)):
        res_twilio = await SMSService.send_otp_sms(
            to_phone="+15551234567",
            code="654321",
            expires_minutes=5,
            config={
                "enabled": True,
                "provider": "twilio",
                "twilio_account_sid": "AC123",
                "twilio_auth_token": "tok123",
                "twilio_from_number": "+15550009999",
            },
        )
        assert res_twilio.ok is True
        assert res_twilio.delivery_status == "sent"
        assert res_twilio.provider == "twilio"

    with patch("app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(post_resp=fail_resp)):
        res_twilio_fail = await SMSService.send_otp_sms(
            to_phone="+15551234567",
            code="654321",
            expires_minutes=5,
            config={
                "enabled": True,
                "provider": "twilio",
                "twilio_account_sid": "AC123",
                "twilio_auth_token": "tok123",
                "twilio_from_number": "+15550009999",
            },
        )
        assert res_twilio_fail.ok is False
        assert res_twilio_fail.delivery_status == "failed"
        assert "Unverified destination" in (res_twilio_fail.error_detail or "")


@pytest.mark.asyncio
async def test_phone_verification_sms_and_admin_dashboard_logs():
    uid = uuid.uuid4().hex[:8]
    user_email = f"svc_{uid}@example.com"
    admin_email = f"admin_{uid}@example.com"
    password = "TestPassword123!"

    saved_email_cfg = None
    saved_sms_cfg = None
    user_id = None
    admin_id = None

    async with async_session_factory() as db:
        row_e = (await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_email_config"))).scalar_one_or_none()
        row_s = (await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_sms_config"))).scalar_one_or_none()
        saved_email_cfg = row_e.value_json if row_e else None
        saved_sms_cfg = row_s.value_json if row_s else None

        user = User(
            username=f"svcuser_{uid}",
            email=user_email,
            hashed_password=await hash_password_async(password),
            role="user",
            is_verified=True,
            is_active=True,
        )
        admin = User(
            username=f"svcadmin_{uid}",
            email=admin_email,
            hashed_password=await hash_password_async(password),
            role="super_admin",
            is_verified=True,
            is_active=True,
        )
        db.add_all([user, admin])
        await db.commit()
        await db.refresh(user)
        await db.refresh(admin)
        user_id = user.id
        admin_id = admin.id

        # Configure strict failing SMS gateway first (webhook pointing nowhere + no sim)
        await AdminService.update_auth_security_config(
            db,
            AuthSecurityConfigPayload(
                email=EmailAuthConfig(otp_enabled=True, allow_dev_simulation=True),
                sms=SmsAuthConfig(
                    enabled=True,
                    provider="twilio",
                    twilio_account_sid="AC_TEST",
                    twilio_auth_token="tok_secret_9876",
                    twilio_from_number="+15550001111",
                    allow_dev_simulation=False,
                ),
                oauth=OAuthConfig(google_enabled=True, google_client_id="gid-123"),
            ),
            actor=admin,
        )

    try:
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            # Check public /auth/providers endpoint (no secrets!)
            prov_res = await client.get("/api/v1/auth/providers")
            assert prov_res.status_code == 200
            prov_data = prov_res.json()
            assert prov_data["google"]["enabled"] is True
            assert prov_data["sms_otp"]["enabled"] is True
            assert "twilio_auth_token" not in prov_res.text

            # Login as normal user and admin
            login_u = await client.post("/api/v1/auth/login", json={"email": user_email, "password": password})
            assert login_u.status_code == 200
            u_token = login_u.json()["access_token"]

            login_a = await client.post("/api/v1/auth/login", json={"email": admin_email, "password": password})
            assert login_a.status_code == 200
            a_token = login_a.json()["access_token"]

            # 1. Mock Twilio HTTP 500 failure on phone OTP send -> expects 502 + logged failed in dashboard
            fail_resp = httpx.Response(500, json={"message": "Twilio upstream outage"}, request=httpx.Request("POST", "https://api.twilio.com"))
            with patch("app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(post_resp=fail_resp)):
                send_fail = await client.post(
                    "/api/v1/auth/phone/send-otp",
                    json={"phone_number": "+15559876543"},
                    headers={"Authorization": f"Bearer {u_token}"},
                )
                assert send_fail.status_code == 502
                assert "SMS" in send_fail.json()["detail"]

            # Verify dashboard logs contain the failure and masked phone target
            logs_res = await client.get(
                "/api/v1/admin/service-verification/logs",
                params={"service_type": "sms_gateway", "status": "failed"},
                headers={"Authorization": f"Bearer {a_token}"},
            )
            assert logs_res.status_code == 200
            log_items = logs_res.json()["items"]
            assert any(
                item["operation"] == "phone_verify_otp" and item["target_masked"] == "*******6543"
                for item in log_items
            )

            # 2. Switch SMS to Twilio HTTP 201 success -> verify OTP end-to-end!
            ok_resp = httpx.Response(201, json={"sid": "SM_OK"}, request=httpx.Request("POST", "https://api.twilio.com"))
            with patch("app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(post_resp=ok_resp)):
                send_ok = await client.post(
                    "/api/v1/auth/phone/send-otp",
                    json={"phone_number": "+15559876543"},
                    headers={"Authorization": f"Bearer {u_token}"},
                )
                assert send_ok.status_code == 200
                body = send_ok.json()
                assert body["delivery_status"] == "sent"
                assert body["delivery_channel"] == "sms"
                assert body["delivery_provider"] == "twilio"

            # Verify admin SMS & OAuth diagnostic probes
            acct_ok = httpx.Response(200, json={"sid": "AC_TEST"}, request=httpx.Request("GET", "https://api.twilio.com"))
            with patch("app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(get_resp=acct_ok)):
                sms_probe = await client.post(
                    "/api/v1/admin/auth-security/test-sms",
                    json={},
                    headers={"Authorization": f"Bearer {a_token}"},
                )
                assert sms_probe.status_code == 200
                assert sms_probe.json()["success"] is True

            oauth_ok = httpx.Response(200, json={"issuer": "https://accounts.google.com"}, request=httpx.Request("GET", "https://accounts.google.com"))
            with patch("app.auth.oauth.httpx.AsyncClient", side_effect=_make_async_client_mock(get_resp=oauth_ok)):
                async with async_session_factory() as db:
                    probe_res = await AdminService.test_oauth_connectivity(
                        db,
                        AuthSecurityTestOAuthRequest(provider="google"),
                        actor=admin,
                    )
                    assert probe_res.success is True
                    assert probe_res.checks["upstream_healthy"] is True

            overview_res = await client.get(
                "/api/v1/admin/service-verification/overview",
                headers={"Authorization": f"Bearer {a_token}"},
            )
            assert overview_res.status_code == 200
            overview_data = overview_res.json()
            assert overview_data["total_events_24h"] >= 2
            assert overview_data["total_services"] >= 15
            assert overview_data["running_services"] >= 1

            by_type = {s["service_type"]: s for s in overview_data["services"]}
            assert "sms_gateway" in by_type
            assert "database" in by_type
            assert "redis_cache" in by_type
            assert "background_scheduler" in by_type
            assert "llm_content_studio" in by_type

            assert by_type["database"]["running"] is True
            assert by_type["database"]["category"] == "infrastructure"
            assert "Running:" in by_type["database"]["status_reason"]

            assert by_type["email_smtp"]["running"] is False
            assert by_type["email_smtp"]["health_state"] == "unconfigured"
            assert "smtp_host" in by_type["email_smtp"]["missing_config"]
            assert "SMTP host is empty" in by_type["email_smtp"]["status_reason"]

            # Live check-all probe endpoint (with mocked external HTTP)
            with patch(
                "app.services.content_studio.llm_client.default_llm_client.test_connection",
                new=AsyncMock(return_value={"success": False, "provider": "ollama", "latency_ms": 5, "message": "Ollama offline", "error_detail": "Connection refused"}),
            ), patch("app.auth.oauth.httpx.AsyncClient", side_effect=_make_async_client_mock(get_resp=oauth_ok)), patch(
                "app.services.sms_service.httpx.AsyncClient", side_effect=_make_async_client_mock(get_resp=acct_ok)
            ):
                check_all_res = await client.post(
                    "/api/v1/admin/service-verification/check-all",
                    headers={"Authorization": f"Bearer {a_token}"},
                )
                assert check_all_res.status_code == 200
                check_data = check_all_res.json()
                assert check_data["probed_count"] >= 3
                assert check_data["failed_probes"] >= 1
                llm_item = next(
                    s for s in check_data["overview"]["services"]
                    if s["service_type"] == "llm_content_studio"
                )
                assert llm_item["running"] is False
                assert "Connection refused" in llm_item["status_reason"]
    finally:
        async with async_session_factory() as db:
            if saved_email_cfg is not None:
                row_e = (await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_email_config"))).scalar_one_or_none()
                if row_e:
                    row_e.value_json = saved_email_cfg
            if saved_sms_cfg is not None:
                row_s = (await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_sms_config"))).scalar_one_or_none()
                if row_s:
                    row_s.value_json = saved_sms_cfg
            await db.execute(delete(ServiceDeliveryLog).where(ServiceDeliveryLog.user_id.in_([user_id, admin_id])))
            await db.execute(delete(UserSMSOTP).where(UserSMSOTP.user_id == user_id))
            await db.execute(delete(User).where(User.id.in_([user_id, admin_id])))
            await db.commit()


@pytest.mark.asyncio
async def test_llm_204_and_storage_live_check_regression():
    from app.services.content_studio.llm_client import LLMClient, LLMConfig
    from app.services.service_verification_service import ServiceVerificationService

    # 1. HTTP 204 / empty response on Ollama /api/tags gives explicit error (not JSONDecodeError)
    fake_req = httpx.Request("GET", "http://localhost:11434/api/tags")
    resp_204 = httpx.Response(204, content=b"", request=fake_req)
    client_obj = LLMClient(LLMConfig(provider="ollama", endpoint="http://localhost:11434"))

    with patch(
        "app.services.content_studio.llm_client.httpx.AsyncClient",
        side_effect=_make_async_client_mock(get_resp=resp_204),
    ):
        probe_res = await client_obj.test_connection()
        assert probe_res["success"] is False
        assert "HTTP 204" in (probe_res["error_detail"] or "")
        assert "Expecting value" not in (probe_res["error_detail"] or "")

        health_res = await client_obj.check_health()
        assert health_res["status"] == "offline"
        assert "HTTP 204" in (health_res.get("error") or "")

    # 2. media_storage local live check runs StorageTestResult via to_thread cleanly
    uid = uuid.uuid4().hex[:8]
    actor_email = f"stor_probe_{uid}@example.com"
    actor_id = None
    async with async_session_factory() as db:
        actor = User(
            username=f"storprobe_{uid}",
            email=actor_email,
            hashed_password=await hash_password_async("TestPassword123!"),
            role="super_admin",
            is_verified=True,
            is_active=True,
        )
        db.add(actor)
        await db.commit()
        await db.refresh(actor)
        actor_id = actor.id

    try:
        async with async_session_factory() as db:
            with patch(
                "app.services.content_studio.llm_client.default_llm_client.test_connection",
                new=AsyncMock(return_value={"success": False, "provider": "ollama", "latency_ms": 2, "message": "Offline", "error_detail": "HTTP 204"}),
            ):
                res = await ServiceVerificationService.run_live_checks(
                    db,
                    actor_id=actor_id,
                    email_cfg={"otp_enabled": False},
                    sms_cfg={"enabled": False},
                    oauth_cfg={},
                    webhook_cfg={},
                    redis_cfg={"enabled": False},
                    storage_cfg={"enabled": True, "provider": "local", "bucket_name": ""},
                    llm_cfg={"llm_provider": "ollama"},
                )
        by_type = {s["service_type"]: s for s in res["overview"]["services"]}
        assert by_type["media_storage"]["running"] is True
        assert by_type["media_storage"]["health_state"] == "healthy"
        assert by_type["llm_content_studio"]["health_state"] == "degraded"
        assert "HTTP 204" in by_type["llm_content_studio"]["status_reason"]
    finally:
        async with async_session_factory() as db:
            await db.execute(delete(ServiceDeliveryLog).where(ServiceDeliveryLog.user_id == actor_id))
            await db.execute(delete(User).where(User.id == actor_id))
            await db.commit()
