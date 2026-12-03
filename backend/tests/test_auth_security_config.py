import json
from unittest.mock import MagicMock, patch
import pytest
from app.db.database import async_session_factory
from app.models.user import EmailOTP, OAuthAccount, User
from app.schemas.admin import (
    AuthSecurityConfigPayload,
    AuthSecurityTestEmailRequest,
    EmailAuthConfig,
    OAuthConfig,
)
from app.services.admin_service import AdminService, mask_secret
from app.services.email_service import EmailService


def test_mask_secret():
    assert mask_secret("") == ""
    assert mask_secret(None) == ""
    assert mask_secret("123") == "••••"
    assert mask_secret("1234") == "••••"
    assert mask_secret("my-super-secret-key-1234") == "••••••••1234"


@pytest.mark.asyncio
async def test_auth_security_config_lifecycle():
    from sqlalchemy import delete
    from app.models.admin import SystemSetting
    async with async_session_factory() as db_session:
        try:
            # 1. Fetch default / initial config
            cfg = await AdminService.get_auth_security_config(db_session)
            assert isinstance(cfg, AuthSecurityConfigPayload)
            assert cfg.email.otp_enabled is True
            assert cfg.email.require_verification_to_login is False

            # 2. Create actual admin user for audit log FK
            import uuid
            uid = uuid.uuid4().hex[:6]
            admin_user = User(
                username=f"superadmin_{uid}",
                email=f"superadmin_{uid}@example.com",
                role="super_admin",
                is_verified=True,
            )
            db_session.add(admin_user)
            await db_session.commit()
            await db_session.refresh(admin_user)
            new_payload = AuthSecurityConfigPayload(
                email=EmailAuthConfig(
                    otp_enabled=True,
                    require_verification_to_login=True,
                    smtp_host="smtp.resend.com",
                    smtp_port=587,
                    smtp_username="resend",
                    smtp_password="re_super_secret_token_1234",
                    smtp_from_email="noreply@mycustomdomain.com",
                    smtp_from_name="My AniTrack",
                    smtp_use_tls=True,
                    smtp_use_ssl=False,
                    otp_expire_minutes=15,
                    otp_resend_cooldown_seconds=45,
                ),
                oauth=OAuthConfig(
                    google_enabled=True,
                    google_client_id="123456789-google.apps.googleusercontent.com",
                    google_client_secret="GOCSPX-secret_code_5678",
                    github_enabled=True,
                    github_client_id="github_client_id_abc",
                    github_client_secret="ghp_github_secret_code_9999",
                    discord_enabled=True,
                    discord_client_id="discord_app_id_444",
                    discord_client_secret="discord_secret_code_7777",
                ),
            )

            updated = await AdminService.update_auth_security_config(db_session, new_payload, actor=admin_user)
            assert updated.email.require_verification_to_login is True
            assert updated.email.smtp_host == "smtp.resend.com"
            # Secrets must be masked in response
            assert updated.email.smtp_password.startswith("••••")
            assert updated.oauth.google_client_secret.startswith("••••")
            assert updated.oauth.github_client_secret.startswith("••••")
            assert updated.oauth.discord_client_secret.startswith("••••")

            # 3. Update config with masked secrets (simulating frontend saving other fields)
            subsequent_payload = AuthSecurityConfigPayload(
                email=EmailAuthConfig(
                    otp_enabled=False,
                    require_verification_to_login=False,
                    smtp_host="smtp.resend.com",
                    smtp_port=587,
                    smtp_username="resend",
                    smtp_password="••••••••1234",  # Masked secret from UI
                    smtp_from_email="noreply@mycustomdomain.com",
                    smtp_from_name="My AniTrack",
                    smtp_use_tls=True,
                    smtp_use_ssl=False,
                    otp_expire_minutes=15,
                    otp_resend_cooldown_seconds=45,
                ),
                oauth=OAuthConfig(
                    google_enabled=True,
                    google_client_id="123456789-google.apps.googleusercontent.com",
                    google_client_secret="••••••••5678",
                    github_enabled=False,
                    github_client_id="github_client_id_abc",
                    github_client_secret="••••••••9999",
                    discord_enabled=False,
                    discord_client_id="discord_app_id_444",
                    discord_client_secret="••••••••7777",
                ),
            )

            updated2 = await AdminService.update_auth_security_config(db_session, subsequent_payload, actor=admin_user)
            assert updated2.email.otp_enabled is False
            assert updated2.oauth.github_enabled is False

            # Check raw unmasked DB values to ensure original secrets were preserved
            raw_email = await AdminService.get_auth_email_raw_config(db_session)
            assert raw_email["smtp_password"] == "re_super_secret_token_1234"

            raw_oauth = await AdminService.get_auth_oauth_raw_config(db_session)
            assert raw_oauth["google_client_secret"] == "GOCSPX-secret_code_5678"
            assert raw_oauth["github_client_secret"] == "ghp_github_secret_code_9999"
        finally:
            await db_session.execute(
                delete(SystemSetting).where(
                    SystemSetting.key.in_(["auth_email_config", "auth_oauth_config"])
                )
            )
            await db_session.commit()


@pytest.mark.asyncio
async def test_auth_security_stats():
    async with async_session_factory() as db_session:
        stats = await AdminService.get_auth_security_stats(db_session)
        assert stats.total_users >= 0
        assert stats.verified_percentage >= 0.0
        assert stats.pending_otps >= 0


def test_email_test_connection_sync_mocked():
    with patch("socket.create_connection") as mock_conn, \
         patch("smtplib.SMTP") as mock_smtp:
        mock_server = MagicMock()
        mock_smtp.return_value.__enter__.return_value = mock_server

        res = EmailService.test_connection_sync(
            "test_admin@example.com",
            {
                "smtp_host": "smtp.test.com",
                "smtp_port": 587,
                "smtp_username": "testuser",
                "smtp_password": "testpassword",
                "smtp_use_tls": True,
                "smtp_use_ssl": False,
                "smtp_from_email": "noreply@test.com",
                "smtp_from_name": "Test AniTrack",
            },
        )

        assert res["success"] is True
        assert res["checks"]["endpoint_reachable"] is True
        assert res["checks"]["tls_negotiated"] is True
        assert res["checks"]["auth_successful"] is True
        assert res["checks"]["message_sent"] is True
        assert res["latency_ms"] is not None
        assert "Test verification email delivered" in res["message"]
