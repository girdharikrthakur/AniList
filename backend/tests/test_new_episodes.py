import time
from datetime import date, datetime, timedelta, timezone

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import AiringScheduleEntry, Anime, AnimeGenre
from app.models.episode import Episode
from app.services.anime_service import AnimeService


@pytest.mark.asyncio
async def test_get_new_episodes_ordering_dedup_badge_and_adult_filter():
    now_ts = int(time.time())
    tag = now_ts % 100000
    created_ids: list[int] = []

    async with async_session_factory() as db:
        try:
            a_recent = Anime(
                anilist_id=-(910000 + tag),
                title_romaji=f"New Ep Recent {tag}",
                status="RELEASING",
                format="TV",
                trending=500,
                popularity=1000,
            )
            a_older = Anime(
                anilist_id=-(920000 + tag),
                title_romaji=f"New Ep Older {tag}",
                status="RELEASING",
                format="TV",
                trending=400,
                popularity=900,
            )
            a_ep_fallback = Anime(
                anilist_id=-(930000 + tag),
                title_romaji=f"New Ep Fallback {tag}",
                status="RELEASING",
                format="TV",
                trending=300,
                popularity=800,
            )
            a_adult = Anime(
                anilist_id=-(940000 + tag),
                title_romaji=f"New Ep Adult {tag}",
                status="RELEASING",
                format="OVA",
                trending=600,
                popularity=1100,
            )
            db.add_all([a_recent, a_older, a_ep_fallback, a_adult])
            await db.flush()
            created_ids.extend([a_recent.id, a_older.id, a_ep_fallback.id, a_adult.id])

            db.add(AnimeGenre(anime_id=a_adult.id, genre="Hentai"))
            # Two entries for a_recent: should deduplicate keeping ep 8 (newest)
            db.add_all([
                AiringScheduleEntry(
                    anime_id=a_recent.id,
                    anilist_id=a_recent.anilist_id,
                    episode=7,
                    airing_at=now_ts - 3600 * 10,
                    source="admin",
                ),
                AiringScheduleEntry(
                    anime_id=a_recent.id,
                    anilist_id=a_recent.anilist_id,
                    episode=8,
                    airing_at=now_ts - 3600 * 2,
                    source="admin",
                ),
                # Older than 72h badge threshold, still within 168h window
                AiringScheduleEntry(
                    anime_id=a_older.id,
                    anilist_id=a_older.anilist_id,
                    episode=4,
                    airing_at=now_ts - 3600 * 110,
                    source="admin",
                ),
                # Adult anime aired 1h ago
                AiringScheduleEntry(
                    anime_id=a_adult.id,
                    anilist_id=a_adult.anilist_id,
                    episode=1,
                    airing_at=now_ts - 3600,
                    source="admin",
                ),
                # Episode.air_date fallback (yesterday)
                Episode(
                    anime_id=a_ep_fallback.id,
                    number=3,
                    title="Fallback Drop",
                    air_date=(datetime.now(timezone.utc) - timedelta(days=1)).date(),
                ),
            ])
            await db.commit()

            filtered = await AnimeService.get_new_episodes(
                db,
                page=1,
                per_page=100,
                window_hours=168,
                new_badge_hours=72,
                filter_18_plus=True,
            )
            by_id = {item.id: item for item in filtered.items}
            assert a_recent.id in by_id
            assert a_older.id in by_id
            assert a_ep_fallback.id in by_id
            assert a_adult.id not in by_id

            recent_item = by_id[a_recent.id]
            assert recent_item.latest_episode == 8
            assert recent_item.is_new_episode is True
            assert len([i for i in filtered.items if i.id == a_recent.id]) == 1

            older_item = by_id[a_older.id]
            assert older_item.latest_episode == 4
            assert older_item.is_new_episode is False

            fallback_item = by_id[a_ep_fallback.id]
            assert fallback_item.latest_episode == 3
            assert fallback_item.is_new_episode is True

            # Verify descending ordering: recent (2h ago) appears before older (110h ago)
            ids_order = [i.id for i in filtered.items]
            assert ids_order.index(a_recent.id) < ids_order.index(a_older.id)

            unfiltered = await AnimeService.get_new_episodes(
                db,
                page=1,
                per_page=100,
                window_hours=168,
                new_badge_hours=72,
                filter_18_plus=False,
            )
            assert any(item.id == a_adult.id for item in unfiltered.items)
        finally:
            if created_ids:
                await db.execute(delete(Anime).where(Anime.id.in_(created_ids)))
                await db.commit()


@pytest.mark.asyncio
async def test_new_episodes_http_bundle_and_flag():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        res = await client.get(
            "/api/v1/anime/new-episodes",
            params={"page": 1, "per_page": 10, "window_hours": 168},
        )
        assert res.status_code == 200
        body = res.json()
        assert "items" in body
        assert "total" in body
        assert isinstance(body["items"], list)
        assert body["page"] == 1
        assert body["per_page"] == 10

        bundle_res = await client.get(
            "/api/v1/anime/discover-bundle",
            params={"season": "FALL", "year": date.today().year},
        )
        assert bundle_res.status_code == 200
        bundle = bundle_res.json()
        assert "new_episodes" in bundle
        assert isinstance(bundle["new_episodes"], list)

        flags_res = await client.get("/api/v1/system/flags")
        assert flags_res.status_code == 200
        flags = flags_res.json()
        flag_map = flags.get("flags", flags) if isinstance(flags, dict) else {}
        assert "section_new_episodes_rail_enabled" in flag_map
        assert bool(flag_map["section_new_episodes_rail_enabled"]) is True
