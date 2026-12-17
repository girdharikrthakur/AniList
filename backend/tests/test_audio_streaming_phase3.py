import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.audio_track import AnimeAudioTrack
from app.models.user import User
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_regional_audio_tracks_and_legal_streaming_links(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))

    uid = uuid.uuid4().hex[:8]
    al_id = 920000 + int(uid[:4], 16)
    anime_id = None
    admin_id = None
    user_id = None

    try:
        async with async_session_factory() as db:
            # 1. Create plain user and admin user
            plain_user = User(
                email=f"plain_{uid}@anitrack.com",
                username=f"plain_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            admin_user = User(
                email=f"curator_{uid}@anitrack.com",
                username=f"curator_{uid}",
                role="admin",
                is_active=True,
                is_verified=True,
            )
            db.add_all([plain_user, admin_user])
            await db.flush()
            user_id = plain_user.id
            admin_id = admin_user.id

            # 2. Upsert anime from realistic AniList payload with Japanese + English VA + Muse Asia link
            al_payload = {
                "id": al_id,
                "idMal": 992001,
                "title": {"romaji": f"Phase3 Dub Test {uid}", "english": f"Phase 3 Dub {uid}", "native": None},
                "format": "TV",
                "status": "RELEASING",
                "episodes": 12,
                "duration": 24,
                "season": "SPRING",
                "seasonYear": 2026,
                "averageScore": 85,
                "popularity": 999999,
                "countryOfOrigin": "JP",
                "genres": ["Action"],
                "externalLinks": [
                    {"site": "Muse Asia", "url": "https://www.youtube.com/@MuseAsia", "type": "STREAMING"},
                    {"site": "Crunchyroll", "url": "https://www.crunchyroll.com/series/test", "type": "STREAMING"},
                ],
                "characters": {
                    "edges": [
                        {
                            "role": "MAIN",
                            "node": {"id": 88001, "name": {"full": "Hero One"}, "favourites": 100},
                            "voiceActors": [
                                {"name": {"full": "JP VA"}, "languageV2": "Japanese"},
                                {"name": {"full": "EN VA"}, "languageV2": "English"},
                            ],
                        }
                    ]
                },
            }
            anime = await AnimeService.upsert_from_anilist(db, al_payload)
            anime_id = anime.id

            tracks = (
                await db.execute(select(AnimeAudioTrack).where(AnimeAudioTrack.anime_id == anime_id))
            ).scalars().all()
            langs_db = {t.language for t in tracks}
            assert "Japanese" in langs_db
            assert "English" in langs_db
            # Never fabricates Tamil/Telugu when unverified
            assert "Tamil" not in langs_db
            assert "Telugu" not in langs_db

        plain_headers = {"Authorization": f"Bearer {create_access_token({'sub': str(user_id), 'role': 'user'})}"}
        admin_headers = {"Authorization": f"Bearer {create_access_token({'sub': str(admin_id), 'role': 'admin'})}"}

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 3. Non-admin forbidden from modifying curated audio tracks
            forbid = await client.put(
                f"/api/v1/anime/{anime_id}/audio-tracks",
                json={"tracks": [{"language": "Tamil", "dub_status": "CONFIRMED", "platform": "Crunchyroll"}]},
                headers=plain_headers,
            )
            assert forbid.status_code == 403

            # 4. Curator adds verified Hindi, Tamil, Telugu tracks + Ani-One India link
            put_audio = await client.put(
                f"/api/v1/anime/{anime_id}/audio-tracks",
                json={
                    "tracks": [
                        {"language": "Hindi", "dub_status": "SIMULDUB", "platform": "Crunchyroll"},
                        {"language": "Tamil", "dub_status": "CONFIRMED", "platform": "Crunchyroll"},
                        {"language": "Telugu", "dub_status": "CONFIRMED", "platform": "Crunchyroll"},
                    ]
                },
                headers=admin_headers,
            )
            assert put_audio.status_code == 200
            assert {x["language"] for x in put_audio.json()} >= {"Japanese", "English", "Hindi", "Tamil", "Telugu"}

            put_links = await client.put(
                f"/api/v1/anime/{anime_id}/streaming-links",
                json={
                    "links": [
                        {
                            "site": "Ani-One India",
                            "url": "https://www.youtube.com/@AniOneIndia",
                            "audio_languages": ["Japanese", "Hindi"],
                        }
                    ]
                },
                headers=admin_headers,
            )
            assert put_links.status_code == 200
            ani_one = next(x for x in put_links.json() if x["site"] == "Ani-One India")
            assert ani_one["is_free_with_ads"] is True
            assert ani_one["region_codes"] == "IN,ASIA"

            # 5. Detail endpoint returns full audio_tracks & region/free streaming metadata
            detail_res = await client.get(f"/api/v1/anime/{anime_id}")
            assert detail_res.status_code == 200
            detail = detail_res.json()
            assert {"Japanese", "English", "Hindi", "Tamil", "Telugu"}.issubset(set(detail["available_languages"]))
            muse = next(s for s in detail["streaming_links"] if s["site"] == "Muse Asia")
            assert muse["is_free_with_ads"] is True
            assert muse["region_codes"] == "IN,ASIA"

            # 6. List/Search endpoint exposes available_languages & watch_platforms on cards
            search_res = await client.get("/api/v1/search", params={"q": f"Phase 3 Dub {uid}"})
            assert search_res.status_code == 200
            card_item = next(x for x in search_res.json()["items"] if x["id"] == anime_id)
            assert "Hindi" in card_item["available_languages"]
            assert "Tamil" in card_item["available_languages"]
            assert "Telugu" in card_item["available_languages"]
            assert "Crunchyroll" in card_item["watch_platforms"]
            assert "Muse Asia" in card_item["watch_platforms"]
    finally:
        async with async_session_factory() as db:
            if anime_id:
                a = await db.get(Anime, anime_id)
                if a:
                    await db.delete(a)
            for uid_del in (user_id, admin_id):
                if uid_del:
                    u = await db.get(User, uid_del)
                    if u:
                        await db.delete(u)
            await db.commit()


@pytest.mark.asyncio
async def test_va_language_bulk_hydration_and_cover_dub_preference():
    from app.models.character import Character, VoiceActor
    from app.schemas.anime import AnimeListItem
    from app.schemas.user import UserPreferencesData, UserPreferencesPatch
    from app.services.audio_streaming_service import AudioStreamingService

    prefs = UserPreferencesData()
    assert prefs.cover_dub_language == "all"
    patch = UserPreferencesPatch(cover_dub_language="HI")
    assert patch.cover_dub_language == "HI"

    uid = uuid.uuid4().hex[:8]
    al_id = 930000 + int(uid[:4], 16)
    anime_id = None

    try:
        async with async_session_factory() as db:
            anime = Anime(
                anilist_id=al_id,
                title_romaji=f"VA Hydration {uid}",
                title_english=f"VA Hydration {uid}",
                format="TV",
                status="RELEASING",
                episodes=None,
            )
            db.add(anime)
            await db.flush()
            anime_id = anime.id

            ch = Character(anime_id=anime_id, anilist_char_id=880000 + int(uid[:4], 16), name_full="Hero VA", role="MAIN")
            db.add(ch)
            await db.flush()

            db.add_all([
                VoiceActor(character_id=ch.id, name_full="VA En", language="English"),
                VoiceActor(character_id=ch.id, name_full="VA Hi", language="Hindi"),
            ])
            await db.commit()

            card = AnimeListItem(
                id=anime_id,
                title_romaji=anime.title_romaji,
                available_languages=[],
            )
            await AudioStreamingService.enrich_available_languages_bulk(db, [card])
            assert "English" in card.available_languages
            assert "Hindi" in card.available_languages
    finally:
        async with async_session_factory() as db:
            if anime_id:
                a = await db.get(Anime, anime_id)
                if a:
                    await db.delete(a)
            await db.commit()
