from datetime import datetime, timedelta, timezone
import json
import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.audio_track import AnimeAudioTrack
from app.models.user import User
from app.models.watchlist import Watchlist
from app.services.sync.anilist_client import anilist_client


@pytest.mark.asyncio
async def test_schedule_timezone_filters_and_ics_honesty(monkeypatch):
    monkeypatch.setattr(anilist_client, "get_airing_schedule", AsyncMock(return_value=[]))

    uid = uuid.uuid4().hex[:8]
    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    # Construct a UTC timestamp that is INSIDE today in IST (tz_offset_min=330),
    # and OUTSIDE today in UTC (tz_offset_min=0), regardless of when the test runs.
    now_utc = datetime.now(timezone.utc)
    ist_now = now_utc + timedelta(minutes=330)
    ist_midnight_utc = datetime(ist_now.year, ist_now.month, ist_now.day, tzinfo=timezone.utc) - timedelta(minutes=330)
    utc_midnight = datetime(now_utc.year, now_utc.month, now_utc.day, tzinfo=timezone.utc)
    if ist_midnight_utc < utc_midnight:
        # IST today began before UTC today -> pick 20:00 UTC yesterday (01:30 IST today)
        target_utc = ist_midnight_utc + timedelta(hours=1, minutes=30)
    else:
        # IST today extends past UTC today -> pick 12:00 IST today (06:30 UTC tomorrow)
        target_utc = ist_midnight_utc + timedelta(hours=12)
    target_ts = int(target_utc.timestamp())

    try:
        async with async_session_factory() as db:
            user = User(
                email=f"p5_user_{uid}@anitrack.com",
                username=f"p5_user_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            db.add(user)
            await db.flush()
            created_user_ids.append(user.id)

            anime_scheduled = Anime(
                anilist_id=970000 + int(uid[:4], 16),
                title_romaji=f"Midnight IST Airing {uid}",
                title_english=f"Midnight IST Airing {uid}",
                format="TV",
                status="RELEASING",
                duration=24,
                popularity=9999999,
                trending=999999,
                next_airing_episode_json=json.dumps(
                    {
                        "episode": 14,
                        "airingAt": target_ts,
                        "timeUntilAiring": 3600,
                    }
                ),
            )
            anime_unscheduled = Anime(
                anilist_id=980000 + int(uid[:4], 16),
                title_romaji=f"Unscheduled Releasing {uid}",
                title_english=f"Unscheduled Releasing {uid}",
                format="TV",
                status="RELEASING",
                duration=24,
                popularity=9999998,
                trending=999998,
                next_airing_episode_json=None,
            )
            db.add_all([anime_scheduled, anime_unscheduled])
            await db.flush()
            created_anime_ids.extend([anime_scheduled.id, anime_unscheduled.id])

            db.add(
                AnimeAudioTrack(
                    anime_id=anime_scheduled.id,
                    language="Hindi",
                    dub_status="SIMULDUB",
                    platform="Crunchyroll",
                )
            )
            db.add(
                Watchlist(
                    user_id=user.id,
                    anime_id=anime_scheduled.id,
                    status="WATCHING",
                    progress=13,
                )
            )
            await db.commit()
            token = create_access_token({"sub": str(user.id)})

        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            # 1. With IST tz_offset_min=330 + watching_only + dubbed_only + audio_language=Hindi
            res_ist = await client.get(
                "/api/v1/anime/schedule",
                params={
                    "day_offset": 0,
                    "tz_offset_min": 330,
                    "watching_only": True,
                    "dubbed_only": True,
                    "audio_language": "Hindi",
                },
                headers={"Authorization": f"Bearer {token}"},
            )
            assert res_ist.status_code == 200
            items_ist = res_ist.json()
            returned_ids = [i["anime_id"] for i in items_ist]
            assert created_anime_ids[0] in returned_ids
            # Must NEVER fabricate schedule entries for unscheduled RELEASING anime
            assert created_anime_ids[1] not in returned_ids
            matched = next(i for i in items_ist if i["anime_id"] == created_anime_ids[0])
            assert matched["episode"] == 14
            assert matched["is_dubbed"] is True
            assert "Hindi" in matched["available_languages"]

            # 2. Same timestamp belongs to yesterday (day_offset=-1) in UTC (tz_offset_min=0), NOT today
            res_utc_today = await client.get(
                "/api/v1/anime/schedule",
                params={"day_offset": 0, "tz_offset_min": 0, "watching_only": True},
                headers={"Authorization": f"Bearer {token}"},
            )
            assert res_utc_today.status_code == 200
            assert created_anime_ids[0] not in [i["anime_id"] for i in res_utc_today.json()]

            # 3. Unauthenticated watching_only returns empty without leaking any private data
            res_anon = await client.get(
                "/api/v1/anime/schedule",
                params={"day_offset": 0, "tz_offset_min": 330, "watching_only": True},
            )
            assert res_anon.status_code == 200
            assert res_anon.json() == []

            # 4. .ics returns 404 when no verified airing timestamp exists (no fake +2d +3h fallback)
            ics_missing = await client.get(f"/api/v1/anime/{created_anime_ids[1]}/schedule/calendar.ics")
            assert ics_missing.status_code == 404

            # 5. .ics succeeds with exact DTSTART, Episode number, and RRULE for real scheduled anime
            ics_real = await client.get(f"/api/v1/anime/{created_anime_ids[0]}/schedule/calendar.ics")
            assert ics_real.status_code == 200
            assert "text/calendar" in ics_real.headers["content-type"]
            body = ics_real.text
            assert f"DTSTART:{target_utc.strftime('%Y%m%dT%H%M%SZ')}" in body
            assert "Episode 14" in body
            assert "RRULE:FREQ=WEEKLY;COUNT=12" in body
    finally:
        async with async_session_factory() as db:
            if created_anime_ids:
                await db.execute(delete(Watchlist).where(Watchlist.anime_id.in_(created_anime_ids)))
                await db.execute(delete(AnimeAudioTrack).where(AnimeAudioTrack.anime_id.in_(created_anime_ids)))
                await db.execute(delete(Anime).where(Anime.id.in_(created_anime_ids)))
            if created_user_ids:
                await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.commit()
