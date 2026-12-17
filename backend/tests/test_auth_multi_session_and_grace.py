import json
import time

import pytest
from fastapi import HTTPException
from sqlalchemy import delete, select

from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.models.admin import SystemSetting
from app.models.user import RefreshToken, User
from app.services.auth_service import AuthService


@pytest.mark.asyncio
async def test_admin_multi_session_eviction_and_rotation_grace_window():
    suffix = int(time.time()) % 1000000
    async with async_session_factory() as db:
        user = User(
            email=f"multisess_{suffix}@test.local",
            username=f"ms_{suffix}",
            hashed_password="not_a_real_login_hash",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        db.add(user)
        await db.flush()
        user_id = user.id
        await db.commit()

        setting_row = await db.get(SystemSetting, "admin_max_concurrent_sessions")
        prev_setting = setting_row.value_json if setting_row else None

        try:
            # Ensure setting is 5 (multi-device friendly default)
            if setting_row:
                setting_row.value_json = json.dumps(5)
            else:
                db.add(
                    SystemSetting(
                        key="admin_max_concurrent_sessions",
                        value_json=json.dumps(5),
                        description="test",
                        updated_by="pytest",
                    )
                )
            await db.commit()

            # Issue 5 concurrent sessions — all 5 stay active!
            sessions = []
            for _ in range(5):
                sessions.append(await AuthService.issue_tokens(db, user))

            active_count = len(
                (
                    await db.execute(
                        select(RefreshToken).where(
                            RefreshToken.user_id == user_id,
                            RefreshToken.revoked.is_(False),
                        )
                    )
                )
                .scalars()
                .all()
            )
            assert active_count == 5

            # 6th login evicts only session #1 (leaving 5 active)
            s6 = await AuthService.issue_tokens(db, user)
            with pytest.raises(HTTPException) as evicted_exc:
                await AuthService.refresh_access_token(db, sessions[0].refresh_token)
            assert evicted_exc.value.status_code == 401
            assert "newer login" in evicted_exc.value.detail.lower()

            # Evicted token call must NOT cascade-wipe active sessions #2..#6!
            s6_rotated = await AuthService.refresh_access_token(db, s6.refresh_token)
            assert s6_rotated.access_token

            # Replaying just-rotated s6 within 15s grace window fails 401 WITHOUT wiping s6_rotated!
            with pytest.raises(HTTPException) as grace_exc:
                await AuthService.refresh_access_token(db, s6.refresh_token)
            assert grace_exc.value.status_code == 401
            assert "just rotated" in grace_exc.value.detail.lower()

            # s6_rotated is still completely valid!
            s6_next = await AuthService.refresh_access_token(db, s6_rotated.refresh_token)
            assert s6_next.access_token

            # Simulate grace window expiry: single-family replay isolates ONLY s6's family (leaving #2..#5 alive)
            all_rows = (
                await db.execute(
                    select(RefreshToken).where(RefreshToken.user_id == user_id)
                )
            ).scalars().all()
            for r in all_rows:
                await cache_service.delete(f"rt_grace:{r.id}")
                await cache_service.delete(f"rt_evicted:{r.id}")

            with pytest.raises(HTTPException) as reuse_exc:
                await AuthService.refresh_access_token(db, s6_rotated.refresh_token)
            assert reuse_exc.value.status_code == 401
            assert "reuse detected" in reuse_exc.value.detail.lower()

            remaining_after_one_family = (
                await db.execute(
                    select(RefreshToken).where(
                        RefreshToken.user_id == user_id,
                        RefreshToken.revoked.is_(False),
                    )
                )
            ).scalars().all()
            assert len(remaining_after_one_family) == 4

            # Second compromised family escalates to full staff-account revocation (0 remaining)
            s2_rot = await AuthService.refresh_access_token(db, sessions[1].refresh_token)
            assert s2_rot.access_token
            s2_rows = (
                await db.execute(select(RefreshToken).where(RefreshToken.user_id == user_id))
            ).scalars().all()
            for r in s2_rows:
                await cache_service.delete(f"rt_grace:{r.id}")
            with pytest.raises(HTTPException) as escalate_exc:
                await AuthService.refresh_access_token(db, sessions[1].refresh_token)
            assert escalate_exc.value.status_code == 401

            remaining = (
                await db.execute(
                    select(RefreshToken).where(
                        RefreshToken.user_id == user_id,
                        RefreshToken.revoked.is_(False),
                    )
                )
            ).scalars().all()
            assert len(remaining) == 0
        finally:
            await db.execute(delete(RefreshToken).where(RefreshToken.user_id == user_id))
            await db.execute(delete(User).where(User.id == user_id))
            if prev_setting is not None:
                row = await db.get(SystemSetting, "admin_max_concurrent_sessions")
                if row:
                    row.value_json = prev_setting
            await db.commit()
