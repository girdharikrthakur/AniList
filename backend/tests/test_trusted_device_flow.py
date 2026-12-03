import uuid
import pyotp
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.crypto import encrypt_secret
from app.auth.password import hash_password_async
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_trusted_device_full_security_lifecycle():
    """Verify that trusted device token securely bypasses 2FA, rotates on use, and revokes on demand or password change."""
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        raw_password = "P@ssword1234Secure!"
        hashed_password = await hash_password_async(raw_password)
        totp_secret = pyotp.random_base32()
        encrypted_secret = encrypt_secret(totp_secret)

        async with async_session_factory() as db:
            user = User(
                email=f"trusted_{uid}@anitrack.com",
                username=f"trusted_{uid}",
                hashed_password=hashed_password,
                is_active=True,
                is_verified=True,
                is_two_factor_enabled=True,
                two_factor_method="totp",
                totp_secret_encrypted=encrypted_secret,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)

        # 1. Initial Login: Without device token, 2FA challenge is required
        res_login_1 = await client.post(
            "/api/v1/auth/login",
            json={"email": user.email, "password": raw_password},
        )
        assert res_login_1.status_code == 200
        data_login_1 = res_login_1.json()
        assert data_login_1["requires_2fa"] is True
        mfa_token = data_login_1["mfa_token"]
        assert mfa_token is not None

        # 2. Complete 2FA with remember_device = True
        totp_code = pyotp.TOTP(totp_secret).now()
        res_verify_1 = await client.post(
            "/api/v1/auth/2fa/verify",
            json={
                "mfa_token": mfa_token,
                "factor": "totp",
                "code": totp_code,
                "remember_device": True,
                "device_name": "Chrome Test Workstation",
                "device_fingerprint": "fingerprint_hash_abc123",
            },
        )
        assert res_verify_1.status_code == 200
        data_verify_1 = res_verify_1.json()
        assert data_verify_1["access_token"] is not None
        device_token_1 = data_verify_1["trusted_device_token"]
        assert device_token_1 is not None
        assert len(device_token_1) > 20

        # 3. Subsequent Login with device token: Bypasses 2FA challenge immediately
        res_login_2 = await client.post(
            "/api/v1/auth/login",
            json={
                "email": user.email,
                "password": raw_password,
                "trusted_device_token": device_token_1,
                "device_fingerprint": "fingerprint_hash_abc123",
            },
        )
        assert res_login_2.status_code == 200
        data_login_2 = res_login_2.json()
        assert data_login_2["requires_2fa"] is False
        assert data_login_2["access_token"] is not None
        # Token rotated for replay defense
        device_token_2 = data_login_2["trusted_device_token"]
        assert device_token_2 is not None
        assert device_token_2 != device_token_1

        auth_headers = {"Authorization": f"Bearer {data_login_2['access_token']}"}

        # 4. List active trusted devices in Settings
        res_devices = await client.get("/api/v1/auth/trusted-devices", headers=auth_headers)
        assert res_devices.status_code == 200
        devices_list = res_devices.json()["devices"]
        assert len(devices_list) == 1
        device_entry = devices_list[0]
        assert device_entry["device_name"] == "Chrome Test Workstation"
        device_id = device_entry["id"]

        # 5. Revoke specific device
        res_revoke = await client.delete(
            f"/api/v1/auth/trusted-devices/{device_id}",
            headers=auth_headers,
        )
        assert res_revoke.status_code == 200

        # 6. Login with rotated token now fails to bypass because it was revoked -> triggers 2FA
        res_login_3 = await client.post(
            "/api/v1/auth/login",
            json={
                "email": user.email,
                "password": raw_password,
                "trusted_device_token": device_token_2,
                "device_fingerprint": "fingerprint_hash_abc123",
            },
        )
        assert res_login_3.status_code == 200
        data_login_3 = res_login_3.json()
        assert data_login_3["requires_2fa"] is True

        # 7. Re-trust device, then verify changing password revokes all trusted devices
        from app.core.cache import cache_service
        totp_code_2 = pyotp.TOTP(totp_secret).now()
        await cache_service.delete(f"totp_replay:{user.id}:{totp_code_2}")
        res_verify_2 = await client.post(
            "/api/v1/auth/2fa/verify",
            json={
                "mfa_token": data_login_3["mfa_token"],
                "factor": "totp",
                "code": totp_code_2,
                "remember_device": True,
                "device_name": "Firefox Test Laptop",
            },
        )
        assert res_verify_2.status_code == 200
        device_token_3 = res_verify_2.json()["trusted_device_token"]
        new_auth_headers = {"Authorization": f"Bearer {res_verify_2.json()['access_token']}"}

        # Change password
        new_password = "N@wSecurePassword456!"
        res_change = await client.post(
            "/api/v1/auth/change-password",
            json={
                "current_password": raw_password,
                "new_password": new_password,
            },
            headers=new_auth_headers,
        )
        assert res_change.status_code == 200

        # Login with new password and previous trusted device token -> 2FA MUST be prompted!
        res_login_4 = await client.post(
            "/api/v1/auth/login",
            json={
                "email": user.email,
                "password": new_password,
                "trusted_device_token": device_token_3,
            },
        )
        assert res_login_4.status_code == 200
        assert res_login_4.json()["requires_2fa"] is True

        # 8. Complete 2FA with device fingerprint binding
        totp_code_3 = pyotp.TOTP(totp_secret).now()
        await cache_service.delete(f"totp_replay:{user.id}:{totp_code_3}")
        res_verify_3 = await client.post(
            "/api/v1/auth/2fa/verify",
            json={
                "mfa_token": res_login_4.json()["mfa_token"],
                "factor": "totp",
                "code": totp_code_3,
                "remember_device": True,
                "device_name": "Fingerprinted Device",
                "device_fingerprint": "legitimate_hardware_hash_999",
            },
        )
        assert res_verify_3.status_code == 200
        fp_device_token = res_verify_3.json()["trusted_device_token"]
        assert fp_device_token is not None

        # 9. Attacker attempts to replay token from a spoofed/different device fingerprint
        res_spoof = await client.post(
            "/api/v1/auth/login",
            json={
                "email": user.email,
                "password": new_password,
                "trusted_device_token": fp_device_token,
                "device_fingerprint": "attacker_stolen_token_other_device",
            },
        )
        assert res_spoof.status_code == 200
        # Mismatch must deny bypass and demand full 2FA
        assert res_spoof.json()["requires_2fa"] is True

        # 10. Legitimate login with matching fingerprint succeeds
        res_legit = await client.post(
            "/api/v1/auth/login",
            json={
                "email": user.email,
                "password": new_password,
                "trusted_device_token": fp_device_token,
                "device_fingerprint": "legitimate_hardware_hash_999",
            },
        )
        assert res_legit.status_code == 200
        assert res_legit.json()["requires_2fa"] is False

        # 11. Bulk revoke all devices
        headers_final = {"Authorization": f"Bearer {res_legit.json()['access_token']}"}
        res_bulk_revoke = await client.delete("/api/v1/auth/trusted-devices", headers=headers_final)
        assert res_bulk_revoke.status_code == 200
        res_devices_empty = await client.get("/api/v1/auth/trusted-devices", headers=headers_final)
        assert len(res_devices_empty.json()["devices"]) == 0

