from typing import AsyncGenerator
from sqlalchemy import event, inspect, text
from sqlalchemy.ext.asyncio import (
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase
from app.config import settings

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


def _build_engine(db_url: str) -> AsyncEngine:
    """Create a tuned async engine for SQLite (WAL) or PostgreSQL (pooled)."""
    is_sqlite = db_url.startswith("sqlite")
    kwargs: dict = {"echo": False, "future": True}
    if is_sqlite:
        kwargs["connect_args"] = {"check_same_thread": False, "timeout": 15}
    else:
        kwargs["pool_size"] = settings.DB_POOL_SIZE
        kwargs["max_overflow"] = settings.DB_MAX_OVERFLOW
        kwargs["pool_recycle"] = settings.DB_POOL_RECYCLE
        kwargs["pool_pre_ping"] = True

    engine = create_async_engine(db_url, **kwargs)
    if is_sqlite:
        @event.listens_for(engine.sync_engine, "connect")
        def _configure_sqlite_pragmas(dbapi_connection, _connection_record):
            """Enforce foreign keys and WAL concurrency pragmas on SQLite connections."""
            cursor = dbapi_connection.cursor()
            cursor.execute("PRAGMA foreign_keys=ON")
            cursor.execute("PRAGMA journal_mode=WAL")
            cursor.execute("PRAGMA synchronous=NORMAL")
            cursor.execute("PRAGMA busy_timeout=5000")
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


async def ensure_schema_columns() -> None:
    """Idempotently add newly introduced columns to existing database tables."""
    async with async_engine.begin() as conn:
        def _sync_migrate(sync_conn) -> None:
            from app.models.analytics import BehaviorEvent, UserBehaviorProfile
            from app.models.anime import AnimeImage
            from app.models.episode import EpisodeNote
            from app.models.user import EmailOTP

            inspector = inspect(sync_conn)
            table_names = set(inspector.get_table_names())
            if "users" in table_names:
                cols = {col["name"] for col in inspector.get_columns("users")}
                if "custom_permissions_json" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN custom_permissions_json TEXT")
                    )
                if "preferences_json" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN preferences_json TEXT")
                    )
                if "preferences_updated_at" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN preferences_updated_at TIMESTAMP")
                    )
            if "anime" in table_names:
                anime_cols = {col["name"] for col in inspector.get_columns("anime")}
                if "manga_source_type" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_source_type VARCHAR(50)"))
                if "manga_start_chapter" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_start_chapter VARCHAR(50)"))
                if "manga_start_volume" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_start_volume VARCHAR(50)"))
                if "manga_adaptation_notes" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_adaptation_notes TEXT"))
                if "manga_read_url" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_read_url VARCHAR(500)"))
                if "relations_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN relations_json TEXT"))
                if "themes_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN themes_json TEXT"))

            EmailOTP.__table__.create(sync_conn, checkfirst=True)
            EpisodeNote.__table__.create(sync_conn, checkfirst=True)
            BehaviorEvent.__table__.create(sync_conn, checkfirst=True)
            UserBehaviorProfile.__table__.create(sync_conn, checkfirst=True)
            AnimeImage.__table__.create(sync_conn, checkfirst=True)

        await conn.run_sync(_sync_migrate)
