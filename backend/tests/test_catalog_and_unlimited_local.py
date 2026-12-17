import json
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
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client


@pytest.mark.asyncio
async def test_local_only_skips_online_and_unlimited_enriches_from_online_sources(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    created_ids = []
    anilist_calls = []

    async def _fail_if_called(*args, **kwargs):
        raise AssertionError("AniList client must NOT be called when explicit local_only=True")

    monkeypatch.setattr(anilist_client, "get_catalog_page", _fail_if_called)
    monkeypatch.setattr(anilist_client, "get_trending", _fail_if_called)
    monkeypatch.setattr(anilist_client, "get_seasonal", _fail_if_called)

    async with async_session_factory() as db:
        a1 = Anime(
            title_romaji=f"Local Only One {uid}",
            title_english=f"Local Only One {uid}",
            status="RELEASING",
            format="TV",
            season="FALL",
            season_year=2026,
            popularity=5000,
            trending=120,
            is_deleted=False,
        )
        db.add(a1)
        await db.flush()
        db.add(AnimeGenre(anime_id=a1.id, genre=f"TestGenre_{uid}"))
        await db.commit()
        created_ids.append(a1.id)

        # 1. Explicit local_only=True returns strictly local DB rows and NEVER calls online sources
        res_local = await AnimeService.list_anime(
            db=db,
            page=1,
            per_page=50,
            genre=f"TestGenre_{uid}",
            local_only=True,
        )
        assert res_local.total == 1
        assert len(res_local.items) == 1

    # 2. Now stub online sources and verify bounded per_page=50 DOES fetch & merge online data while per_page=0 is rejected
    online_anilist_id = 900000000 + (abs(hash(uid)) % 1000000)

    async def _mock_catalog_page(**kwargs):
        anilist_calls.append(kwargs)
        # First call passes tag/genre; simulate canonical vs non-canonical tag lookup returning an online item
        if kwargs.get("tag") == f"TestGenre_{uid}" or kwargs.get("search") == f"TestGenre_{uid}":
            return [
                {
                    "id": online_anilist_id,
                    "title": {
                        "romaji": f"Online Enriched {uid}",
                        "english": f"Online Enriched {uid}",
                    },
                    "format": "TV",
                    "status": "FINISHED",
                    "averageScore": 82,
                    "popularity": 7500,
                    "genres": ["Action", f"TestGenre_{uid}"],
                    "tags": [{"name": f"TestGenre_{uid}", "rank": 90, "isMediaSpoiler": False}],
                }
            ], False
        return [], False

    monkeypatch.setattr(anilist_client, "get_catalog_page", _mock_catalog_page)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        denied_unlim = await client.get(f"/api/v1/anime?genre=TestGenre_{uid}&per_page=0")
        assert denied_unlim.status_code == 422

        resp_unlim = await client.get(f"/api/v1/anime?genre=TestGenre_{uid}&per_page=50")
        assert resp_unlim.status_code == 200
        payload = resp_unlim.json()
        assert len(anilist_calls) >= 1
        assert payload["total"] >= 2
        titles = {item["title_romaji"] for item in payload["items"]}
        assert f"Local Only One {uid}" in titles
        assert f"Online Enriched {uid}" in titles

    # Track any newly upserted ID for cleanup
    async with async_session_factory() as db:
        await db.execute(delete(AnimeGenre).where(AnimeGenre.genre == f"TestGenre_{uid}"))
        await db.execute(delete(Anime).where(Anime.anilist_id == online_anilist_id))
        await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
        await db.commit()


@pytest.mark.asyncio
async def test_discover_bundle_unlimited_rails_include_online_sources_for_tags_and_seasonal(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    created_anilist_ids = []
    prev_setting_json = None
    online_id_tag = 910000000 + (abs(hash(uid)) % 1000000)
    online_id_season = online_id_tag + 1

    async def _mock_catalog_page(**kwargs):
        if kwargs.get("tag") in ("Vampire", "Vampires") or kwargs.get("search") == "Vampires":
            return [
                {
                    "id": online_id_tag,
                    "title": {"romaji": f"Online Vampire {uid}", "english": f"Online Vampire {uid}"},
                    "format": "TV",
                    "status": "FINISHED",
                    "averageScore": 84,
                    "popularity": 12000,
                    "genres": ["Supernatural", "Action"],
                    "tags": [{"name": "Vampire", "rank": 95, "isMediaSpoiler": False}],
                }
            ], False
        return [], False

    async def _mock_seasonal(season: str, year: int, page: int = 1, per_page: int = 20):
        return [
            {
                "id": online_id_season,
                "title": {"romaji": f"Online Seasonal {uid}", "english": f"Online Seasonal {uid}"},
                "format": "TV",
                "status": "RELEASING",
                "season": season,
                "seasonYear": year,
                "averageScore": 86,
                "popularity": 15000,
                "genres": ["Action"],
                "tags": [],
            }
        ]

    async def _mock_jikan(*args, **kwargs):
        return [], False

    monkeypatch.setattr(anilist_client, "get_catalog_page", _mock_catalog_page)
    monkeypatch.setattr(anilist_client, "get_seasonal", _mock_seasonal)
    monkeypatch.setattr(jikan_client, "search_anime", _mock_jikan)
    created_anilist_ids = [online_id_tag, online_id_season]

    rails_cfg = [
        {"id": "trending", "title": "Trending Now", "type": "builtin", "enabled": False, "limit": 15, "unlimited": False},
        {"id": "seasonal", "title": "Seasonal", "type": "builtin", "enabled": True, "limit": 0, "unlimited": True},
        {"id": "action", "title": "Action", "type": "builtin", "enabled": False, "limit": 20, "unlimited": False},
        {"id": "romance", "title": "Romance", "type": "builtin", "enabled": False, "limit": 20, "unlimited": False},
        {"id": "slice_of_life", "title": "Slice of Life", "type": "builtin", "enabled": False, "limit": 20, "unlimited": False},
        {"id": "psychological", "title": "Psychological", "type": "builtin", "enabled": False, "limit": 20, "unlimited": False},
        {"id": "sci_fi", "title": "Sci-Fi", "type": "builtin", "enabled": False, "limit": 20, "unlimited": False},
        {"id": "top_rated", "title": "Top Rated", "type": "builtin", "enabled": False, "limit": 25, "unlimited": False},
        {
            "id": f"vampires_{uid}",
            "title": "Blood Thirsty Vampires",
            "type": "genre",
            "genre": "Vampires",
            "tags": ["Vampire"],
            "enabled": True,
            "limit": 0,
            "unlimited": True,
        },
    ]

    try:
        async with async_session_factory() as db:
            setting = await db.get(SystemSetting, "discover_rails_config")
            if setting:
                prev_setting_json = setting.value_json
                setting.value_json = json.dumps(rails_cfg)
            else:
                db.add(SystemSetting(key="discover_rails_config", value_json=json.dumps(rails_cfg)))
            await db.commit()

        await cache_service.delete_prefix("catalog:discover_bundle:")

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.get("/api/v1/anime/discover-bundle?season=FALL&year=2026")
            assert res.status_code == 200
            data = res.json()
            assert any(item["title_romaji"] == f"Online Seasonal {uid}" for item in data["seasonal"])
            assert f"vampires_{uid}" in data["dynamic_rails"]
            assert any(
                item["title_romaji"] == f"Online Vampire {uid}"
                for item in data["dynamic_rails"][f"vampires_{uid}"]
            )
    finally:
        async with async_session_factory() as db:
            if prev_setting_json is not None:
                setting = await db.get(SystemSetting, "discover_rails_config")
                if setting:
                    setting.value_json = prev_setting_json
            else:
                await db.execute(delete(SystemSetting).where(SystemSetting.key == "discover_rails_config"))
            await db.execute(delete(Anime).where(Anime.anilist_id.in_(created_anilist_ids)))
            await db.commit()
        await cache_service.delete_prefix("catalog:discover_bundle:")


@pytest.mark.asyncio
async def test_admin_catalog_trending_and_genre_filters():
    uid = uuid.uuid4().hex[:8]
    created_ids = []
    admin_id = None

    try:
        async with async_session_factory() as db:
            admin_user = User(
                email=f"cat_admin_{uid}@anitrack.com",
                username=f"cat_admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            trend_a = Anime(
                title_romaji=f"Trending Genre Hit {uid}",
                title_english=f"Trending Genre Hit {uid}",
                status="RELEASING",
                format="TV",
                trending=999999,
                popularity=50000,
                is_deleted=False,
            )
            non_trend = Anime(
                title_romaji=f"Non Trending Genre {uid}",
                title_english=f"Non Trending Genre {uid}",
                status="FINISHED",
                format="TV",
                trending=None,
                popularity=45000,
                is_deleted=False,
            )
            other_trend = Anime(
                title_romaji=f"Trending Other Genre {uid}",
                title_english=f"Trending Other Genre {uid}",
                status="RELEASING",
                format="TV",
                trending=888888,
                popularity=40000,
                is_deleted=False,
            )
            db.add_all([admin_user, trend_a, non_trend, other_trend])
            await db.flush()
            admin_id = admin_user.id
            created_ids = [trend_a.id, non_trend.id, other_trend.id]
            db.add_all([
                AnimeGenre(anime_id=trend_a.id, genre=f"CatGenre_{uid}"),
                AnimeGenre(anime_id=non_trend.id, genre=f"CatGenre_{uid}"),
                AnimeGenre(anime_id=other_trend.id, genre=f"OtherGenre_{uid}"),
            ])
            await db.commit()

        token = create_access_token({"sub": str(admin_id)})
        headers = {"Authorization": f"Bearer {token}"}

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 1. Genres endpoint returns local genre counts
            g_res = await client.get("/api/v1/admin/anime/genres", headers=headers)
            assert g_res.status_code == 200
            genres_payload = g_res.json()
            match_g = next((g for g in genres_payload if g["genre"] == f"CatGenre_{uid}"), None)
            assert match_g is not None and match_g["count"] == 2

            # 2. Genre filter returns only matching genre
            list_g = await client.get(f"/api/v1/admin/anime?genre=CatGenre_{uid}", headers=headers)
            assert list_g.status_code == 200
            ids_g = {item["id"] for item in list_g.json()["items"]}
            assert ids_g == {trend_a.id, non_trend.id}

            # 3. Trending + Genre combined returns only trending item in that genre
            list_tg = await client.get(
                f"/api/v1/admin/anime?filter_by=trending&genre=CatGenre_{uid}",
                headers=headers,
            )
            assert list_tg.status_code == 200
            tg_items = list_tg.json()["items"]
            assert [item["id"] for item in tg_items] == [trend_a.id]
    finally:
        async with async_session_factory() as db:
            if created_ids:
                await db.execute(delete(AnimeGenre).where(AnimeGenre.anime_id.in_(created_ids)))
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
            if admin_id:
                await db.execute(delete(User).where(User.id == admin_id))
            await db.commit()
