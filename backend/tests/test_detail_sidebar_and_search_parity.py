import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.auth.jwt import create_access_token
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeGenre
from app.models.user import User
from app.models.watchlist import Watchlist


@pytest.mark.asyncio
async def test_anime_detail_recommendations_quick_index_and_social_settings():
    uid = uuid.uuid4().hex[:8]
    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    try:
        async with async_session_factory() as db:
            admin = User(
                email=f"rec_admin_{uid}@anitrack.com",
                username=f"rec_admin_{uid}",
                role="super_admin",
                is_active=True,
                is_verified=True,
            )
            viewer = User(
                email=f"rec_user_{uid}@anitrack.com",
                username=f"rec_user_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            target = Anime(
                title_romaji=f"Target Mystery {uid}",
                title_english=f"Target Mystery {uid}",
                format="TV",
                status="RELEASING",
                episodes=24,
                avg_score=8.7,
                popularity=120000,
            )
            target.genres = [AnimeGenre(genre="Mystery"), AnimeGenre(genre="Psychological")]

            similar = Anime(
                title_romaji=f"Similar Mystery {uid}",
                title_english=f"Similar Mystery {uid}",
                format="TV",
                status="FINISHED",
                episodes=12,
                avg_score=8.5,
                popularity=95000,
            )
            similar.genres = [AnimeGenre(genre="Mystery"), AnimeGenre(genre="Psychological")]

            fav_watched = Anime(
                title_romaji=f"Watched Sci-Fi {uid}",
                title_english=f"Watched Sci-Fi {uid}",
                format="TV",
                status="FINISHED",
                episodes=13,
                avg_score=9.0,
                popularity=90000,
            )
            fav_watched.genres = [AnimeGenre(genre="Sci-Fi")]

            scifi_rec = Anime(
                title_romaji=f"Recommended Sci-Fi {uid}",
                title_english=f"Recommended Sci-Fi {uid}",
                format="TV",
                status="FINISHED",
                episodes=24,
                avg_score=8.8,
                popularity=98000,
            )
            scifi_rec.genres = [AnimeGenre(genre="Sci-Fi"), AnimeGenre(genre="Mystery")]

            db.add_all([admin, viewer, target, similar, fav_watched, scifi_rec])
            await db.flush()
            created_user_ids = [admin.id, viewer.id]
            created_anime_ids = [target.id, similar.id, fav_watched.id, scifi_rec.id]

            db.add(
                Watchlist(
                    user_id=viewer.id,
                    anime_id=fav_watched.id,
                    status="COMPLETED",
                    score=9.5,
                    progress=13,
                )
            )
            await db.commit()

        admin_token = create_access_token({"sub": str(admin.id)})
        viewer_token = create_access_token({"sub": str(viewer.id)})
        await cache_service.delete("catalog:quick_search_index:v3")

        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            # 1. Guest recommendations return similar titles excluding target itself
            res_guest = await client.get(
                f"/api/v1/anime/{created_anime_ids[0]}/recommendations",
                params={"limit": 6},
            )
            assert res_guest.status_code == 200, res_guest.text
            guest_ids = [item["id"] for item in res_guest.json()]
            assert created_anime_ids[0] not in guest_ids
            assert created_anime_ids[1] in guest_ids

            # 2. Authenticated recommendations exclude watched anime & boost user's interest
            res_auth = await client.get(
                f"/api/v1/anime/{created_anime_ids[0]}/recommendations",
                params={"limit": 6},
                headers={"Authorization": f"Bearer {viewer_token}"},
            )
            assert res_auth.status_code == 200
            auth_ids = [item["id"] for item in res_auth.json()]
            assert created_anime_ids[2] not in auth_ids  # already watched
            assert created_anime_ids[3] in auth_ids  # Sci-Fi + Mystery match

            # 3. Quick index includes Discovery card parity fields (episodes, status, available_languages)
            res_qi = await client.get("/api/v1/search/quick-index", params={"limit": 500})
            assert res_qi.status_code == 200
            qi_items = res_qi.json()["items"]
            assert len(qi_items) >= 1
            sample_qi = qi_items[0]
            assert "episodes" in sample_qi
            assert "status" in sample_qi
            assert "available_languages" in sample_qi
            assert "aired_string" in sample_qi

            # 4. Admin social links validation rejects unsafe schemes & accepts valid 6-slot list
            res_bad = await client.patch(
                "/api/v1/admin/settings/community_social_links",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={
                    "value": [
                        {
                            "id": "slot_1",
                            "name": "Bad",
                            "icon": "globe",
                            "url": "javascript:alert(1)",
                            "enabled": True,
                        }
                    ]
                },
            )
            assert res_bad.status_code == 422

            res_ok = await client.patch(
                "/api/v1/admin/settings/community_social_links",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={
                    "value": [
                        {"id": "slot_1", "name": "Discord", "icon": "discord", "url": "https://discord.gg/test", "enabled": True},
                        {"id": "slot_2", "name": "X", "icon": "x", "url": "https://x.com/test", "enabled": True},
                        {"id": "slot_3", "name": "YouTube", "icon": "youtube", "url": "https://youtube.com/@test", "enabled": True},
                        {"id": "slot_4", "name": "Instagram", "icon": "instagram", "url": "https://instagram.com/test", "enabled": True},
                        {"id": "slot_5", "name": "Reddit", "icon": "reddit", "url": "https://reddit.com/r/test", "enabled": True},
                        {"id": "slot_6", "name": "Telegram", "icon": "telegram", "url": "https://t.me/test", "enabled": True},
                    ]
                },
            )
            assert res_ok.status_code == 200, res_ok.text

            # 5. Public flags expose social links & dual detail sidebar ad settings
            res_flags = await client.get("/api/v1/system/flags")
            assert res_flags.status_code == 200
            flags = res_flags.json()["flags"]
            assert len(flags["community_social_links"]) == 6
            assert flags["community_social_links"][0]["url"] == "https://discord.gg/test"
            assert "feature_detail_sidebar_ad_enabled" in flags
            assert "detail_sidebar_ad_payload" in flags
            assert "detail_sidebar_ad_secondary_payload" in flags
            assert flags["detail_sidebar_ad_default_slot"] in {"primary", "secondary", "builtin"}

            # 6. Validate secondary ad payload URLs and default slot allowlist
            res_bad_ad = await client.patch(
                "/api/v1/admin/settings/detail_sidebar_ad_secondary_payload",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={
                    "value": {
                        "title": "Bad Ad",
                        "subtitle": "Unsafe action URL",
                        "action_url": "javascript:alert(1)",
                    }
                },
            )
            assert res_bad_ad.status_code == 422

            res_good_ad = await client.patch(
                "/api/v1/admin/settings/detail_sidebar_ad_secondary_payload",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={
                    "value": {
                        "title": "Secondary Ad",
                        "subtitle": "Verified secondary sponsor",
                        "badge_label": "Featured",
                        "image_url": "https://example.com/ad2.png",
                        "action_label": "Open",
                        "action_url": "https://example.com/promo",
                    }
                },
            )
            assert res_good_ad.status_code == 200

            res_bad_slot = await client.patch(
                "/api/v1/admin/settings/detail_sidebar_ad_default_slot",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={"value": "invalid_slot"},
            )
            assert res_bad_slot.status_code == 422

            res_good_slot = await client.patch(
                "/api/v1/admin/settings/detail_sidebar_ad_default_slot",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={"value": "secondary"},
            )
            assert res_good_slot.status_code == 200
            assert res_good_slot.json()["value"] == "secondary"
    finally:
        async with async_session_factory() as db:
            await db.execute(delete(Watchlist).where(Watchlist.user_id.in_(created_user_ids)))
            await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.execute(
                delete(SystemSetting).where(
                    SystemSetting.key.in_(
                        [
                            "community_social_links",
                            "detail_sidebar_ad_secondary_payload",
                            "detail_sidebar_ad_default_slot",
                        ]
                    )
                )
            )
            await db.commit()
        await cache_service.delete("catalog:quick_search_index:v3")


@pytest.mark.asyncio
async def test_detail_recommendations_give_50_percent_weight_to_opened_anime_and_exclude_franchise():
    """Detail recommendations prioritize niche tag/genre similarity (50% weight) over generic popularity/huge watchlists and exclude direct franchise sequels."""
    import json
    from app.models.anime import AnimeTag

    uid = uuid.uuid4().hex[:8]
    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    try:
        async with async_session_factory() as db:
            viewer = User(
                email=f"weight_user_{uid}@anitrack.com",
                username=f"weight_user_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            # Niche opened title with Slice of Life + specific tags
            opened = Anime(
                anilist_id=881001,
                title_romaji=f"Cozy Shark Tale {uid}",
                title_english=f"Cozy Shark Tale {uid}",
                format="TV_SHORT",
                status="FINISHED",
                season_year=2025,
                avg_score=7.1,
                popularity=650,
                relations_json=json.dumps([
                    {
                        "relation": "Sequel",
                        "title": f"Cozy Shark Tale {uid} Season 2",
                        "anilist_id": 881002,
                        "media_type": "ANIME",
                    }
                ]),
            )
            opened.genres = [AnimeGenre(genre="Slice of Life")]
            opened.tags = [
                AnimeTag(name="Iyashikei", rank=94, is_spoiler=False),
                AnimeTag(name="Animals", rank=90, is_spoiler=False),
            ]

            sequel = Anime(
                anilist_id=881002,
                title_romaji=f"Cozy Shark Tale {uid} Season 2",
                title_english=f"Cozy Shark Tale {uid} Season 2",
                format="TV_SHORT",
                status="FINISHED",
                season_year=2026,
                avg_score=8.5,
                popularity=12000,
            )
            sequel.genres = [AnimeGenre(genre="Slice of Life")]
            sequel.tags = [
                AnimeTag(name="Iyashikei", rank=95, is_spoiler=False),
                AnimeTag(name="Animals", rank=92, is_spoiler=False),
            ]

            close_niche_match = Anime(
                anilist_id=881003,
                title_romaji=f"Cozy Puppy Garden {uid}",
                title_english=f"Cozy Puppy Garden {uid}",
                format="TV_SHORT",
                status="FINISHED",
                season_year=2024,
                avg_score=7.4,
                popularity=8500,
            )
            close_niche_match.genres = [AnimeGenre(genre="Slice of Life")]
            close_niche_match.tags = [
                AnimeTag(name="Iyashikei", rank=92, is_spoiler=False),
                AnimeTag(name="Animals", rank=88, is_spoiler=False),
            ]

            tone_mismatch_hit = Anime(
                anilist_id=881004,
                title_romaji=f"Dark Psychological Drama {uid}",
                title_english=f"Dark Psychological Drama {uid}",
                format="TV",
                status="FINISHED",
                season_year=2020,
                avg_score=9.3,
                popularity=980000,
            )
            tone_mismatch_hit.genres = [
                AnimeGenre(genre="Drama"),
                AnimeGenre(genre="Mystery"),
                AnimeGenre(genre="Psychological"),
                AnimeGenre(genre="Slice of Life"),
            ]
            tone_mismatch_hit.tags = []

            # Heavy action watchlist entries to verify unbounded watchlist affinity does not drown out the opened anime
            action_seeds = []
            for idx in range(6):
                a = Anime(
                    anilist_id=881010 + idx,
                    title_romaji=f"Action Watch {uid} {idx}",
                    title_english=f"Action Watch {uid} {idx}",
                    format="TV",
                    status="FINISHED",
                    avg_score=8.4,
                    popularity=400000,
                )
                a.genres = [AnimeGenre(genre="Action"), AnimeGenre(genre="Comedy")]
                action_seeds.append(a)

            action_candidate = Anime(
                anilist_id=881099,
                title_romaji=f"Pure Action Blockbuster {uid}",
                title_english=f"Pure Action Blockbuster {uid}",
                format="TV",
                status="FINISHED",
                avg_score=9.1,
                popularity=990000,
            )
            action_candidate.genres = [AnimeGenre(genre="Action"), AnimeGenre(genre="Comedy")]

            db.add_all(
                [viewer, opened, sequel, close_niche_match, tone_mismatch_hit, action_candidate, *action_seeds]
            )
            await db.flush()
            created_user_ids = [viewer.id]
            created_anime_ids = [
                opened.id,
                sequel.id,
                close_niche_match.id,
                tone_mismatch_hit.id,
                action_candidate.id,
                *[a.id for a in action_seeds],
            ]

            for a in action_seeds:
                db.add(
                    Watchlist(
                        user_id=viewer.id,
                        anime_id=a.id,
                        status="COMPLETED",
                        score=9.0,
                        progress=12,
                    )
                )
            await db.commit()

        viewer_token = create_access_token({"sub": str(viewer.id)})
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res_guest = await client.get(
                f"/api/v1/anime/{opened.id}/recommendations",
                params={"limit": 6},
            )
            assert res_guest.status_code == 200
            guest_ids = [item["id"] for item in res_guest.json()]
            assert opened.id not in guest_ids
            assert sequel.id not in guest_ids
            assert close_niche_match.id in guest_ids
            if tone_mismatch_hit.id in guest_ids:
                assert guest_ids.index(close_niche_match.id) < guest_ids.index(tone_mismatch_hit.id)

            res_auth = await client.get(
                f"/api/v1/anime/{opened.id}/recommendations",
                params={"limit": 6},
                headers={"Authorization": f"Bearer {viewer_token}"},
            )
            assert res_auth.status_code == 200
            auth_ids = [item["id"] for item in res_auth.json()]
            assert sequel.id not in auth_ids
            assert close_niche_match.id in auth_ids
            if action_candidate.id in auth_ids:
                assert auth_ids.index(close_niche_match.id) < auth_ids.index(action_candidate.id)
    finally:
        async with async_session_factory() as db:
            await db.execute(delete(Watchlist).where(Watchlist.user_id.in_(created_user_ids)))
            await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.commit()
