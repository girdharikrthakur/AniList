import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.episode import Episode
from app.models.user import User
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.imdb_client import imdb_client


@pytest.mark.asyncio
async def test_manga_bridge_and_episode_notes_and_calendar(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        # 1. Create a user and an anime with episodes
        async with async_session_factory() as db:
            user = User(
                email=f"otaku_{uid}@anitrack.com",
                username=f"otaku_{uid}",
                role="user",
                is_active=True,
            )
            anime = Anime(
                title_romaji=f"Sousou no Frieren {uid}",
                title_english="Frieren: Beyond Journey's End",
                format="TV",
                status="FINISHED",
                episodes=28,
                duration=24,
                manga_source_type="Manga",
                manga_start_chapter="61",
                manga_start_volume="7",
                manga_adaptation_notes="Season 1 adapts chapters 1-60. Pick up reading at Chapter 61 (Vol 7)!",
            )
            db.add_all([user, anime])
            await db.commit()
            await db.refresh(user)
            await db.refresh(anime)

            ep1 = Episode(anime_id=anime.id, number=1, title="The Journey's End")
            ep2 = Episode(anime_id=anime.id, number=2, title="It Didn't Have to Be Magic...")
            db.add_all([ep1, ep2])
            await db.commit()

            token = create_access_token({"sub": str(user.id), "role": "user"})
            auth_headers = {"Authorization": f"Bearer {token}"}
            anime_id = anime.id

        # 2. Verify Anime Detail includes Manga Bridge
        detail_resp = await client.get(f"/api/v1/anime/{anime_id}")
        assert detail_resp.status_code == 200
        detail_data = detail_resp.json()
        assert detail_data["manga_source_type"] == "Manga"
        assert detail_data["manga_start_chapter"] == "61"
        assert detail_data["manga_start_volume"] == "7"
        assert "Chapter 61" in detail_data["manga_adaptation_notes"]

        # 2b. Verify unauthenticated guest can fetch notes without 401 error
        guest_notes = await client.get(f"/api/v1/anime/{anime_id}/episodes/notes")
        assert guest_notes.status_code == 200
        assert guest_notes.json() == []

        # 3. Add personal episode notes
        note_payload = {
            "note_text": "Himmel the hero was truly extraordinary. Beautiful OST!",
            "rating": 9.5,
            "is_spoiler": False,
        }
        put_resp = await client.put(
            f"/api/v1/anime/{anime_id}/episodes/1/note",
            headers=auth_headers,
            json=note_payload,
        )
        assert put_resp.status_code == 200
        note_data = put_resp.json()
        assert note_data["episode_number"] == 1
        assert note_data["rating"] == 9.5

        # 4. Fetch all notes for this anime
        notes_resp = await client.get(
            f"/api/v1/anime/{anime_id}/episodes/notes",
            headers=auth_headers,
        )
        assert notes_resp.status_code == 200
        notes_list = notes_resp.json()
        assert len(notes_list) == 1
        assert notes_list[0]["episode_number"] == 1

        # 5. Fetch Journey Receipt
        receipt_resp = await client.get(
            f"/api/v1/anime/{anime_id}/journey-receipt",
            headers=auth_headers,
        )
        assert receipt_resp.status_code == 200
        receipt = receipt_resp.json()
        assert receipt["anime_id"] == anime_id
        assert receipt["notes_count"] == 1
        assert receipt["average_note_rating"] == 9.5
        assert receipt["receipt_code"].startswith("ANITRACK-RC-")

        # 6. Fetch Airing Calendar .ics (unscheduled finished returns 404; real RELEASING returns .ics)
        cal_missing = await client.get(f"/api/v1/anime/{anime_id}/schedule/calendar.ics")
        assert cal_missing.status_code == 404

        import json
        from sqlalchemy import update
        async with async_session_factory() as db:
            await db.execute(
                update(Anime)
                .where(Anime.id == anime_id)
                .values(
                    status="RELEASING",
                    next_airing_episode_json=json.dumps({"episode": 5, "airingAt": 1776000000}),
                )
            )
            await db.commit()

        cal_resp = await client.get(f"/api/v1/anime/{anime_id}/schedule/calendar.ics")
        assert cal_resp.status_code == 200
        assert "text/calendar" in cal_resp.headers.get("content-type", "")
        ics_text = cal_resp.text
        assert "BEGIN:VCALENDAR" in ics_text
        assert "BEGIN:VEVENT" in ics_text
        assert "RRULE:FREQ=WEEKLY" in ics_text
