import uuid
from datetime import datetime, timedelta
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from app.auth.jwt import hash_token
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.analytics import BehaviorEvent
from app.models.user import RefreshToken, User
from app.services.analytics_service import AnalyticsService
from app.services.admin_service import AdminService
from app.services.auth_service import AuthService


@pytest.mark.asyncio
async def test_admin_single_session_lock():
    """Admin users default to single session lock: second login revokes the first."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        admin_user = User(
            email=f"admin_{unique_id}@anitrack.local",
            username=f"admin_{unique_id}",
            hashed_password="pw",
            role="admin",
            is_verified=True,
            is_active=True,
        )
        db.add(admin_user)
        await db.commit()
        await db.refresh(admin_user)

        # 1. First login
        token1 = await AuthService.issue_tokens(db, admin_user)
        assert token1.access_token is not None

        # Verify active refresh token in DB
        res1 = await db.execute(
            select(RefreshToken).where(
                RefreshToken.user_id == admin_user.id,
                RefreshToken.revoked.is_(False),
            )
        )
        active_tokens_1 = res1.scalars().all()
        assert len(active_tokens_1) == 1
        first_token_id = active_tokens_1[0].id

        # 2. Second login on new device/browser
        token2 = await AuthService.issue_tokens(db, admin_user)
        assert token2.access_token is not None

        # Verify first session was revoked and only second session remains active
        res2 = await db.execute(
            select(RefreshToken).where(RefreshToken.user_id == admin_user.id)
        )
        all_tokens = res2.scalars().all()
        assert len(all_tokens) == 2

        first_rec = next(t for t in all_tokens if t.id == first_token_id)
        second_rec = next(t for t in all_tokens if t.id != first_token_id)

        assert first_rec.revoked is True
        assert second_rec.revoked is False


@pytest.mark.asyncio
async def test_admin_configurable_concurrent_sessions():
    """When admin_max_concurrent_sessions is configured (e.g. 3), allows up to 3 concurrent logins."""
    async with async_session_factory() as db:
        unique_id = uuid.uuid4().hex[:8]
        admin_user = User(
            email=f"super_{unique_id}@anitrack.local",
            username=f"super_{unique_id}",
            hashed_password="pw",
            role="super_admin",
            is_verified=True,
            is_active=True,
        )
        db.add(admin_user)

        # Configure 3 concurrent sessions
        setting = await db.execute(
            select(SystemSetting).where(SystemSetting.key == "admin_max_concurrent_sessions")
        )
        s_row = setting.scalar_one_or_none()
        if not s_row:
            s_row = SystemSetting(
                key="admin_max_concurrent_sessions",
                value_json="3",
                description="Max concurrent admin sessions",
                updated_by="system",
            )
            db.add(s_row)
        else:
            s_row.value_json = "3"
        await db.commit()
        await db.refresh(admin_user)

        # Login 1, 2, 3
        t1 = await AuthService.issue_tokens(db, admin_user)
        t2 = await AuthService.issue_tokens(db, admin_user)
        t3 = await AuthService.issue_tokens(db, admin_user)

        res = await db.execute(
            select(RefreshToken).where(
                RefreshToken.user_id == admin_user.id,
                RefreshToken.revoked.is_(False),
            )
        )
        active = res.scalars().all()
        assert len(active) == 3

        # Login 4 - should revoke the oldest (t1)
        t4 = await AuthService.issue_tokens(db, admin_user)

        res_after = await db.execute(
            select(RefreshToken).where(
                RefreshToken.user_id == admin_user.id,
                RefreshToken.revoked.is_(False),
            )
        )
        active_after = res_after.scalars().all()
        assert len(active_after) == 3

        # Reset setting back to 1
        s_row.value_json = "1"
        await db.commit()


@pytest.mark.asyncio
async def test_hardware_telemetry_user_scoping():
    """Telemetry analytics respects user_id scoping filter."""
    async with async_session_factory() as db:
        uid = uuid.uuid4().hex[:6]
        user1 = User(
            email=f"u1_{uid}@test.local",
            username=f"u1_{uid}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            is_active=True,
        )
        user2 = User(
            email=f"u2_{uid}@test.local",
            username=f"u2_{uid}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            is_active=True,
        )
        db.add_all([user1, user2])
        await db.commit()
        await db.refresh(user1)
        await db.refresh(user2)

        u1_id = user1.id
        u2_id = user2.id

        now = datetime.utcnow()
        ev1 = BehaviorEvent(
            user_id=u1_id,
            session_id="sess_u1_alpha",
            event_name="page_view",
            category="navigation",
            device_id="dev_u1_alpha",
            device_class="desktop",
            platform="windows",
            created_at=now,
        )
        ev2 = BehaviorEvent(
            user_id=u2_id,
            session_id="sess_u2_beta",
            event_name="page_view",
            category="navigation",
            device_id="dev_u2_beta",
            device_class="mobile",
            platform="android",
            created_at=now,
        )
        db.add_all([ev1, ev2])
        await db.commit()

        # Telemetry scoped to u1
        telemetry_u1 = await AnalyticsService.get_device_telemetry_analytics(
            db, window_days=1, user_id=u1_id
        )
        fingerprints_u1 = [d.fingerprint for d in telemetry_u1.device_fleet]
        assert "dev_u1_alpha" in fingerprints_u1
        assert "dev_u2_beta" not in fingerprints_u1

        # Device environment stats scoped to u1
        env_u1 = await AnalyticsService.get_device_and_environment_stats(
            db, window_days=1, user_id=u1_id
        )
        assert "desktop" in env_u1.device_breakdown
        assert "mobile" not in env_u1.device_breakdown


@pytest.mark.asyncio
async def test_list_users_staff_vs_regular_separation():
    """AdminService.list_users cleanly separates role='staff' and role='regular'."""
    async with async_session_factory() as db:
        unique = uuid.uuid4().hex[:6]
        staff = User(
            email=f"mod_{unique}@test.local",
            username=f"mod_{unique}",
            hashed_password="pw",
            role="moderator",
            is_verified=True,
            is_active=True,
        )
        reg = User(
            email=f"reg_{unique}@test.local",
            username=f"reg_{unique}",
            hashed_password="pw",
            role="user",
            is_verified=True,
            is_active=True,
        )
        db.add_all([staff, reg])
        await db.commit()

        staff_list = await AdminService.list_users(db, role="staff", per_page=100)
        staff_usernames = [u.username for u in staff_list.items]
        assert staff.username in staff_usernames
        assert reg.username not in staff_usernames

        regular_list = await AdminService.list_users(db, role="regular", per_page=100)
        reg_usernames = [u.username for u in regular_list.items]
        assert reg.username in reg_usernames
        assert staff.username not in reg_usernames
