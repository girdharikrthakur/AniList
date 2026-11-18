from datetime import datetime
from typing import Annotated, Any, Optional
from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.jwt import decode_access_token
from app.auth.permissions import resolve_user_permissions
from app.core.cache import cache_service
from app.db.database import get_db
from app.models.user import User

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login")
oauth2_scheme_optional = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login", auto_error=False)

_USER_AUTH_CACHE_TTL_S = 180


def _user_cache_key(user_id: int) -> str:
    return f"user_auth:{user_id}"


def _serialize_user_auth(user: User) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "username": user.username,
        "avatar_url": user.avatar_url,
        "role": user.role,
        "custom_permissions_json": user.custom_permissions_json,
        "preferences_json": user.preferences_json,
        "preferences_updated_at": (
            user.preferences_updated_at.isoformat() if user.preferences_updated_at else None
        ),
        "is_active": bool(user.is_active),
        "is_verified": bool(user.is_verified),
        "created_at": user.created_at.isoformat() if user.created_at else None,
        "updated_at": user.updated_at.isoformat() if user.updated_at else None,
    }


def _hydrate_cached_user(data: dict) -> User:
    def _dt(val: Optional[str]) -> Optional[datetime]:
        if not val:
            return None
        try:
            return datetime.fromisoformat(val)
        except ValueError:
            return None

    return User(
        id=int(data["id"]),
        email=data["email"],
        username=data["username"],
        avatar_url=data.get("avatar_url"),
        role=data.get("role") or "user",
        custom_permissions_json=data.get("custom_permissions_json"),
        preferences_json=data.get("preferences_json"),
        preferences_updated_at=_dt(data.get("preferences_updated_at")),
        is_active=bool(data.get("is_active", True)),
        is_verified=bool(data.get("is_verified", False)),
        created_at=_dt(data.get("created_at")),
        updated_at=_dt(data.get("updated_at")),
    )


async def invalidate_user_auth_cache(user_id: int) -> None:
    """Evict cached auth projection after role, status, password, or profile updates."""
    await cache_service.delete(_user_cache_key(user_id))


async def _load_user_cached(db: AsyncSession, user_id: int) -> Optional[User]:
    cached = await cache_service.get_json(_user_cache_key(user_id))
    if isinstance(cached, dict) and cached.get("id") == user_id:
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


async def get_current_user(
    token: Annotated[str, Depends(oauth2_scheme)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> User:
    """Dependency that extracts and validates the JWT bearer token, returning the User object."""
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    payload = decode_access_token(token)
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

    return user


async def get_current_user_optional(
    token: Annotated[Optional[str], Depends(oauth2_scheme_optional)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Optional[User]:
    """Dependency that extracts and validates the JWT bearer token if present, or returns None."""
    if not token:
        return None
    payload = decode_access_token(token)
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
    return user


ADMIN_ROLES = {"admin", "super_admin", "catalog_editor", "moderator", "analyst"}


async def require_admin(
    current_user: Annotated[User, Depends(get_current_user)],
) -> User:
    """Dependency requiring user to have any administrative role or delegated permission."""
    perms = resolve_user_permissions(current_user.role, current_user.custom_permissions_json)
    if current_user.role not in ADMIN_ROLES and not perms:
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
