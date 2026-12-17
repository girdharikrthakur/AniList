from datetime import datetime
from typing import Annotated, Any, Optional
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.cookies import ACCESS_COOKIE_NAME
from app.auth.jwt import decode_access_token
from app.auth.permissions import ADMIN_STAFF_ROLES, resolve_user_permissions
from app.config import settings
from app.core.cache import cache_service
from app.core.time_utils import ensure_utc, utc_now
from app.db.database import get_db
from app.models.user import RefreshToken, User

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login")
oauth2_scheme_optional = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login", auto_error=False)

_USER_AUTH_CACHE_TTL_S = 180


def _user_cache_key(user_id: int) -> str:
    return f"user_auth:v2:{user_id}"


def _serialize_user_auth(user: User) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "username": user.username,
        "avatar_url": user.avatar_url,
        "avatar_history_json": user.avatar_history_json,
        "role": user.role,
        "is_pro": bool(getattr(user, "is_pro", False)),
        "custom_permissions_json": user.custom_permissions_json,
        "preferences_json": user.preferences_json,
        "preferences_updated_at": (
            user.preferences_updated_at.isoformat() if user.preferences_updated_at else None
        ),
        "is_active": bool(user.is_active),
        "is_verified": bool(user.is_verified),
        "is_two_factor_enabled": bool(user.is_two_factor_enabled),
        "two_factor_method": user.two_factor_method or "totp",
        "totp_secret_encrypted": user.totp_secret_encrypted,
        "phone_number": user.phone_number,
        "phone_verified": bool(user.phone_verified),
        "country_code": user.country_code,
        "profile_completed": bool(user.profile_completed),
        "username_updated_at": (
            user.username_updated_at.isoformat() if user.username_updated_at else None
        ),
        "require_2fa_setup_on_login": bool(user.require_2fa_setup_on_login),
        "created_at": user.created_at.isoformat() if user.created_at else None,
        "updated_at": user.updated_at.isoformat() if user.updated_at else None,
    }


def _hydrate_cached_user(data: dict) -> User:
    def _dt(val: Optional[str]) -> Optional[datetime]:
        if not val:
            return None
        try:
            return ensure_utc(datetime.fromisoformat(val.replace("Z", "+00:00")))
        except ValueError:
            return None

    return User(
        id=int(data["id"]),
        email=data["email"],
        username=data["username"],
        avatar_url=data.get("avatar_url"),
        avatar_history_json=data.get("avatar_history_json"),
        role=data.get("role") or "user",
        is_pro=bool(data.get("is_pro", False)),
        custom_permissions_json=data.get("custom_permissions_json"),
        preferences_json=data.get("preferences_json"),
        preferences_updated_at=_dt(data.get("preferences_updated_at")),
        is_active=bool(data.get("is_active", True)),
        is_verified=bool(data.get("is_verified", False)),
        is_two_factor_enabled=bool(data.get("is_two_factor_enabled", False)),
        two_factor_method=data.get("two_factor_method") or "totp",
        totp_secret_encrypted=data.get("totp_secret_encrypted"),
        phone_number=data.get("phone_number"),
        phone_verified=bool(data.get("phone_verified", False)),
        country_code=data.get("country_code"),
        profile_completed=bool(data.get("profile_completed", False)),
        username_updated_at=_dt(data.get("username_updated_at")),
        require_2fa_setup_on_login=bool(data.get("require_2fa_setup_on_login", False)),
        created_at=_dt(data.get("created_at")),
        updated_at=_dt(data.get("updated_at")),
    )


async def invalidate_user_auth_cache(user_id: int) -> None:
    """Evict cached auth projection after role, status, password, or profile updates."""
    await cache_service.delete(_user_cache_key(user_id))


async def _load_user_cached(db: AsyncSession, user_id: int) -> Optional[User]:
    cached = await cache_service.get_json(_user_cache_key(user_id))
    if isinstance(cached, dict) and cached.get("id") == user_id and "profile_completed" in cached:
        return _hydrate_cached_user(cached)

    stmt = select(User).where(User.id == user_id)
    result = await db.execute(stmt)
    user = result.scalar_one_or_none()
    if user is not None:
        await cache_service.set_json(
            _user_cache_key(user_id),
            _serialize_user_auth(user),
            ttl_seconds=_USER_AUTH_CACHE_TTL_S,
        )
    return user


async def _validate_token_session(
    db: AsyncSession,
    user: User,
    payload: dict,
    *,
    strict: bool,
) -> Optional[User]:
    """Validate sid-based global revocations, explicit logout revocations, and admin session locks."""
    sid_str = payload.get("sid")
    if sid_str:
        try:
            sid_num = int(sid_str)
        except (TypeError, ValueError):
            if strict:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid session identifier format.",
                    headers={"WWW-Authenticate": "Bearer"},
                )
            return None

        if await cache_service.get_raw(f"revoked_sid:{user.id}:{sid_num}") == "1":
            if strict:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Session has been logged out. Please sign in again.",
                    headers={"WWW-Authenticate": "Bearer"},
                )
            return None

        min_sid_raw = await cache_service.get_raw(f"user_min_valid_sid:{user.id}")
        if min_sid_raw is not None:
            try:
                if sid_num < int(min_sid_raw):
                    if strict:
                        raise HTTPException(
                            status_code=status.HTTP_401_UNAUTHORIZED,
                            detail="Session has been invalidated. Please sign in again.",
                            headers={"WWW-Authenticate": "Bearer"},
                        )
                    return None
            except ValueError:
                pass

    if user.role in ADMIN_STAFF_ROLES:
        if not sid_str and settings.APP_ENV != "test":
            if strict:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Admin session identifier required. Please re-authenticate.",
                    headers={"WWW-Authenticate": "Bearer"},
                )
            return None
        if sid_str:
            try:
                sid = int(sid_str)
                cache_key = f"admin_session_valid:{user.id}:{sid}"
                is_valid = await cache_service.get_raw(cache_key)
                if is_valid == "0":
                    if strict:
                        raise HTTPException(
                            status_code=status.HTTP_401_UNAUTHORIZED,
                            detail="Admin session expired: logged in from another device or concurrent session limit reached.",
                            headers={"WWW-Authenticate": "Bearer"},
                        )
                    return None
                elif is_valid != "1":
                    res = await db.execute(
                        select(RefreshToken).where(
                            RefreshToken.id == sid,
                            RefreshToken.user_id == user.id,
                            RefreshToken.revoked.is_(False),
                            RefreshToken.expires_at > utc_now(),
                        )
                    )
                    token_rec = res.scalar_one_or_none()
                    if not token_rec:
                        await cache_service.set_raw(cache_key, "0", ttl_seconds=300)
                        if strict:
                            raise HTTPException(
                                status_code=status.HTTP_401_UNAUTHORIZED,
                                detail="Admin session expired: logged in from another device or concurrent session limit reached.",
                                headers={"WWW-Authenticate": "Bearer"},
                            )
                        return None
                    await cache_service.set_raw(cache_key, "1", ttl_seconds=120)
            except ValueError:
                if strict:
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Invalid admin session identifier format.",
                        headers={"WWW-Authenticate": "Bearer"},
                    )
                return None

    return user


async def get_current_user(
    request: Request,
    token: Annotated[Optional[str], Depends(oauth2_scheme_optional)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> User:
    """Dependency that extracts and validates JWT from Bearer header or HttpOnly session cookie."""
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    raw_token = token or request.cookies.get(ACCESS_COOKIE_NAME)
    if not raw_token:
        raise credentials_exception
    payload = decode_access_token(raw_token)
    if payload is None:
        raise credentials_exception

    user_id_str: str = payload.get("sub")
    if user_id_str is None:
        raise credentials_exception

    try:
        user_id = int(user_id_str)
    except ValueError:
        raise credentials_exception

    user = await _load_user_cached(db, user_id)

    if user is None:
        raise credentials_exception

    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Inactive user account",
        )

    validated_user = await _validate_token_session(db, user, payload, strict=True)
    assert validated_user is not None
    return validated_user


async def get_current_user_optional(
    request: Request,
    token: Annotated[Optional[str], Depends(oauth2_scheme_optional)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Optional[User]:
    """Dependency that extracts and validates JWT from Bearer header or cookie if present."""
    raw_token = token or request.cookies.get(ACCESS_COOKIE_NAME)
    if not raw_token:
        return None
    payload = decode_access_token(raw_token)
    if payload is None:
        return None
    user_id_str: str = payload.get("sub")
    if user_id_str is None:
        return None
    try:
        user_id = int(user_id_str)
    except ValueError:
        return None
    user = await _load_user_cached(db, user_id)
    if user is None or not user.is_active:
        return None
    return await _validate_token_session(db, user, payload, strict=False)


ADMIN_ROLES = {"admin", "super_admin", "catalog_editor", "moderator", "analyst"}


async def require_admin(
    current_user: Annotated[User, Depends(get_current_user)],
) -> User:
    """Dependency requiring user to hold an administrative staff role."""
    if current_user.role not in ADMIN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operation requires administrator privileges",
        )
    return current_user


def require_permission(permission: str):
    """Granular permission guard checking super_admin override or explicit/role permissions."""

    async def _guard(
        current_user: Annotated[User, Depends(get_current_user)],
    ) -> User:
        if current_user.role == "super_admin":
            return current_user
        perms = resolve_user_permissions(current_user.role, current_user.custom_permissions_json)
        if permission not in perms:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Missing required permission: {permission}",
            )
        return current_user

    return _guard


def require_roles(*allowed_roles: Any):
    """Granular RBAC dependency factory respecting role privilege hierarchy."""
    roles = []
    for r in allowed_roles:
        if isinstance(r, (list, tuple, set)):
            roles.extend(r)
        else:
            roles.append(r)
    requested = set(roles)
    if "super_admin" in requested and "admin" not in requested:
        allowed_set = requested
    elif "admin" in requested:
        allowed_set = requested | {"super_admin"}
    else:
        allowed_set = requested | {"admin", "super_admin"}

    async def _guard(
        current_user: Annotated[User, Depends(get_current_user)],
    ) -> User:
        if current_user.role not in allowed_set:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Requires one of roles: {', '.join(sorted(allowed_set))}",
            )
        return current_user

    return _guard
