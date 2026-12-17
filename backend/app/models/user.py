import json
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional
from sqlalchemy import Boolean, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.auth.permissions import resolve_user_permissions
from app.core.time_utils import ensure_utc, utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime

USERNAME_CHANGE_COOLDOWN = timedelta(days=7)


class User(Base, TimestampMixin):
    __tablename__ = "users"
    __table_args__ = (
        Index("ix_users_role_active_created", "role", "is_active", "created_at"),
        {"sqlite_autoincrement": True},
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    username: Mapped[str] = mapped_column(String(50), unique=True, index=True, nullable=False)
    hashed_password: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    avatar_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    avatar_history_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    display_name: Mapped[Optional[str]] = mapped_column(String(60), nullable=True)
    banner_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    bio: Mapped[Optional[str]] = mapped_column(String(300), nullable=True)
    location: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)
    website_url: Mapped[Optional[str]] = mapped_column(String(300), nullable=True)
    profile_accent: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    pinned_post_id: Mapped[Optional[int]] = mapped_column(
        Integer,
        ForeignKey("feed_posts.id", ondelete="SET NULL", use_alter=True, name="fk_users_pinned_post_id"),
        nullable=True,
    )
    show_likes_publicly: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    show_watchlist_publicly: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    role: Mapped[str] = mapped_column(String(20), default="user", nullable=False)  # "user" | "admin"
    is_pro: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    custom_permissions_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    preferences_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    preferences_updated_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    is_two_factor_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    two_factor_method: Mapped[str] = mapped_column(String(20), default="totp", nullable=False)  # "totp" | "email" | "sms"
    totp_secret_encrypted: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    phone_number: Mapped[Optional[str]] = mapped_column(String(32), nullable=True)
    phone_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    country_code: Mapped[Optional[str]] = mapped_column(String(10), nullable=True, index=True)
    profile_completed: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    username_updated_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    require_2fa_setup_on_login: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    @property
    def has_password(self) -> bool:
        """Return True when this account has a local password hash configured."""
        return bool(self.hashed_password)

    @property
    def username_next_change_at(self) -> Optional[datetime]:
        """Return UTC timestamp when weekly username cooldown expires, if currently active."""
        if not self.profile_completed or self.username_updated_at is None:
            return None
        next_allowed = ensure_utc(self.username_updated_at) + USERNAME_CHANGE_COOLDOWN
        if next_allowed <= utc_now():
            return None
        return next_allowed

    @property
    def permissions(self) -> List[str]:
        """Effective RBAC permission keys resolved from role defaults or custom overrides."""
        return resolve_user_permissions(self.role, self.custom_permissions_json)

    @property
    def preferences(self) -> Dict[str, Any]:
        """Parsed user UI/playback preferences dict stored in JSON."""
        if not self.preferences_json:
            return {}
        try:
            parsed = json.loads(self.preferences_json)
            return parsed if isinstance(parsed, dict) else {}
        except Exception:
            return {}

    @property
    def avatar_history(self) -> List[str]:
        """Chronological list (most recent first) of previously uploaded custom avatar URLs."""
        if not self.avatar_history_json:
            return []
        try:
            parsed = json.loads(self.avatar_history_json)
            if not isinstance(parsed, list):
                return []
            return [str(u).strip() for u in parsed if isinstance(u, str) and u.strip()]
        except Exception:
            return []

    # Relationships
    oauth_accounts: Mapped[List["OAuthAccount"]] = relationship(
        "OAuthAccount", back_populates="user", cascade="all, delete-orphan"
    )
    refresh_tokens: Mapped[List["RefreshToken"]] = relationship(
        "RefreshToken", back_populates="user", cascade="all, delete-orphan"
    )
    email_otps: Mapped[List["EmailOTP"]] = relationship(
        "EmailOTP", back_populates="user", cascade="all, delete-orphan"
    )
    recovery_codes: Mapped[List["UserRecoveryCode"]] = relationship(
        "UserRecoveryCode", back_populates="user", cascade="all, delete-orphan"
    )
    sms_otps: Mapped[List["UserSMSOTP"]] = relationship(
        "UserSMSOTP", back_populates="user", cascade="all, delete-orphan"
    )
    trusted_devices: Mapped[List["UserTrustedDevice"]] = relationship(
        "UserTrustedDevice", back_populates="user", cascade="all, delete-orphan"
    )
    watchlist: Mapped[List["Watchlist"]] = relationship(
        "Watchlist", back_populates="user", cascade="all, delete-orphan"
    )


class OAuthAccount(Base):
    __tablename__ = "oauth_accounts"
    __table_args__ = (
        UniqueConstraint("provider", "provider_user_id", name="uq_oauth_provider_user"),
        Index("ix_oauth_accounts_user_id", "user_id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    provider: Mapped[str] = mapped_column(String(50), nullable=False)  # "google", "github", "discord", "anilist"
    provider_user_id: Mapped[str] = mapped_column(String(255), nullable=False)
    access_token: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    refresh_token: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    expires_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    user: Mapped["User"] = relationship("User", back_populates="oauth_accounts")


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"
    __table_args__ = (
        Index("ix_refresh_tokens_user_revoked_expires", "user_id", "revoked", "expires_at"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    token_hash: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    family_id: Mapped[Optional[str]] = mapped_column(String(36), index=True, nullable=True)
    device_name: Mapped[str] = mapped_column(String(120), default="Unknown Device", nullable=False)
    device_type: Mapped[str] = mapped_column(String(24), default="unknown", nullable=False)
    user_agent: Mapped[Optional[str]] = mapped_column(String(300), nullable=True)
    ip_address: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    last_ip_address: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    last_used_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    revoked: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    revoked_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    revoked_reason: Mapped[Optional[str]] = mapped_column(String(40), nullable=True)
    replaced_by_id: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user: Mapped["User"] = relationship("User", back_populates="refresh_tokens")


class AuthSecurityEvent(Base):
    """Immutable per-user authentication and misuse audit event log (scrubbed metadata only)."""

    __tablename__ = "auth_security_events"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    session_id: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    family_id: Mapped[Optional[str]] = mapped_column(String(36), index=True, nullable=True)
    event_type: Mapped[str] = mapped_column(String(50), index=True, nullable=False)
    severity: Mapped[str] = mapped_column(String(16), default="info", nullable=False)  # info | warning | critical
    ip_address: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    user_agent: Mapped[Optional[str]] = mapped_column(String(300), nullable=True)
    device_name: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    metadata_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, index=True, nullable=False)


class EmailOTP(Base):
    __tablename__ = "email_otps"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    email: Mapped[str] = mapped_column(String(255), index=True, nullable=False)
    purpose: Mapped[str] = mapped_column(String(32), default="email_verification", nullable=False)
    code_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    consumed_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user: Mapped["User"] = relationship("User", back_populates="email_otps")


class UserRecoveryCode(Base):
    __tablename__ = "user_recovery_codes"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    code_hash: Mapped[str] = mapped_column(String(64), index=True, nullable=False)
    consumed_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user: Mapped["User"] = relationship("User", back_populates="recovery_codes")


class UserSMSOTP(Base):
    __tablename__ = "user_sms_otps"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    phone_number: Mapped[str] = mapped_column(String(32), nullable=False)
    code_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    consumed_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user: Mapped["User"] = relationship("User", back_populates="sms_otps")


class PhoneLoginOTP(Base):
    __tablename__ = "phone_login_otps"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    phone_number: Mapped[str] = mapped_column(String(32), index=True, nullable=False)
    code_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    consumed_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)


class UserTrustedDevice(Base):
    __tablename__ = "user_trusted_devices"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    device_name: Mapped[str] = mapped_column(String(120), default="Unknown Device", nullable=False)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    fingerprint_hash: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    ip_address: Mapped[Optional[str]] = mapped_column(String(45), nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    last_used_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    is_revoked: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    user: Mapped["User"] = relationship("User", back_populates="trusted_devices")


