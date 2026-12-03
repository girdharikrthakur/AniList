import uuid
import pytest
import pyotp
from fastapi import HTTPException
from sqlalchemy import select
from app.auth.crypto import (
    decrypt_secret,
    encrypt_secret,
    generate_recovery_codes,
    hash_recovery_code,
    normalize_recovery_code,
    verify_recovery_code,
)
from app.db.database import async_session_factory
from app.models.user import User, UserRecoveryCode
from app.services.auth_service import AuthService


@pytest.mark.asyncio
async def test_crypto_roundtrip_and_recovery_codes():
    """Verify AES-256-GCM encryption roundtrip and recovery code verification."""
    secret = "JBSWY3DPEHPK3PXP"
    ciphertext = encrypt_secret(secret)
    assert ciphertext != secret
    decrypted = decrypt_secret(ciphertext)
    assert decrypted == secret

    # Test recovery code formatting and normalization
    plain_codes, hashed_codes = generate_recovery_codes(10)
    assert len(plain_codes) == 10
    assert len(hashed_codes) == 10

    first_plain = plain_codes[0]
    first_hash = hashed_codes[0]

    # Matching with varied whitespace and lowercase
    assert verify_recovery_code(first_plain, first_hash)
    assert verify_recovery_code(first_plain.lower(), first_hash)
    assert verify_recovery_code(first_plain.replace("-", " "), first_hash)
    assert not verify_recovery_code("WRONG-CODE", first_hash)


@pytest.mark.asyncio
async def test_two_factor_enrollment_and_confirm():
    """Verify TOTP setup wizard, code verification, and recovery code generation."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        user = User(
            email=f"user_{unique_id}@anitrack.local",
            username=f"u_{unique_id}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            phone_verified=True,
            is_active=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        # 1. Setup 2FA
        setup_res = await AuthService.setup_two_factor(db, user)
        assert setup_res.secret is not None
        assert setup_res.qr_code_data_uri.startswith("data:image/png;base64,")

        # 2. Confirm with bad code should fail
        with pytest.raises(HTTPException) as exc_bad:
            await AuthService.confirm_two_factor(db, user, "000000")
        assert exc_bad.value.status_code == 400

        # 3. Confirm with valid code
        totp = pyotp.TOTP(setup_res.secret)
        valid_code = totp.now()
        confirm_res = await AuthService.confirm_two_factor(db, user, valid_code)
        assert len(confirm_res.recovery_codes) == 10

        # Verify user state in DB
        await db.refresh(user)
        assert user.is_two_factor_enabled is True
        assert user.two_factor_method == "totp"
        assert user.totp_secret_encrypted is not None

        # Verify 10 recovery codes created in DB
        rec_rows = (
            await db.execute(
                select(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id)
            )
        ).scalars().all()
        assert len(rec_rows) == 10


@pytest.mark.asyncio
async def test_mfa_login_challenge_and_replay_protection():
    """Verify MFA login challenge, TOTP validation, and single-use replay protection."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        secret = pyotp.random_base32()
        user = User(
            email=f"mfa_{unique_id}@anitrack.local",
            username=f"mfa_{unique_id}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            phone_verified=True,
            is_active=True,
            is_two_factor_enabled=True,
            two_factor_method="totp",
            totp_secret_encrypted=encrypt_secret(secret),
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        # 1. Challenge creation
        challenge = await AuthService.create_mfa_challenge(db, user)
        assert challenge.requires_2fa is True
        assert challenge.mfa_token is not None
        assert "totp" in challenge.allowed_methods

        # 2. Verify with valid TOTP code
        totp = pyotp.TOTP(secret)
        current_code = totp.now()

        tokens = await AuthService.verify_mfa_challenge(
            db, mfa_token=challenge.mfa_token, factor="totp", code=current_code
        )
        assert tokens.access_token is not None

        # 3. Replay Protection: Using the same code on a new challenge must fail with 401
        challenge2 = await AuthService.create_mfa_challenge(db, user)
        with pytest.raises(HTTPException) as exc_replay:
            await AuthService.verify_mfa_challenge(
                db, mfa_token=challenge2.mfa_token, factor="totp", code=current_code
            )
        assert exc_replay.value.status_code == 401
        assert "already been used" in exc_replay.value.detail.lower()


@pytest.mark.asyncio
async def test_mfa_recovery_code_consumption():
    """Verify emergency backup recovery code works, is single-use, and subsequent reuse fails."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        user = User(
            email=f"rec_{unique_id}@anitrack.local",
            username=f"rec_{unique_id}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            phone_verified=True,
            is_active=True,
            is_two_factor_enabled=True,
            two_factor_method="totp",
            totp_secret_encrypted=encrypt_secret(pyotp.random_base32()),
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        plain_codes, hashed_codes = generate_recovery_codes(3)
        for h in hashed_codes:
            db.add(UserRecoveryCode(user_id=user.id, code_hash=h))
        await db.commit()

        # Create challenge
        challenge = await AuthService.create_mfa_challenge(db, user)
        assert "recovery_code" in challenge.allowed_methods

        # Use first recovery code
        test_code = plain_codes[0]
        tokens = await AuthService.verify_mfa_challenge(
            db, mfa_token=challenge.mfa_token, factor="recovery_code", code=test_code
        )
        assert tokens.access_token is not None

        # Try to use the exact same recovery code again on a new challenge -> must fail
        challenge2 = await AuthService.create_mfa_challenge(db, user)
        with pytest.raises(HTTPException) as exc_consumed:
            await AuthService.verify_mfa_challenge(
                db, mfa_token=challenge2.mfa_token, factor="recovery_code", code=test_code
            )
        assert exc_consumed.value.status_code == 401
        assert "consumed" in exc_consumed.value.detail.lower() or "invalid" in exc_consumed.value.detail.lower()


@pytest.mark.asyncio
async def test_admin_reset_two_factor():
    """Verify administrator override resets 2FA on a locked user account."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        admin = User(
            email=f"admin_{unique_id}@anitrack.local",
            username=f"adm_{unique_id}",
            hashed_password="pw",
            role="super_admin",
            is_verified=True,
            is_active=True,
        )
        locked_user = User(
            email=f"locked_{unique_id}@anitrack.local",
            username=f"lock_{unique_id}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            phone_verified=True,
            is_active=True,
            is_two_factor_enabled=True,
            two_factor_method="totp",
            totp_secret_encrypted=encrypt_secret(pyotp.random_base32()),
        )
        db.add_all([admin, locked_user])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(locked_user)

        # Admin resets 2FA
        res = await AuthService.admin_reset_two_factor(
            db, target_user_id=locked_user.id, admin_user=admin
        )
        assert res["user_id"] == locked_user.id

        await db.refresh(locked_user)
        assert locked_user.is_two_factor_enabled is False
        assert locked_user.totp_secret_encrypted is None


@pytest.mark.asyncio
async def test_send_mfa_otp_destination_verification():
    """Verify Google-style destination confirmation for email and SMS OTP dispatch."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        user_email = f"dest_{unique_id}@anitrack.local"
        user_phone = "+15551234567"
        user = User(
            email=user_email,
            username=f"dest_{unique_id}",
            hashed_password="pw",
            phone_number=user_phone,
            role="user",
            is_verified=True,
            phone_verified=True,
            is_active=True,
            is_two_factor_enabled=True,
            two_factor_method="email",
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        challenge = await AuthService.create_mfa_challenge(db, user)

        # 1. Email OTP - Mismatched destination should raise HTTP 400
        with pytest.raises(HTTPException) as exc_email_bad:
            await AuthService.send_mfa_otp(
                db, mfa_token=challenge.mfa_token, factor="email", destination="wrong@email.com"
            )
        assert exc_email_bad.value.status_code == 400
        assert "does not match" in exc_email_bad.value.detail

        # 2. SMS OTP - Mismatched phone should raise HTTP 400
        with pytest.raises(HTTPException) as exc_sms_bad:
            await AuthService.send_mfa_otp(
                db, mfa_token=challenge.mfa_token, factor="sms", destination="+19998887777"
            )
        assert exc_sms_bad.value.status_code == 400
        assert "does not match" in exc_sms_bad.value.detail

        # 3. Email OTP - Correct matching destination should succeed
        res_email_ok = await AuthService.send_mfa_otp(
            db, mfa_token=challenge.mfa_token, factor="email", destination=user_email.upper()  # case-insensitive
        )
        assert res_email_ok["expires_in_seconds"] == 300
