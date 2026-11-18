from typing import Any, Dict, Optional
import httpx
from fastapi import HTTPException, status
from app.config import settings


async def verify_google_token(id_token: str, expected_client_id: Optional[str] = None) -> Dict[str, Any]:
    """
    Verify Google OAuth ID token using Google's tokeninfo API.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    client_id_to_check = expected_client_id or settings.GOOGLE_CLIENT_ID
    async with httpx.AsyncClient() as client:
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
            if client_id_to_check and data.get("aud") != client_id_to_check:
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
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Could not connect to Google OAuth service: {exc}",
            )


async def verify_discord_token(access_token: str) -> Dict[str, Any]:
    """
    Verify Discord OAuth access token using Discord's users/@me API.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    headers = {"Authorization": f"Bearer {access_token}"}
    async with httpx.AsyncClient() as client:
        try:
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
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Could not connect to Discord OAuth service: {exc}",
            )


async def verify_github_token(access_token: str) -> Dict[str, Any]:
    """
    Verify GitHub OAuth access token using GitHub's user API.
    Returns:
        Dict with email, name, avatar_url, email_verified, and provider_user_id.
    """
    headers = {
        "Authorization": f"Bearer {access_token}",
        "Accept": "application/vnd.github.v3+json",
    }
    async with httpx.AsyncClient() as client:
        try:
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
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Could not connect to GitHub OAuth service: {exc}",
            )
