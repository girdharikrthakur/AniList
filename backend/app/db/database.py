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


async def ensure_schema_columns() -> None:
    """Idempotently add newly introduced columns to existing database tables."""
    async with async_engine.begin() as conn:
        def _sync_migrate(sync_conn) -> None:
            from app.models.analytics import BehaviorEvent, UserBehaviorProfile
            from app.models.anime import AnimeImage, TagDefinition
            from app.models.audio_track import AnimeAudioTrack
            from app.models.episode import EpisodeNote
            from app.models.user import EmailOTP, UserRecoveryCode, UserSMSOTP, UserTrustedDevice
            from app.models.content_studio import (
                ContentOpportunity,
                ContentResearchRecord,
                GeneratedContentItem,
                ContentScheduleItem,
                ContentPerformanceMetric,
            )
            from app.models.scrobble import (
                ScrobbleToken,
                ScrobbleProviderMapping,
                ScrobbleEvent,
                ScrobbleWebhookIntegration,
            )
            from app.models.notifications import (
                UserNotification,
                AnimeNotificationSubscription,
                UserDeviceToken,
            )
            from app.models.service_log import ServiceDeliveryLog

            inspector = inspect(sync_conn)
            bool_false = "0" if sync_conn.dialect.name == "sqlite" else "FALSE"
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
                if "is_two_factor_enabled" not in cols:
                    sync_conn.execute(
                        text(f"ALTER TABLE users ADD COLUMN is_two_factor_enabled BOOLEAN NOT NULL DEFAULT {bool_false}")
                    )
                if "two_factor_method" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN two_factor_method VARCHAR(20) NOT NULL DEFAULT 'totp'")
                    )
                if "totp_secret_encrypted" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN totp_secret_encrypted VARCHAR(500)")
                    )
                if "phone_number" not in cols:
                    sync_conn.execute(
                        text("ALTER TABLE users ADD COLUMN phone_number VARCHAR(32)")
                    )
                if "phone_verified" not in cols:
                    sync_conn.execute(
                        text(f"ALTER TABLE users ADD COLUMN phone_verified BOOLEAN NOT NULL DEFAULT {bool_false}")
                    )
                sync_conn.execute(
                    text(f"UPDATE users SET phone_verified = {bool_false} WHERE phone_verified IS NULL")
                )
                if "require_2fa_setup_on_login" not in cols:
                    sync_conn.execute(
                        text(f"ALTER TABLE users ADD COLUMN require_2fa_setup_on_login BOOLEAN NOT NULL DEFAULT {bool_false}")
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
                if "manga_adapted_range" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_adapted_range VARCHAR(80)"))
                if "manga_skipped_notes" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_skipped_notes TEXT"))
                if "manga_source_anilist_id" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_source_anilist_id INTEGER"))
                if "manga_verification_source" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN manga_verification_source VARCHAR(50)"))
                if "relations_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN relations_json TEXT"))
                if "themes_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN themes_json TEXT"))
                if "trailer_url" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN trailer_url VARCHAR(500)"))
                if "trailer_site" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN trailer_site VARCHAR(50)"))
                if "trailer_thumbnail" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN trailer_thumbnail VARCHAR(500)"))
                if "age_rating" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN age_rating VARCHAR(50)"))
                if "age_rating_guide" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN age_rating_guide VARCHAR(255)"))
                if "country_of_origin" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN country_of_origin VARCHAR(10)"))
                if "original_source" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN original_source VARCHAR(50)"))
                if "synonyms_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN synonyms_json TEXT"))
                if "staff_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN staff_json TEXT"))
                if "broadcast_day" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN broadcast_day VARCHAR(20)"))
                if "broadcast_time" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN broadcast_time VARCHAR(20)"))
                if "next_airing_episode_json" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN next_airing_episode_json TEXT"))
                if "is_deleted" not in anime_cols:
                    sync_conn.execute(text(f"ALTER TABLE anime ADD COLUMN is_deleted BOOLEAN NOT NULL DEFAULT {bool_false}"))
                if "deleted_at" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN deleted_at TIMESTAMP"))
                if "deleted_by_id" not in anime_cols:
                    sync_conn.execute(text("ALTER TABLE anime ADD COLUMN deleted_by_id INTEGER REFERENCES users(id) ON DELETE SET NULL"))

                # Performance covering indexes for high-throughput catalog queries
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_format ON anime(format)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_trending ON anime(trending)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_popularity ON anime(is_deleted, popularity)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_score ON anime(is_deleted, avg_score)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_trending ON anime(is_deleted, trending)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_status_pop ON anime(is_deleted, status, popularity)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_format_pop ON anime(is_deleted, format, popularity)"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_active_season_pop ON anime(is_deleted, season_year, season, popularity)"))

                if sync_conn.dialect.name == "sqlite":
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

            if "anime_genres" in table_names:
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_genres_lookup ON anime_genres(genre, anime_id)"))

            if "anime_tags" in table_names:
                tag_cols = {col["name"] for col in inspector.get_columns("anime_tags")}
                if "category" not in tag_cols:
                    sync_conn.execute(text("ALTER TABLE anime_tags ADD COLUMN category VARCHAR(100)"))
                if "description" not in tag_cols:
                    sync_conn.execute(text("ALTER TABLE anime_tags ADD COLUMN description TEXT"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_tags_lookup ON anime_tags(name, anime_id)"))

            if "episodes" in table_names:
                ep_cols = {col["name"] for col in inspector.get_columns("episodes")}
                if "canon_type" not in ep_cols:
                    sync_conn.execute(text("ALTER TABLE episodes ADD COLUMN canon_type VARCHAR(30)"))

            if "anime_relations" in table_names:
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_anime_relations_reverse ON anime_relations(related_anime_id, relation_type)"))

            if "streaming_links" in table_names:
                sl_cols = {col["name"] for col in inspector.get_columns("streaming_links")}
                if "region_codes" not in sl_cols:
                    sync_conn.execute(text("ALTER TABLE streaming_links ADD COLUMN region_codes VARCHAR(120)"))
                if "is_free_with_ads" not in sl_cols:
                    sync_conn.execute(
                        text(f"ALTER TABLE streaming_links ADD COLUMN is_free_with_ads BOOLEAN NOT NULL DEFAULT {bool_false}")
                    )
                if "audio_languages_csv" not in sl_cols:
                    sync_conn.execute(text("ALTER TABLE streaming_links ADD COLUMN audio_languages_csv VARCHAR(200)"))

            if "watchlist" in table_names:
                wl_cols = {col["name"] for col in inspector.get_columns("watchlist")}
                if "anilist_entry_id" not in wl_cols:
                    sync_conn.execute(text("ALTER TABLE watchlist ADD COLUMN anilist_entry_id INTEGER"))
                if "anilist_updated_at" not in wl_cols:
                    sync_conn.execute(text("ALTER TABLE watchlist ADD COLUMN anilist_updated_at INTEGER"))
                if "sync_status" not in wl_cols:
                    sync_conn.execute(text("ALTER TABLE watchlist ADD COLUMN sync_status VARCHAR(24) NOT NULL DEFAULT 'LOCAL_ONLY'"))
                if "last_synced_at" not in wl_cols:
                    sync_conn.execute(text("ALTER TABLE watchlist ADD COLUMN last_synced_at TIMESTAMP"))
                sync_conn.execute(text("CREATE INDEX IF NOT EXISTS idx_watchlist_anilist_entry ON watchlist(anilist_entry_id)"))

            if "editorial_curations" in table_names:
                curation_cols = {col["name"] for col in inspector.get_columns("editorial_curations")}
                if "is_deleted" not in curation_cols:
                    sync_conn.execute(text(f"ALTER TABLE editorial_curations ADD COLUMN is_deleted BOOLEAN NOT NULL DEFAULT {bool_false}"))
                if "deleted_at" not in curation_cols:
                    sync_conn.execute(text("ALTER TABLE editorial_curations ADD COLUMN deleted_at TIMESTAMP"))
                if "deleted_by_id" not in curation_cols:
                    sync_conn.execute(text("ALTER TABLE editorial_curations ADD COLUMN deleted_by_id INTEGER REFERENCES users(id) ON DELETE SET NULL"))

            if "feed_posts" in table_names:
                feed_cols = {col["name"] for col in inspector.get_columns("feed_posts")}
                if "reviewer_id" not in feed_cols:
                    sync_conn.execute(text("ALTER TABLE feed_posts ADD COLUMN reviewer_id INTEGER REFERENCES users(id) ON DELETE SET NULL"))
                if "reviewed_at" not in feed_cols:
                    sync_conn.execute(text("ALTER TABLE feed_posts ADD COLUMN reviewed_at TIMESTAMP"))
                if "review_notes" not in feed_cols:
                    sync_conn.execute(text("ALTER TABLE feed_posts ADD COLUMN review_notes TEXT"))

            if "external_source_logs" in table_names:
                log_cols = {col["name"] for col in inspector.get_columns("external_source_logs")}
                if "is_cached" not in log_cols:
                    sync_conn.execute(text(f"ALTER TABLE external_source_logs ADD COLUMN is_cached BOOLEAN NOT NULL DEFAULT {bool_false}"))

            EmailOTP.__table__.create(sync_conn, checkfirst=True)
            UserRecoveryCode.__table__.create(sync_conn, checkfirst=True)
            UserSMSOTP.__table__.create(sync_conn, checkfirst=True)
            UserTrustedDevice.__table__.create(sync_conn, checkfirst=True)
            EpisodeNote.__table__.create(sync_conn, checkfirst=True)
            BehaviorEvent.__table__.create(sync_conn, checkfirst=True)
            UserBehaviorProfile.__table__.create(sync_conn, checkfirst=True)
            AnimeImage.__table__.create(sync_conn, checkfirst=True)
            ContentOpportunity.__table__.create(sync_conn, checkfirst=True)
            ContentResearchRecord.__table__.create(sync_conn, checkfirst=True)
            GeneratedContentItem.__table__.create(sync_conn, checkfirst=True)
            ContentScheduleItem.__table__.create(sync_conn, checkfirst=True)
            ContentPerformanceMetric.__table__.create(sync_conn, checkfirst=True)
            ScrobbleToken.__table__.create(sync_conn, checkfirst=True)
            ScrobbleProviderMapping.__table__.create(sync_conn, checkfirst=True)
            ScrobbleEvent.__table__.create(sync_conn, checkfirst=True)
            ScrobbleWebhookIntegration.__table__.create(sync_conn, checkfirst=True)
            UserNotification.__table__.create(sync_conn, checkfirst=True)
            AnimeNotificationSubscription.__table__.create(sync_conn, checkfirst=True)
            UserDeviceToken.__table__.create(sync_conn, checkfirst=True)
            ServiceDeliveryLog.__table__.create(sync_conn, checkfirst=True)
            AnimeAudioTrack.__table__.create(sync_conn, checkfirst=True)
            TagDefinition.__table__.create(sync_conn, checkfirst=True)

        await conn.run_sync(_sync_migrate)
