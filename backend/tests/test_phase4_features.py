import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User
from app.services.anime_service import AnimeService

MOCK_ANIME_P4 = {
    "id": 88822,
    "idMal": 88822,
    "title": {"romaji": "Jujutsu Kaisen Season 2", "english": "Jujutsu Kaisen Season 2", "native": "呪術廻戦"},
    "description": "The past and Shibuya Incident arcs.",
    "status": "FINISHED",
    "format": "TV",
    "episodes": 23,
    "duration": 24,
    "season": "SUMMER",
    "seasonYear": 2023,
    "averageScore": 89,
    "popularity": 45000,
    "trending": 98,
    "genres": ["Action", "Fantasy"],
    "tags": [{"name": "Shounen"}, {"name": "Super Power"}],
}


@pytest.mark.asyncio
async def test_seiyuu_constellation():
    from app.models.character import Character, VoiceActor

    uid = uuid.uuid4().hex[:8]
    va_shared_name = f"Kenjiro Tsuda {uid}"
    al_main = 980000 + int(uid[:4], 16)
    al_cross = 990000 + int(uid[:4], 16)

    async with async_session_factory() as db:
        anime_main = await AnimeService.upsert_from_anilist(
            db,
            {
                **MOCK_ANIME_P4,
                "id": al_main,
                "idMal": al_main,
                "title": {"romaji": f"Seiyuu Main {uid}", "english": f"Seiyuu Main {uid}"},
            },
        )
        anime_cross = await AnimeService.upsert_from_anilist(
            db,
            {
                **MOCK_ANIME_P4,
                "id": al_cross,
                "idMal": al_cross,
                "title": {"romaji": f"Cross Reference Show {uid}", "english": f"Cross Reference Show {uid}"},
            },
        )
        char_1 = Character(anime_id=anime_main.id, name_full=f"Hero Main {uid}", role="MAIN")
        char_2 = Character(anime_id=anime_cross.id, name_full=f"Side Cross {uid}", role="SUPPORTING")
        db.add_all([char_1, char_2])
        await db.flush()
        db.add_all(
            [
                VoiceActor(character_id=char_1.id, name_full=va_shared_name, language="Japanese"),
                VoiceActor(character_id=char_2.id, name_full=va_shared_name, language="Japanese"),
            ]
        )
        await db.commit()
        main_id = anime_main.id

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        res = await client.get(f"/api/v1/anime/{main_id}/seiyuu-constellation")
        assert res.status_code == 200, res.text
        data = res.json()
        assert data["anime_id"] == main_id
        assert len(data["constellation"]) >= 1
        node = next(n for n in data["constellation"] if n["voice_actor_name"] == va_shared_name)
        assert len(node["iconic_roles"]) >= 1
        assert node["iconic_roles"][0]["character_name"] == f"Side Cross {uid}"


@pytest.mark.asyncio
async def test_watch_party_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            await AnimeService.upsert_from_anilist(db, MOCK_ANIME_P4)
            user = User(
                email=f"host_{uid}@anitrack.com",
                username=f"host_{uid}",
                role="user",
                is_active=True,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            token = create_access_token({"sub": str(user.id), "role": "user"})
        headers = {"Authorization": f"Bearer {token}"}

        # 1. List active companion rooms
        list_res = await client.get("/api/v1/community/watch-party/rooms")
        assert list_res.status_code == 200
        rooms = list_res.json()
        assert isinstance(rooms, list)

        # 2. Host a new companion room
        create_res = await client.post(
            "/api/v1/community/watch-party/rooms",
            headers=headers,
            json={
                "anime_id": 88822,
                "episode_number": 5,
                "room_title": "Shibuya Incident Live Watch Party",
            },
        )
        assert create_res.status_code == 200
        room = create_res.json()
        room_id = room["id"]
        assert room["host_handle"] == f"host_{uid}"
        assert room["episode_number"] == 5

        # 3. Post a reaction chat
        chat_res = await client.post(
            f"/api/v1/community/watch-party/rooms/{room_id}/chat",
            headers=headers,
            json={
                "timestamp_seconds": 645,
                "message": "SUKUNA VS JOGO LOOKS INSANE!!",
            },
        )
        assert chat_res.status_code == 200
        msg = chat_res.json()
        assert msg["timestamp_seconds"] == 645
        assert "SUKUNA" in msg["message"]

        # 4. Sync playback timestamp
        sync_res = await client.post(
            f"/api/v1/community/watch-party/rooms/{room_id}/sync",
            headers=headers,
            json={
                "is_playing": True,
                "current_timestamp_seconds": 650,
            },
        )
        assert sync_res.status_code == 200
        synced_room = sync_res.json()
        assert synced_room["is_playing"] is True
        assert synced_room["current_timestamp_seconds"] == 650
        assert len(synced_room["messages"]) == 1
