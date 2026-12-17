import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from app.main import app
from app.models.anime import Anime
from app.models.character import Character, VoiceActor
from app.db.database import async_session_factory


@pytest.mark.asyncio
async def test_voice_actor_endpoint():
    uid = uuid.uuid4().hex[:8]
    va_name = f"Seiyuu Test {uid}"

    async with async_session_factory() as db:
        anime = Anime(
            title_romaji=f"Heroic Journey {uid}",
            title_english=f"Heroic Journey {uid}",
            avg_score=85.0,
            popularity=10000,
            episodes=12,
            duration=24,
            status="FINISHED",
            format="TV",
            is_custom=True,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)

        character = Character(
            anime_id=anime.id,
            name_full=f"Protagonist {uid}",
            role="MAIN",
            image_url="https://example.com/char.jpg",
        )
        db.add(character)
        await db.commit()
        await db.refresh(character)

        va = VoiceActor(
            character_id=character.id,
            name_full=va_name,
            language="Japanese",
            image_url="https://example.com/va.jpg",
        )
        db.add(va)
        await db.commit()
        await db.refresh(va)
        va_id = va.id

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Query by ID
        res_id = await client.get(f"/api/v1/voice-actors/{va_id}")
        assert res_id.status_code == 200, res_id.text
        data_id = res_id.json()
        assert data_id["name_full"] == va_name
        assert data_id["language"] == "Japanese"
        assert len(data_id["roles"]) >= 1
        assert data_id["roles"][0]["character_name"] == f"Protagonist {uid}"
        assert data_id["roles"][0]["anime_id"] == anime.id

        # 2. Query by Name (URL-encoded)
        res_name = await client.get(f"/api/v1/voice-actors/{va_name}")
        assert res_name.status_code == 200, res_name.text
        data_name = res_name.json()
        assert data_name["name_full"] == va_name

        # 3. Query non-existent voice actor
        res_404 = await client.get("/api/v1/voice-actors/NonExistentPersonXYZ999123")
        assert res_404.status_code == 404


def test_seiyuu_schemas_normalize_relative_media_urls():
    from app.schemas.anime import SeiyuuCharacterRole, SeiyuuConstellationNode

    node = SeiyuuConstellationNode(
        voice_actor_name="Kenjiro Tsuda",
        voice_actor_image="/media/cached/voice_actors/10.jpg",
        current_character_name="Nanami",
        iconic_roles=[
            SeiyuuCharacterRole(
                character_name="Seto Kaiba",
                character_image="media/cached/characters/20.jpg",
                anime_id=1,
                anime_title="Yu-Gi-Oh!",
                anime_cover="/media/cached/covers/1_large.jpg",
            )
        ],
    )
    assert node.voice_actor_image == "http://localhost:8000/media/cached/voice_actors/10.jpg"
    assert node.iconic_roles[0].character_image == "http://localhost:8000/media/cached/characters/20.jpg"
    assert node.iconic_roles[0].anime_cover == "http://localhost:8000/media/cached/covers/1_large.jpg"
