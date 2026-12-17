import base64
import hashlib
import hmac
import logging
import secrets
import time
from typing import Any, Dict, Optional
from urllib.parse import urlencode, urlparse
import httpx
from fastapi import HTTPException, status
from app.config import settings
from app.core.network import build_ssl_context

logger = logging.getLogger("anitrack.oauth")

_OAUTH_STATE_TTL_SECONDS = 600


def create_oauth_state(purpose: str = "login", user_id: Optional[int] = None) -> str:
    """Create a short-lived HMAC-signed CSRF state token for OAuth2 authorization redirects."""
    nonce = secrets.token_urlsafe(16)
    exp = int(time.time()) + _OAUTH_STATE_TTL_SECONDS
    uid_str = str(user_id) if user_id is not None else "0"
    payload = f"{purpose}:{uid_str}:{exp}:{nonce}"
    sig = hmac.new(
        settings.SECRET_KEY.encode("utf-8"),
        payload.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()[:32]
    raw = f"{payload}:{sig}".encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def verify_oauth_state(
    state: Optional[str],
    *,
    expected_purpose: str = "login",
    expected_user_id: Optional[int] = None,
) -> bool:
    """Verify HMAC signature, expiry, purpose, and optional user binding for an OAuth2 state token."""
    if not state or not state.strip():
        return False
    try:
        padded = state.strip() + "=" * (-len(state.strip()) % 4)
        decoded = base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8")
        parts = decoded.split(":")
        if len(parts) != 5:
            return False
        purpose, uid_str, exp_str, nonce, sig = parts
        if purpose != expected_purpose or not nonce:
            return False
        if expected_user_id is not None and uid_str != str(expected_user_id):
            return False
        exp = int(exp_str)
        if exp < int(time.time()):
            return False
        payload = f"{purpose}:{uid_str}:{exp}:{nonce}"
        expected_sig = hmac.new(
            settings.SECRET_KEY.encode("utf-8"),
            payload.encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()[:32]
        return hmac.compare_digest(sig, expected_sig)
    except Exception:
        return False


def validate_anilist_redirect_uri(
    candidate: Optional[str],
    *,
    configured_redirect_uri: Optional[str] = None,
) -> str:
    """Resolve and validate an AniList OAuth2 redirect URI against allowed schemes and origins."""
    fallback = (configured_redirect_uri or settings.ANILIST_REDIRECT_URI or "anitrack://oauth/anilist/callback").strip()
    target = (candidate or fallback).strip()
    if not target:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="AniList redirect URI cannot be empty.",
        )
    if target == fallback:
        return target
    parsed = urlparse(target)
    if parsed.scheme == "anitrack" and parsed.netloc == "oauth":
        return target
    if parsed.scheme in {"http", "https"} and parsed.netloc:
        origin = f"{parsed.scheme}://{parsed.netloc}".rstrip("/")
        if parsed.hostname in {"localhost", "127.0.0.1"} or origin in set(settings.CORS_ORIGINS):
            return target
    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Untrusted AniList OAuth redirect_uri.",
    )


def build_anilist_authorize_url(
    *,
    client_id: str,
    redirect_uri: str,
    state: Optional[str] = None,
) -> str:
    """Build the real AniList OAuth2 authorization endpoint URL."""
    params: Dict[str, str] = {
        "client_id": client_id.strip(),
        "redirect_uri": redirect_uri.strip(),
        "response_type": "code",
    }
    if state:
        params["state"] = state
    base = (settings.ANILIST_OAUTH_AUTHORIZE_URL or "https://anilist.co/api/v2/oauth/authorize").strip()
    return f"{base}?{urlencode(params)}"


async def exchange_anilist_code(
    code: str,
    *,
    redirect_uri: Optional[str] = None,
    expected_client_id: Optional[str] = None,
    expected_client_secret: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Exchange an AniList OAuth2 authorization code for an access token and fetch the real
    authenticated Viewer profile via AniList GraphQL.
    """
    from app.services.sync.anilist_client import AniListAuthError, anilist_client

    client_id = (expected_client_id or settings.ANILIST_CLIENT_ID or "").strip()
    client_secret = (expected_client_secret or settings.ANILIST_CLIENT_SECRET or "").strip()
    if not client_id or not client_secret:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="AniList OAuth client credentials are not configured on the server.",
        )

    clean_code = (code or "").strip()
    if not clean_code:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="AniList authorization code is required.",
        )

    resolved_redirect = validate_anilist_redirect_uri(redirect_uri)
    token_url = (settings.ANILIST_OAUTH_TOKEN_URL or "https://anilist.co/api/v2/oauth/token").strip()

    async with httpx.AsyncClient(timeout=15.0, verify=build_ssl_context()) as client:
        try:
            token_resp = await client.post(
                token_url,
                json={
                    "grant_type": "authorization_code",
                    "client_id": client_id,
                    "client_secret": client_secret,
                    "redirect_uri": resolved_redirect,
                    "code": clean_code,
                },
                headers={
                    "Content-Type": "application/json",
                    "Accept": "application/json",
                },
            )
        except httpx.RequestError as exc:
            logger.error("AniList OAuth token request failed: %s", exc, exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Could not connect to AniList OAuth service. Please try again.",
            )

    if token_resp.status_code != 200:
        logger.warning("AniList OAuth token exchange rejected with HTTP %s", token_resp.status_code)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired AniList authorization code.",
        )

    token_data = token_resp.json()
    access_token = (token_data.get("access_token") or "").strip()
    refresh_token = (token_data.get("refresh_token") or "").strip() or None
    expires_in = token_data.get("expires_in")
    if not access_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="AniList token exchange did not return an access token.",
        )

    try:
        viewer = await anilist_client.get_viewer(access_token)
    except AniListAuthError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(exc),
        )
    except Exception as exc:
        logger.error("AniList Viewer profile lookup failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Failed to retrieve authenticated AniList Viewer profile.",
        )

    anilist_uid = viewer.get("id")
    username = (viewer.get("name") or "").strip()
    if not anilist_uid or not username:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="AniList Viewer response missing required user identity fields.",
        )

    avatar_obj = viewer.get("avatar") or {}
    avatar_url = avatar_obj.get("large") or avatar_obj.get("medium")

    return {
        "provider_user_id": str(anilist_uid),
        "email": f"{anilist_uid}@users.noreply.anilist.co",
        "email_verified": False,
        "name": username,
        "avatar_url": avatar_url,
        "access_token": access_token,
        "refresh_token": refresh_token,
        "expires_in": int(expires_in) if isinstance(expires_in, (int, float)) else 31536000,
        "viewer": viewer,
    }


async def verify_google_token(id_token: str, expected_client_id: Optional[str] = None) -> Dict[str, Any]:
    """
    Verify Google OAuth ID token using Google's tokeninfo API.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    client_id_to_check = (expected_client_id or settings.GOOGLE_CLIENT_ID or "").strip()
    if not client_id_to_check:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Google OAuth client ID is not configured on the server.",
        )
    async with httpx.AsyncClient(verify=build_ssl_context()) as client:
        try:
            response = await client.get(
                "https://oauth2.googleapis.com/tokeninfo",
                params={"id_token": id_token},
                timeout=10.0,
            )
            if response.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid Google OAuth token",
                )
            data = response.json()
            sub = data.get("sub")
            email = data.get("email")
            if not sub or not email:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Google OAuth token missing required identity claims",
                )
            if str(data.get("email_verified", "")).lower() != "true":
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Google account email must be verified",
                )
            if data.get("aud") != client_id_to_check:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Google OAuth token audience mismatch",
                )
            return {
                "provider_user_id": str(sub),
                "email": str(email),
                "email_verified": True,
                "name": data.get("name") or str(email).split("@")[0],
                "avatar_url": data.get("picture"),
            }
        except httpx.RequestError as exc:
            logger.error(f"Google OAuth connection failed: {exc}", exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Could not connect to Google OAuth service. Please try again.",
            )


async def verify_discord_token(
    access_token: str,
    expected_client_id: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Verify Discord OAuth access token using Discord's /oauth2/@me (app audience check) and users/@me.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    client_id_to_check = (expected_client_id or "").strip()
    if not client_id_to_check:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Discord OAuth client ID is not configured on the server.",
        )
    headers = {"Authorization": f"Bearer {access_token}"}
    async with httpx.AsyncClient(verify=build_ssl_context()) as client:
        try:
            me_oauth = await client.get("https://discord.com/api/v10/oauth2/@me", headers=headers, timeout=10.0)
            if me_oauth.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid Discord OAuth access token",
                )
            app_info = me_oauth.json().get("application") or {}
            if str(app_info.get("id") or "") != client_id_to_check:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Discord OAuth token application audience mismatch",
                )

            resp = await client.get("https://discord.com/api/v10/users/@me", headers=headers, timeout=10.0)
            if resp.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid Discord OAuth access token",
                )
            data = resp.json()
            user_id = data.get("id")
            username = data.get("global_name") or data.get("username")
            email = data.get("email")
            email_verified = bool(data.get("verified", False))
            avatar_hash = data.get("avatar")
            avatar_url = f"https://cdn.discordapp.com/avatars/{user_id}/{avatar_hash}.png" if avatar_hash else None

            if not user_id or not username:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Discord OAuth profile missing required claims",
                )

            return {
                "provider_user_id": str(user_id),
                "email": str(email) if email else f"{user_id}@users.noreply.discord.com",
                "email_verified": email_verified,
                "name": str(username),
                "avatar_url": avatar_url,
            }
        except httpx.RequestError as exc:
            logger.error(f"Discord OAuth connection failed: {exc}", exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Could not connect to Discord OAuth service. Please try again.",
            )


async def verify_github_token(
    access_token: str,
    expected_client_id: Optional[str] = None,
    expected_client_secret: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Verify GitHub OAuth access token via GitHub application token introspection and /user API.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    client_id_to_check = (expected_client_id or settings.GITHUB_CLIENT_ID or "").strip()
    client_secret_to_check = (expected_client_secret or "").strip()
    if not client_id_to_check or not client_secret_to_check:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="GitHub OAuth application credentials are not configured on the server.",
        )
    headers = {
        "Authorization": f"Bearer {access_token}",
        "Accept": "application/vnd.github.v3+json",
    }
    async with httpx.AsyncClient(verify=build_ssl_context()) as client:
        try:
            check_resp = await client.post(
                f"https://api.github.com/applications/{client_id_to_check}/token",
                auth=(client_id_to_check, client_secret_to_check),
                json={"access_token": access_token},
                headers={"Accept": "application/vnd.github+json"},
                timeout=10.0,
            )
            if check_resp.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="GitHub OAuth token is not valid for this application",
                )
            token_app = check_resp.json().get("app") or {}
            if token_app.get("client_id") and str(token_app.get("client_id")) != client_id_to_check:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="GitHub OAuth token audience mismatch",
                )

            user_resp = await client.get("https://api.github.com/user", headers=headers, timeout=10.0)
            if user_resp.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid GitHub OAuth access token",
                )
            user_data = user_resp.json()
            user_id = user_data.get("id")
            login = user_data.get("login")
            if not user_id or not login:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="GitHub OAuth profile missing required claims",
                )

            # Resolve verified email from GitHub /user/emails when available
            email = None
            email_verified = False
            email_resp = await client.get("https://api.github.com/user/emails", headers=headers, timeout=10.0)
            if email_resp.status_code == 200:
                emails = email_resp.json()
                for em in emails:
                    if em.get("primary") and em.get("verified") and em.get("email"):
                        email = em["email"]
                        email_verified = True
                        break
                if not email:
                    for em in emails:
                        if em.get("verified") and em.get("email"):
                            email = em["email"]
                            email_verified = True
                            break

            if not email:
                email = user_data.get("email") or f"{login}@users.noreply.github.com"

            return {
                "provider_user_id": str(user_id),
                "email": str(email),
                "email_verified": email_verified,
                "name": user_data.get("name") or login,
                "avatar_url": user_data.get("avatar_url"),
            }
        except httpx.RequestError as exc:
            logger.error(f"GitHub OAuth connection failed: {exc}", exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Could not connect to GitHub OAuth service. Please try again.",
            )


async def probe_oauth_provider(
    provider: str,
    cfg: Dict[str, Any],
) -> Dict[str, Any]:
    """Verify OAuth provider enablement, credentials presence, and upstream API reachability."""
    prov = provider.strip().lower()
    start = time.perf_counter()
    checks = {
        "provider_enabled": False,
        "credentials_present": False,
        "endpoint_reachable": False,
        "upstream_healthy": False,
    }

    probe_urls = {
        "google": "https://accounts.google.com/.well-known/openid-configuration",
        "github": "https://api.github.com/rate_limit",
        "discord": "https://discord.com/api/v10/gateway",
        "anilist": settings.ANILIST_GRAPHQL_URL or "https://graphql.anilist.co",
    }
    if prov not in probe_urls:
        return {
            "success": False,
            "provider": prov,
            "latency_ms": 0,
            "checks": checks,
            "message": f"Unsupported OAuth provider '{prov}'.",
            "error_detail": "Supported providers: google, github, discord, anilist.",
        }

    enabled = bool(cfg.get(f"{prov}_enabled", False))
    client_id = (cfg.get(f"{prov}_client_id") or "").strip()
    client_secret = (cfg.get(f"{prov}_client_secret") or "").strip()
    if prov == "google" and not client_id and settings.GOOGLE_CLIENT_ID:
        client_id = settings.GOOGLE_CLIENT_ID
        enabled = True
    if prov == "github" and not client_id and settings.GITHUB_CLIENT_ID:
        client_id = settings.GITHUB_CLIENT_ID
    if prov == "anilist":
        if not client_id and settings.ANILIST_CLIENT_ID:
            client_id = settings.ANILIST_CLIENT_ID
        if not client_secret and settings.ANILIST_CLIENT_SECRET:
            client_secret = settings.ANILIST_CLIENT_SECRET
        if client_id and client_secret and not cfg:
            enabled = True

    checks["provider_enabled"] = enabled
    checks["credentials_present"] = bool(
        client_id and (prov == "google" or client_secret)
    )

    try:
        async with httpx.AsyncClient(timeout=8.0, verify=build_ssl_context()) as client:
            if prov == "anilist":
                resp = await client.post(
                    probe_urls[prov],
                    json={"query": "query { __typename }"},
                    headers={"Content-Type": "application/json", "Accept": "application/json"},
                )
            else:
                resp = await client.get(probe_urls[prov], headers={"Accept": "application/json"})
        checks["endpoint_reachable"] = True
        checks["upstream_healthy"] = resp.status_code == 200
        latency = int((time.perf_counter() - start) * 1000)

        if not enabled:
            return {
                "success": False,
                "provider": prov,
                "latency_ms": latency,
                "checks": checks,
                "message": f"{prov.title()} OAuth is disabled in configuration.",
                "error_detail": f"Upstream API reachable ({latency}ms), but {prov}_enabled is false.",
            }

        if not checks["credentials_present"]:
            return {
                "success": False,
                "provider": prov,
                "latency_ms": latency,
                "checks": checks,
                "message": f"{prov.title()} OAuth credentials are incomplete.",
                "error_detail": "Missing Client ID" + ("" if prov == "google" else " or Client Secret") + ".",
            }

        if not checks["upstream_healthy"]:
            return {
                "success": False,
                "provider": prov,
                "latency_ms": latency,
                "checks": checks,
                "message": f"{prov.title()} OAuth upstream returned HTTP {resp.status_code}.",
                "error_detail": f"Probe endpoint returned HTTP {resp.status_code}.",
            }

        return {
            "success": True,
            "provider": prov,
            "latency_ms": latency,
            "checks": checks,
            "message": f"{prov.title()} OAuth verified cleanly in {latency}ms.",
            "error_detail": None,
        }
    except httpx.RequestError as exc:
        latency = int((time.perf_counter() - start) * 1000)
        return {
            "success": False,
            "provider": prov,
            "latency_ms": latency,
            "checks": checks,
            "message": f"Cannot reach {prov.title()} OAuth endpoint.",
            "error_detail": str(exc)[:400],
        }
