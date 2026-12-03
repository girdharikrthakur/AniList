import hashlib
import hmac
import json
import secrets
from datetime import datetime
from typing import Any, Dict, List, Optional
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.crypto import decrypt_secret, encrypt_secret
from app.config import settings
from app.models.scrobble import ScrobbleWebhookIntegration
from app.models.user import User
from app.schemas.scrobble import (
    ScrobbleEventIngest,
    ScrobbleEventResponse,
    ScrobbleWebhookCreateResponse,
    ScrobbleWebhookResponse,
)
from app.services.scrobble.processor import ScrobbleProcessorService


class ScrobbleWebhookService:
    """Manages per-user Plex/Jellyfin/Emby webhooks and verifies cryptographic signatures."""

    @staticmethod
    def _build_webhook_path(provider: str, webhook_id: str) -> str:
        return f"{settings.API_V1_PREFIX}/scrobble/webhooks/{provider}/{webhook_id}"

    @staticmethod
    async def create_integration(
        db: AsyncSession,
        user_id: int,
        provider: str,
        label: str,
    ) -> ScrobbleWebhookCreateResponse:
        webhook_id = secrets.token_urlsafe(18)
        raw_secret = secrets.token_urlsafe(32)
        encrypted_secret = encrypt_secret(raw_secret)

        record = ScrobbleWebhookIntegration(
            user_id=user_id,
            provider=provider,
            label=label,
            webhook_id=webhook_id,
            secret_encrypted=encrypted_secret,
            is_active=True,
        )
        db.add(record)
        await db.commit()
        await db.refresh(record)

        return ScrobbleWebhookCreateResponse(
            id=record.id,
            provider=record.provider,
            label=record.label,
            webhook_id=record.webhook_id,
            webhook_path=ScrobbleWebhookService._build_webhook_path(record.provider, record.webhook_id),
            is_active=record.is_active,
            last_event_at=record.last_event_at,
            created_at=record.created_at,
            secret=raw_secret,
        )

    @staticmethod
    async def list_integrations(db: AsyncSession, user_id: int) -> List[ScrobbleWebhookResponse]:
        stmt = (
            select(ScrobbleWebhookIntegration)
            .where(ScrobbleWebhookIntegration.user_id == user_id)
            .order_by(ScrobbleWebhookIntegration.created_at.desc())
        )
        rows = (await db.execute(stmt)).scalars().all()
        return [
            ScrobbleWebhookResponse(
                id=row.id,
                provider=row.provider,
                label=row.label,
                webhook_id=row.webhook_id,
                webhook_path=ScrobbleWebhookService._build_webhook_path(row.provider, row.webhook_id),
                is_active=row.is_active,
                last_event_at=row.last_event_at,
                created_at=row.created_at,
            )
            for row in rows
        ]

    @staticmethod
    async def delete_integration(db: AsyncSession, user_id: int, integration_id: int) -> None:
        stmt = select(ScrobbleWebhookIntegration).where(
            ScrobbleWebhookIntegration.id == integration_id,
            ScrobbleWebhookIntegration.user_id == user_id,
        )
        rec = (await db.execute(stmt)).scalar_one_or_none()
        if rec is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Webhook integration not found",
            )
        await db.delete(rec)
        await db.commit()

    @staticmethod
    def _verify_signature(
        expected_secret: str,
        raw_body: bytes,
        signature_header: Optional[str],
        secret_header: Optional[str],
    ) -> bool:
        """
        Verify either HMAC-SHA256 signature (`sha256=<hex>` or `<hex>`) over raw_body
        or an exact constant-time shared secret header (`X-Webhook-Secret`).
        """
        if signature_header:
            candidate = signature_header.strip()
            if candidate.lower().startswith("sha256="):
                candidate = candidate[7:]
            expected_sig = hmac.new(
                expected_secret.encode("utf-8"),
                raw_body,
                hashlib.sha256,
            ).hexdigest()
            if hmac.compare_digest(candidate.lower(), expected_sig.lower()):
                return True

        if secret_header:
            if hmac.compare_digest(secret_header.strip(), expected_secret):
                return True

        return False

    @staticmethod
    async def process_incoming_webhook(
        db: AsyncSession,
        provider: str,
        webhook_id: str,
        raw_body: bytes,
        payload_dict: Dict[str, Any],
        signature_header: Optional[str],
        secret_header: Optional[str],
    ) -> Optional[ScrobbleEventResponse]:
        stmt = select(ScrobbleWebhookIntegration).where(
            ScrobbleWebhookIntegration.webhook_id == webhook_id,
            ScrobbleWebhookIntegration.provider == provider,
            ScrobbleWebhookIntegration.is_active.is_(True),
        )
        integration = (await db.execute(stmt)).scalar_one_or_none()
        if integration is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Webhook endpoint not found or inactive",
            )

        expected_secret = decrypt_secret(integration.secret_encrypted)
        if not ScrobbleWebhookService._verify_signature(
            expected_secret=expected_secret,
            raw_body=raw_body,
            signature_header=signature_header,
            secret_header=secret_header,
        ):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid webhook signature or secret",
            )

        user = (
            await db.execute(select(User).where(User.id == integration.user_id))
        ).scalar_one_or_none()
        if user is None or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Webhook owner account is inactive",
            )

        ingest = ScrobbleWebhookService._parse_provider_payload(provider, payload_dict)
        integration.last_event_at = datetime.utcnow()
        await db.commit()

        if ingest is None:
            return None

        return await ScrobbleProcessorService.ingest_event(db=db, user=user, payload=ingest)

    @staticmethod
    def _parse_provider_payload(provider: str, data: Dict[str, Any]) -> Optional[ScrobbleEventIngest]:
        if provider == "plex":
            event_name = str(data.get("event") or "").lower()
            if event_name not in {"media.scrobble", "media.stop"}:
                return None
            meta = data.get("Metadata") or {}
            if not isinstance(meta, dict):
                return None
            media_type = str(meta.get("type") or "").lower()
            if media_type not in {"episode", "movie"}:
                return None
            raw_title = str(meta.get("grandparentTitle") or meta.get("title") or "").strip()
            if not raw_title:
                return None
            episode_num = 1 if media_type == "movie" else int(meta.get("index") or 1)
            season_num = meta.get("parentIndex")
            series_id = str(meta.get("grandparentRatingKey") or meta.get("ratingKey") or raw_title)
            progress = 100.0 if event_name == "media.scrobble" else float(data.get("progress_percent") or 0.0)
            retry_window = int(datetime.utcnow().timestamp() // 600)
            key_raw = f"plex:{series_id}:{season_num or 1}:{episode_num}:{event_name}:{retry_window}"
            idem_key = hashlib.sha256(key_raw.encode("utf-8")).hexdigest()[:32]
            return ScrobbleEventIngest(
                provider="plex",
                provider_series_id=series_id[:255],
                raw_title=raw_title[:300],
                season_number=int(season_num) if isinstance(season_num, int) and season_num >= 1 else None,
                episode_number=max(1, episode_num),
                progress_percent=max(0.0, min(100.0, progress)),
                watched_seconds=0,
                idempotency_key=idem_key,
                event_type="scrobble",
            )

        if provider in {"jellyfin", "emby"}:
            notif_type = str(
                data.get("NotificationType") or data.get("Event") or ""
            ).lower()
            if notif_type not in {"playbackstop", "playback.stop", "itemmarkedplayed"}:
                return None
            played = bool(data.get("PlayedToCompletion", False))
            progress_val = data.get("PlaybackPositionTicks")
            runtime_val = data.get("RunTimeTicks")
            progress_pct = 100.0 if played else 0.0
            if not played and progress_val and runtime_val and float(runtime_val) > 0:
                progress_pct = min(100.0, (float(progress_val) / float(runtime_val)) * 100.0)

            raw_title = str(
                data.get("SeriesName")
                or data.get("Name")
                or (data.get("Item") or {}).get("SeriesName")
                or (data.get("Item") or {}).get("Name")
                or ""
            ).strip()
            if not raw_title:
                return None
            ep = data.get("EpisodeNumber") or (data.get("Item") or {}).get("IndexNumber") or 1
            season = data.get("SeasonNumber") or (data.get("Item") or {}).get("ParentIndexNumber")
            series_id = str(
                data.get("SeriesId")
                or (data.get("Item") or {}).get("SeriesId")
                or raw_title
            )
            retry_window = int(datetime.utcnow().timestamp() // 600)
            key_raw = f"{provider}:{series_id}:{season or 1}:{ep}:{notif_type}:{retry_window}"
            idem_key = hashlib.sha256(key_raw.encode("utf-8")).hexdigest()[:32]
            return ScrobbleEventIngest(
                provider=provider,
                provider_series_id=series_id[:255],
                raw_title=raw_title[:300],
                season_number=int(season) if isinstance(season, int) and season >= 1 else None,
                episode_number=max(1, int(ep)),
                progress_percent=max(0.0, min(100.0, progress_pct)),
                watched_seconds=0,
                idempotency_key=idem_key,
                event_type="scrobble",
            )

        return None
