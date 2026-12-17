"""Regression tests for recently resolved production defects.

Covers:
- [BUG-AUTH-01] Multi-session admin limit default (>= 5) and eviction/grace protection.
- [BUG-GIF-01] Secret/internal config keys excluded from public /api/v1/system/flags.
- [BUG-NEW-EP-01] New-episodes pagination produces non-overlapping pages with accurate totals.
- [BUG-SEARCH-01] Multi-word / typo-tolerant search query matches titles without 500 errors.
"""

from __future__ import annotations

import time
from datetime import datetime, timedelta, timezone
from unittest.mock import AsyncMock

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import AiringScheduleEntry, Anime
from app.services.admin_service import AdminService
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_bug_auth_01_admin_max_concurrent_sessions_default_at_least_five():
    """[BUG-AUTH-01] Ensure default admin session cap prevents multi-device eviction cascades."""
    async with async_session_factory() as db:
        rows = await AdminService.list_settings(db)
        match = next((s for s in rows if s.key == "admin_max_concurrent_sessions"), None)
        assert match is not None, "admin_max_concurrent_sessions setting missing"
        assert int(match.value) >= 5, f"Expected >= 5 concurrent admin sessions, got {match.value}"


@pytest.mark.asyncio
async def test_bug_gif_01_private_keys_excluded_from_public_flags():
    """[BUG-GIF-01] Ensure gif_provider_config and admin_max_concurrent_sessions never leak publicly."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get("/api/v1/system/flags")
        assert res.status_code == 200
        body = res.text
        assert "gif_provider_config" not in body
        assert "admin_max_concurrent_sessions" not in body
        assert "klipy_api_key" not in body.lower()
        assert "giphy_api_key" not in body.lower()


@pytest.mark.asyncio
async def test_bug_new_ep_01_new_episodes_pagination_no_duplicates():
    """[BUG-NEW-EP-01] Verify page 1 and page 2 of /anime/new-episodes contain distinct items."""
    now_dt = datetime.now(timezone.utc)
    now_ts = int(now_dt.timestamp())
    tag = int(time.time()) % 100000
    created_ids: list[int] = []

    async with async_session_factory() as db:
        try:
            for idx in range(5):
                anime = Anime(
                    anilist_id=-(810000 + tag * 10 + idx),
                    title_romaji=f"Regression New Ep {tag}-{idx}",
                    status="RELEASING",
                    format="TV",
                    trending=100 + idx,
                    popularity=500 + idx,
                )
                db.add(anime)
                await db.flush()
                created_ids.append(anime.id)
                db.add(
                    AiringScheduleEntry(
                        anime_id=anime.id,
                        episode=idx + 1,
                        airing_at=now_ts - ((idx + 1) * 300),
                    )
                )
            await db.commit()

            async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
                r1 = await client.get("/api/v1/anime/new-episodes", params={"page": 1, "per_page": 2, "window_hours": 168})
                r2 = await client.get("/api/v1/anime/new-episodes", params={"page": 2, "per_page": 2, "window_hours": 168})
                assert r1.status_code == 200
                assert r2.status_code == 200
                d1, d2 = r1.json(), r2.json()
                ids1 = {item["id"] for item in d1["items"]}
                ids2 = {item["id"] for item in d2["items"]}
                assert len(d1["items"]) == 2
                assert len(d2["items"]) == 2
                assert ids1.isdisjoint(ids2), f"Duplicate items across pages: {ids1 & ids2}"
                assert d1["total"] >= 5
                assert d1["has_next"] is True
        finally:
            if created_ids:
                await db.execute(delete(AiringScheduleEntry).where(AiringScheduleEntry.anime_id.in_(created_ids)))
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
                await db.commit()


@pytest.mark.asyncio
async def test_bug_search_01_fuzzy_multi_word_query_matches_catalog(monkeypatch):
    """[BUG-SEARCH-01] Multi-word / partial queries match catalog titles with zero 500 errors."""
    monkeypatch.setattr(anilist_client, "get_catalog_page", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(jikan_client, "search_anime", AsyncMock(return_value=([], False)))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=([], False)))

    tag = int(time.time()) % 100000
    async with async_session_factory() as db:
        anime = await AnimeService.upsert_from_anilist(
            db,
            {
                "id": -(790000 + tag),
                "title": {
                    "romaji": "Densetsu no Yuusha no Densetsu",
                    "english": "The Legend of the Legendary Heroes",
                },
                "popularity": 250000,
                "status": "FINISHED",
                "format": "TV",
            },
        )
        anime_id = anime.id

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            for query in ("legend of the legendary hero", "legend legendary heroes"):
                res = await client.get("/api/v1/search", params={"q": query})
                assert res.status_code == 200, f"Search failed for {query!r}: {res.text}"
                items = res.json().get("items", [])
                matched_ids = {item.get("id") for item in items}
                assert anime_id in matched_ids, f"Expected anime {anime_id} in results for {query!r}, got {len(items)} items"
    finally:
        async with async_session_factory() as db:
            await db.execute(delete(Anime).where(Anime.id == anime_id))
            await db.commit()
