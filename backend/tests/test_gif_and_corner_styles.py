import json
from unittest.mock import AsyncMock, patch

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError
from sqlalchemy import delete

from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.schemas.user import UserPreferencesPatch
from app.services.gif_service import (
    GIF_PROVIDER_SETTINGS_KEY,
    GifItemResponse,
    GifProviderConfigUpdate,
    GifService,
)


def test_corner_style_accepts_five_presets_and_rejects_invalid():
    for style in ("sharp", "subtle", "standard", "soft", "pill"):
        parsed = UserPreferencesPatch(corner_style=style)
        assert parsed.corner_style == style

    with pytest.raises(ValidationError):
        UserPreferencesPatch(corner_style="invalid_radius")


@pytest.mark.asyncio
async def test_gif_config_encrypted_masked_and_excluded_from_public_flags():
    secret_key = "klipy_test_secret_value_987654"
    async with async_session_factory() as db:
        prev = await db.get(SystemSetting, GIF_PROVIDER_SETTINGS_KEY)
        prev_val = prev.value_json if prev else None
        try:
            updated = await GifService.update_admin_config(
                db,
                GifProviderConfigUpdate(
                    provider="klipy",
                    klipy_api_key=secret_key,
                ),
                updated_by="pytest_admin",
            )
            assert updated.provider == "klipy"
            assert updated.has_klipy_key is True
            assert updated.klipy_source == "admin"
            assert updated.klipy_key_masked is not None
            assert secret_key not in updated.klipy_key_masked
            assert secret_key not in updated.model_dump_json()

            # Verify DB row stores AES-256-GCM ciphertext ("enc:" prefix), never plaintext
            raw_row = await db.get(SystemSetting, GIF_PROVIDER_SETTINGS_KEY)
            assert raw_row is not None
            assert secret_key not in (raw_row.value_json or "")
            parsed = json.loads(raw_row.value_json)
            assert parsed["klipy_api_key"].startswith("enc:")

            # Verify public flags endpoint never leaks gif_provider_config
            transport = ASGITransport(app=app)
            async with AsyncClient(transport=transport, base_url="http://test") as client:
                flags_res = await client.get("/api/v1/system/flags")
                assert flags_res.status_code == 200
                assert "gif_provider_config" not in flags_res.text
                assert secret_key not in flags_res.text

                # Verify unauthenticated /community/gifs is rejected
                unauth_res = await client.get("/api/v1/community/gifs")
                assert unauth_res.status_code in (401, 403)

            # Mock upstream fetch to verify proxy search normalization
            with patch.object(
                GifService,
                "_fetch_upstream",
                new=AsyncMock(
                    return_value=(
                        [
                            GifItemResponse(
                                id="g1",
                                title="Anime Wave",
                                preview_url="https://cdn.klipy.com/wave-sm.gif",
                                url="https://cdn.klipy.com/wave-hd.gif",
                                width=320,
                                height=240,
                            )
                        ],
                        True,
                    )
                ),
            ):
                res = await GifService.search_gifs(db, q="wave_test_unique", page=1, limit=12)
                assert res.configured is True
                assert res.provider == "klipy"
                assert res.has_next is True
                assert len(res.items) == 1
                assert res.items[0].url == "https://cdn.klipy.com/wave-hd.gif"
        finally:
            if prev_val is None:
                await db.execute(
                    delete(SystemSetting).where(SystemSetting.key == GIF_PROVIDER_SETTINGS_KEY)
                )
            else:
                row = await db.get(SystemSetting, GIF_PROVIDER_SETTINGS_KEY)
                if row:
                    row.value_json = prev_val
            await db.commit()


def test_klipy_parser_drops_non_https_urls():
    items, has_next = GifService._parse_klipy_items(
        {
            "data": {
                "has_next": True,
                "data": [
                    {
                        "id": "safe",
                        "title": "Safe GIF",
                        "file": {
                            "hd": {"gif": {"url": "https://cdn.klipy.com/ok.gif", "width": 400, "height": 300}},
                            "sm": {"gif": {"url": "https://cdn.klipy.com/ok-sm.gif"}},
                        },
                    },
                    {
                        "id": "unsafe",
                        "title": "Insecure GIF",
                        "file": {
                            "hd": {"gif": {"url": "http://insecure.example/bad.gif"}},
                            "sm": {"gif": {"url": "http://insecure.example/bad-sm.gif"}},
                        },
                    },
                ],
            }
        }
    )
    assert has_next is True
    assert [i.id for i in items] == ["safe"]
