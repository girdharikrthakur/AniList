import hashlib
import hmac
import secrets
from datetime import timedelta
from typing import List, Optional
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.core.time_utils import ensure_utc, utc_now
from app.models.scrobble import ScrobbleToken
from app.models.user import User
from app.schemas.scrobble import ScrobbleTokenCreateResponse, ScrobbleTokenResponse


SCROBBLE_TOKEN_PREFIX = "at_scr_"


class ScrobbleTokenService:
    """Manages lifecycle and constant-time verification of scoped scrobble API tokens."""

    @staticmethod
    def hash_token(raw_token: str) -> str:
        """Compute peppered HMAC-SHA256 digest of a raw scrobble token."""
        return hmac.new(
            settings.SECRET_KEY.encode("utf-8"),
            raw_token.strip().encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()

    @staticmethod
    async def create_token(
        db: AsyncSession,
        user_id: int,
        name: str,
        expires_in_days: Optional[int] = None,
    ) -> ScrobbleTokenCreateResponse:
        """Mint a new scoped scrobble token, storing only its HMAC hash."""
        raw_secret = secrets.token_urlsafe(32)
        raw_token = f"{SCROBBLE_TOKEN_PREFIX}{raw_secret}"
        token_prefix = raw_token[:14]
        token_hash = ScrobbleTokenService.hash_token(raw_token)
        expires_at = (
            utc_now() + timedelta(days=expires_in_days)
            if expires_in_days is not None
            else None
        )

        record = ScrobbleToken(
            user_id=user_id,
            name=name,
            token_prefix=token_prefix,
            token_hash=token_hash,
            scopes="scrobble:write",
            is_revoked=False,
            expires_at=expires_at,
        )
        db.add(record)
        await db.commit()
        await db.refresh(record)

        return ScrobbleTokenCreateResponse(
            id=record.id,
            name=record.name,
            token_prefix=record.token_prefix,
            scopes=record.scopes,
            is_revoked=record.is_revoked,
            expires_at=record.expires_at,
            last_used_at=record.last_used_at,
            created_at=record.created_at,
            raw_token=raw_token,
        )

    @staticmethod
    async def list_tokens(db: AsyncSession, user_id: int) -> List[ScrobbleTokenResponse]:
        """List all scrobble tokens belonging to the user without exposing secrets."""
        stmt = (
            select(ScrobbleToken)
            .where(ScrobbleToken.user_id == user_id)
            .order_by(ScrobbleToken.created_at.desc())
        )
        rows = (await db.execute(stmt)).scalars().all()
        return [ScrobbleTokenResponse.model_validate(row) for row in rows]

    @staticmethod
    async def revoke_token(db: AsyncSession, user_id: int, token_id: int) -> None:
        """Revoke an owned scrobble token immediately."""
        stmt = select(ScrobbleToken).where(
            ScrobbleToken.id == token_id,
            ScrobbleToken.user_id == user_id,
        )
        record = (await db.execute(stmt)).scalar_one_or_none()
        if record is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scrobble token not found",
            )
        record.is_revoked = True
        await db.commit()

    @staticmethod
    async def authenticate(db: AsyncSession, raw_token: str) -> User:
        """Validate a scoped scrobble token and return its owning active User."""
        cleaned = raw_token.strip()
        if not cleaned.startswith(SCROBBLE_TOKEN_PREFIX) or len(cleaned) < 24:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid scrobble token",
            )

        candidate_hash = ScrobbleTokenService.hash_token(cleaned)
        stmt = select(ScrobbleToken).where(ScrobbleToken.token_hash == candidate_hash)
        token_rec = (await db.execute(stmt)).scalar_one_or_none()

        if token_rec is None or not hmac.compare_digest(token_rec.token_hash, candidate_hash):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid scrobble token",
            )

        if token_rec.is_revoked:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Scrobble token has been revoked",
            )

        exp_at = ensure_utc(token_rec.expires_at)
        if exp_at is not None and exp_at <= utc_now():
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Scrobble token has expired",
            )

        if "scrobble:write" not in token_rec.scopes.split(","):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient scrobble token scope",
            )

        user_stmt = select(User).where(User.id == token_rec.user_id)
        user = (await db.execute(user_stmt)).scalar_one_or_none()
        if user is None or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Inactive user account",
            )

        token_rec.last_used_at = utc_now()
        await db.commit()
        return user
