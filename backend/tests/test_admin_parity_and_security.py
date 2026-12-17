import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.dependencies import invalidate_user_auth_cache
from app.main import app
from app.models.admin import AdminAuditLog, SystemSetting
from app.models.anime import Anime
from app.models.episode import Episode
from app.models.streaming import StreamingLink
from app.models.user import User
from app.services.admin_service import AdminService


@pytest.mark.asyncio
async def test_admin_parity_continuation_audio_episodes_security_and_oauth_masking():
    uid = uuid.uuid4().hex[:8]
    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    async with async_session_factory() as db:
        plain_user = User(
            email=f"parity_user_{uid}@anitrack.com",
            username=f"parity_user_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        super_admin = User(
            email=f"parity_admin_{uid}@anitrack.com",
            username=f"parity_admin_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        db.add_all([plain_user, super_admin])
        await db.flush()
        created_user_ids.extend([plain_user.id, super_admin.id])
        await db.commit()

        user_token = create_access_token({"sub": str(plain_user.id), "role": "user"})
        admin_token = create_access_token({"sub": str(super_admin.id), "role": "super_admin"})

    user_headers = {"Authorization": f"Bearer {user_token}"}
    admin_headers = {"Authorization": f"Bearer {admin_token}"}

    # Save previous auth config to restore cleanly
    async with async_session_factory() as db:
        prev_config = await AdminService.get_auth_oauth_raw_config(db)

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 1. Security: SSRF / XSS URL in manga_read_url is rejected (422)
            bad_url_res = await client.post(
                "/api/v1/admin/anime",
                headers=admin_headers,
                json={
                    "title_romaji": f"Bad URL Test {uid}",
                    "format": "TV",
                    "status": "FINISHED",
                    "manga_read_url": "javascript:alert(1)",
                },
            )
            assert bad_url_res.status_code == 422

            # 2. Create custom anime with full Phase 4 continuation fields
            create_res = await client.post(
                "/api/v1/admin/anime",
                headers=admin_headers,
                json={
                    "title_romaji": f"Admin Parity Anime {uid}",
                    "title_english": f"Admin Parity {uid}",
                    "format": "TV",
                    "status": "FINISHED",
                    "episodes": 12,
                    "manga_source_type": "Light Novel",
                    "manga_start_chapter": "42",
                    "manga_start_volume": "4",
                    "manga_adapted_range": "Vol. 1 - 3",
                    "manga_skipped_notes": "Interlude chapter skipped",
                    "manga_adaptation_notes": "Season 1 covers Vols 1-3 cleanly.",
                    "manga_read_url": "https://bookwalker.jp/series/test",
                    "manga_source_anilist_id": 123456,
                    "manga_verification_source": "admin_verified",
                },
            )
            assert create_res.status_code == 201, create_res.text
            created = create_res.json()
            anime_id = created["id"]
            created_anime_ids.append(anime_id)
            assert created["manga_adapted_range"] == "Vol. 1 - 3"
            assert created["manga_skipped_notes"] == "Interlude chapter skipped"
            assert created["manga_source_anilist_id"] == 123456
            assert created["manga_verification_source"] == "admin_verified"
            assert created["continuation_status"] == "VERIFIED"

            # 3. Security: Plain user blocked from episode & streaming & oauth admin endpoints
            assert (
                await client.post(
                    f"/api/v1/admin/anime/{anime_id}/episodes",
                    headers=user_headers,
                    json={"number": 1, "canon_type": "canon"},
                )
            ).status_code == 403
            assert (
                await client.post(
                    "/api/v1/admin/auth-security/config",
                    headers=user_headers,
                    json={},
                )
            ).status_code == 403

            # 4. Security: Invalid canon_type rejected (422)
            bad_ep = await client.post(
                f"/api/v1/admin/anime/{anime_id}/episodes",
                headers=admin_headers,
                json={"number": 1, "canon_type": "made_up_type"},
            )
            assert bad_ep.status_code == 422

            # 5. Upsert mixed_canon + filler episodes and enriched streaming link
            assert (
                await client.post(
                    f"/api/v1/admin/anime/{anime_id}/episodes",
                    headers=admin_headers,
                    json={"number": 1, "title": "Mixed Start", "canon_type": "mixed_canon"},
                )
            ).status_code == 200
            assert (
                await client.post(
                    f"/api/v1/admin/anime/{anime_id}/episodes",
                    headers=admin_headers,
                    json={"number": 2, "title": "Beach Trip", "canon_type": "filler"},
                )
            ).status_code == 200
            stream_res = await client.post(
                f"/api/v1/admin/anime/{anime_id}/streaming-links",
                headers=admin_headers,
                json={
                    "site": "Muse India",
                    "url": "https://www.youtube.com/@MuseIndia",
                    "type": "STREAMING",
                    "region_codes": "IN",
                    "is_free_with_ads": True,
                    "audio_languages": ["Hindi", "Japanese"],
                },
            )
            assert stream_res.status_code == 201, stream_res.text
            stream_data = stream_res.json()
            assert stream_data["region_codes"] == "IN"
            assert stream_data["is_free_with_ads"] is True
            assert stream_data["audio_languages"] == ["Hindi", "Japanese"]

            # 6. Admin detail reflects canon_breakdown, continuation_status, and enriched links
            admin_detail_res = await client.get(
                f"/api/v1/admin/anime/{anime_id}",
                headers=admin_headers,
            )
            assert admin_detail_res.status_code == 200
            admin_detail = admin_detail_res.json()
            assert admin_detail["canon_breakdown"] == {
                "total_episodes": 2,
                "canon_count": 0,
                "mixed_canon_count": 1,
                "anime_canon_count": 0,
                "filler_count": 1,
                "recap_count": 0,
                "filler_percentage": 50.0,
            }
            assert "Hindi" in admin_detail["available_languages"]
            assert "Muse India" in admin_detail["watch_platforms"]

            # 6b. Verify full Create <-> Edit <-> Public Detail parity across all classification/media fields
            patch_res = await client.patch(
                f"/api/v1/admin/anime/{anime_id}",
                headers=admin_headers,
                json={
                    "title_native": "アドミン検証",
                    "description": "Updated full parity synopsis.",
                    "format": "TV_SHORT",
                    "duration": 15,
                    "season": "SPRING",
                    "season_year": 2026,
                    "age_rating": "R-17+",
                    "age_rating_guide": "Violence",
                    "country_of_origin": "JP",
                    "original_source": "LIGHT_NOVEL",
                    "broadcast_day": "Sundays",
                    "broadcast_time": "22:30",
                    "trailer_url": "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                    "trailer_site": "youtube",
                    "trailer_thumbnail": "https://cdn.example.com/thumb.jpg",
                    "synonyms": ["Parity Alt", "PARITY-S1"],
                    "themes": {"openings": ["OP 1"], "endings": ["ED 1"]},
                    "imdb_votes": "12,500",
                    "popularity": 8800,
                    "trending": 320,
                },
            )
            assert patch_res.status_code == 200, patch_res.text
            pub_res = await client.get(f"/api/v1/anime/{anime_id}")
            assert pub_res.status_code == 200, pub_res.text
            pub = pub_res.json()
            assert pub["title_native"] == "アドミン検証"
            assert pub["description"] == "Updated full parity synopsis."
            assert pub["format"] == "TV_SHORT"
            assert pub["duration"] == 15
            assert pub["age_rating"] == "R-17+"
            assert pub["age_rating_guide"] == "Violence"
            assert pub["country_of_origin"] == "JP"
            assert pub["original_source"] == "LIGHT_NOVEL"
            assert pub["broadcast_day"] == "Sundays"
            assert pub["broadcast_time"] == "22:30"
            assert pub["trailer_site"] == "youtube"
            assert pub["trailer_thumbnail"] == "https://cdn.example.com/thumb.jpg"
            assert pub["synonyms"] == ["Parity Alt", "PARITY-S1"]
            assert pub["themes"] == {"openings": ["OP 1"], "endings": ["ED 1"]}
            assert pub["imdb_votes"] == "12,500"
            assert pub["popularity"] == 8800
            assert pub["trending"] == 320

            # 7. OAuth Secret Masking & Preservation across repeated saves
            cfg_res = await client.get("/api/v1/admin/auth-security/config", headers=admin_headers)
            assert cfg_res.status_code == 200
            base_cfg = cfg_res.json()
            base_cfg["oauth"]["anilist_enabled"] = True
            base_cfg["oauth"]["anilist_client_id"] = f"cid_{uid}"
            base_cfg["oauth"]["anilist_client_secret"] = "secret_value_12345"
            base_cfg["oauth"]["anilist_redirect_uri"] = "anitrack://oauth/anilist/callback"

            save_1 = await client.post(
                "/api/v1/admin/auth-security/config",
                headers=admin_headers,
                json=base_cfg,
            )
            assert save_1.status_code == 200
            masked_payload = save_1.json()
            assert masked_payload["oauth"]["anilist_client_secret"].startswith("••••")
            assert "secret_value_12345" not in masked_payload["oauth"]["anilist_client_secret"]

            # Re-save submitting masked secret back (UI behavior when secret untouched)
            save_2 = await client.post(
                "/api/v1/admin/auth-security/config",
                headers=admin_headers,
                json=masked_payload,
            )
            assert save_2.status_code == 200

            async with async_session_factory() as db:
                raw_after = await AdminService.get_auth_oauth_raw_config(db)
                assert raw_after["anilist_client_secret"] == "secret_value_12345"
    finally:
        async with async_session_factory() as db:
            # Restore OAuth config
            row = (
                await db.execute(
                    delete(SystemSetting).where(SystemSetting.key == "auth_oauth_config")
                )
            )
            if prev_config:
                import json
                db.add(
                    SystemSetting(
                        key="auth_oauth_config",
                        value_json=json.dumps(prev_config),
                    )
                )
            if created_anime_ids:
                await db.execute(delete(StreamingLink).where(StreamingLink.anime_id.in_(created_anime_ids)))
                await db.execute(delete(Episode).where(Episode.anime_id.in_(created_anime_ids)))
                await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            if created_user_ids:
                for uid_cleanup in created_user_ids:
                    await invalidate_user_auth_cache(uid_cleanup)
                await db.execute(delete(AdminAuditLog).where(AdminAuditLog.actor_id.in_(created_user_ids)))
                await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.commit()
