import os
from pathlib import Path
import pytest_asyncio

# Configure isolated test database BEFORE app initialization
TEST_DB_PATH = Path(__file__).resolve().parent / "test_anitrack.db"
if TEST_DB_PATH.exists():
    try:
        TEST_DB_PATH.unlink(missing_ok=True)
    except Exception:
        pass
TEST_DB_URL = f"sqlite+aiosqlite:///{TEST_DB_PATH.as_posix()}"

os.environ["DATABASE_URL"] = TEST_DB_URL
os.environ["APP_ENV"] = "test"
os.environ["ENABLE_IN_PROCESS_SCHEDULER"] = "false"

from app.config import settings
settings.DATABASE_URL = TEST_DB_URL
settings.APP_ENV = "test"
settings.ENABLE_IN_PROCESS_SCHEDULER = False

import app.db.database as db_module

# Build isolated engine and session factory for all tests
test_engine = db_module._build_engine(TEST_DB_URL)
test_session_factory = db_module.async_sessionmaker(
    bind=test_engine,
    class_=db_module.AsyncSession,
    expire_on_commit=False,
    autocommit=False,
    autoflush=False,
)

# Rebind module-level objects so tests and app dependencies use test database
db_module.async_engine = test_engine
db_module.read_async_engine = test_engine
db_module.async_session_factory = test_session_factory
db_module.read_session_factory = test_session_factory

from app.core.cache import cache_service
from app.db.database import Base, ensure_sqlite_fts5, get_db, get_read_db
from app.main import app as fastapi_app
import app.models  # noqa: F401


async def _override_get_db():
    async with test_session_factory() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()


fastapi_app.dependency_overrides[get_db] = _override_get_db
fastapi_app.dependency_overrides[get_read_db] = _override_get_db


@pytest_asyncio.fixture(scope="session", autouse=True)
async def setup_test_database():
    """Ensure all database tables exist cleanly in the isolated test database."""
    async with test_engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_sqlite_fts5()
    yield
    await test_engine.dispose()
    if TEST_DB_PATH.exists():
        try:
            TEST_DB_PATH.unlink(missing_ok=True)
        except Exception:
            pass


@pytest_asyncio.fixture(autouse=True)
def reset_rate_limit_windows():
    """Keep per-test IP rate-limit windows, circuit breakers, and upstream limiters isolated across test functions."""
    from app.services.sync.http_pool import http_pool
    from app.services.sync.request_manager import upstream_request_manager

    def _reset_sync_state() -> None:
        cache_service.clear_local_rate_limits()
        cache_service.delete_prefix_sync("user_auth:")
        for breaker in http_pool._breakers.values():
            breaker.record_success()
        for limiter in upstream_request_manager._limiters.values():
            limiter.paused_until = 0.0
            limiter.tokens = limiter.capacity
        for q in upstream_request_manager._queues.values():
            while not q.empty():
                try:
                    item = q.get_nowait()
                    if hasattr(item, "future") and not item.future.done():
                        item.future.cancel()
                    q.task_done()
                except Exception:
                    break

    _reset_sync_state()
    yield
    _reset_sync_state()
