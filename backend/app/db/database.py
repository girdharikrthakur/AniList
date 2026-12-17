import logging
from typing import AsyncGenerator
from sqlalchemy import event, inspect, text
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase
from app.config import settings

logger = logging.getLogger("anitrack.database")


def _build_engine(db_url: str) -> AsyncEngine:
    """Create a tuned async engine for SQLite (WAL) or PostgreSQL (pooled)."""
    is_sqlite = db_url.startswith("sqlite")
    kwargs: dict = {"echo": False, "future": True}
    if is_sqlite:
        from sqlalchemy.pool import NullPool
        kwargs["poolclass"] = NullPool
        kwargs["connect_args"] = {"check_same_thread": False, "timeout": 30}
    else:
        kwargs["pool_size"] = settings.DB_POOL_SIZE
        kwargs["max_overflow"] = settings.DB_MAX_OVERFLOW
        kwargs["pool_recycle"] = settings.DB_POOL_RECYCLE
        kwargs["pool_pre_ping"] = True

    engine = create_async_engine(db_url, **kwargs)
    if is_sqlite:
        _wal_configured = False

        @event.listens_for(engine.sync_engine, "connect")
        def _configure_sqlite_pragmas(dbapi_connection, _connection_record):
            """Enforce foreign keys, WAL concurrency, memory caching, and mmap pragmas on SQLite connections."""
            nonlocal _wal_configured
            cursor = dbapi_connection.cursor()
            cursor.execute("PRAGMA foreign_keys=ON")
            if not _wal_configured:
                cursor.execute("PRAGMA journal_mode=WAL")
                _wal_configured = True
            cursor.execute("PRAGMA synchronous=NORMAL")
            cursor.execute("PRAGMA busy_timeout=30000")
            cursor.execute("PRAGMA cache_size=-64000")
            cursor.execute("PRAGMA mmap_size=268435456")
            cursor.execute("PRAGMA temp_store=MEMORY")
            cursor.close()
    return engine


async_engine = _build_engine(settings.resolved_database_url)
read_async_engine = (
    _build_engine(settings.resolved_read_database_url)
    if settings.DATABASE_READ_URL
    else async_engine
)

async_session_factory = async_sessionmaker(
    bind=async_engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autocommit=False,
    autoflush=False,
)

read_session_factory = (
    async_sessionmaker(
        bind=read_async_engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autocommit=False,
        autoflush=False,
    )
    if settings.DATABASE_READ_URL
    else async_session_factory
)


class Base(DeclarativeBase):
    """Base class for all SQLAlchemy declarative models."""
    pass


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """FastAPI dependency for obtaining a primary read/write async database session."""
    async with async_session_factory() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()


async def get_read_db() -> AsyncGenerator[AsyncSession, None]:
    """FastAPI dependency routed to read-replica when configured, else primary."""
    async with read_session_factory() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()


async def ensure_sqlite_fts5() -> None:
    """Create SQLite FTS5 virtual table and sync triggers when running on SQLite.

    All relational tables, columns, indexes, and constraints are owned solely by Alembic.
    """
    if async_engine.dialect.name != "sqlite":
        return

    async with async_engine.begin() as conn:
        def _sync_init_fts5(sync_conn) -> None:
            inspector = inspect(sync_conn)
            if "anime" not in set(inspector.get_table_names()):
                return
            try:
                sync_conn.execute(text("""
                    CREATE VIRTUAL TABLE IF NOT EXISTS anime_fts USING fts5(
                        anime_id UNINDEXED,
                        title_romaji,
                        title_english,
                        title_native,
                        tokenize = 'unicode61 remove_diacritics 2'
                    );
                """))
                sync_conn.execute(text("""
                    INSERT INTO anime_fts (anime_id, title_romaji, title_english, title_native)
                    SELECT a.id, COALESCE(a.title_romaji, ''), COALESCE(a.title_english, ''), COALESCE(a.title_native, '')
                    FROM anime a
                    WHERE a.id NOT IN (SELECT anime_id FROM anime_fts)
                      AND a.is_deleted = 0;
                """))
                sync_conn.execute(text("""
                    CREATE TRIGGER IF NOT EXISTS trg_anime_fts_ai AFTER INSERT ON anime WHEN new.is_deleted = 0 BEGIN
                        INSERT INTO anime_fts(anime_id, title_romaji, title_english, title_native)
                        VALUES (new.id, COALESCE(new.title_romaji, ''), COALESCE(new.title_english, ''), COALESCE(new.title_native, ''));
                    END;
                """))
                sync_conn.execute(text("""
                    CREATE TRIGGER IF NOT EXISTS trg_anime_fts_ad AFTER DELETE ON anime BEGIN
                        DELETE FROM anime_fts WHERE anime_id = old.id;
                    END;
                """))
                sync_conn.execute(text("""
                    CREATE TRIGGER IF NOT EXISTS trg_anime_fts_au AFTER UPDATE ON anime BEGIN
                        DELETE FROM anime_fts WHERE anime_id = old.id;
                        INSERT INTO anime_fts(anime_id, title_romaji, title_english, title_native)
                        SELECT new.id, COALESCE(new.title_romaji, ''), COALESCE(new.title_english, ''), COALESCE(new.title_native, '')
                        WHERE new.is_deleted = 0;
                    END;
                """))
            except Exception as e:
                logger.warning(f"FTS5 virtual table or triggers initialization skipped: {e}")

        await conn.run_sync(_sync_init_fts5)
