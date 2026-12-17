from datetime import datetime, timedelta, timezone
import uuid
from unittest.mock import AsyncMock
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete

from app.auth.jwt import create_access_token
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.anime import AiringScheduleEntry, Anime
from app.models.sync_log import SyncLog
from app.models.user import User
from app.services.sync.anilist_client import anilist_client
from app.services.upcoming_schedule_service import (
    CACHE_KEY_WEEKLY_SLOTS,
    SETTING_LAST_SYNC_DATE,
    SETTING_LAST_SYNC_META,
    UpcomingScheduleService,
)


@pytest.mark.asyncio
async def test_admin_upcoming_crud_weekly_cache_and_daily_sync(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    created_anime_ids: list[int] = []
    created_user_ids: list[int] = []

    now_utc = datetime.now(timezone.utc)
    tomorrow_ts = int((now_utc + timedelta(hours=18)).timestamp())
    day_after_ts = int((now_utc + timedelta(days=2)).timestamp())
    mock_al_id = 8800000 + int(uid[:4], 16)
    mock_sched_al_id = 8900000 + int(uid[:4], 16)

    async def _fake_get_catalog(**kwargs):
        if kwargs.get("page", 1) > 1:
            return []
        return [
            {
                "id": mock_al_id,
                "title": {
                    "romaji": f"Synced Upcoming {uid}",
                    "english": f"Synced Upcoming EN {uid}",
                },
                "status": "NOT_YET_RELEASED",
                "format": "TV",
                "season": "SPRING",
                "seasonYear": now_utc.year + 1,
                "popularity": 55000,
                "genres": ["Action"],
            }
        ]

    async def _fake_get_airing_schedule(start_ts, end_ts, page=1, per_page=50):
        if page > 1:
            return []
        return [
            {
                "id": 9100000 + int(uid[:4], 16),
                "episode": 5,
                "airingAt": day_after_ts,
                "media": {
                    "id": mock_sched_al_id,
                    "title": {
                        "romaji": f"Scheduled Weekly Show {uid}",
                        "english": f"Scheduled Weekly Show EN {uid}",
                    },
                    "format": "TV",
                    "status": "RELEASING",
                    "episodes": 12,
                    "genres": ["Sci-Fi"],
                },
            }
        ]

    catalog_mock = AsyncMock(side_effect=_fake_get_catalog)
    schedule_mock = AsyncMock(side_effect=_fake_get_airing_schedule)
    monkeypatch.setattr(anilist_client, "get_catalog", catalog_mock)
    monkeypatch.setattr(anilist_client, "get_airing_schedule", schedule_mock)

    try:
        async with async_session_factory() as db:
            # Clean any leftover daily sync settings from previous runs
            await db.execute(
                delete(SystemSetting).where(
                    SystemSetting.key.in_([SETTING_LAST_SYNC_DATE, SETTING_LAST_SYNC_META])
                )
            )
            admin_user = User(
                email=f"up_admin_{uid}@anitrack.com",
                username=f"up_admin_{uid}",
                role="super_admin",
                is_active=True,
                is_verified=True,
            )
            normal_user = User(
                email=f"up_user_{uid}@anitrack.com",
                username=f"up_user_{uid}",
                role="user",
                is_active=True,
                is_verified=True,
            )
            db.add_all([admin_user, normal_user])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(normal_user)
            created_user_ids = [admin_user.id, normal_user.id]

        admin_token = create_access_token({"sub": str(admin_user.id)})
        user_token = create_access_token({"sub": str(normal_user.id)})
        admin_headers = {"Authorization": f"Bearer {admin_token}"}

        await UpcomingScheduleService.invalidate_caches()

        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            # 1. Non-admin forbidden
            res_forbidden = await client.get(
                "/api/v1/admin/upcoming",
                headers={"Authorization": f"Bearer {user_token}"},
            )
            assert res_forbidden.status_code == 403

            # 2. Create a custom upcoming anime with next airing info
            res_create = await client.post(
                "/api/v1/admin/anime",
                headers=admin_headers,
                json={
                    "title_romaji": f"Custom Upcoming Title {uid}",
                    "title_english": f"Custom Upcoming Title EN {uid}",
                    "format": "TV",
                    "status": "NOT_YET_RELEASED",
                    "season": "SUMMER",
                    "season_year": now_utc.year + 1,
                    "start_date": f"{now_utc.year + 1}-07-05",
                    "episodes": 24,
                    "broadcast_day": "Saturday",
                    "broadcast_time": "23:00",
                    "next_airing_episode": 1,
                    "next_airing_at": tomorrow_ts,
                    "genres": ["Fantasy", "Adventure"],
                    "studios": ["Studio Bind"],
                },
            )
            assert res_create.status_code == 201, res_create.text
            created_anime = res_create.json()
            created_id = created_anime["id"]
            created_anime_ids.append(created_id)

            # 3. Verify upcoming listing & readiness filter
            res_list = await client.get(
                "/api/v1/admin/upcoming",
                headers=admin_headers,
                params={"q": uid, "readiness": "confirmed_date"},
            )
            assert res_list.status_code == 200
            list_data = res_list.json()
            assert list_data["total"] >= 1
            matched = next(i for i in list_data["items"] if i["id"] == created_id)
            assert matched["is_custom"] is True
            assert matched["next_airing_episode"] == 1
            assert matched["next_airing_at"] == tomorrow_ts
            assert "Studio Bind" in matched["studios"]

            # 4. Edit upcoming anime via PATCH
            res_patch = await client.patch(
                f"/api/v1/admin/anime/{created_id}",
                headers=admin_headers,
                json={"episodes": 26, "broadcast_time": "23:30"},
            )
            assert res_patch.status_code == 200
            assert res_patch.json()["episodes"] == 26

            # 5. Upsert a custom override slot on weekly schedule
            res_slot = await client.put(
                f"/api/v1/admin/upcoming/weekly-schedule/{created_id}",
                headers=admin_headers,
                json={
                    "episode": 2,
                    "airing_at": tomorrow_ts + 3600,
                    "broadcast_day": "Saturday",
                    "broadcast_time": "23:30",
                    "is_custom_override": True,
                },
            )
            assert res_slot.status_code == 200, res_slot.text
            slot_data = res_slot.json()
            assert slot_data["episode"] == 2
            assert slot_data["is_custom_override"] is True

            # 6. First GET weekly-schedule populates L1 cache from DB (`db_rebuilt`)
            res_sched_1 = await client.get(
                "/api/v1/admin/upcoming/weekly-schedule",
                headers=admin_headers,
                params={"tz_offset_min": 0},
            )
            assert res_sched_1.status_code == 200
            s1 = res_sched_1.json()
            assert len(s1["days"]) == 7
            assert s1["total_slots"] >= 1
            assert s1["cache_meta"]["cache_source"] == "db_rebuilt"

            # Second GET weekly-schedule hits L1 cache (`redis_or_memory`)
            res_sched_2 = await client.get(
                "/api/v1/admin/upcoming/weekly-schedule",
                headers=admin_headers,
                params={"tz_offset_min": 0},
            )
            assert res_sched_2.status_code == 200
            assert res_sched_2.json()["cache_meta"]["cache_source"] == "redis_or_memory"

            # 7. Daily one-time sync: first call executes, second call on same day skips
            res_sync_1 = await client.post(
                "/api/v1/admin/upcoming/sync",
                headers=admin_headers,
                json={"force": False},
            )
            assert res_sync_1.status_code == 200, res_sync_1.text
            sync1 = res_sync_1.json()
            assert sync1["status"] == "SUCCESS"
            assert sync1["skipped"] is False
            assert sync1["upcoming_synced"] >= 1
            assert sync1["schedule_synced"] >= 1
            assert sync1["cache_meta"]["synced_today"] is True
            assert catalog_mock.call_count >= 1
            assert schedule_mock.call_count >= 1

            prev_catalog_calls = catalog_mock.call_count
            prev_schedule_calls = schedule_mock.call_count

            # Second non-forced sync on same day must SKIP without calling AniList
            res_sync_2 = await client.post(
                "/api/v1/admin/upcoming/sync",
                headers=admin_headers,
                json={"force": False},
            )
            assert res_sync_2.status_code == 200
            sync2 = res_sync_2.json()
            assert sync2["status"] == "SKIPPED"
            assert sync2["skipped"] is True
            assert catalog_mock.call_count == prev_catalog_calls
            assert schedule_mock.call_count == prev_schedule_calls

            # Force sync bypasses daily guard
            res_sync_force = await client.post(
                "/api/v1/admin/upcoming/sync",
                headers=admin_headers,
                json={"force": True},
            )
            assert res_sync_force.status_code == 200
            assert res_sync_force.json()["status"] == "SUCCESS"
            assert res_sync_force.json()["skipped"] is False
            assert catalog_mock.call_count > prev_catalog_calls

            # 8. Verify sync status endpoint & cache fallback after clearing L1
            res_status = await client.get(
                "/api/v1/admin/upcoming/sync-status", headers=admin_headers
            )
            assert res_status.status_code == 200
            status_data = res_status.json()
            assert status_data["cache_meta"]["synced_today"] is True
            assert len(status_data["recent_logs"]) >= 1

            await cache_service.delete(CACHE_KEY_WEEKLY_SLOTS)
            res_sched_3 = await client.get(
                "/api/v1/admin/upcoming/weekly-schedule",
                headers=admin_headers,
                params={"tz_offset_min": 0},
            )
            assert res_sched_3.status_code == 200
            assert res_sched_3.json()["cache_meta"]["cache_source"] == "db_rebuilt"
            # Verify both custom override slot and synced AniList slot are present
            all_slot_titles = {
                slot["title_romaji"]
                for day in res_sched_3.json()["days"]
                for slot in day["items"]
            }
            assert f"Custom Upcoming Title {uid}" in all_slot_titles
            assert f"Scheduled Weekly Show {uid}" in all_slot_titles

            # 9. Delete the custom slot
            res_del_slot = await client.delete(
                f"/api/v1/admin/upcoming/weekly-schedule/slots/{slot_data['id']}",
                headers=admin_headers,
            )
            assert res_del_slot.status_code == 204
    finally:
        async with async_session_factory() as db:
            await db.execute(
                delete(AiringScheduleEntry).where(
                    AiringScheduleEntry.anilist_id.in_([mock_al_id, mock_sched_al_id])
                )
            )
            await db.execute(
                delete(Anime).where(
                    (Anime.id.in_(created_anime_ids))
                    | (Anime.anilist_id.in_([mock_al_id, mock_sched_al_id]))
                )
            )
            await db.execute(
                delete(SystemSetting).where(
                    SystemSetting.key.in_([SETTING_LAST_SYNC_DATE, SETTING_LAST_SYNC_META])
                )
            )
            await db.execute(
                delete(SyncLog).where(
                    SyncLog.job_name == "sync_upcoming_and_weekly_schedule"
                )
            )
            if created_user_ids:
                await db.execute(delete(User).where(User.id.in_(created_user_ids)))
            await db.commit()
        await UpcomingScheduleService.invalidate_caches()
