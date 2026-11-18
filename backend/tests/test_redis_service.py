import pytest
from app.core.cache import cache_service
from app.models.user import User
from app.schemas.admin import RedisConfigPayload, RedisTestRequest
from app.services.admin_service import AdminService, mask_redis_url


def test_mask_redis_url():
    # Passwords should be masked with ••••••••
    assert mask_redis_url("redis://:secretpassword@redis.railway.internal:6379/0") == "redis://:••••••••@redis.railway.internal:6379/0"
    assert mask_redis_url("rediss://default:token123@upstash.io:6379") == "rediss://default:••••••••@upstash.io:6379"
    # No password present
    assert mask_redis_url("redis://localhost:6379/0") == "redis://localhost:6379/0"
    assert mask_redis_url(None) == ""
    assert mask_redis_url("") == ""


@pytest.mark.asyncio
async def test_redis_config_crud_and_secret_preservation(setup_test_database):
    from app.db.database import async_session_factory
    from sqlalchemy import select, delete
    from app.models.admin import SystemSetting

    async with async_session_factory() as db:
        # Clean any existing setting
        await db.execute(delete(SystemSetting).where(SystemSetting.key == "redis_config"))
        await db.commit()

        # 1. Default config when not in db
        initial_cfg = await AdminService.get_redis_config_masked(db)
        assert initial_cfg.is_connected is False
        assert initial_cfg.key_prefix == "anitrack:"

        # 2. Update config with real password
        admin_actor = User(email="test_redis_admin@test.local", username="redis_admin", hashed_password="hashed_pwd_1234", role="super_admin")
        db.add(admin_actor)
        await db.commit()
        await db.refresh(admin_actor)

        payload = RedisConfigPayload(
            redis_url="redis://:my_ultra_secret_pw@roundhouse.proxy.rlwy.net:12345/0",
            enabled=True,
            key_prefix="test_prefix:",
            default_ttl=450,
        )
        saved = await AdminService.update_redis_config(db, payload, actor=admin_actor)
        assert saved.enabled is True
        assert saved.default_ttl == 450
        assert saved.key_prefix == "test_prefix:"
        assert "my_ultra_secret_pw" not in saved.redis_url
        assert "••••" in saved.redis_url

        # 3. Update with masked input - secret must be preserved
        masked_update = RedisConfigPayload(
            redis_url=saved.redis_url,  # masked input
            enabled=True,
            key_prefix="test_prefix:",
            default_ttl=900,
        )
        updated = await AdminService.update_redis_config(db, masked_update, actor=admin_actor)
        assert updated.default_ttl == 900

        # Verify underlying unmasked password was preserved in database
        raw_db = await AdminService.get_redis_config_raw(db)
        assert "my_ultra_secret_pw" in raw_db["redis_url"]
        assert raw_db["default_ttl"] == 900

        # Clean up
        await db.execute(delete(SystemSetting).where(SystemSetting.key == "redis_config"))
        await db.commit()


@pytest.mark.asyncio
async def test_redis_connection_probe_validation():
    # Empty / None URL probe
    await cache_service.reconfigure(None, enabled=False)
    res_empty = await cache_service.test_connection("")
    assert res_empty["success"] is False
    assert "No Redis connection URL" in res_empty["message"]

    # Invalid connection string / unreachable host probe (should fail gracefully without crash)
    res_invalid = await cache_service.test_connection("redis://127.0.0.1:59999")
    assert res_invalid["success"] is False
    assert res_invalid["latency_ms"] is None


@pytest.mark.asyncio
async def test_redis_stats_fallback():
    stats = await cache_service.get_stats()
    assert "connected" in stats
    assert "engine" in stats
    assert "hit_ratio_percent" in stats
    assert isinstance(stats["total_keys"], int)
