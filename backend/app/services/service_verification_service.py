import asyncio
import json
import logging
import re
import time
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

from sqlalchemy import case, desc, func, or_, select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.core.time_utils import ensure_utc, utc_now
from app.db.query_utils import escape_like
from app.models.service_log import ServiceDeliveryLog
from app.models.source_log import ExternalSourceLog

logger = logging.getLogger("anitrack.service_verification")

ALL_MONITORED_SERVICES: List[Dict[str, str]] = [
    # Core Runtime & Infrastructure
    {"service_type": "database", "label": "Primary Database", "category": "infrastructure", "channel": "database"},
    {"service_type": "redis_cache", "label": "Distributed Redis Cache", "category": "infrastructure", "channel": "cache"},
    {"service_type": "background_scheduler", "label": "Background Sync Scheduler", "category": "infrastructure", "channel": "worker"},
    {"service_type": "upstream_queue", "label": "Upstream Request Queue", "category": "infrastructure", "channel": "worker"},
    {"service_type": "media_storage", "label": "Media & Asset Storage", "category": "infrastructure", "channel": "storage"},
    # Authentication & Identity
    {"service_type": "email_smtp", "label": "Email OTP / SMTP", "category": "auth", "channel": "email"},
    {"service_type": "sms_gateway", "label": "SMS OTP Gateway", "category": "auth", "channel": "sms"},
    {"service_type": "oauth_google", "label": "Google OAuth 2.0", "category": "auth", "channel": "oauth"},
    {"service_type": "oauth_github", "label": "GitHub OAuth", "category": "auth", "channel": "oauth"},
    {"service_type": "oauth_discord", "label": "Discord OAuth", "category": "auth", "channel": "oauth"},
    {"service_type": "oauth_anilist", "label": "AniList OAuth 2.0", "category": "auth", "channel": "oauth"},
    # Webhooks & Broadcast
    {"service_type": "webhook_discord", "label": "Discord Webhook", "category": "webhooks", "channel": "webhook"},
    {"service_type": "webhook_telegram", "label": "Telegram Bot Webhook", "category": "webhooks", "channel": "webhook"},
    # External APIs & AI
    {"service_type": "llm_content_studio", "label": "AI Content Studio LLM", "category": "external_api", "channel": "ai"},
    {"service_type": "upstream_anilist", "label": "AniList GraphQL API", "category": "external_api", "channel": "sync"},
    {"service_type": "upstream_jikan", "label": "Jikan / MAL API", "category": "external_api", "channel": "sync"},
]


@dataclass(frozen=True)
class DeliveryResult:
    """Uniform outcome value object returned by Email, SMS, and probe services."""

    ok: bool
    delivery_status: str  # "sent" | "simulated" | "failed" | "verified"
    channel: str          # "email" | "sms" | "oauth" | "webhook"
    provider: str         # "smtp" | "twilio" | "webhook" | "console_dev" | ...
    latency_ms: Optional[int] = None
    message: str = ""
    error_code: Optional[str] = None
    error_detail: Optional[str] = None
    log_id: Optional[int] = None


@dataclass
class _ServiceDiagnosis:
    enabled: bool
    configured: bool
    provider: str
    running: bool
    health_state: str
    status_reason: str
    missing_config: List[str] = field(default_factory=list)
    action_hint: Optional[str] = None
    runtime_latency_ms: Optional[int] = None
    last_error_override: Optional[str] = None


def mask_email_target(email: Optional[str]) -> Optional[str]:
    if not email:
        return None
    raw = email.strip()
    if "@" not in raw:
        return "***"
    local, domain = raw.split("@", 1)
    if len(local) <= 1:
        masked_local = "*"
    elif len(local) == 2:
        masked_local = f"{local[0]}*"
    else:
        masked_local = f"{local[0]}***{local[-1]}"
    return f"{masked_local}@{domain}"


def mask_phone_target(phone: Optional[str]) -> Optional[str]:
    if not phone:
        return None
    digits = re.sub(r"\D", "", phone)
    if len(digits) <= 4:
        return "*" * max(1, len(digits))
    return ("*" * (len(digits) - 4)) + digits[-4:]


def _resolve_health_from_logs(
    *,
    enabled: bool,
    configured: bool,
    latest: Optional[ServiceDeliveryLog],
    count_fail: int,
    success_rate: float,
    disabled_reason: str,
    unconfigured_reason: str,
    healthy_reason: str,
    action_hint: Optional[str] = None,
    missing_config: Optional[List[str]] = None,
    provider: str = "unknown",
) -> _ServiceDiagnosis:
    """Shared state resolver for configuration-driven services backed by ServiceDeliveryLog."""
    if not enabled:
        return _ServiceDiagnosis(
            enabled=False,
            configured=configured,
            provider=provider,
            running=False,
            health_state="disabled",
            status_reason=disabled_reason,
            missing_config=missing_config or [],
            action_hint=action_hint,
        )
    if not configured:
        return _ServiceDiagnosis(
            enabled=True,
            configured=False,
            provider=provider,
            running=False,
            health_state="unconfigured",
            status_reason=unconfigured_reason,
            missing_config=missing_config or [],
            action_hint=action_hint,
        )
    if latest and latest.status in {"failed", "blocked"}:
        detail = latest.error_detail or latest.error_code or f"Last {latest.operation} returned '{latest.status}'."
        return _ServiceDiagnosis(
            enabled=True,
            configured=True,
            provider=provider,
            running=False,
            health_state="failing",
            status_reason=f"Error: {detail}",
            action_hint=action_hint,
            last_error_override=detail,
        )
    if count_fail > 0 and success_rate < 90.0:
        return _ServiceDiagnosis(
            enabled=True,
            configured=True,
            provider=provider,
            running=True,
            health_state="degraded",
            status_reason=f"Degraded: {count_fail} recent delivery failure(s) ({success_rate}% 24h success rate).",
            action_hint=action_hint,
        )
    return _ServiceDiagnosis(
        enabled=True,
        configured=True,
        provider=provider,
        running=True,
        health_state="healthy",
        status_reason=healthy_reason,
        action_hint=action_hint,
    )


class ServiceVerificationService:
    """Centralized delivery telemetry logger, runtime diagnostics, and health verifier."""

    @staticmethod
    async def record_event(
        db: AsyncSession,
        *,
        service_type: str,
        operation: str,
        provider: str,
        status: str,
        user_id: Optional[int] = None,
        target_masked: Optional[str] = None,
        latency_ms: Optional[int] = None,
        error_code: Optional[str] = None,
        error_detail: Optional[str] = None,
        metadata: Optional[Dict[str, Any]] = None,
        commit: bool = True,
    ) -> Optional[int]:
        try:
            row = ServiceDeliveryLog(
                service_type=service_type[:40],
                operation=operation[:60],
                provider=provider[:40],
                status=status[:24],
                user_id=user_id,
                target_masked=target_masked[:160] if target_masked else None,
                latency_ms=latency_ms,
                error_code=error_code[:64] if error_code else None,
                error_detail=error_detail[:500] if error_detail else None,
                metadata_json=json.dumps(metadata) if metadata else None,
                created_at=utc_now(),
            )
            db.add(row)
            if commit:
                await db.commit()
                await db.refresh(row)
            else:
                await db.flush()
            return row.id
        except Exception as exc:
            logger.warning("Failed persisting ServiceDeliveryLog (%s/%s): %s", service_type, operation, exc)
            try:
                await db.rollback()
            except Exception:
                pass
            return None

    @staticmethod
    async def _diagnose_infrastructure(
        service_type: str,
        db: AsyncSession,
        *,
        redis_cfg: Dict[str, Any],
        storage_cfg: Dict[str, Any],
        latest: Optional[ServiceDeliveryLog],
    ) -> _ServiceDiagnosis:
        if service_type == "database":
            t0 = time.perf_counter()
            dialect = db.bind.dialect.name if db.bind is not None else "sqlite"
            try:
                await db.execute(text("SELECT 1"))
                latency_ms = max(1, int((time.perf_counter() - t0) * 1000))
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider=dialect,
                    running=True,
                    health_state="healthy",
                    status_reason=f"Running: Primary {dialect} database responded to health query in {latency_ms} ms.",
                    runtime_latency_ms=latency_ms,
                )
            except Exception as exc:
                err = str(exc)[:300]
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider=dialect,
                    running=False,
                    health_state="failing",
                    status_reason=f"Error: Database connectivity check failed ({err}).",
                    action_hint="Inspect database file permissions, lock contention, or DATABASE_URL credentials.",
                    last_error_override=err,
                )

        if service_type == "redis_cache":
            from app.core.cache import cache_service

            enabled = bool(redis_cfg.get("enabled", False))
            redis_url = (redis_cfg.get("redis_url") or settings.REDIS_URL or "").strip()
            configured = bool(redis_url)
            if not enabled:
                return _ServiceDiagnosis(
                    enabled=False,
                    configured=configured,
                    provider="memory_fallback",
                    running=False,
                    health_state="disabled",
                    status_reason="Disabled: Distributed Redis cache is disabled; using process-local memory cache.",
                    action_hint="Enable Redis in System Settings > Redis & Cache if scaling across workers.",
                )
            if not configured:
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=False,
                    provider="memory_fallback",
                    running=False,
                    health_state="unconfigured",
                    status_reason="Not configured: Redis connection URL is empty (process-local memory cache fallback active).",
                    missing_config=["redis_url"],
                    action_hint="Set Redis connection URL in System Settings > Redis & Cache.",
                )
            t0 = time.perf_counter()
            connected = await cache_service.is_connected()
            latency_ms = max(1, int((time.perf_counter() - t0) * 1000))
            if connected:
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider="redis",
                    running=True,
                    health_state="healthy",
                    status_reason=f"Running: Distributed Redis server answered PING in {latency_ms} ms.",
                    runtime_latency_ms=latency_ms,
                )
            err_msg = (
                latest.error_detail
                if latest and latest.status in {"failed", "blocked"} and latest.error_detail
                else "Configured Redis server could not be reached; falling back to local memory cache."
            )
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider="memory_fallback",
                running=False,
                health_state="failing",
                status_reason=f"Connection error: {err_msg}",
                action_hint="Verify Redis daemon is running and check URL/password in System Settings > Redis & Cache.",
                last_error_override=err_msg,
            )

        if service_type == "background_scheduler":
            from app.services.sync.scheduler import scheduler

            in_process_enabled = bool(settings.ENABLE_IN_PROCESS_SCHEDULER)
            is_running = bool(scheduler.running)
            if is_running:
                jobs = scheduler.get_jobs()
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider="apscheduler",
                    running=True,
                    health_state="healthy",
                    status_reason=f"Running: Background scheduler active with {len(jobs)} registered sync/dispatch job(s).",
                )
            if not in_process_enabled:
                return _ServiceDiagnosis(
                    enabled=False,
                    configured=True,
                    provider="apscheduler",
                    running=False,
                    health_state="disabled",
                    status_reason="Disabled: In-process scheduler is turned off via ENABLE_IN_PROCESS_SCHEDULER=false.",
                    action_hint="Enable ENABLE_IN_PROCESS_SCHEDULER or run dedicated scheduler worker.",
                )
            if settings.APP_ENV == "test":
                return _ServiceDiagnosis(
                    enabled=False,
                    configured=True,
                    provider="apscheduler",
                    running=False,
                    health_state="disabled",
                    status_reason="Standby: Background scheduler does not auto-start in APP_ENV=test.",
                )
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider="apscheduler",
                running=False,
                health_state="failing",
                status_reason="Stopped: Background sync scheduler is not running in the current process.",
                action_hint="Restart the backend server or inspect startup logs for scheduler initialization errors.",
                last_error_override="APScheduler state is stopped.",
            )

        if service_type == "upstream_queue":
            from app.services.sync.request_manager import upstream_request_manager

            is_running = bool(getattr(upstream_request_manager, "_is_running", False))
            workers = getattr(upstream_request_manager, "_workers", {}) or {}
            alive_workers = sum(1 for task in workers.values() if not task.done())
            crashed = [name for name, task in workers.items() if task.done() and not task.cancelled()]
            metrics = upstream_request_manager.get_metrics()
            total_queued = sum(int(m.get("queue_depth", 0) or 0) for m in metrics.values())

            if is_running and not crashed and alive_workers > 0:
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider="asyncio_workers",
                    running=True,
                    health_state="healthy",
                    status_reason=f"Running: {alive_workers} upstream dispatcher worker(s) online ({total_queued} queued request(s)).",
                )
            if crashed:
                err = f"Worker task(s) exited unexpectedly: {', '.join(crashed)}"
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider="asyncio_workers",
                    running=False,
                    health_state="failing",
                    status_reason=f"Error: {err}",
                    action_hint="Restart the backend process to respawn upstream dispatcher workers.",
                    last_error_override=err,
                )
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider="asyncio_workers",
                running=False,
                health_state="failing" if settings.APP_ENV != "test" else "disabled",
                status_reason="Stopped: Upstream priority request queue workers are not running.",
                action_hint="Ensure FastAPI lifespan startup ran cleanly without blocking startup hooks.",
                last_error_override="Upstream request queue workers stopped." if settings.APP_ENV != "test" else None,
            )

        # media_storage
        enabled = bool(storage_cfg.get("enabled", False))
        provider = str(storage_cfg.get("provider") or "r2").strip().lower()
        if not enabled:
            return _ServiceDiagnosis(
                enabled=False,
                configured=False,
                provider="local_disk",
                running=False,
                health_state="disabled",
                status_reason="Disabled: Cloud object storage (R2/S3) is disabled; serving assets from local /media storage.",
                action_hint="Enable Cloudflare R2 or S3 in System Settings > Storage & Cache for CDN hosting.",
            )

        missing: List[str] = []
        if provider in {"r2", "s3"}:
            if not (storage_cfg.get("bucket_name") or "").strip():
                missing.append("bucket_name")
            if not (storage_cfg.get("access_key_id") or "").strip():
                missing.append("access_key_id")
            if not (storage_cfg.get("secret_access_key") or "").strip():
                missing.append("secret_access_key")
            if provider == "r2" and not (storage_cfg.get("account_id") or "").strip() and not (storage_cfg.get("endpoint_url") or "").strip():
                missing.append("account_id or endpoint_url")
            elif provider == "s3" and not (storage_cfg.get("endpoint_url") or "").strip() and not (storage_cfg.get("region") or "").strip():
                missing.append("endpoint_url or region")

        if missing:
            return _ServiceDiagnosis(
                enabled=True,
                configured=False,
                provider=provider,
                running=False,
                health_state="unconfigured",
                status_reason=f"Not configured: Missing storage credential(s): {', '.join(missing)}.",
                missing_config=missing,
                action_hint="Complete object storage credentials in System Settings > Storage & Cache.",
            )

        last_status = str(storage_cfg.get("last_test_status") or "").lower()
        last_msg = storage_cfg.get("last_test_message")
        last_tested_raw = storage_cfg.get("last_tested_at")
        last_tested_at: Optional[datetime] = None
        if isinstance(last_tested_raw, str) and last_tested_raw.strip():
            try:
                last_tested_at = ensure_utc(datetime.fromisoformat(last_tested_raw.strip().replace("Z", "+00:00")))
            except ValueError:
                last_tested_at = None

        latest_is_failed = bool(latest and latest.status in {"failed", "blocked"})
        config_test_is_newer_success = bool(
            last_status == "success"
            and last_tested_at is not None
            and (latest is None or latest.created_at is None or last_tested_at >= ensure_utc(latest.created_at))
        )

        if last_status in {"error", "failed"} or (latest_is_failed and not config_test_is_newer_success):
            err = (latest.error_detail if latest_is_failed and latest and latest.error_detail else None) or last_msg or "Storage connection probe failed."
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider=provider,
                running=False,
                health_state="failing",
                status_reason=f"Error: {err}",
                action_hint="Re-test storage permissions and endpoint in System Settings > Storage & Cache.",
                last_error_override=err,
            )

        healthy_reason = (
            "Running: Local disk media storage (/media/cached) active and writable."
            if provider == "local"
            else f"Running: {provider.upper()} object storage bucket configured ({storage_cfg.get('bucket_name')})."
        )
        return _ServiceDiagnosis(
            enabled=True,
            configured=True,
            provider=provider,
            running=True,
            health_state="healthy",
            status_reason=healthy_reason,
            runtime_latency_ms=storage_cfg.get("last_test_latency_ms"),
        )

    @staticmethod
    async def _diagnose_auth_or_webhook(
        service_type: str,
        *,
        email_cfg: Dict[str, Any],
        sms_cfg: Dict[str, Any],
        oauth_cfg: Dict[str, Any],
        webhook_cfg: Dict[str, str],
        latest: Optional[ServiceDeliveryLog],
        count_fail: int,
        success_rate: float,
    ) -> _ServiceDiagnosis:
        if service_type == "email_smtp":
            enabled = bool(email_cfg.get("otp_enabled", True))
            smtp_host = (email_cfg.get("smtp_host") or "").strip()
            smtp_from = (email_cfg.get("smtp_from_email") or "").strip()
            missing = [k for k, v in [("smtp_host", smtp_host), ("smtp_from_email", smtp_from)] if not v]
            configured = bool(smtp_host)
            sim = bool(email_cfg.get("allow_dev_simulation", False))
            unconf_msg = (
                "Not configured: SMTP host is empty (email OTPs are using console simulation fallback)."
                if sim
                else "Not configured: SMTP host is empty and dev simulation is off — outgoing emails will fail."
            )
            return _resolve_health_from_logs(
                enabled=enabled,
                configured=configured,
                latest=latest,
                count_fail=count_fail,
                success_rate=success_rate,
                provider="smtp" if configured else "console_dev",
                disabled_reason="Disabled: Email OTP verification is turned off in Auth & SMS settings.",
                unconfigured_reason=unconf_msg,
                healthy_reason=f"Running: SMTP relay ({smtp_host}:{email_cfg.get('smtp_port', 587)}) active.",
                missing_config=missing,
                action_hint="Configure SMTP host, port, and sender address in System Settings > Auth & SMS.",
            )

        if service_type == "sms_gateway":
            enabled = bool(sms_cfg.get("enabled", False))
            provider = (sms_cfg.get("provider") or "console").strip().lower()
            missing: List[str] = []
            if provider == "twilio":
                if not (sms_cfg.get("twilio_account_sid") or "").strip():
                    missing.append("twilio_account_sid")
                if not (sms_cfg.get("twilio_auth_token") or "").strip():
                    missing.append("twilio_auth_token")
                if not (sms_cfg.get("twilio_from_number") or "").strip():
                    missing.append("twilio_from_number")
                configured = len(missing) == 0
                unconf_msg = f"Not configured: Missing Twilio setting(s): {', '.join(missing)}."
            elif provider == "webhook":
                if not (sms_cfg.get("webhook_url") or "").strip():
                    missing.append("webhook_url")
                configured = len(missing) == 0
                unconf_msg = "Not configured: SMS HTTP webhook URL is empty."
            else:
                configured = False
                missing.append("sms_provider (twilio or webhook)")
                sim = bool(sms_cfg.get("allow_dev_simulation", False))
                unconf_msg = (
                    "Not configured: Provider is set to 'console' simulation; no external SMS carrier configured."
                    if sim
                    else "Not configured: No external SMS provider (Twilio/Webhook) configured — SMS sends fail strictly."
                )
            return _resolve_health_from_logs(
                enabled=enabled,
                configured=configured,
                latest=latest,
                count_fail=count_fail,
                success_rate=success_rate,
                provider=provider,
                disabled_reason="Disabled: SMS OTP login and phone verification are disabled.",
                unconfigured_reason=unconf_msg,
                healthy_reason=f"Running: SMS gateway configured using '{provider}' provider.",
                missing_config=missing,
                action_hint="Configure Twilio or Webhook SMS provider in System Settings > Auth & SMS.",
            )

        if service_type in {"oauth_google", "oauth_github", "oauth_discord", "oauth_anilist"}:
            provider = service_type.removeprefix("oauth_")
            enabled = bool(oauth_cfg.get(f"{provider}_enabled", False))
            missing: List[str] = []
            if not (oauth_cfg.get(f"{provider}_client_id") or "").strip():
                missing.append(f"{provider}_client_id")
            if provider in {"github", "discord", "anilist"} and not (oauth_cfg.get(f"{provider}_client_secret") or "").strip():
                missing.append(f"{provider}_client_secret")
            configured = len(missing) == 0
            label = "AniList" if provider == "anilist" else provider.capitalize()
            return _resolve_health_from_logs(
                enabled=enabled,
                configured=configured,
                latest=latest,
                count_fail=count_fail,
                success_rate=success_rate,
                provider=provider,
                disabled_reason=f"Disabled: {label} OAuth sign-in toggle is turned off.",
                unconfigured_reason=f"Not configured: Missing {label} OAuth field(s): {', '.join(missing)}.",
                healthy_reason=f"Running: {label} OAuth credentials configured and ready.",
                missing_config=missing,
                action_hint=f"Enter {label} OAuth credentials in System Settings > Auth & SMS.",
            )

        if service_type == "webhook_discord":
            url = (webhook_cfg.get("discord_webhook_url") or "").strip()
            return _resolve_health_from_logs(
                enabled=bool(url),
                configured=bool(url),
                latest=latest,
                count_fail=count_fail,
                success_rate=success_rate,
                provider="discord",
                disabled_reason="Not configured: Discord broadcast webhook URL is not set.",
                unconfigured_reason="Not configured: Discord broadcast webhook URL is not set.",
                healthy_reason="Running: Discord webhook URL configured.",
                missing_config=[] if url else ["discord_webhook_url"],
                action_hint="Add Discord Webhook URL in System Settings > Webhooks.",
            )

        # webhook_telegram
        token = (webhook_cfg.get("telegram_bot_token") or "").strip()
        chan = (webhook_cfg.get("telegram_channel_id") or "").strip()
        missing = [k for k, v in [("telegram_bot_token", token), ("telegram_channel_id", chan)] if not v]
        has_tg = len(missing) == 0
        return _resolve_health_from_logs(
            enabled=has_tg,
            configured=has_tg,
            latest=latest,
            count_fail=count_fail,
            success_rate=success_rate,
            provider="telegram",
            disabled_reason=f"Not configured: Missing {', '.join(missing) or 'Telegram config'}.",
            unconfigured_reason=f"Not configured: Missing Telegram setting(s): {', '.join(missing)}.",
            healthy_reason="Running: Telegram bot webhook configured.",
            missing_config=missing,
            action_hint="Configure Telegram bot token and channel ID in System Settings > Webhooks.",
        )

    @staticmethod
    async def _diagnose_external_or_ai(
        service_type: str,
        db: AsyncSession,
        *,
        llm_cfg: Dict[str, Any],
        latest: Optional[ServiceDeliveryLog],
        count_fail: int,
        success_rate: float,
    ) -> _ServiceDiagnosis:
        if service_type == "llm_content_studio":
            from app.services.content_studio.llm_client import default_llm_client

            provider = str(llm_cfg.get("llm_provider") or default_llm_client.config.provider or "ollama").strip().lower()
            endpoint = (
                llm_cfg.get("llm_endpoint")
                or llm_cfg.get("ollama_endpoint")
                or default_llm_client.config.endpoint
                or ""
            ).strip()
            api_key = (llm_cfg.get("llm_api_key") or default_llm_client.config.api_key or "").strip()
            model = (llm_cfg.get("llm_model") or default_llm_client.config.model or "").strip()

            if provider == "fallback":
                return _ServiceDiagnosis(
                    enabled=False,
                    configured=False,
                    provider="fallback",
                    running=False,
                    health_state="disabled",
                    status_reason="Disabled: AI Content Studio is set to deterministic template fallback.",
                    action_hint="Select Ollama, Gemini, OpenAI, or Anthropic in Content Studio > Settings.",
                )

            missing: List[str] = []
            if provider in {"gemini", "openai", "anthropic"} and not api_key:
                missing.append("llm_api_key")
            elif provider == "openai_compatible" and not endpoint:
                missing.append("llm_endpoint")

            configured = len(missing) == 0
            ep_display = endpoint or ("http://localhost:11434" if provider == "ollama" else f"{provider} API")
            healthy_msg = f"Running: {provider} LLM ready ({model or 'auto-model'} @ {ep_display})."
            if provider == "ollama" and latest is None:
                healthy_msg = f"Configured: Ollama ({ep_display}) — click 'Run Live Check' to verify local model daemon."

            if provider == "ollama" and latest is not None and latest.status in {"failed", "blocked"}:
                err = latest.error_detail or latest.error_code or "Ollama endpoint unreachable"
                return _ServiceDiagnosis(
                    enabled=True,
                    configured=True,
                    provider=provider,
                    running=False,
                    health_state="degraded",
                    status_reason=f"Fallback active: Ollama offline ({err}) — Content Studio is using the built-in template engine.",
                    action_hint="Start local Ollama on http://localhost:11434 or switch Content Studio > Settings to Template Fallback or Gemini.",
                    last_error_override=err,
                )

            return _resolve_health_from_logs(
                enabled=True,
                configured=configured,
                latest=latest,
                count_fail=count_fail,
                success_rate=success_rate,
                provider=provider,
                disabled_reason="Disabled: Content Studio LLM disabled.",
                unconfigured_reason=f"Not configured: Missing {provider} field(s): {', '.join(missing)}. Content Studio falls back to static templates.",
                healthy_reason=healthy_msg,
                missing_config=missing,
                action_hint="Verify LLM endpoint, model, or API key in Content Studio > Settings.",
            )

        # upstream_anilist / upstream_jikan
        source = service_type.removeprefix("upstream_")
        from app.services.sync.http_pool import http_pool
        from app.services.sync.request_manager import upstream_request_manager

        breaker = http_pool.breaker(source)
        breaker_state = breaker.state
        metrics = upstream_request_manager.get_metrics().get(source, {})
        is_paused = bool(metrics.get("is_paused", False))
        paused_s = float(metrics.get("paused_remaining_s", 0.0) or 0.0)

        window_start = utc_now() - timedelta(hours=24)
        recent_source_err = (
            await db.execute(
                select(ExternalSourceLog)
                .where(
                    ExternalSourceLog.source == source,
                    ExternalSourceLog.created_at >= window_start,
                    ExternalSourceLog.status.in_(["FAILED", "RATE_LIMITED", "TIMEOUT"]),
                )
                .order_by(desc(ExternalSourceLog.created_at), desc(ExternalSourceLog.id))
                .limit(1)
            )
        ).scalar_one_or_none()

        label = "AniList GraphQL" if source == "anilist" else "Jikan / MAL"
        if breaker_state == "OPEN":
            err = f"Circuit breaker OPEN for {label} after repeated upstream errors/429s."
            if recent_source_err and recent_source_err.error_message:
                err = f"{err} Last error: {recent_source_err.error_message}"
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider=source,
                running=False,
                health_state="failing",
                status_reason=f"Error: {err}",
                action_hint="Inspect Sync & Backups > External Sources or reset circuit breaker.",
                last_error_override=err,
            )
        if is_paused:
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider=source,
                running=True,
                health_state="degraded",
                status_reason=f"Rate-limited: {label} cooldown active ({paused_s}s remaining).",
                action_hint="Wait for rate-limit window reset before large batch syncs.",
                last_error_override=recent_source_err.error_message if recent_source_err else None,
            )
        if latest and latest.status in {"failed", "blocked"}:
            err = latest.error_detail or latest.error_code or f"{label} health probe failed."
            return _ServiceDiagnosis(
                enabled=True,
                configured=True,
                provider=source,
                running=False,
                health_state="failing",
                status_reason=f"Error: {err}",
                action_hint="Check network egress or upstream API availability.",
                last_error_override=err,
            )
        return _ServiceDiagnosis(
            enabled=True,
            configured=True,
            provider=source,
            running=True,
            health_state="healthy",
            status_reason=f"Running: {label} circuit breaker CLOSED (RPM target {int(metrics.get('target_rpm', 0) or 0)}).",
        )

    @staticmethod
    async def get_overview(
        db: AsyncSession,
        *,
        hours: int = 24,
        email_cfg: Dict[str, Any],
        sms_cfg: Dict[str, Any],
        oauth_cfg: Dict[str, Any],
        webhook_cfg: Dict[str, str],
        redis_cfg: Optional[Dict[str, Any]] = None,
        storage_cfg: Optional[Dict[str, Any]] = None,
        llm_cfg: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        window_start = utc_now() - timedelta(hours=max(1, hours))

        agg_stmt = (
            select(
                ServiceDeliveryLog.service_type,
                func.count(ServiceDeliveryLog.id).label("total"),
                func.sum(
                    case((ServiceDeliveryLog.status.in_(["sent", "verified"]), 1), else_=0)
                ).label("succeeded"),
                func.sum(case((ServiceDeliveryLog.status == "simulated", 1), else_=0)).label("simulated"),
                func.sum(case((ServiceDeliveryLog.status.in_(["failed", "blocked"]), 1), else_=0)).label("failed"),
                func.avg(ServiceDeliveryLog.latency_ms).label("avg_latency"),
            )
            .where(ServiceDeliveryLog.created_at >= window_start)
            .group_by(ServiceDeliveryLog.service_type)
        )
        agg_rows = {
            row.service_type: row
            for row in (await db.execute(agg_stmt)).all()
        }

        latest_rows: Dict[str, ServiceDeliveryLog] = {}
        for meta in ALL_MONITORED_SERVICES:
            st = meta["service_type"]
            last_row = (
                await db.execute(
                    select(ServiceDeliveryLog)
                    .where(ServiceDeliveryLog.service_type == st)
                    .order_by(desc(ServiceDeliveryLog.created_at), desc(ServiceDeliveryLog.id))
                    .limit(1)
                )
            ).scalar_one_or_none()
            if last_row:
                latest_rows[st] = last_row

        services: List[Dict[str, Any]] = []
        total_events = 0
        total_failed = 0
        healthy_count = 0
        running_count = 0
        unconfigured_count = 0
        failing_count = 0
        disabled_count = 0

        resolved_redis_cfg = redis_cfg or {}
        resolved_storage_cfg = storage_cfg or {}
        resolved_llm_cfg = llm_cfg or {}

        for meta in ALL_MONITORED_SERVICES:
            st = meta["service_type"]
            cat = meta["category"]
            agg = agg_rows.get(st)
            latest = latest_rows.get(st)

            count_total = int(agg.total or 0) if agg else 0
            count_ok = int(agg.succeeded or 0) if agg else 0
            count_sim = int(agg.simulated or 0) if agg else 0
            count_fail = int(agg.failed or 0) if agg else 0
            avg_lat = int(round(agg.avg_latency)) if agg and agg.avg_latency is not None else None
            total_events += count_total
            total_failed += count_fail

            deliverable_attempts = count_ok + count_fail
            default_ok_rate = 100.0
            if deliverable_attempts > 0:
                success_rate = round((count_ok / deliverable_attempts) * 100, 1)
            else:
                success_rate = default_ok_rate

            if cat == "infrastructure":
                diag = await ServiceVerificationService._diagnose_infrastructure(
                    st,
                    db,
                    redis_cfg=resolved_redis_cfg,
                    storage_cfg=resolved_storage_cfg,
                    latest=latest,
                )
            elif cat in {"auth", "webhooks"}:
                diag = await ServiceVerificationService._diagnose_auth_or_webhook(
                    st,
                    email_cfg=email_cfg,
                    sms_cfg=sms_cfg,
                    oauth_cfg=oauth_cfg,
                    webhook_cfg=webhook_cfg,
                    latest=latest,
                    count_fail=count_fail,
                    success_rate=success_rate,
                )
            else:
                diag = await ServiceVerificationService._diagnose_external_or_ai(
                    st,
                    db,
                    llm_cfg=resolved_llm_cfg,
                    latest=latest,
                    count_fail=count_fail,
                    success_rate=success_rate,
                )

            if deliverable_attempts == 0 and not (diag.enabled and diag.configured):
                success_rate = 0.0

            if diag.health_state == "healthy":
                healthy_count += 1
            elif diag.health_state == "unconfigured":
                unconfigured_count += 1
            elif diag.health_state == "disabled":
                disabled_count += 1
            elif diag.health_state in {"failing", "degraded"}:
                failing_count += 1

            if diag.running:
                running_count += 1

            effective_lat = avg_lat if avg_lat is not None else diag.runtime_latency_ms
            effective_last_err = (
                diag.last_error_override
                or (latest.error_detail if latest and latest.status in {"failed", "blocked"} else None)
            )

            services.append(
                {
                    "service_type": st,
                    "label": meta["label"],
                    "category": cat,
                    "channel": meta["channel"],
                    "provider": diag.provider,
                    "enabled": diag.enabled,
                    "configured": diag.configured,
                    "running": diag.running,
                    "health_state": diag.health_state,
                    "status_reason": diag.status_reason,
                    "missing_config": diag.missing_config,
                    "action_hint": diag.action_hint,
                    "total_24h": count_total,
                    "succeeded_24h": count_ok,
                    "simulated_24h": count_sim,
                    "failed_24h": count_fail,
                    "success_rate": success_rate,
                    "avg_latency_ms": effective_lat,
                    "last_status": latest.status if latest else None,
                    "last_checked_at": latest.created_at if latest else None,
                    "last_error": effective_last_err,
                }
            )

        return {
            "window_hours": hours,
            "total_events_24h": total_events,
            "total_failures_24h": total_failed,
            "healthy_services": healthy_count,
            "running_services": running_count,
            "unconfigured_services": unconfigured_count,
            "failing_services": failing_count,
            "disabled_services": disabled_count,
            "total_services": len(ALL_MONITORED_SERVICES),
            "services": services,
        }

    @staticmethod
    async def run_live_checks(
        db: AsyncSession,
        *,
        actor_id: Optional[int],
        email_cfg: Dict[str, Any],
        sms_cfg: Dict[str, Any],
        oauth_cfg: Dict[str, Any],
        webhook_cfg: Dict[str, str],
        redis_cfg: Dict[str, Any],
        storage_cfg: Dict[str, Any],
        llm_cfg: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Run active health probes across runtime services and persist results to ServiceDeliveryLog."""
        probed = 0
        failed = 0

        # 1. Database ping
        probed += 1
        t0 = time.perf_counter()
        dialect = db.bind.dialect.name if db.bind is not None else "sqlite"
        try:
            await db.execute(text("SELECT 1"))
            lat = max(1, int((time.perf_counter() - t0) * 1000))
            await ServiceVerificationService.record_event(
                db,
                service_type="database",
                operation="live_check",
                provider=dialect,
                status="verified",
                user_id=actor_id,
                target_masked=dialect,
                latency_ms=lat,
            )
        except Exception as exc:
            failed += 1
            await ServiceVerificationService.record_event(
                db,
                service_type="database",
                operation="live_check",
                provider=dialect,
                status="failed",
                user_id=actor_id,
                target_masked=dialect,
                error_code="DB_UNREACHABLE",
                error_detail=str(exc)[:300],
            )

        # 2. Redis ping if configured & enabled
        if bool(redis_cfg.get("enabled")) and (redis_cfg.get("redis_url") or settings.REDIS_URL or "").strip():
            from app.core.cache import cache_service

            probed += 1
            url = (redis_cfg.get("redis_url") or settings.REDIS_URL or "").strip()
            res = await cache_service.test_connection(url)
            ok = bool(res.get("success"))
            if not ok:
                failed += 1
            await ServiceVerificationService.record_event(
                db,
                service_type="redis_cache",
                operation="live_check",
                provider="redis",
                status="verified" if ok else "failed",
                user_id=actor_id,
                target_masked="redis_cluster",
                latency_ms=res.get("latency_ms"),
                error_code=None if ok else "REDIS_CONNECT_FAILED",
                error_detail=res.get("error_detail") or (None if ok else res.get("message")),
            )

        # 3. Storage test if enabled (supports local filesystem or S3/R2 bucket)
        storage_provider_name = str(storage_cfg.get("provider") or "r2").strip().lower()
        has_storage_target = storage_provider_name == "local" or bool((storage_cfg.get("bucket_name") or "").strip())
        if bool(storage_cfg.get("enabled")) and has_storage_target:
            from app.services.storage import create_storage_provider

            probed += 1
            t0 = time.perf_counter()
            target_label = (
                "local_disk"
                if storage_provider_name == "local"
                else str(storage_cfg.get("bucket_name") or storage_provider_name)
            )
            try:
                provider = create_storage_provider(storage_cfg)
                test_result = await asyncio.to_thread(provider.test_connection)
                ok_storage = bool(test_result.success)
                lat = test_result.latency_ms if test_result.latency_ms is not None else max(1, int((time.perf_counter() - t0) * 1000))
                err_msg = test_result.error_detail or test_result.message
                if not ok_storage:
                    failed += 1
                await ServiceVerificationService.record_event(
                    db,
                    service_type="media_storage",
                    operation="live_check",
                    provider=storage_provider_name,
                    status="verified" if ok_storage else "failed",
                    user_id=actor_id,
                    target_masked=target_label,
                    latency_ms=lat,
                    error_code=None if ok_storage else "STORAGE_CHECK_FAILED",
                    error_detail=None if ok_storage else str(err_msg)[:300],
                )
            except Exception as exc:
                failed += 1
                await ServiceVerificationService.record_event(
                    db,
                    service_type="media_storage",
                    operation="live_check",
                    provider=storage_provider_name,
                    status="failed",
                    user_id=actor_id,
                    target_masked=target_label,
                    error_code="STORAGE_CHECK_ERROR",
                    error_detail=str(exc)[:300],
                )

        # 4. Content Studio LLM probe (when not fallback and not in offline test unless mocked)
        llm_provider = str(llm_cfg.get("llm_provider") or "ollama").strip().lower()
        if llm_provider != "fallback":
            from app.services.content_studio.llm_client import LLMConfig, default_llm_client

            probed += 1
            endpoint = (llm_cfg.get("llm_endpoint") or llm_cfg.get("ollama_endpoint") or "").strip() or None
            api_key = (llm_cfg.get("llm_api_key") or "").strip() or default_llm_client.config.api_key
            model = (llm_cfg.get("llm_model") or "").strip()
            temp_cfg = LLMConfig(provider=llm_provider, endpoint=endpoint, api_key=api_key, model=model)
            res = await default_llm_client.test_connection(temp_cfg)
            ok_llm = bool(res.get("success"))
            if not ok_llm:
                failed += 1
            await ServiceVerificationService.record_event(
                db,
                service_type="llm_content_studio",
                operation="live_check",
                provider=llm_provider,
                status="verified" if ok_llm else "failed",
                user_id=actor_id,
                target_masked=endpoint or llm_provider,
                latency_ms=res.get("latency_ms"),
                error_code=None if ok_llm else "LLM_UNREACHABLE",
                error_detail=res.get("error_detail") or (None if ok_llm else res.get("message")),
            )

        # 5. Enabled OAuth discovery probes
        from app.auth.oauth import probe_oauth_provider

        for oauth_provider in ("google", "github", "discord"):
            if bool(oauth_cfg.get(f"{oauth_provider}_enabled")):
                probed += 1
                res = await probe_oauth_provider(oauth_provider, oauth_cfg)
                ok_oauth = bool(res.get("success"))
                if not ok_oauth:
                    failed += 1
                await ServiceVerificationService.record_event(
                    db,
                    service_type=f"oauth_{oauth_provider}",
                    operation="live_check",
                    provider=oauth_provider,
                    status="verified" if ok_oauth else "failed",
                    user_id=actor_id,
                    target_masked=f"{oauth_provider}_oauth_app",
                    latency_ms=res.get("latency_ms"),
                    error_code=None if ok_oauth else "OAUTH_PROBE_FAILED",
                    error_detail=res.get("error_detail") or (None if ok_oauth else res.get("message")),
                )

        # 6. SMS credential verification when enabled
        if bool(sms_cfg.get("enabled")):
            from app.services.sms_service import SMSService

            probed += 1
            res = await SMSService.test_connection(to_phone=None, config=sms_cfg)
            ok_sms = bool(res.get("success"))
            if not ok_sms:
                failed += 1
            await ServiceVerificationService.record_event(
                db,
                service_type="sms_gateway",
                operation="live_check",
                provider=res.get("provider") or "console",
                status="verified" if ok_sms else "failed",
                user_id=actor_id,
                target_masked="credential_check",
                latency_ms=res.get("latency_ms"),
                error_code=None if ok_sms else "SMS_CREDENTIAL_CHECK_FAILED",
                error_detail=res.get("error_detail") or (None if ok_sms else res.get("message")),
            )

        overview = await ServiceVerificationService.get_overview(
            db,
            hours=24,
            email_cfg=email_cfg,
            sms_cfg=sms_cfg,
            oauth_cfg=oauth_cfg,
            webhook_cfg=webhook_cfg,
            redis_cfg=redis_cfg,
            storage_cfg=storage_cfg,
            llm_cfg=llm_cfg,
        )
        return {
            "checked_at": utc_now(),
            "probed_count": probed,
            "failed_probes": failed,
            "overview": overview,
        }

    @staticmethod
    async def list_logs(
        db: AsyncSession,
        *,
        service_type: Optional[str] = None,
        status_filter: Optional[str] = None,
        search: Optional[str] = None,
        page: int = 1,
        per_page: int = 25,
    ) -> Dict[str, Any]:
        filters = []
        if service_type and service_type.strip() and service_type != "all":
            filters.append(ServiceDeliveryLog.service_type == service_type.strip())
        if status_filter and status_filter.strip() and status_filter != "all":
            filters.append(ServiceDeliveryLog.status == status_filter.strip())
        if search and search.strip():
            term = f"%{escape_like(search.strip())}%"
            filters.append(
                or_(
                    ServiceDeliveryLog.operation.ilike(term, escape="\\"),
                    ServiceDeliveryLog.provider.ilike(term, escape="\\"),
                    ServiceDeliveryLog.target_masked.ilike(term, escape="\\"),
                    ServiceDeliveryLog.error_detail.ilike(term, escape="\\"),
                    ServiceDeliveryLog.error_code.ilike(term, escape="\\"),
                )
            )

        count_stmt = select(func.count(ServiceDeliveryLog.id))
        if filters:
            count_stmt = count_stmt.where(*filters)
        total = (await db.execute(count_stmt)).scalar_one() or 0

        offset = max(0, (page - 1) * per_page)
        items_stmt = (
            select(ServiceDeliveryLog)
            .where(*filters)
            .order_by(desc(ServiceDeliveryLog.created_at), desc(ServiceDeliveryLog.id))
            .offset(offset)
            .limit(per_page)
        )
        rows = (await db.execute(items_stmt)).scalars().all()
        items = [
            {
                "id": r.id,
                "service_type": r.service_type,
                "operation": r.operation,
                "provider": r.provider,
                "status": r.status,
                "user_id": r.user_id,
                "target_masked": r.target_masked,
                "latency_ms": r.latency_ms,
                "error_code": r.error_code,
                "error_detail": r.error_detail,
                "created_at": r.created_at,
            }
            for r in rows
        ]
        total_pages = max(1, (total + per_page - 1) // per_page)
        return {
            "items": items,
            "total": total,
            "page": page,
            "per_page": per_page,
            "total_pages": total_pages,
        }
