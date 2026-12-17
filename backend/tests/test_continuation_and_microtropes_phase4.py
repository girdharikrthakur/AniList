import json
import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime, AnimeTag, TagDefinition
from app.models.audio_track import AnimeAudioTrack
from app.models.episode import Episode
from app.models.streaming import StreamingLink
from app.models.user import User
from app.services.sync.anilist_client import anilist_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client


@pytest.mark.asyncio
async def test_continuation_honesty_canon_breakdown_and_tag_taxonomy(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_anime_by_id", AsyncMock(return_value=None))
    monkeypatch.setattr(anilist_client, "search", AsyncMock(return_value=[]))
    monkeypatch.setattr(anilist_client, "get_relations_and_airing", AsyncMock(return_value={}))
    monkeypatch.setattr(jikan_client, "get_pictures", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_relations", AsyncMock(return_value=[]))
    monkeypatch.setattr(jikan_client, "get_themes", AsyncMock(return_value={"openings": [], "endings": []}))
    monkeypatch.setattr(kitsu_client, "get_anime_info", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "search_anime", AsyncMock(return_value=None))
    monkeypatch.setattr(kitsu_client, "get_screenshots", AsyncMock(return_value=[]))
    monkeypatch.setattr(imdb_client, "get_imdb_details", AsyncMock(return_value={}))

    uid = uuid.uuid4().hex[:8]
    tag_a = f"KingdomPolitics_{uid}"
    tag_b = f"SlowEconomics_{uid}"
    tag_excl = f"HaremTrap_{uid}"

    monkeypatch.setattr(
        anilist_client,
        "get_media_tag_collection",
        AsyncMock(
            return_value=[
                {
                    "name": tag_a,
                    "category": "Theme-Other",
                    "description": "Statecraft and realm governance",
                    "isAdult": False,
                },
                {
                    "name": tag_b,
                    "category": "Theme-Slice of Life",
                    "description": "Economic and town building progression",
                    "isAdult": False,
                },
                {
                    "name": tag_excl,
                    "category": "Cast-Traits",
                    "description": "Multiple romantic suitors",
                    "isAdult": False,
                },
            ]
        ),
    )

    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    try:
        async with async_session_factory() as db:
            plain_user = User(
                email=f"p4_user_{uid}@anitrack.com",
                username=f"p4_user_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            admin_user = User(
                email=f"p4_admin_{uid}@anitrack.com",
                username=f"p4_admin_{uid}",
                role="admin",
                is_active=True,
                is_verified=True,
            )
            db.add_all([plain_user, admin_user])
            await db.flush()
            created_user_ids.extend([plain_user.id, admin_user.id])

            anime_clean = Anime(
                anilist_id=950000 + int(uid[:4], 16),
                title_romaji=f"Kingdom Chronicles {uid}",
                title_english=f"Kingdom Chronicles {uid}",
                format="TV",
                status="FINISHED",
                episodes=24,
                original_source="MANGA",
                avg_score=86.0,
                popularity=50000,
                relations_json=json.dumps(
                    [
                        {
                            "anime_id": None,
                            "relation": "SOURCE",
                            "title": f"Kingdom Source Manga {uid}",
                            "anilist_id": 8800123,
                            "type": "MANGA",
                            "media_type": "MANGA",
                            "url": "https://anilist.co/manga/8800123",
                        }
                    ]
                ),
            )
            anime_harem = Anime(
                anilist_id=960000 + int(uid[:4], 16),
                title_romaji=f"Harem Politics {uid}",
                title_english=f"Harem Politics {uid}",
                format="TV",
                status="FINISHED",
                episodes=12,
                original_source="MANGA",
                avg_score=74.0,
                popularity=30000,
            )
            db.add_all([anime_clean, anime_harem])
            await db.flush()
            created_anime_ids.extend([anime_clean.id, anime_harem.id])

            # Episodes with canon_type + tags + audio + streaming
            db.add_all(
                [
                    Episode(anime_id=anime_clean.id, number=1, title="Ep 1", is_filler=False, is_recap=False, canon_type="CANON"),
                    Episode(anime_id=anime_clean.id, number=2, title="Ep 2", is_filler=False, is_recap=False, canon_type="CANON"),
                    Episode(anime_id=anime_clean.id, number=3, title="Ep 3", is_filler=False, is_recap=False, canon_type="MIXED_CANON"),
                    Episode(anime_id=anime_clean.id, number=4, title="Ep 4", is_filler=True, is_recap=False, canon_type="FILLER"),
                    Episode(anime_id=anime_clean.id, number=5, title="Ep 5", is_filler=True, is_recap=True, canon_type="RECAP"),
                ]
            )
            db.add_all(
                [
                    AnimeTag(anime_id=anime_clean.id, name=tag_a, rank=85, category="Theme-Other"),
                    AnimeTag(anime_id=anime_clean.id, name=tag_b, rank=78, category="Theme-Slice of Life"),
                    AnimeTag(anime_id=anime_harem.id, name=tag_a, rank=80, category="Theme-Other"),
                    AnimeTag(anime_id=anime_harem.id, name=tag_b, rank=70, category="Theme-Slice of Life"),
                    AnimeTag(anime_id=anime_harem.id, name=tag_excl, rank=90, category="Cast-Traits"),
                    AnimeAudioTrack(anime_id=anime_clean.id, language="Hindi", dub_status="COMPLETE", platform="Crunchyroll"),
                    StreamingLink(
                        anime_id=anime_clean.id,
                        site="Crunchyroll",
                        url="https://www.crunchyroll.com/series/kingdom-test",
                        type="STREAMING",
                        region_codes="IN,GLOBAL",
                        is_free_with_ads=False,
                        audio_languages_csv="Hindi,Japanese",
                    ),
                ]
            )
            await db.commit()

            plain_token = create_access_token({"sub": str(plain_user.id)})
            admin_token = create_access_token({"sub": str(admin_user.id)})

        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            # 1. Detail before continuation curation: NO fabricated 24 * 2.2 chapters
            detail_res = await client.get(f"/api/v1/anime/{created_anime_ids[0]}")
            assert detail_res.status_code == 200
            detail = detail_res.json()
            assert detail["manga_start_chapter"] is None
            assert detail["continuation_status"] == "SOURCE_LINKED"
            assert detail["canon_breakdown"] == {
                "total_episodes": 5,
                "canon_count": 2,
                "mixed_canon_count": 1,
                "anime_canon_count": 0,
                "filler_count": 1,
                "recap_count": 1,
                "filler_percentage": 40.0,
            }
            manga_rels = [r for r in detail["relations"] if r.get("media_type") == "MANGA"]
            assert len(manga_rels) == 1
            assert manga_rels[0]["url"] == "https://anilist.co/manga/8800123"
            assert manga_rels[0]["anime_id"] is None

            # 2. Episodes list exposes canon_type
            eps_res = await client.get(f"/api/v1/anime/{created_anime_ids[0]}/episodes")
            assert eps_res.status_code == 200
            eps = eps_res.json()
            assert [e["canon_type"] for e in eps] == ["CANON", "CANON", "MIXED_CANON", "FILLER", "RECAP"]

            # 3. Curate continuation: plain user rejected, admin succeeds
            forbid_res = await client.put(
                f"/api/v1/anime/{created_anime_ids[0]}/continuation",
                headers={"Authorization": f"Bearer {plain_token}"},
                json={"manga_start_chapter": "61"},
            )
            assert forbid_res.status_code == 403

            curate_res = await client.put(
                f"/api/v1/anime/{created_anime_ids[0]}/continuation",
                headers={"Authorization": f"Bearer {admin_token}"},
                json={
                    "manga_source_type": "Manga",
                    "manga_start_chapter": "61",
                    "manga_start_volume": "7",
                    "manga_adapted_range": "Ch. 1 - 60",
                    "manga_skipped_notes": "Side chapter 32.5 omitted",
                    "manga_verification_source": "verified",
                },
            )
            assert curate_res.status_code == 200
            curated = curate_res.json()
            assert curated["continuation_status"] == "VERIFIED"
            assert curated["manga_start_chapter"] == "61"
            assert curated["manga_adapted_range"] == "Ch. 1 - 60"
            assert curated["manga_skipped_notes"] == "Side chapter 32.5 omitted"

            # 4. Sync AniList MediaTagCollection & query /anime/tags with category
            sync_res = await client.post(
                "/api/v1/anime/tags/sync",
                headers={"Authorization": f"Bearer {admin_token}"},
            )
            assert sync_res.status_code == 200
            assert sync_res.json()["synced_count"] >= 3

            tags_res = await client.get("/api/v1/anime/tags", params={"limit": 100, "category": "Theme-Other"})
            assert tags_res.status_code == 200
            tag_names = {t["tag"]: t for t in tags_res.json()}
            assert tag_a in tag_names
            assert tag_names[tag_a]["category"] == "Theme-Other"

            # 5. Multi-tag include (AND) + exclude + audio + platform search
            search_excl = await client.get(
                "/api/v1/search",
                params={
                    "include_tags": f"{tag_a},{tag_b}",
                    "exclude_tags": tag_excl,
                    "tag_mode": "and",
                    "audio_languages": "Hindi",
                    "platforms": "Crunchyroll",
                },
            )
            assert search_excl.status_code == 200
            found_ids = [item["id"] for item in search_excl.json()["items"]]
            assert created_anime_ids[0] in found_ids
            assert created_anime_ids[1] not in found_ids
    finally:
        async with async_session_factory() as db:
            await db.execute(
                delete(TagDefinition).where(TagDefinition.name.in_([tag_a, tag_b, tag_excl]))
            )
            if created_anime_ids:
                await db.execute(delete(StreamingLink).where(StreamingLink.anime_id.in_(created_anime_ids)))
                await db.execute(delete(AnimeAudioTrack).where(AnimeAudioTrack.anime_id.in_(created_anime_ids)))
                await db.execute(delete(AnimeTag).where(AnimeTag.anime_id.in_(created_anime_ids)))
                await db.execute(delete(Episode).where(Episode.anime_id.in_(created_anime_ids)))
                await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            if created_user_ids:
                await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.commit()


def test_mangaupdates_continuation_parser_and_season_inference():
    from app.services.sync.mangaupdates_client import (
        infer_season_and_part,
        parse_mangaupdates_continuation,
    )

    anime_field = {
        "start": "Vol. 1, Ch. 1 (S1) / Vol. 7, Ch. 61 (S2) / Vol. 15, Ch. 131 (S4 P2)",
        "end": "Vol. 7, Ch. 60 (S1) / Vol. 13, Ch. 119 (S2) / Vol. 17, Ch. 139 (S4 P2)",
    }

    s1 = parse_mangaupdates_continuation(
        anime_field=anime_field,
        target_season=1,
        target_part=None,
        completed=False,
        latest_chapter=145,
        series_type="Manga",
        series_url="https://www.mangaupdates.com/series/frieren",
    )
    assert s1 is not None
    assert s1["manga_start_chapter"] == "61"
    assert s1["manga_start_volume"] == "7"
    assert s1["manga_adapted_range"] == "Vol. 1, Ch. 1 - Vol. 7, Ch. 60"
    assert s1["manga_source_type"] == "Manga"
    assert s1["manga_verification_source"] == "mangaupdates"

    s2 = parse_mangaupdates_continuation(
        anime_field=anime_field,
        target_season=2,
        target_part=None,
        completed=False,
        latest_chapter=145,
        series_type="Manga",
        series_url="https://www.mangaupdates.com/series/frieren",
    )
    assert s2 is not None
    assert s2["manga_start_chapter"] == "120"
    assert s2["manga_start_volume"] == "13"
    assert s2["manga_adapted_range"] == "Vol. 7, Ch. 61 - Vol. 13, Ch. 119"

    # "Final Season Part 2" without a Season 3 prequel must NOT fabricate S1/S2.
    unlinked_final = infer_season_and_part(
        title_english="Attack on Titan Final Season Part 2",
        title_romaji="Shingeki no Kyojin: The Final Season Part 2",
    )
    assert unlinked_final == (None, 2)
    assert (
        parse_mangaupdates_continuation(
            anime_field=anime_field,
            target_season=unlinked_final[0],
            target_part=unlinked_final[1],
        )
        is None
    )

    # With a Season 3 prequel, Final Season Part 2 maps cleanly to S4 P2.
    linked_final = infer_season_and_part(
        title_english="Attack on Titan Final Season Part 2",
        title_romaji="Shingeki no Kyojin: The Final Season Part 2",
        relations=[
            {
                "relation": "PREQUEL",
                "media_type": "ANIME",
                "type": "TV",
                "title": "Attack on Titan Season 3 Part 2",
            }
        ],
    )
    assert linked_final == (4, 2)
    s4p2 = parse_mangaupdates_continuation(
        anime_field=anime_field,
        target_season=linked_final[0],
        target_part=linked_final[1],
        completed=True,
        latest_chapter=139,
        series_type="Manga",
        series_url="https://www.mangaupdates.com/series/aot",
    )
    assert s4p2 is not None
    assert s4p2["manga_start_chapter"] is None
    assert s4p2["manga_adapted_range"] == "Vol. 15, Ch. 131 - Vol. 17, Ch. 139"
    assert "Full source adaptation completed at Chapter 139." in (s4p2["manga_adaptation_notes"] or "")


@pytest.mark.asyncio
async def test_anime_detail_heals_legacy_relations_missing_source_and_preserves_admin_curations(
    monkeypatch,
):
    import asyncio
    import json
    from datetime import datetime, timezone
    from app.config import settings
    from app.services.anime_service import AnimeService
    from app.services.sync.anilist_client import anilist_client
    from app.services.sync.imdb_client import imdb_client
    from app.services.sync.jikan_client import jikan_client
    from app.services.sync.mangaupdates_client import mangaupdates_client

    uid = uuid.uuid4().hex[:8]
    created_ids = []
    try:
        async with async_session_factory() as db:
            # 1. Legacy anime row from catalog sync: missing original_source + legacy relations missing media_type
            legacy_anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Sousou no Frieren {uid}",
                title_english="Frieren: Beyond Journey's End",
                format="TV",
                status="FINISHED",
                episodes=28,
                original_source=None,
                banner_image="https://cdn.example/frieren_banner.jpg",
                imdb_rating=8.9,
                themes_json=json.dumps({"openings": [], "endings": []}),
                relations_json=json.dumps([
                    {
                        "id": 182255,
                        "relation": "SEQUEL",
                        "title": "Sousou no Frieren 2nd Season",
                        "type": "TV",
                    }
                ]),
                fetched_at=datetime.now(timezone.utc),
            )
            # 2. Admin-verified anime must NEVER be overwritten by MangaUpdates
            admin_anime = Anime(
                anilist_id=int(uuid.uuid4().int % 800_000_000) + 100_000_000,
                title_romaji=f"Admin Curated {uid}",
                original_source="MANGA",
                manga_source_type="Manga",
                manga_start_chapter="999",
                manga_verification_source="admin_verified",
                relations_json=json.dumps([
                    {
                        "id": 999001,
                        "relation": "ADAPTATION",
                        "media_type": "MANGA",
                        "title": "Admin Curated Manga",
                        "type": "MANGA",
                    }
                ]),
                fetched_at=datetime.now(timezone.utc),
            )
            db.add_all([legacy_anime, admin_anime])
            await db.commit()
            await db.refresh(legacy_anime)
            await db.refresh(admin_anime)
            created_ids = [legacy_anime.id, admin_anime.id]

        assert AnimeService._has_legacy_relations_or_missing_source(legacy_anime) is True
        assert AnimeService._has_legacy_relations_or_missing_source(admin_anime) is False

        async def _fake_mu_fail(*args, **kwargs):
            raise AssertionError("MangaUpdates must not be called for admin_verified anime")

        monkeypatch.setattr(mangaupdates_client, "fetch_continuation_for_anime", _fake_mu_fail)
        admin_updates = await AnimeService.enrich_continuation_from_mangaupdates(admin_anime)
        assert admin_updates == {}
        assert admin_anime.manga_start_chapter == "999"

        async def _fake_anilist_relations(anilist_id: int, *args, **kwargs):
            return {
                "id": anilist_id,
                "source": "MANGA",
                "nextAiringEpisode": None,
                "relations": {
                    "edges": [
                        {
                            "relationType": "ADAPTATION",
                            "node": {
                                "id": 118586,
                                "type": "MANGA",
                                "format": "MANGA",
                                "status": "RELEASING",
                                "title": {
                                    "romaji": "Sousou no Frieren",
                                    "english": "Frieren: Beyond Journey's End",
                                },
                                "coverImage": {"large": "https://cdn.example/frieren_manga.jpg"},
                                "seasonYear": 2020,
                                "episodes": None,
                                "averageScore": 88,
                            },
                        },
                        {
                            "relationType": "SEQUEL",
                            "node": {
                                "id": 182255,
                                "type": "ANIME",
                                "format": "TV",
                                "status": "NOT_YET_RELEASED",
                                "title": {
                                    "romaji": "Sousou no Frieren 2nd Season",
                                    "english": "Frieren Season 2",
                                },
                                "coverImage": {"large": "https://cdn.example/frieren_s2.jpg"},
                                "seasonYear": 2026,
                                "episodes": None,
                                "averageScore": None,
                            },
                        },
                    ]
                },
            }

        async def _fake_mu_success(**kwargs):
            assert kwargs["original_source"] == "MANGA"
            return {
                "manga_source_type": "Manga",
                "manga_start_chapter": "61",
                "manga_start_volume": "7",
                "manga_adapted_range": "Vol. 1, Ch. 1 - Vol. 7, Ch. 60",
                "manga_adaptation_notes": None,
                "manga_read_url": "https://www.mangaupdates.com/series/frieren",
                "manga_verification_source": "mangaupdates",
            }

        async def _noop_none(*args, **kwargs):
            return None

        async def _noop_list(*args, **kwargs):
            return []

        monkeypatch.setattr(settings, "APP_ENV", "development")
        monkeypatch.setattr(anilist_client, "get_relations_and_airing", _fake_anilist_relations)
        monkeypatch.setattr(mangaupdates_client, "fetch_continuation_for_anime", _fake_mu_success)
        monkeypatch.setattr(imdb_client, "get_imdb_details", _noop_none)
        monkeypatch.setattr(jikan_client, "get_pictures", _noop_list)
        monkeypatch.setattr(jikan_client, "get_relations", _noop_list)
        monkeypatch.setattr(jikan_client, "get_themes", _noop_none)

        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            res = await client.get(f"/api/v1/anime/{legacy_anime.id}")
            assert res.status_code == 200
            body = res.json()
            assert body["original_source"] == "MANGA"
            assert body["continuation_status"] == "VERIFIED"
            assert body["manga_start_chapter"] == "61"
            assert body["manga_start_volume"] == "7"
            assert body["manga_adapted_range"] == "Vol. 1, Ch. 1 - Vol. 7, Ch. 60"
            assert body["manga_read_url"] == "https://www.mangaupdates.com/series/frieren"
            assert body["manga_verification_source"] == "mangaupdates"
            assert any(r.get("media_type") == "MANGA" for r in body["relations"])

        # Allow scheduled background persistence tasks to flush cleanly before DB cleanup.
        await asyncio.sleep(0.05)
    finally:
        if created_ids:
            async with async_session_factory() as db:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
                await db.commit()
