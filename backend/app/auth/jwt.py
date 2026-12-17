import hashlib
import secrets
from datetime import datetime, timedelta
from typing import Optional, Tuple
from jose import JWTError, jwt
from app.config import settings
from app.core.time_utils import utc_now


def hash_token(raw_token: str) -> str:
    """Hash a token using SHA256 before persisting to database."""
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    """Create a signed JWT access token."""
    to_encode = data.copy()
    now = utc_now()
    if expires_delta:
        expire = now + expires_delta
    else:
        expire = now + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)

    to_encode.update({"exp": expire, "iat": now, "type": to_encode.get("type", "access")})
    encoded_jwt = jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded_jwt


def create_refresh_token() -> Tuple[str, str, datetime]:
    """
    Generate a cryptographically secure random refresh token.
    Returns:
        (raw_token, token_hash, expires_at)
    """
    raw_token = secrets.token_urlsafe(64)
    token_hash = hash_token(raw_token)
    expires_at = utc_now() + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    return raw_token, token_hash, expires_at


def decode_access_token(token: str) -> Optional[dict]:
    """Decode and validate a JWT access token, rejecting non-access challenge tokens."""
    try:
        payload = jwt.decode(
            token,
            settings.SECRET_KEY,
            algorithms=[settings.ALGORITHM],
            options={"leeway": 15},
        )
        tok_type = payload.get("type")
        if tok_type is not None and tok_type != "access":
            return None
        return payload
    except JWTError:
        return None


def create_mfa_token(
    user_id: int, allowed_methods: list, expires_delta: Optional[timedelta] = None
) -> Tuple[str, str]:
    """
    Create a short-lived (5-minute default) signed JWT challenge token for multi-factor authentication.
    Returns: (encoded_jwt, jti).
    """
    jti = secrets.token_hex(16)
    now = utc_now()
    expire = now + (expires_delta or timedelta(minutes=5))
    payload = {
        "sub": str(user_id),
        "type": "mfa_challenge",
        "allowed_methods": allowed_methods,
        "jti": jti,
        "iat": now,
        "exp": expire,
    }
    encoded = jwt.encode(payload, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded, jti


def decode_mfa_token(token: str) -> Optional[dict]:
    """Decode and validate an MFA challenge token, verifying its type is mfa_challenge."""
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        if payload.get("type") != "mfa_challenge":
            return None
        return payload
    except JWTError:
        return None
