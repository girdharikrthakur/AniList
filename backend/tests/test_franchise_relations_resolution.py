import json
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete
from app.main import app
from app.models.anime import Anime
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.imdb_client import imdb_client
from tests.conftest import test_session_factory as _test_session_factory


@pytest.mark.asyncio
async def test_franchise_relations_db_id_resolution(monkeypatch):
    """Verify that franchise relations resolve their internal database anime_id, preventing namespace collisions."""
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))
    async with _test_session_factory() as session:
        # Remove any stale rows from prior tests sharing these AniList IDs
        await session.execute(delete(Anime).where(Anime.anilist_id.in_([20, 1735, 10460])))
        await session.commit()

        # Seed test anime
        shippuden = Anime(
            title_romaji="NARUTO: Shippuuden",
            title_english="Naruto: Shippuden",
            anilist_id=1735,
            format="TV",
            is_deleted=False,
            is_custom=False,
        )
        session.add(shippuden)
        await session.commit()
        await session.refresh(shippuden)

        you_and_me = Anime(
            title_romaji="Kimi to Boku.",
            title_english="You and Me.",
            anilist_id=10460,
            format="TV",
            is_deleted=False,
            is_custom=False,
        )
        session.add(you_and_me)
        await session.commit()
        await session.refresh(you_and_me)

        naruto = Anime(
            title_romaji="NARUTO",
            title_english="Naruto",
            anilist_id=20,
            format="TV",
            is_deleted=False,
            is_custom=False,
            relations_json=json.dumps([
                {
                    "relation": "Sequel",
                    "title": "Naruto: Shippuden",
                    "anilist_id": 1735,
                }
            ]),
        )
        session.add(naruto)
        await session.commit()
        await session.refresh(naruto)

        naruto_id = naruto.id
        shippuden_id = shippuden.id
        you_and_me_id = you_and_me.id

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Fetch Naruto by its primary key ID
        res = await client.get(f"/api/v1/anime/{naruto_id}")
        assert res.status_code == 200
        data = res.json()
        assert data["id"] == naruto_id

        # Verify that the relation to Naruto: Shippuden has resolved anime_id to shippuden_id
        shippuden_rel = next(
            (r for r in data.get("relations", []) if r.get("anilist_id") == 1735),
            None,
        )
        assert shippuden_rel is not None
        assert shippuden_rel["title"] == "Naruto: Shippuden"
        assert shippuden_rel["anilist_id"] == 1735
        assert shippuden_rel["anime_id"] == shippuden_id

        # 2. Verify /by-anilist/{anilist_id} returns Shippuden (not You and Me)
        res_al = await client.get("/api/v1/anime/by-anilist/1735")
        assert res_al.status_code == 200
        data_al = res_al.json()
        assert data_al["id"] == shippuden_id
        assert data_al["title_english"] == "Naruto: Shippuden"

        # 3. Verify primary key lookup for You and Me returns You and Me
        res_pk = await client.get(f"/api/v1/anime/{you_and_me_id}")
        assert res_pk.status_code == 200
        data_pk = res_pk.json()
        assert data_pk["id"] == you_and_me_id
        assert data_pk["title_english"] == "You and Me."

        # 4. Verify /anime/resolve resolves by anilist_id and title locally without external hits
        res_resolve_al = await client.get("/api/v1/anime/resolve", params={"anilist_id": 1735})
        assert res_resolve_al.status_code == 200
        assert res_resolve_al.json()["id"] == shippuden_id

        res_resolve_title = await client.get("/api/v1/anime/resolve", params={"title": "You and Me."})
        assert res_resolve_title.status_code == 200
        assert res_resolve_title.json()["id"] == you_and_me_id

        res_resolve_bad = await client.get("/api/v1/anime/resolve")
        assert res_resolve_bad.status_code == 400
