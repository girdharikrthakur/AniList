import uuid
import pyotp
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import update

from app.auth.cookies import (
    ACCESS_COOKIE_NAME,
    CSRF_COOKIE_NAME,
    DEVICE_COOKIE_NAME,
    REFRESH_COOKIE_NAME,
)
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_cookie_auth_lifecycle_csrf_and_rotation():
    uid = uuid.uuid4().hex[:8]
    email = f"cookie_{uid}@anitrack.com"
    username = f"cookie_{uid}"
    password = "StrongCookiePassword123!"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://localhost:8000",
    ) as client:
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert reg_res.status_code == 201
        bearer_token = reg_res.json()["access_token"]
        assert bearer_token

        # Bearer clients must not be blocked by CSRF middleware when no auth cookies exist
        bearer_patch = await client.patch(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {bearer_token}"},
            json={"country_code": "JP"},
        )
        assert bearer_patch.status_code == 200
        assert bearer_patch.json()["country_code"] == "JP"

    # Fresh browser client using HttpOnly cookie transport
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://localhost:8000",
    ) as browser:
        login_res = await browser.post(
            "/api/v1/auth/login",
            headers={"X-Auth-Transport": "cookie"},
            json={"email": email, "password": password},
        )
        assert login_res.status_code == 200
        body = login_res.json()
        assert body["token_type"] == "cookie"
        assert body["access_token"] is None
        assert body["refresh_token"] is None

        set_cookies = login_res.headers.get_list("set-cookie")
        access_hdr = [c for c in set_cookies if c.startswith(f"{ACCESS_COOKIE_NAME}=")]
        refresh_hdr = [c for c in set_cookies if c.startswith(f"{REFRESH_COOKIE_NAME}=")]
        csrf_hdr = [c for c in set_cookies if c.startswith(f"{CSRF_COOKIE_NAME}=")]
        assert access_hdr and "httponly" in access_hdr[0].lower()
        assert refresh_hdr and "httponly" in refresh_hdr[0].lower()
        assert csrf_hdr and "httponly" not in csrf_hdr[0].lower()

        csrf_token = browser.cookies.get(CSRF_COOKIE_NAME)
        assert csrf_token and login_res.headers.get("X-CSRF-Token") == csrf_token

        # Cookie-authenticated GET works without Authorization header
        me_res = await browser.get("/api/v1/auth/me", headers={"X-Auth-Transport": "cookie"})
        assert me_res.status_code == 200
        assert me_res.json()["username"] == username

        # Unsafe request without X-CSRF-Token is rejected (403)
        no_csrf = await browser.patch("/api/v1/auth/me", json={"country_code": "US"})
        assert no_csrf.status_code == 403
        assert "csrf" in no_csrf.json()["detail"].lower()

        # Unsafe request with mismatched X-CSRF-Token is rejected (403)
        bad_csrf = await browser.patch(
            "/api/v1/auth/me",
            headers={"X-CSRF-Token": "mismatched-token"},
            json={"country_code": "US"},
        )
        assert bad_csrf.status_code == 403

        # Unsafe request from untrusted Origin is rejected even with valid CSRF token
        evil_origin = await browser.patch(
            "/api/v1/auth/me",
            headers={
                "X-CSRF-Token": csrf_token,
                "Origin": "https://evil.attacker.invalid",
            },
            json={"country_code": "US"},
        )
        assert evil_origin.status_code == 403

        # Unsafe request with valid CSRF + trusted Origin succeeds
        ok_patch = await browser.patch(
            "/api/v1/auth/me",
            headers={
                "X-CSRF-Token": csrf_token,
                "Origin": "http://localhost:8000",
            },
            json={"country_code": "IN"},
        )
        assert ok_patch.status_code == 200
        assert ok_patch.json()["country_code"] == "IN"

        # Unsafe request with valid CSRF + RFC1918 LAN Origin succeeds in debug mode
        lan_patch = await browser.patch(
            "/api/v1/auth/me",
            headers={
                "X-CSRF-Token": csrf_token,
                "Origin": "http://192.168.1.42:8080",
            },
            json={"country_code": "JP"},
        )
        assert lan_patch.status_code == 200
        assert lan_patch.json()["country_code"] == "JP"

        # Cookie-based refresh without JSON refresh_token rotates cookies & redacts JSON tokens
        old_refresh_cookie = browser.cookies.get(REFRESH_COOKIE_NAME, path="/api/v1/auth")
        ref_res = await browser.post(
            "/api/v1/auth/refresh",
            headers={"X-Auth-Transport": "cookie", "X-CSRF-Token": csrf_token},
            json={},
        )
        assert ref_res.status_code == 200
        ref_body = ref_res.json()
        assert ref_body["token_type"] == "cookie"
        assert ref_body["access_token"] is None
        assert ref_body["refresh_token"] is None
        new_refresh_cookie = browser.cookies.get(REFRESH_COOKIE_NAME, path="/api/v1/auth")
        assert new_refresh_cookie and new_refresh_cookie != old_refresh_cookie

        # Logout clears cookies and revokes active access session
        out_res = await browser.post(
            "/api/v1/auth/logout",
            headers={"X-Auth-Transport": "cookie", "X-CSRF-Token": csrf_token},
        )
        assert out_res.status_code == 204
        assert not browser.cookies.get(ACCESS_COOKIE_NAME)

        # Replay using old refresh cookie from an isolated client is rejected
        async with AsyncClient(
            transport=ASGITransport(app=app),
            base_url="http://localhost:8000",
        ) as replay_client:
            replay_res = await replay_client.post(
                "/api/v1/auth/refresh",
                headers={
                    "X-Auth-Transport": "cookie",
                    "X-CSRF-Token": csrf_token,
                    "Cookie": f"{REFRESH_COOKIE_NAME}={old_refresh_cookie}; {CSRF_COOKIE_NAME}={csrf_token}",
                },
                json={},
            )
            assert replay_res.status_code == 401


@pytest.mark.asyncio
async def test_cookie_2fa_verify_issues_device_cookie_and_skips_challenge():
    uid = uuid.uuid4().hex[:8]
    email = f"mfa_cookie_{uid}@anitrack.com"
    username = f"mfa_cookie_{uid}"
    password = "StrongMfaPassword123!"

    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://localhost:8000",
    ) as client:
        reg_res = await client.post(
            "/api/v1/auth/register",
            json={"email": email, "username": username, "password": password},
        )
        assert reg_res.status_code == 201
        user_id = reg_res.json()["user"]["id"]

        async with async_session_factory() as db:
            await db.execute(update(User).where(User.id == user_id).values(role="admin"))
            await db.commit()

        login_res = await client.post(
            "/api/v1/auth/login",
            headers={"X-Auth-Transport": "cookie"},
            json={"email": email, "password": password},
        )
        assert login_res.status_code == 200
        csrf_token = client.cookies.get(CSRF_COOKIE_NAME)

        setup_res = await client.post(
            "/api/v1/auth/2fa/setup",
            headers={"X-CSRF-Token": csrf_token},
        )
        assert setup_res.status_code == 200
        secret = setup_res.json()["secret"]
        totp = pyotp.TOTP(secret)

        confirm_res = await client.post(
            "/api/v1/auth/2fa/confirm",
            headers={"X-CSRF-Token": csrf_token},
            json={"code": totp.now()},
        )
        assert confirm_res.status_code == 200

    # Sign in with a fresh cookie browser and verify 2FA with remember_device
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://localhost:8000",
    ) as browser:
        step1 = await browser.post(
            "/api/v1/auth/login",
            headers={"X-Auth-Transport": "cookie"},
            json={"email": email, "password": password, "device_fingerprint": "fp-browser-1"},
        )
        assert step1.status_code == 200
        step1_data = step1.json()
        assert step1_data["requires_2fa"] is True
        mfa_token = step1_data["mfa_token"]

        step2 = await browser.post(
            "/api/v1/auth/2fa/verify",
            headers={"X-Auth-Transport": "cookie"},
            json={
                "mfa_token": mfa_token,
                "factor": "totp",
                "code": totp.now(),
                "remember_device": True,
                "device_fingerprint": "fp-browser-1",
                "device_name": "Chrome Windows",
            },
        )
        assert step2.status_code == 200
        step2_data = step2.json()
        assert step2_data["token_type"] == "cookie"
        assert step2_data["access_token"] is None
        assert step2_data["refresh_token"] is None
        assert step2_data["trusted_device_token"] is None

        device_cookie = browser.cookies.get(DEVICE_COOKIE_NAME, path="/api/v1/auth")
        assert device_cookie
        csrf_token = browser.cookies.get(CSRF_COOKIE_NAME)

        # Logout preserves HttpOnly trusted device expectation? Wait: logout clears device cookie,
        # so let's also verify device cookie sent directly on re-login before logout skips 2FA!
        relogin = await browser.post(
            "/api/v1/auth/login",
            headers={"X-Auth-Transport": "cookie", "X-CSRF-Token": csrf_token},
            json={"email": email, "password": password, "device_fingerprint": "fp-browser-1"},
        )
        assert relogin.status_code == 200
        relogin_data = relogin.json()
        assert relogin_data["requires_2fa"] is False
        assert relogin_data["access_token"] is None
        assert relogin_data["token_type"] == "cookie"
        new_device_cookie = browser.cookies.get(DEVICE_COOKIE_NAME, path="/api/v1/auth")
        assert new_device_cookie and new_device_cookie != device_cookie
