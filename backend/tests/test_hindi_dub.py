from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.character import Character, VoiceActor
from app.services.hindi_dub_service import HindiDubService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.imdb_client import imdb_client


@pytest.mark.asyncio
async def test_hindi_dub_enrichment_and_language_priority(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))
    async with async_session_factory() as db_session:
        # 1. Create a sample anime matching Demon Slayer
        anime = Anime(
            anilist_id=999101,
            title_romaji="Kimetsu no Yaiba Test Dub",
            title_english="Demon Slayer Test Dub",
            format="TV",
            status="FINISHED",
            season_year=2019,
        )
        db_session.add(anime)
        await db_session.flush()

        # 2. Enrich with HindiDubService
        enriched = await HindiDubService.enrich_anime(db_session, anime)
        assert enriched is True
        await db_session.commit()

        # 3. Verify characters and Hindi voice actors were attached
        stmt = select(Character).where(Character.anime_id == anime.id)
        chars = (await db_session.execute(stmt)).scalars().all()
        assert len(chars) >= 4

        char_names = {c.name_full for c in chars}
        assert "Tanjiro Kamado" in char_names

        # Verify voice actor language and name
        stmt_va = (
            select(VoiceActor)
            .join(Character)
            .where(Character.anime_id == anime.id, VoiceActor.language == "Hindi")
        )
        hindi_vas = (await db_session.execute(stmt_va)).scalars().all()
        assert len(hindi_vas) >= 4
        va_names = {v.name_full for v in hindi_vas}
        assert "Priyanka Bhandari" in va_names
        assert "Hitanshi Jha" in va_names

        anime_id = anime.id

    # 4. Query API endpoint to verify available_languages and character cast
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        response = await client.get(f"/api/v1/anime/{anime_id}")
        assert response.status_code == 200
        data = response.json()
        assert "Hindi" in data["available_languages"]
        assert len(data["characters"]) >= 4

    # 5. Cleanup test record
    async with async_session_factory() as db_session:
        stmt_find = select(Anime).where(Anime.id == anime_id)
        to_del = (await db_session.execute(stmt_find)).scalar_one_or_none()
        if to_del:
            await db_session.delete(to_del)
            await db_session.commit()
