import hashlib
import hmac
import json
import logging
import re
import time
from abc import ABC, abstractmethod
from typing import Any, Dict, Optional

import httpx

from app.config import settings
from app.services.service_verification_service import DeliveryResult, mask_phone_target
from app.services.sync.http_pool import build_ssl_context

logger = logging.getLogger("anitrack.sms")


def normalize_phone_number(phone: Optional[str]) -> str:
    """Normalize input phone number to canonical E.164-like form (+digits) or empty string."""
    if not phone:
        return ""
    raw = phone.strip()
    has_plus = raw.startswith("+")
    digits = re.sub(r"\D", "", raw)
    if len(digits) < 7 or len(digits) > 15:
        return ""
    return f"+{digits}" if has_plus or len(digits) >= 10 else digits


class SMSProvider(ABC):
    """Strategy contract for SMS OTP delivery and connectivity probing."""

    provider_name: str = "unknown"

    @abstractmethod
    async def send_sms(
        self,
        *,
        to_phone: str,
        body: str,
        config: Dict[str, Any],
    ) -> DeliveryResult:
        raise NotImplementedError

    @abstractmethod
    async def probe(
        self,
        *,
        to_phone: Optional[str],
        config: Dict[str, Any],
    ) -> Dict[str, Any]:
        raise NotImplementedError


class TwilioSMSProvider(SMSProvider):
    """Twilio REST Messages API provider using shared HTTP client calls."""

    provider_name = "twilio"

    async def send_sms(
        self,
        *,
        to_phone: str,
        body: str,
        config: Dict[str, Any],
    ) -> DeliveryResult:
        start = time.perf_counter()
        sid = (config.get("twilio_account_sid") or "").strip()
        token = (config.get("twilio_auth_token") or "").strip()
        from_num = (config.get("twilio_from_number") or "").strip()
        if not sid or not token or not from_num:
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=int((time.perf_counter() - start) * 1000),
                message="Twilio SMS credentials are incomplete.",
                error_code="SMS_TWILIO_MISSING_CREDS",
                error_detail="Missing Twilio Account SID, Auth Token, or From Phone Number.",
            )

        url = f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json"
        try:
            async with httpx.AsyncClient(timeout=12.0, verify=build_ssl_context()) as client:
                resp = await client.post(
                    url,
                    data={"To": to_phone, "From": from_num, "Body": body},
                    auth=(sid, token),
                )
            latency = int((time.perf_counter() - start) * 1000)
            if resp.status_code in (200, 201):
                return DeliveryResult(
                    ok=True,
                    delivery_status="sent",
                    channel="sms",
                    provider=self.provider_name,
                    latency_ms=latency,
                    message=f"Verification SMS sent to {mask_phone_target(to_phone)}.",
                )
            err_msg = f"Twilio returned HTTP {resp.status_code}"
            try:
                payload = resp.json()
                if payload.get("message"):
                    err_msg = f"Twilio HTTP {resp.status_code}: {payload['message']}"
            except Exception:
                pass
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=latency,
                message="SMS delivery failed via Twilio.",
                error_code=f"TWILIO_HTTP_{resp.status_code}",
                error_detail=err_msg[:450],
            )
        except httpx.RequestError as exc:
            latency = int((time.perf_counter() - start) * 1000)
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=latency,
                message="Unable to reach Twilio SMS gateway.",
                error_code="TWILIO_NETWORK_ERROR",
                error_detail=str(exc)[:450],
            )

    async def probe(
        self,
        *,
        to_phone: Optional[str],
        config: Dict[str, Any],
    ) -> Dict[str, Any]:
        start = time.perf_counter()
        checks = {
            "config_valid": False,
            "endpoint_reachable": False,
            "auth_successful": False,
            "message_sent": False,
        }
        sid = (config.get("twilio_account_sid") or "").strip()
        token = (config.get("twilio_auth_token") or "").strip()
        from_num = (config.get("twilio_from_number") or "").strip()

        if not sid or not token or not from_num:
            return {
                "success": False,
                "provider": self.provider_name,
                "latency_ms": None,
                "checks": checks,
                "message": "Twilio SMS configuration is incomplete.",
                "error_detail": "Provide Account SID, Auth Token, and From Number.",
            }
        checks["config_valid"] = True

        try:
            async with httpx.AsyncClient(timeout=10.0, verify=build_ssl_context()) as client:
                acct_resp = await client.get(
                    f"https://api.twilio.com/2010-04-01/Accounts/{sid}.json",
                    auth=(sid, token),
                )
            checks["endpoint_reachable"] = True
            if acct_resp.status_code != 200:
                latency = int((time.perf_counter() - start) * 1000)
                return {
                    "success": False,
                    "provider": self.provider_name,
                    "latency_ms": latency,
                    "checks": checks,
                    "message": "Twilio authentication rejected credentials.",
                    "error_detail": f"Twilio Account API returned HTTP {acct_resp.status_code}.",
                }
            checks["auth_successful"] = True

            if to_phone:
                send_res = await self.send_sms(
                    to_phone=to_phone,
                    body=f"{settings.APP_NAME} SMS diagnostic probe code: 789123",
                    config=config,
                )
                checks["message_sent"] = send_res.ok
                latency = int((time.perf_counter() - start) * 1000)
                return {
                    "success": send_res.ok,
                    "provider": self.provider_name,
                    "latency_ms": latency,
                    "checks": checks,
                    "message": send_res.message,
                    "error_detail": send_res.error_detail,
                }

            latency = int((time.perf_counter() - start) * 1000)
            checks["message_sent"] = True
            return {
                "success": True,
                "provider": self.provider_name,
                "latency_ms": latency,
                "checks": checks,
                "message": "Twilio account credentials verified successfully.",
                "error_detail": None,
            }
        except httpx.RequestError as exc:
            latency = int((time.perf_counter() - start) * 1000)
            return {
                "success": False,
                "provider": self.provider_name,
                "latency_ms": latency,
                "checks": checks,
                "message": "Cannot connect to Twilio API.",
                "error_detail": str(exc)[:450],
            }


class WebhookSMSProvider(SMSProvider):
    """Generic signed HTTPS webhook adapter for custom SMS relays (e.g., MSG91/Vonage bridge)."""

    provider_name = "webhook"

    async def send_sms(
        self,
        *,
        to_phone: str,
        body: str,
        config: Dict[str, Any],
    ) -> DeliveryResult:
        start = time.perf_counter()
        url = (config.get("webhook_url") or "").strip()
        secret = (config.get("webhook_secret") or "").strip()
        if not url or not url.startswith(("https://", "http://")):
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=int((time.perf_counter() - start) * 1000),
                message="SMS Webhook URL is missing or invalid.",
                error_code="SMS_WEBHOOK_INVALID_URL",
                error_detail="Configure a valid HTTP/HTTPS SMS gateway webhook URL.",
            )

        payload = {"to": to_phone, "message": body, "source": "anitrack"}
        raw_bytes = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        headers = {"Content-Type": "application/json"}
        if secret:
            sig = hmac.new(secret.encode("utf-8"), raw_bytes, hashlib.sha256).hexdigest()
            headers["X-AniTrack-Signature"] = f"sha256={sig}"

        try:
            async with httpx.AsyncClient(timeout=10.0, verify=build_ssl_context()) as client:
                resp = await client.post(url, content=raw_bytes, headers=headers)
            latency = int((time.perf_counter() - start) * 1000)
            if 200 <= resp.status_code < 300:
                return DeliveryResult(
                    ok=True,
                    delivery_status="sent",
                    channel="sms",
                    provider=self.provider_name,
                    latency_ms=latency,
                    message=f"Verification SMS dispatched via webhook to {mask_phone_target(to_phone)}.",
                )
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=latency,
                message="SMS webhook rejected delivery.",
                error_code=f"SMS_WEBHOOK_HTTP_{resp.status_code}",
                error_detail=f"Webhook returned HTTP {resp.status_code}",
            )
        except httpx.RequestError as exc:
            latency = int((time.perf_counter() - start) * 1000)
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider=self.provider_name,
                latency_ms=latency,
                message="Could not reach SMS webhook gateway.",
                error_code="SMS_WEBHOOK_NETWORK_ERROR",
                error_detail=str(exc)[:450],
            )

    async def probe(
        self,
        *,
        to_phone: Optional[str],
        config: Dict[str, Any],
    ) -> Dict[str, Any]:
        target = to_phone or "+10000000000"
        res = await self.send_sms(
            to_phone=target,
            body=f"{settings.APP_NAME} SMS webhook health probe",
            config=config,
        )
        return {
            "success": res.ok,
            "provider": self.provider_name,
            "latency_ms": res.latency_ms,
            "checks": {
                "config_valid": bool((config.get("webhook_url") or "").strip()),
                "endpoint_reachable": res.error_code != "SMS_WEBHOOK_NETWORK_ERROR",
                "auth_successful": res.ok or res.error_code not in {"SMS_WEBHOOK_HTTP_401", "SMS_WEBHOOK_HTTP_403"},
                "message_sent": res.ok,
            },
            "message": res.message,
            "error_detail": res.error_detail,
        }


class DevConsoleSMSProvider(SMSProvider):
    """Explicit dev simulation or strict failure when no live SMS gateway is configured."""

    provider_name = "console_dev"

    async def send_sms(
        self,
        *,
        to_phone: str,
        body: str,
        config: Dict[str, Any],
    ) -> DeliveryResult:
        allow_sim = bool(config.get("allow_dev_simulation", True)) and (
            settings.APP_ENV.lower() not in {"production", "prod"}
        )
        masked = mask_phone_target(to_phone)
        if allow_sim:
            logger.info("SMS dev simulation for %s: %s", masked, body)
            return DeliveryResult(
                ok=True,
                delivery_status="simulated",
                channel="sms",
                provider=self.provider_name,
                latency_ms=1,
                message=f"SMS gateway not configured — code simulated in dev console for {masked}.",
            )
        return DeliveryResult(
            ok=False,
            delivery_status="failed",
            channel="sms",
            provider=self.provider_name,
            latency_ms=1,
            message="SMS delivery service is unavailable. Please use Authenticator App or Email verification.",
            error_code="SMS_NOT_CONFIGURED",
            error_detail="No live SMS provider (Twilio or Webhook) is configured or simulation is disabled.",
        )

    async def probe(
        self,
        *,
        to_phone: Optional[str],
        config: Dict[str, Any],
    ) -> Dict[str, Any]:
        return {
            "success": False,
            "provider": self.provider_name,
            "latency_ms": 0,
            "checks": {
                "config_valid": False,
                "endpoint_reachable": False,
                "auth_successful": False,
                "message_sent": False,
            },
            "message": "No external SMS provider configured (running in Dev Console mode).",
            "error_detail": "Select Twilio or Custom Webhook and supply valid credentials to send real SMS.",
        }


class SMSService:
    """Facade selecting the configured SMSProvider strategy."""

    _PROVIDERS: Dict[str, SMSProvider] = {
        "twilio": TwilioSMSProvider(),
        "webhook": WebhookSMSProvider(),
        "console": DevConsoleSMSProvider(),
    }

    @classmethod
    def resolve_provider(cls, config: Optional[Dict[str, Any]]) -> SMSProvider:
        cfg = config or {}
        if not cfg.get("enabled", False):
            return cls._PROVIDERS["console"]
        provider_key = str(cfg.get("provider") or "console").strip().lower()
        return cls._PROVIDERS.get(provider_key, cls._PROVIDERS["console"])

    @classmethod
    async def send_otp_sms(
        cls,
        *,
        to_phone: str,
        code: str,
        expires_minutes: int,
        config: Optional[Dict[str, Any]] = None,
    ) -> DeliveryResult:
        normalized = normalize_phone_number(to_phone)
        if not normalized:
            return DeliveryResult(
                ok=False,
                delivery_status="failed",
                channel="sms",
                provider="none",
                message="Invalid destination phone number.",
                error_code="SMS_INVALID_PHONE",
                error_detail="Phone number must contain 7 to 15 digits.",
            )

        cfg = config or {}
        if not cfg.get("enabled", False):
            # Explicitly distinguish disabled SMS service vs simulated dev console
            return await DevConsoleSMSProvider().send_sms(
                to_phone=normalized,
                body=f"{settings.APP_NAME} verification code: {code} (valid {expires_minutes} min)",
                config=cfg,
            )

        provider = cls.resolve_provider(cfg)
        body = f"Your {settings.APP_NAME} verification code is {code}. Expires in {expires_minutes} min."
        return await provider.send_sms(to_phone=normalized, body=body, config=cfg)

    @classmethod
    async def test_connection(
        cls,
        *,
        to_phone: Optional[str],
        config: Optional[Dict[str, Any]],
    ) -> Dict[str, Any]:
        cfg = config or {}
        provider_key = str(cfg.get("provider") or "console").strip().lower()
        provider = cls._PROVIDERS.get(provider_key, cls._PROVIDERS["console"])
        normalized = normalize_phone_number(to_phone) if to_phone else None
        if to_phone and not normalized:
            return {
                "success": False,
                "provider": provider.provider_name,
                "latency_ms": None,
                "checks": {
                    "config_valid": False,
                    "endpoint_reachable": False,
                    "auth_successful": False,
                    "message_sent": False,
                },
                "message": "Invalid destination phone number format.",
                "error_detail": "Provide a valid phone number including country code (e.g., +15551234567).",
            }
        return await provider.probe(to_phone=normalized, config=cfg)
