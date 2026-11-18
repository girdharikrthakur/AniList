import asyncio
import html
import logging
import smtplib
import socket
import ssl
import time
from email.message import EmailMessage
from typing import Any, Dict, Optional
from app.config import settings

logger = logging.getLogger("anitrack.email")


class EmailService:
    """Transactional email sender using SMTP with dynamic DB config and dev console fallback."""

    @staticmethod
    def _send_smtp_sync(
        message: EmailMessage,
        custom_config: Optional[Dict[str, Any]] = None,
    ) -> None:
        cfg = custom_config or {}
        host = (cfg.get("smtp_host") or settings.SMTP_HOST or "").strip()
        port = int(cfg.get("smtp_port") or settings.SMTP_PORT or 587)
        username = (cfg.get("smtp_username") or settings.SMTP_USERNAME or "").strip()
        password = (cfg.get("smtp_password") or settings.SMTP_PASSWORD or "").strip()
        use_tls = cfg.get("smtp_use_tls") if "smtp_use_tls" in cfg else settings.SMTP_USE_TLS
        use_ssl = cfg.get("smtp_use_ssl") if "smtp_use_ssl" in cfg else (port == 465 and not use_tls)

        if not host:
            logger.info("SMTP_HOST is not configured; dev email logged: %s", message["Subject"])
            return

        if use_ssl or (port == 465 and not use_tls):
            with smtplib.SMTP_SSL(host, port, timeout=15) as server:
                if username and password:
                    server.login(username, password)
                server.send_message(message)
            return

        with smtplib.SMTP(host, port, timeout=15) as server:
            server.ehlo()
            if use_tls:
                server.starttls()
                server.ehlo()
            if username and password:
                server.login(username, password)
            server.send_message(message)

    @staticmethod
    def test_connection_sync(
        to_email: str,
        custom_config: Dict[str, Any],
    ) -> Dict[str, Any]:
        """
        Run a 4-phase SMTP diagnostic probe and send a test verification email.
        Phases:
          1. endpoint_reachable (TCP socket / DNS resolution)
          2. tls_negotiated (STARTTLS or SSL context)
          3. auth_successful (SMTP login if credentials provided)
          4. message_sent (Message handoff)
        """
        start = time.perf_counter()
        checks = {
            "endpoint_reachable": False,
            "tls_negotiated": False,
            "auth_successful": False,
            "message_sent": False,
        }
        host = (custom_config.get("smtp_host") or "").strip()
        port = int(custom_config.get("smtp_port") or 587)
        username = (custom_config.get("smtp_username") or "").strip()
        password = (custom_config.get("smtp_password") or "").strip()
        use_tls = bool(custom_config.get("smtp_use_tls", True))
        use_ssl = bool(custom_config.get("smtp_use_ssl", False))
        from_email = (custom_config.get("smtp_from_email") or "noreply@anitrack.app").strip()
        from_name = (custom_config.get("smtp_from_name") or "AniTrack Security").strip()

        if not host:
            return {
                "success": False,
                "latency_ms": None,
                "checks": checks,
                "message": "SMTP Host is missing or invalid",
                "error_detail": "Please configure a valid SMTP Host (e.g. smtp.gmail.com, smtp.resend.com, smtp.sendgrid.net)",
            }

        try:
            # 1. TCP connection probe
            with socket.create_connection((host, port), timeout=10):
                checks["endpoint_reachable"] = True

            # Prepare test message
            msg = EmailMessage()
            msg["Subject"] = f"{from_name} Verification Test Probe"
            msg["From"] = f"{from_name} <{from_email}>"
            msg["To"] = to_email
            test_code = "789123"
            msg.set_content(
                f"AniTrack Email Verification Test Probe\n\n"
                f"Your SMTP configuration was successfully verified!\n"
                f"Sample OTP: {test_code}\n\n"
                f"Timestamp: {time.strftime('%Y-%m-%d %H:%M:%S UTC', time.gmtime())}"
            )
            msg.add_alternative(
                f"""<html><body style="font-family: Arial, sans-serif; color: #0f172a; padding: 20px;">
                    <h2 style="color: #ea580c;">AniTrack SMTP Diagnostic Verified</h2>
                    <p>Your transactional email server configuration is operating normally.</p>
                    <div style="font-size: 24px; font-weight: bold; letter-spacing: 4px; padding: 12px 18px; background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 6px; display: inline-block;">
                        {test_code}
                    </div>
                    <p style="color: #64748b; font-size: 12px; margin-top: 15px;">
                        Probe dispatched from host <code>{host}:{port}</code>.
                    </p>
                </body></html>""",
                subtype="html",
            )

            # 2. Connect & Negotiate TLS
            if use_ssl or (port == 465 and not use_tls):
                with smtplib.SMTP_SSL(host, port, timeout=12) as server:
                    checks["tls_negotiated"] = True
                    if username and password:
                        server.login(username, password)
                        checks["auth_successful"] = True
                    else:
                        checks["auth_successful"] = True
                    server.send_message(msg)
                    checks["message_sent"] = True
            else:
                with smtplib.SMTP(host, port, timeout=12) as server:
                    server.ehlo()
                    if use_tls:
                        server.starttls()
                        server.ehlo()
                        checks["tls_negotiated"] = True
                    else:
                        checks["tls_negotiated"] = True
                    if username and password:
                        server.login(username, password)
                        checks["auth_successful"] = True
                    else:
                        checks["auth_successful"] = True
                    server.send_message(msg)
                    checks["message_sent"] = True

            latency = int((time.perf_counter() - start) * 1000)
            return {
                "success": True,
                "latency_ms": latency,
                "checks": checks,
                "message": f"Test verification email delivered to {to_email} in {latency}ms",
                "error_detail": None,
            }
        except smtplib.SMTPAuthenticationError as exc:
            checks["endpoint_reachable"] = True
            latency = int((time.perf_counter() - start) * 1000)
            return {
                "success": False,
                "latency_ms": latency,
                "checks": checks,
                "message": "SMTP Authentication Failed",
                "error_detail": f"Server rejected username/password: {exc.smtp_error.decode('utf-8', errors='ignore') if isinstance(exc.smtp_error, bytes) else str(exc)}",
            }
        except (socket.timeout, smtplib.SMTPConnectError, socket.gaierror) as exc:
            latency = int((time.perf_counter() - start) * 1000)
            return {
                "success": False,
                "latency_ms": latency,
                "checks": checks,
                "message": f"Cannot connect to SMTP Host {host}:{port}",
                "error_detail": f"Network or DNS error: {str(exc)}",
            }
        except Exception as exc:
            latency = int((time.perf_counter() - start) * 1000)
            return {
                "success": False,
                "latency_ms": latency,
                "checks": checks,
                "message": "SMTP Delivery Failed",
                "error_detail": str(exc),
            }

    @staticmethod
    async def send_otp_email(
        *,
        to_email: str,
        username: str,
        code: str,
        expires_minutes: int,
        custom_config: Optional[Dict[str, Any]] = None,
    ) -> None:
        """Send a 6-digit email verification OTP via SMTP, or log in dev/test mode."""
        cfg = custom_config or {}
        host = (cfg.get("smtp_host") or settings.SMTP_HOST or "").strip()
        from_name = (cfg.get("smtp_from_name") or settings.SMTP_FROM_NAME or settings.APP_NAME).strip()
        from_email = (cfg.get("smtp_from_email") or settings.SMTP_FROM_EMAIL or "noreply@anitrack.app").strip()
        app_name = settings.APP_NAME

        if not host:
            logger.info(
                "SMTP_HOST is not configured; dev OTP for %s (%s): %s (valid %d min)",
                to_email,
                username,
                code,
                expires_minutes,
            )
            return

        msg = EmailMessage()
        msg["Subject"] = f"{app_name} Verification Code: {code}"
        msg["From"] = f"{from_name} <{from_email}>"
        msg["To"] = to_email

        msg.set_content(
            f"Hi {username},\n\n"
            f"Your {app_name} verification code is: {code}\n\n"
            f"This code expires in {expires_minutes} minutes.\n"
            f"If you did not request this, you can safely ignore this email.\n"
        )
        safe_app = html.escape(app_name)
        safe_user = html.escape(username)
        msg.add_alternative(
            f"""
            <html>
              <body style="font-family: Arial, sans-serif; color: #0f172a; line-height: 1.5;">
                <h2>Verify your {safe_app} email</h2>
                <p>Hi <strong>{safe_user}</strong>,</p>
                <p>Use the 6-digit code below to verify your email address:</p>
                <div style="font-size: 28px; font-weight: bold; letter-spacing: 6px; padding: 14px 20px; background: #f1f5f9; border-radius: 8px; display: inline-block; margin: 12px 0;">
                  {code}
                </div>
                <p style="color: #475569; font-size: 13px;">
                  This code expires in {expires_minutes} minutes. If you didn't request this, ignore this email.
                </p>
              </body>
            </html>
            """,
            subtype="html",
        )

        await asyncio.to_thread(EmailService._send_smtp_sync, msg, cfg)

    @staticmethod
    async def send_password_reset_email(
        *,
        to_email: str,
        username: str,
        code: str,
        expires_minutes: int,
        custom_config: Optional[Dict[str, Any]] = None,
    ) -> None:
        """Send a 6-digit password reset code via SMTP, or log in dev/test mode."""
        cfg = custom_config or {}
        host = (cfg.get("smtp_host") or settings.SMTP_HOST or "").strip()
        from_name = (cfg.get("smtp_from_name") or settings.SMTP_FROM_NAME or settings.APP_NAME).strip()
        from_email = (cfg.get("smtp_from_email") or settings.SMTP_FROM_EMAIL or "noreply@anitrack.app").strip()
        app_name = settings.APP_NAME

        if not host:
            logger.info(
                "SMTP_HOST is not configured; dev Password Reset OTP for %s (%s): %s (valid %d min)",
                to_email,
                username,
                code,
                expires_minutes,
            )
            return

        msg = EmailMessage()
        msg["Subject"] = f"{app_name} Password Reset Code: {code}"
        msg["From"] = f"{from_name} <{from_email}>"
        msg["To"] = to_email

        msg.set_content(
            f"Hi {username},\n\n"
            f"You requested to reset your password for {app_name}.\n"
            f"Your 6-digit password reset code is: {code}\n\n"
            f"This code expires in {expires_minutes} minutes.\n"
            f"If you did not request a password reset, please ignore this email.\n"
        )
        safe_app = html.escape(app_name)
        safe_user = html.escape(username)
        msg.add_alternative(
            f"""
            <html>
              <body style="font-family: Arial, sans-serif; color: #0f172a; line-height: 1.5;">
                <h2>Reset Your {safe_app} Password</h2>
                <p>Hi <strong>{safe_user}</strong>,</p>
                <p>Use the 6-digit code below to reset your account password:</p>
                <div style="font-size: 28px; font-weight: bold; letter-spacing: 6px; padding: 14px 20px; background: #f1f5f9; border-radius: 8px; display: inline-block; margin: 12px 0;">
                  {code}
                </div>
                <p style="color: #475569; font-size: 13px;">
                  This code expires in {expires_minutes} minutes. If you did not request a password reset, please ignore this email.
                </p>
              </body>
            </html>
            """,
            subtype="html",
        )

        await asyncio.to_thread(EmailService._send_smtp_sync, msg, cfg)

