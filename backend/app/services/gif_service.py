from __future__ import annotations

import json
import logging
from typing import Any, Dict, List, Literal, Optional
from urllib.parse import quote, urlparse

import httpx
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.crypto import decrypt_setting_secret, encrypt_setting_secret
from app.config import settings
from app.core.cache import cache_service
from app.core.time_utils import utc_now
from app.models.admin import SystemSetting

logger = logging.getLogger("anitrack.gif")

GIF_PROVIDER_SETTINGS_KEY = "gif_provider_config"
GifProviderName = Literal["klipy", "giphy"]


def _mask_secret(secret: Optional[str]) -> Optional[str]:
    clean = (secret or "").strip()
    if not clean:
        return None
    if len(clean) <= 8:
        return "••••••••"
    return f"{clean[:3]}••••{clean[-4:]}"


def _safe_https_url(raw_url: Any) -> Optional[str]:
    if not isinstance(raw_url, str):
        return None
    url = raw_url.strip()
    if not url:
        return None
    parsed = urlparse(url)
    if parsed.scheme != "https" or not parsed.netloc:
        return None
    return url


class GifProviderConfigResponse(BaseModel):
    provider: GifProviderName = "klipy"
    has_klipy_key: bool = False
    klipy_key_masked: Optional[str] = None
    klipy_source: Literal["admin", "env", "none"] = "none"
    has_giphy_key: bool = False
    giphy_key_masked: Optional[str] = None
    giphy_source: Literal["admin", "env", "none"] = "none"
    active_ready: bool = False
    updated_at: Optional[str] = None
    updated_by: Optional[str] = None


class GifProviderConfigUpdate(BaseModel):
    provider: Optional[GifProviderName] = None
    klipy_api_key: Optional[str] = Field(default=None, max_length=256)
    giphy_api_key: Optional[str] = Field(default=None, max_length=256)
    clear_klipy_key: bool = False
    clear_giphy_key: bool = False


class GifProviderTestRequest(BaseModel):
    provider: Optional[GifProviderName] = None
    api_key: Optional[str] = Field(default=None, max_length=256)


class GifProviderTestResponse(BaseModel):
    ok: bool
    provider: GifProviderName
    sample_count: int = 0
    message: str


class GifItemResponse(BaseModel):
    id: str
    title: str = ""
    preview_url: str
    url: str
    width: int = 0
    height: int = 0


class GifSearchResponse(BaseModel):
    configured: bool
    provider: GifProviderName
    items: List[GifItemResponse] = Field(default_factory=list)
    page: int = 1
    has_next: bool = False
    message: Optional[str] = None


class GifService:
    """Server-side GIF proxy and encrypted provider key manager (KLIPY / GIPHY)."""

    @staticmethod
    async def _load_raw_config(db: AsyncSession) -> tuple[Dict[str, Any], Optional[SystemSetting]]:
        row = await db.get(SystemSetting, GIF_PROVIDER_SETTINGS_KEY)
        if not row or not row.value_json:
            return {}, row
        try:
            data = json.loads(row.value_json)
            if not isinstance(data, dict):
                return {}, row
        except Exception:
            return {}, row
        out = dict(data)
        for field in ("klipy_api_key", "giphy_api_key"):
            raw_val = out.get(field)
            if isinstance(raw_val, str) and raw_val.strip():
                try:
                    out[field] = decrypt_setting_secret(raw_val)
                except Exception:
                    out[field] = ""
        return out, row

    @staticmethod
    def _resolve_key(
        raw: Dict[str, Any],
        provider: GifProviderName,
    ) -> tuple[Optional[str], Literal["admin", "env", "none"]]:
        if provider == "klipy":
            admin_key = str(raw.get("klipy_api_key") or "").strip()
            if admin_key:
                return admin_key, "admin"
            env_key = (settings.KLIPY_API_KEY or "").strip()
            if env_key:
                return env_key, "env"
            return None, "none"
        admin_key = str(raw.get("giphy_api_key") or "").strip()
        if admin_key:
            return admin_key, "admin"
        env_key = (settings.GIPHY_API_KEY or "").strip()
        if env_key:
            return env_key, "env"
        return None, "none"

    @classmethod
    async def get_admin_config(cls, db: AsyncSession) -> GifProviderConfigResponse:
        raw, row = await cls._load_raw_config(db)
        provider: GifProviderName = "giphy" if raw.get("provider") == "giphy" else "klipy"
        klipy_key, klipy_src = cls._resolve_key(raw, "klipy")
        giphy_key, giphy_src = cls._resolve_key(raw, "giphy")
        active_ready = bool(klipy_key) if provider == "klipy" else bool(giphy_key)
        return GifProviderConfigResponse(
            provider=provider,
            has_klipy_key=bool(klipy_key),
            klipy_key_masked=_mask_secret(klipy_key),
            klipy_source=klipy_src,
            has_giphy_key=bool(giphy_key),
            giphy_key_masked=_mask_secret(giphy_key),
            giphy_source=giphy_src,
            active_ready=active_ready,
            updated_at=row.updated_at.isoformat() if row and row.updated_at else None,
            updated_by=row.updated_by if row else None,
        )

    @classmethod
    async def update_admin_config(
        cls,
        db: AsyncSession,
        payload: GifProviderConfigUpdate,
        updated_by: str,
    ) -> GifProviderConfigResponse:
        raw, row = await cls._load_raw_config(db)
        provider: GifProviderName = (
            payload.provider
            if payload.provider in {"klipy", "giphy"}
            else ("giphy" if raw.get("provider") == "giphy" else "klipy")
        )
        klipy_stored = str(raw.get("klipy_api_key") or "").strip()
        giphy_stored = str(raw.get("giphy_api_key") or "").strip()

        if payload.clear_klipy_key:
            klipy_stored = ""
        elif payload.klipy_api_key is not None and payload.klipy_api_key.strip():
            klipy_stored = payload.klipy_api_key.strip()

        if payload.clear_giphy_key:
            giphy_stored = ""
        elif payload.giphy_api_key is not None and payload.giphy_api_key.strip():
            giphy_stored = payload.giphy_api_key.strip()

        persist: Dict[str, Any] = {"provider": provider}
        if klipy_stored:
            persist["klipy_api_key"] = encrypt_setting_secret(klipy_stored)
        if giphy_stored:
            persist["giphy_api_key"] = encrypt_setting_secret(giphy_stored)

        serialized = json.dumps(persist)
        now = utc_now()
        if row:
            row.value_json = serialized
            row.updated_by = updated_by
            row.updated_at = now
        else:
            db.add(
                SystemSetting(
                    key=GIF_PROVIDER_SETTINGS_KEY,
                    value_json=serialized,
                    description="Encrypted GIF provider configuration (KLIPY / GIPHY)",
                    updated_by=updated_by,
                    updated_at=now,
                )
            )
        await db.commit()
        return await cls.get_admin_config(db)

    @staticmethod
    def _parse_klipy_items(payload: Any) -> tuple[List[GifItemResponse], bool]:
        items: List[GifItemResponse] = []
        has_next = False
        if not isinstance(payload, dict):
            return items, has_next
        data_obj = payload.get("data")
        if isinstance(data_obj, dict):
            has_next = bool(data_obj.get("has_next", False))
            rows = data_obj.get("data") or data_obj.get("items") or []
        elif isinstance(data_obj, list):
            rows = data_obj
        else:
            rows = payload.get("results") or []

        if not isinstance(rows, list):
            return items, has_next

        for entry in rows:
            if not isinstance(entry, dict):
                continue
            file_map = entry.get("file") if isinstance(entry.get("file"), dict) else {}
            hd_gif = (
                file_map.get("hd", {}).get("gif", {})
                if isinstance(file_map.get("hd"), dict)
                else {}
            )
            md_gif = (
                file_map.get("md", {}).get("gif", {})
                if isinstance(file_map.get("md"), dict)
                else {}
            )
            sm_gif = (
                file_map.get("sm", {}).get("gif", {})
                if isinstance(file_map.get("sm"), dict)
                else {}
            )
            # Support Tenor/Klipy alternate media_formats shape as fallback
            media_formats = (
                entry.get("media_formats")
                if isinstance(entry.get("media_formats"), dict)
                else {}
            )
            full_url = (
                _safe_https_url(hd_gif.get("url"))
                or _safe_https_url(md_gif.get("url"))
                or _safe_https_url((media_formats.get("gif") or {}).get("url"))
                or _safe_https_url(entry.get("url"))
            )
            preview_url = (
                _safe_https_url(sm_gif.get("url"))
                or _safe_https_url(md_gif.get("url"))
                or _safe_https_url((media_formats.get("tinygif") or {}).get("url"))
                or full_url
            )
            if not full_url or not preview_url:
                continue
            width = int(md_gif.get("width") or hd_gif.get("width") or 0)
            height = int(md_gif.get("height") or hd_gif.get("height") or 0)
            items.append(
                GifItemResponse(
                    id=str(entry.get("id") or entry.get("slug") or len(items)),
                    title=str(entry.get("title") or "").strip()[:120],
                    preview_url=preview_url,
                    url=full_url,
                    width=max(0, width),
                    height=max(0, height),
                )
            )
        return items, has_next

    @staticmethod
    def _parse_giphy_items(
        payload: Any,
        *,
        offset: int,
        limit: int,
    ) -> tuple[List[GifItemResponse], bool]:
        items: List[GifItemResponse] = []
        if not isinstance(payload, dict):
            return items, False
        rows = payload.get("data")
        if not isinstance(rows, list):
            return items, False
        for entry in rows:
            if not isinstance(entry, dict):
                continue
            images = entry.get("images") if isinstance(entry.get("images"), dict) else {}
            orig = images.get("original") if isinstance(images.get("original"), dict) else {}
            fixed = images.get("fixed_width") if isinstance(images.get("fixed_width"), dict) else {}
            full_url = _safe_https_url(orig.get("url")) or _safe_https_url(fixed.get("url"))
            preview_url = _safe_https_url(fixed.get("url")) or full_url
            if not full_url or not preview_url:
                continue
            try:
                width = int(fixed.get("width") or orig.get("width") or 0)
            except (TypeError, ValueError):
                width = 0
            try:
                height = int(fixed.get("height") or orig.get("height") or 0)
            except (TypeError, ValueError):
                height = 0
            items.append(
                GifItemResponse(
                    id=str(entry.get("id") or len(items)),
                    title=str(entry.get("title") or "").strip()[:120],
                    preview_url=preview_url,
                    url=full_url,
                    width=max(0, width),
                    height=max(0, height),
                )
            )
        pagination = payload.get("pagination") if isinstance(payload.get("pagination"), dict) else {}
        total_count = int(pagination.get("total_count") or 0)
        has_next = offset + limit < total_count if total_count > 0 else len(items) >= limit
        return items, has_next

    @classmethod
    async def _fetch_upstream(
        cls,
        provider: GifProviderName,
        api_key: str,
        *,
        q: str,
        page: int,
        limit: int,
    ) -> tuple[List[GifItemResponse], bool]:
        async with httpx.AsyncClient(timeout=6.0) as client:
            if provider == "klipy":
                base = settings.KLIPY_BASE_URL.rstrip("/")
                safe_key = quote(api_key, safe="")
                if q:
                    url = f"{base}/{safe_key}/gifs/search"
                    params: Dict[str, Any] = {
                        "q": q,
                        "page": page,
                        "per_page": limit,
                        "customer_id": "anitrack",
                    }
                else:
                    url = f"{base}/{safe_key}/gifs/trending"
                    params = {
                        "page": page,
                        "per_page": limit,
                        "customer_id": "anitrack",
                    }
                resp = await client.get(url, params=params)
                resp.raise_for_status()
                return cls._parse_klipy_items(resp.json())

            offset = (page - 1) * limit
            if q:
                url = "https://api.giphy.com/v1/gifs/search"
                params = {
                    "api_key": api_key,
                    "q": q,
                    "limit": limit,
                    "offset": offset,
                    "rating": "pg-13",
                }
            else:
                url = "https://api.giphy.com/v1/gifs/trending"
                params = {
                    "api_key": api_key,
                    "limit": limit,
                    "offset": offset,
                    "rating": "pg-13",
                }
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            return cls._parse_giphy_items(resp.json(), offset=offset, limit=limit)

    @classmethod
    async def search_gifs(
        cls,
        db: AsyncSession,
        *,
        q: str = "",
        page: int = 1,
        limit: int = 24,
    ) -> GifSearchResponse:
        clean_q = q.strip()[:80]
        bounded_page = max(1, min(50, page))
        bounded_limit = max(1, min(36, limit))

        raw, _ = await cls._load_raw_config(db)
        preferred: GifProviderName = "giphy" if raw.get("provider") == "giphy" else "klipy"
        fallback: GifProviderName = "klipy" if preferred == "giphy" else "giphy"

        chosen_provider: GifProviderName = preferred
        api_key, _ = cls._resolve_key(raw, preferred)
        if not api_key:
            fb_key, _ = cls._resolve_key(raw, fallback)
            if fb_key:
                chosen_provider = fallback
                api_key = fb_key

        if not api_key:
            return GifSearchResponse(
                configured=False,
                provider=preferred,
                items=[],
                page=bounded_page,
                has_next=False,
                message="GIF search is not configured yet. Add a KLIPY or GIPHY API key in Admin Settings.",
            )

        cache_key = f"gifs:v1:{chosen_provider}:{clean_q.lower()}:{bounded_page}:{bounded_limit}"
        cached = await cache_service.get_json(cache_key)
        if isinstance(cached, dict):
            try:
                return GifSearchResponse.model_validate(cached)
            except Exception:
                pass

        try:
            items, has_next = await cls._fetch_upstream(
                chosen_provider,
                api_key,
                q=clean_q,
                page=bounded_page,
                limit=bounded_limit,
            )
        except httpx.HTTPStatusError as exc:
            logger.warning(
                "GIF upstream returned HTTP %s for provider=%s",
                exc.response.status_code,
                chosen_provider,
            )
            return GifSearchResponse(
                configured=True,
                provider=chosen_provider,
                items=[],
                page=bounded_page,
                has_next=False,
                message="GIF provider temporarily rejected the request. Check API key or quota in Admin Settings.",
            )
        except Exception as exc:
            logger.warning("GIF upstream error (%s) for provider=%s", type(exc).__name__, chosen_provider)
            return GifSearchResponse(
                configured=True,
                provider=chosen_provider,
                items=[],
                page=bounded_page,
                has_next=False,
                message="Unable to reach GIF provider right now. Try again shortly.",
            )

        result = GifSearchResponse(
            configured=True,
            provider=chosen_provider,
            items=items,
            page=bounded_page,
            has_next=has_next,
        )
        await cache_service.set_json(cache_key, result.model_dump(mode="json"), ttl_seconds=120)
        return result

    @classmethod
    async def test_connection(
        cls,
        db: AsyncSession,
        payload: GifProviderTestRequest,
    ) -> GifProviderTestResponse:
        raw, _ = await cls._load_raw_config(db)
        provider: GifProviderName = (
            payload.provider
            if payload.provider in {"klipy", "giphy"}
            else ("giphy" if raw.get("provider") == "giphy" else "klipy")
        )
        candidate_key = (payload.api_key or "").strip()
        if not candidate_key:
            stored_key, _ = cls._resolve_key(raw, provider)
            candidate_key = stored_key or ""
        if not candidate_key:
            return GifProviderTestResponse(
                ok=False,
                provider=provider,
                message=f"No {provider.upper()} API key configured yet.",
            )
        try:
            items, _ = await cls._fetch_upstream(
                provider,
                candidate_key,
                q="",
                page=1,
                limit=1,
            )
            return GifProviderTestResponse(
                ok=True,
                provider=provider,
                sample_count=len(items),
                message=f"{provider.upper()} connected cleanly ({len(items)} sample GIF fetched).",
            )
        except httpx.HTTPStatusError as exc:
            return GifProviderTestResponse(
                ok=False,
                provider=provider,
                message=f"{provider.upper()} returned HTTP {exc.response.status_code}. Verify the API key.",
            )
        except Exception as exc:
            return GifProviderTestResponse(
                ok=False,
                provider=provider,
                message=f"Connection failed ({type(exc).__name__}).",
            )
