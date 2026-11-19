import asyncio
import json
import logging
import math
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional, Set
from fastapi import HTTPException, status
from sqlalchemy import case, delete, desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.auth.password import hash_password
from app.auth.permissions import normalize_permissions
from app.core.cache import cache_service
from app.models.admin import (
    AdminAuditLog,
    EditorialCuration,
    SearchTelemetry,
    SystemSetting,
)
from app.models.anime import Anime, AnimeGenre, AnimeImage, AnimeStudio, AnimeTag, Studio
from app.models.character import Character
from app.models.community import FeedPost
from app.models.episode import Episode
from app.models.rating import AnimeRating
from app.models.streaming import StreamingLink
from app.models.sync_log import SyncLog
from app.models.source_log import ExternalSourceLog
from app.models.user import User, EmailOTP, OAuthAccount
from app.models.watchlist import Watchlist
from app.services.sync_version_service import SyncVersionService
from app.schemas.anime import AnimeImageCreate, AnimeRelationItem
from app.config import settings
from app.services.email_service import EmailService
from app.services.sync.source_logger import SourceLogger
from app.schemas.admin import (
    AdminAnalyticsOverview,
    AdminAnimePagination,
    AdminAnimeRow,
    AdminAuditLogItem,
    AdminAuditLogPagination,
    AdminBulkActionResponse,
    AdminDashboardStats,
    AdminEpisodeUpsert,
    AnimeRelationUpsert,
    AdminHallOfFameResponse,
    AdminHallOfFameSlotItem,
    AdminHallOfFameSlotUpdate,
    AdminRatingItem,
    AdminRatingPagination,
    AdminStreamingLinkCreate,
    AdminUserCreateRequest,
    AdminUserItem,
    AdminUserPagination,
    AuthSecurityConfigPayload,
    AuthSecurityStatsResponse,
    AuthSecurityTestEmailRequest,
    AuthSecurityTestEmailResponse,
    BreakdownItem,
    BulkDeleteResponse,
    BulkImportResponse,
    BulkImportResultItem,
    CustomAnimeCreate,
    CustomAnimeUpdate,
    EditorialCurationCreate,
    EditorialCurationItem,
    EditorialCurationUpdate,
    EmailAuthConfig,
    OAuthConfig,
    PublicFeatureFlagsResponse,
    SyncLogResponse,
    SystemSettingItem,
    SystemSettingUpdate,
    StorageBatchCacheRequest,
    StorageBatchCacheResponse,
    StorageConfigPayload,
    StorageStatsResponse,
    StorageTestRequest,
    StorageTestResponse,
    RedisConfigPayload,
    RedisConfigResponse,
    RedisStatsResponse,
    RedisTestRequest,
    RedisTestResponse,
    SourceHealthItem,
    SourceHealthResponse,
    SourceLogItem,
    SourceLogPagination,
    TimeSeriesPoint,
    WebhookBroadcastRequest,
    WebhookBroadcastResponse,
    WebhookBroadcastResult,
    ZeroResultQueryItem,
)
from app.core.cache import cache_service
from app.core.metrics import metrics_registry
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.scheduler import sync_airing_anime, sync_trending_anime
from app.services.storage import (
    DEFAULT_STORAGE_CONFIG,
    batch_cache_anime_images,
    create_storage_provider,
    get_storage_config,
    is_already_cached,
)


def mask_secret(secret: Optional[str]) -> str:
    if not secret:
        return ""
    if len(secret) <= 4:
        return "••••"
    return "••••••••" + secret[-4:]


def mask_redis_url(url: Optional[str]) -> str:
    if not url:
        return ""
    try:
        from urllib.parse import urlsplit, urlunsplit
        parts = urlsplit(url)
        if parts.password:
            masked_netloc = parts.netloc.replace(f":{parts.password}@", ":••••••••@")
            return urlunsplit((parts.scheme, masked_netloc, parts.path, parts.query, parts.fragment))
    except Exception:
        pass
    return url


DEFAULT_SYSTEM_SETTINGS: Dict[str, Dict[str, Any]] = {
    # Core & Global Systems
    "maintenance_mode": {
        "value": False,
        "description": "Display maintenance notice banner and restrict public mutations.",
        "category": "core",
    },
    "allow_registration": {
        "value": True,
        "description": "Allow new user account sign-ups.",
        "category": "core",
    },
    "anitrack_ratings_enabled": {
        "value": True,
        "description": "Enable community 10-star AniTrack rating submissions.",
        "category": "core",
    },
    "anilist_sync_enabled": {
        "value": True,
        "description": "Enable scheduled background AniList & Jikan synchronization.",
        "category": "core",
    },
    "max_watchlist_guest_preview": {
        "value": 15,
        "description": "Maximum trending/preview items shown to guest users.",
        "category": "core",
    },
    "vibe_search_enabled": {
        "value": True,
        "description": "Enable natural-language conversational vibe & mood search.",
        "category": "core",
    },
    "social_webhooks_enabled": {
        "value": True,
        "description": "Enable Discord & Telegram social broadcast workers.",
        "category": "core",
    },
    "feature_creator_studio_enabled": {
        "value": True,
        "description": "Enable YouTube & social media Creator Studio generation tools.",
        "category": "core",
    },
    "feature_launch_ad_enabled": {
        "value": False,
        "description": "Enable launch ad / sponsor card modal when app opens.",
        "category": "core",
    },
    "launch_ad_payload": {
        "value": {
            "title": "AniTrack Supporter Pro",
            "subtitle": "Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups.",
            "image_url": "https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80",
            "action_label": "Learn More",
            "action_url": "https://github.com",
            "badge_label": "Sponsored",
        },
        "description": "JSON payload defining the launch ad or sponsor card content.",
        "category": "core",
    },

    # App Pages & Navigation Routes
    "page_feed_enabled": {
        "value": True,
        "description": "Show Community Feed & News tab in main navigation.",
        "category": "pages",
    },
    "page_social_enabled": {
        "value": True,
        "description": "Show Social Lounge & Community tab in main navigation.",
        "category": "pages",
    },
    "community_posts_enabled": {
        "value": True,
        "description": "Allow community social posts and news discussion authoring.",
        "category": "core",
    },
    "page_schedule_enabled": {
        "value": True,
        "description": "Enable Airing Schedule calendar route and quick links.",
        "category": "pages",
    },
    "page_tier_list_enabled": {
        "value": True,
        "description": "Enable Interactive Tier List Studio page.",
        "category": "pages",
    },
    "page_tournaments_enabled": {
        "value": True,
        "description": "Enable Seasonal Anime Bracket Tournaments & Predictions.",
        "category": "pages",
    },
    "page_compare_enabled": {
        "value": True,
        "description": "Enable Anime Versus side-by-side comparison matrix.",
        "category": "pages",
    },
    "page_watch_party_enabled": {
        "value": True,
        "description": "Enable Synced Live Watch Party companion rooms.",
        "category": "pages",
    },

    # Discover Screen Sections
    "section_hero_slideshow_enabled": {
        "value": True,
        "description": "Display featured anime hero slideshow on Discover.",
        "category": "discover_sections",
    },
    "section_podium_enabled": {
        "value": True,
        "description": "Display Top 3 Hall of Fame podium on Discover.",
        "category": "discover_sections",
    },
    "section_recommendations_rail_enabled": {
        "value": True,
        "description": "Display adaptive personalized recommendations rail on Discover.",
        "category": "discover_sections",
    },
    "section_schedule_bar_enabled": {
        "value": True,
        "description": "Display weekly airing schedule shortcut bar on Discover.",
        "category": "discover_sections",
    },
    "section_genre_rails_enabled": {
        "value": True,
        "description": "Display category & genre horizontal rails on Discover.",
        "category": "discover_sections",
    },
    "discover_rails_config": {
        "value": [
            {"id": "trending", "title": "Trending Now", "type": "builtin", "enabled": True, "limit": 15},
            {"id": "seasonal", "title": "Popular This Season", "type": "builtin", "enabled": True, "limit": 15},
            {"id": "top_rated", "title": "All-Time Masterpieces", "type": "builtin", "enabled": True, "limit": 20},
            {"id": "action", "title": "Top Action & Adventure", "type": "genre", "genre": "Action", "enabled": True, "limit": 20},
            {"id": "romance", "title": "Romance & Drama Hits", "type": "genre", "genre": "Romance", "enabled": True, "limit": 20},
            {"id": "slice_of_life", "title": "Slice of Life & Relaxing", "type": "genre", "genre": "Slice of Life", "enabled": True, "limit": 20},
            {"id": "psychological", "title": "Psychological & Mind Games", "type": "genre", "genre": "Psychological", "enabled": True, "limit": 20},
            {"id": "sci_fi", "title": "Sci-Fi & Cyberpunk", "type": "genre", "genre": "Sci-Fi", "enabled": True, "limit": 20},
        ],
        "description": "Dynamic configuration of Discover screen rails (order, visibility, limits, custom genres).",
        "category": "discover_sections",
    },

    # Anime Detail Features
    "feature_manga_bridge_enabled": {
        "value": True,
        "description": "Display 'Where Anime Left Off' manga reading bridge card.",
        "category": "detail_features",
    },
    "feature_binge_planner_enabled": {
        "value": True,
        "description": "Display Binge Planner pace calculator & release countdown.",
        "category": "detail_features",
    },
    "feature_franchise_graph_enabled": {
        "value": True,
        "description": "Display Franchise Timeline watch order graph.",
        "category": "detail_features",
    },
    "feature_theme_vault_enabled": {
        "value": True,
        "description": "Display Theme Song Vault with Spotify & YouTube links.",
        "category": "detail_features",
    },
    "feature_journey_receipt_enabled": {
        "value": True,
        "description": "Enable episode reaction notes & Journey Memory Receipt card.",
        "category": "detail_features",
    },
    "feature_seiyuu_graph_enabled": {
        "value": True,
        "description": "Enable Voice Actor (Seiyuu) Universe constellation graph.",
        "category": "detail_features",
    },
    "feature_calendar_sync_enabled": {
        "value": True,
        "description": "Enable 1-click Google Calendar & iCal sync buttons.",
        "category": "detail_features",
    },

    # Social & Governance Integrations
    "discord_webhook_url": {
        "value": "",
        "description": "Discord incoming webhook URL for public release & curation broadcasts.",
        "category": "governance",
    },
    "telegram_bot_token": {
        "value": "",
        "description": "Telegram bot token for broadcasting announcements to channels.",
        "category": "governance",
    },
    "telegram_channel_id": {
        "value": "",
        "description": "Target Telegram channel username or ID (e.g. @anitrack_official).",
        "category": "governance",
    },
    "storage_config": {
        "value": {
            "provider": "r2",
            "enabled": False,
            "account_id": "",
            "endpoint_url": "",
            "access_key_id": "",
            "secret_access_key": "",
            "bucket_name": "",
            "public_base_url": "",
            "region": "auto",
            "auto_cache_on_sync": True,
            "last_tested_at": None,
            "last_test_status": "untested",
            "last_test_message": None,
            "last_test_latency_ms": None,
        },
        "description": "Cloudflare R2 and S3 object storage configuration for zero-egress image caching.",
        "category": "storage",
    },
    "auth_email_config": {
        "value": {
            "otp_enabled": True,
            "require_verification_to_login": False,
            "smtp_host": None,
            "smtp_port": 587,
            "smtp_username": None,
            "smtp_password": None,
            "smtp_from_email": None,
            "smtp_from_name": "AniTrack",
            "smtp_use_tls": True,
            "smtp_use_ssl": False,
            "otp_expire_minutes": 10,
            "otp_resend_cooldown_seconds": 60,
        },
        "description": "Email OTP verification and transactional SMTP server settings.",
        "category": "auth",
    },
    "auth_oauth_config": {
        "value": {
            "google_enabled": False,
            "google_client_id": None,
            "google_client_secret": None,
            "github_enabled": False,
            "github_client_id": None,
            "github_client_secret": None,
            "discord_enabled": False,
            "discord_client_id": None,
            "discord_client_secret": None,
        },
        "description": "OAuth 2.0 social identity providers and client credentials.",
        "category": "auth",
    },
}


_log = logging.getLogger(__name__)
_ACTIVE_BACKGROUND_TASKS: Set[asyncio.Task[Any]] = set()

ROLE_RANK: Dict[str, int] = {
    "user": 0,
    "analyst": 1,
    "moderator": 2,
    "catalog_editor": 2,
    "admin": 3,
    "super_admin": 4,
}


def _track_background_task(coro: Any) -> asyncio.Task[Any]:
    task = asyncio.create_task(coro)
    _ACTIVE_BACKGROUND_TASKS.add(task)

    def _done_callback(done: asyncio.Task[Any]) -> None:
        _ACTIVE_BACKGROUND_TASKS.discard(done)
        if not done.cancelled():
            exc = done.exception()
            if exc is not None:
                _log.exception("Background admin task failed", exc_info=exc)

    task.add_done_callback(_done_callback)
    return task


class AdminService:
    @staticmethod
    async def record_audit_log(
        db: AsyncSession,
        *,
        actor: Optional[User],
        action: str,
        target_type: str,
        target_id: Optional[str],
        summary: str,
        changes: Optional[Dict[str, Any]] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        """Persist an immutable administrative audit trail record."""
        entry = AdminAuditLog(
            actor_id=actor.id if actor else None,
            actor_username=actor.username if actor else "system",
            action=action,
            target_type=target_type,
            target_id=str(target_id) if target_id is not None else None,
            summary=summary[:500],
            changes_json=json.dumps(changes, default=str) if changes else None,
            ip_address=ip_address,
        )
        db.add(entry)
        await db.commit()

    @staticmethod
    async def _reload_anime(db: AsyncSession, anime_id: int) -> Anime:
        stmt = (
            select(Anime)
            .where(Anime.id == anime_id)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.streaming_links),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
                selectinload(Anime.images),
            )
        )
        res = await db.execute(stmt)
        anime = res.scalar_one_or_none()
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )
        return anime

    @staticmethod
    async def get_dashboard_stats(db: AsyncSession) -> AdminDashboardStats:
        """Get aggregate operational stats for administrative dashboard."""
        total_anime = (await db.execute(select(func.count(Anime.id)))).scalar_one()
        custom_anime = (
            await db.execute(select(func.count(Anime.id)).where(Anime.is_custom.is_(True)))
        ).scalar_one()
        total_users = (await db.execute(select(func.count(User.id)))).scalar_one()
        active_users = (
            await db.execute(select(func.count(User.id)).where(User.is_active.is_(True)))
        ).scalar_one()
        total_watchlist_items = (
            await db.execute(select(func.count(Watchlist.id)))
        ).scalar_one()
        total_ratings = (
            await db.execute(select(func.count(AnimeRating.id)))
        ).scalar_one()
        missing_cover_count = (
            await db.execute(
                select(func.count(Anime.id)).where(
                    or_(Anime.cover_image_large.is_(None), Anime.cover_image_large == "")
                )
            )
        ).scalar_one()
        missing_banner_count = (
            await db.execute(
                select(func.count(Anime.id)).where(
                    or_(Anime.banner_image.is_(None), Anime.banner_image == "")
                )
            )
        ).scalar_one()
        total_episodes_count = (
            await db.execute(select(func.count(Episode.id)))
        ).scalar_one()
        curations_count = (
            await db.execute(
                select(func.count(EditorialCuration.id)).where(
                    EditorialCuration.is_active.is_(True)
                )
            )
        ).scalar_one()

        last_log_stmt = select(SyncLog).order_by(desc(SyncLog.started_at)).limit(1)
        last_log = (await db.execute(last_log_stmt)).scalar_one_or_none()

        last_sync_at = (last_log.completed_at or last_log.started_at) if last_log else None
        last_sync_status = last_log.status if last_log else "NO_RUNS_YET"

        total_cache_events = cache_service.hits + cache_service.misses
        cache_hit_pct = (
            round((cache_service.hits / total_cache_events) * 100, 1)
            if total_cache_events > 0
            else 100.0
        )
        catalog_completeness = (
            round(
                max(
                    0.0,
                    (total_anime - max(missing_cover_count, missing_banner_count))
                    / total_anime
                    * 100,
                ),
                1,
            )
            if total_anime > 0
            else 100.0
        )

        return AdminDashboardStats(
            total_anime=total_anime,
            custom_anime=custom_anime,
            total_users=total_users,
            last_sync_at=last_sync_at,
            last_sync_status=last_sync_status,
            api_health={
                "database": "CONNECTED",
                "cache": f"{cache_hit_pct}% hit ({cache_service.hits}H/{cache_service.misses}M)",
                "anilist": "ONLINE",
                "jikan": "ONLINE",
            },
            active_users=active_users,
            total_watchlist_items=total_watchlist_items,
            total_ratings=total_ratings,
            missing_cover_count=missing_cover_count,
            missing_banner_count=missing_banner_count,
            total_episodes_count=total_episodes_count,
            curations_count=curations_count,
            catalog_completeness_pct=catalog_completeness,
            cache_hit_ratio_pct=cache_hit_pct,
            in_flight_requests=metrics_registry.in_flight,
        )

    @staticmethod
    async def get_analytics_overview(db: AsyncSession) -> AdminAnalyticsOverview:
        """Compute BI time-series, breakdowns, and search gap telemetry."""
        stats = await AdminService.get_dashboard_stats(db)
        since = datetime.utcnow() - timedelta(days=13)

        # Daily signups (last 14 days)
        user_dates = (
            await db.execute(select(User.created_at).where(User.created_at >= since))
        ).scalars().all()
        signup_buckets: Dict[str, int] = defaultdict(int)
        for dt in user_dates:
            signup_buckets[dt.strftime("%m-%d")] += 1

        # Daily ratings (last 14 days)
        rating_dates = (
            await db.execute(
                select(AnimeRating.created_at).where(AnimeRating.created_at >= since)
            )
        ).scalars().all()
        rating_buckets: Dict[str, int] = defaultdict(int)
        for dt in rating_dates:
            rating_buckets[dt.strftime("%m-%d")] += 1

        daily_signups: List[TimeSeriesPoint] = []
        daily_ratings: List[TimeSeriesPoint] = []
        for offset in range(14):
            day = (since + timedelta(days=offset)).strftime("%m-%d")
            daily_signups.append(TimeSeriesPoint(label=day, value=signup_buckets[day]))
            daily_ratings.append(TimeSeriesPoint(label=day, value=rating_buckets[day]))

        # Format breakdown
        fmt_rows = (
            await db.execute(
                select(
                    func.coalesce(Anime.format, "UNKNOWN"),
                    func.count(Anime.id),
                )
                .group_by(Anime.format)
                .order_by(desc(func.count(Anime.id)))
            )
        ).all()
        format_breakdown = [BreakdownItem(name=row[0], count=row[1]) for row in fmt_rows]

        # Top 8 Genres
        genre_rows = (
            await db.execute(
                select(AnimeGenre.genre, func.count(AnimeGenre.anime_id))
                .group_by(AnimeGenre.genre)
                .order_by(desc(func.count(AnimeGenre.anime_id)))
                .limit(8)
            )
        ).all()
        top_genres = [BreakdownItem(name=row[0], count=row[1]) for row in genre_rows]

        # Zero-result searches
        zero_rows = (
            await db.execute(
                select(
                    SearchTelemetry.query,
                    func.count(SearchTelemetry.id),
                    func.max(SearchTelemetry.searched_at),
                )
                .where(SearchTelemetry.result_count == 0)
                .group_by(SearchTelemetry.query)
                .order_by(desc(func.count(SearchTelemetry.id)))
                .limit(10)
            )
        ).all()
        zero_result_searches = [
            ZeroResultQueryItem(query=r[0], hits=r[1], last_searched_at=r[2])
            for r in zero_rows
        ]

        return AdminAnalyticsOverview(
            stats=stats,
            daily_signups=daily_signups,
            daily_ratings=daily_ratings,
            format_breakdown=format_breakdown,
            top_genres=top_genres,
            zero_result_searches=zero_result_searches,
        )

    @staticmethod
    async def list_anime(
        db: AsyncSession,
        *,
        q: Optional[str] = None,
        filter_by: str = "all",
        sort_by: str = "updated",
        page: int = 1,
        per_page: int = 20,
    ) -> AdminAnimePagination:
        stmt = select(Anime).options(selectinload(Anime.genres))
        count_stmt = select(func.count(Anime.id))

        conditions = []
        if q and q.strip():
            term = f"%{q.strip()}%"
            cond = or_(
                Anime.title_romaji.ilike(term),
                Anime.title_english.ilike(term),
                Anime.title_native.ilike(term),
            )
            conditions.append(cond)

        if filter_by == "custom":
            conditions.append(Anime.is_custom.is_(True))
        elif filter_by == "missing_cover":
            conditions.append(
                or_(Anime.cover_image_large.is_(None), Anime.cover_image_large == "")
            )
        elif filter_by == "missing_banner":
            conditions.append(
                or_(Anime.banner_image.is_(None), Anime.banner_image == "")
            )
        elif filter_by == "releasing":
            conditions.append(Anime.status == "RELEASING")
        elif filter_by == "finished":
            conditions.append(Anime.status == "FINISHED")

        for c in conditions:
            stmt = stmt.where(c)
            count_stmt = count_stmt.where(c)

        total = (await db.execute(count_stmt)).scalar_one()

        if sort_by == "score":
            stmt = stmt.order_by(desc(Anime.avg_score), desc(Anime.id))
        elif sort_by == "popularity":
            stmt = stmt.order_by(desc(Anime.popularity), desc(Anime.id))
        elif sort_by == "title":
            stmt = stmt.order_by(Anime.title_romaji.asc())
        else:
            stmt = stmt.order_by(desc(Anime.updated_at), desc(Anime.id))

        stmt = stmt.offset((page - 1) * per_page).limit(per_page)
        rows = (await db.execute(stmt)).scalars().all()

        items = [
            AdminAnimeRow(
                id=a.id,
                anilist_id=a.anilist_id,
                mal_id=a.mal_id,
                title_romaji=a.title_romaji,
                title_english=a.title_english,
                cover_image_large=a.cover_image_large,
                banner_image=a.banner_image,
                status=a.status,
                format=a.format,
                episodes=a.episodes,
                season_year=a.season_year,
                avg_score=a.avg_score,
                popularity=a.popularity,
                source=a.source,
                is_custom=a.is_custom,
                genres=[g.genre for g in a.genres],
                updated_at=a.updated_at,
            )
            for a in rows
        ]
        total_pages = max(1, math.ceil(total / per_page))
        return AdminAnimePagination(
            items=items,
            total=total,
            page=page,
            per_page=per_page,
            total_pages=total_pages,
        )

    @staticmethod
    async def create_custom_anime(
        db: AsyncSession,
        data: CustomAnimeCreate,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Anime:
        """Create a new custom anime record that will never be overwritten by API sync."""
        relations_payload = None
        if data.relations:
            relations_payload = json.dumps([r.model_dump() for r in data.relations])

        anime = Anime(
            title_romaji=data.title_romaji,
            title_english=data.title_english,
            title_native=data.title_native,
            description=data.description,
            cover_image_large=data.cover_image_large,
            cover_image_medium=data.cover_image_medium or data.cover_image_large,
            banner_image=data.banner_image,
            status=data.status,
            format=data.format,
            episodes=data.episodes,
            duration=data.duration,
            season=data.season,
            season_year=data.season_year,
            start_date=data.start_date,
            end_date=data.end_date,
            avg_score=data.avg_score,
            imdb_id=data.imdb_id,
            imdb_rating=data.imdb_rating,
            manga_source_type=data.manga_source_type,
            manga_start_chapter=data.manga_start_chapter,
            manga_start_volume=data.manga_start_volume,
            manga_adaptation_notes=data.manga_adaptation_notes,
            manga_read_url=data.manga_read_url,
            relations_json=relations_payload,
            source="custom",
            is_custom=True,
            fetched_at=datetime.utcnow(),
        )
        anime.genres = [
            AnimeGenre(genre=g)
            for g in dict.fromkeys(g.strip() for g in data.genres if g.strip())
        ]
        anime.tags = [
            AnimeTag(name=t)
            for t in dict.fromkeys(t.strip() for t in data.tags if t.strip())
        ]

        db.add(anime)
        await db.flush()

        for clean in dict.fromkeys(s.strip() for s in data.studios if s.strip()):
            st_res = await db.execute(select(Studio).where(Studio.name == clean))
            studio = st_res.scalar_one_or_none()
            if not studio:
                studio = Studio(name=clean, is_animation_studio=True)
                db.add(studio)
                await db.flush()
            db.add(AnimeStudio(anime_id=anime.id, studio_id=studio.id, is_main=True))

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.create",
            target_type="anime",
            target_id=str(anime.id),
            summary=f"Created custom anime '{anime.title_romaji}'",
            changes={"title_romaji": anime.title_romaji, "format": anime.format},
            ip_address=ip_address,
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        return await AdminService._reload_anime(db, anime.id)

    @staticmethod
    async def update_anime(
        db: AsyncSession,
        anime_id: int,
        data: CustomAnimeUpdate,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Anime:
        """Partially update an anime record (metadata, artwork, genres, tags, studios, relations)."""
        anime = await AdminService._reload_anime(db, anime_id)
        payload = data.model_dump(exclude_unset=True)
        diff: Dict[str, Any] = {}

        scalar_fields = [
            "title_romaji",
            "title_english",
            "title_native",
            "description",
            "format",
            "status",
            "episodes",
            "duration",
            "season",
            "season_year",
            "start_date",
            "end_date",
            "cover_image_large",
            "cover_image_medium",
            "banner_image",
            "avg_score",
            "popularity",
            "imdb_id",
            "imdb_rating",
            "manga_source_type",
            "manga_start_chapter",
            "manga_start_volume",
            "manga_adaptation_notes",
            "manga_read_url",
        ]
        for field in scalar_fields:
            if field in payload:
                old_val = getattr(anime, field)
                new_val = payload[field]
                if field in {"title_romaji", "format", "status"} and new_val is None:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail=f"Field '{field}' cannot be null",
                    )
                if old_val != new_val:
                    diff[field] = {"before": old_val, "after": new_val}
                    setattr(anime, field, new_val)

        if "cover_image_large" in payload and "cover_image_medium" not in payload:
            anime.cover_image_medium = payload["cover_image_large"]

        if "relations" in payload and payload["relations"] is not None:
            relations_list = [
                r.model_dump() if hasattr(r, "model_dump") else r
                for r in payload["relations"]
            ]
            old_rels = anime.relations_json
            new_rels = json.dumps(relations_list) if relations_list else None
            anime.relations_json = new_rels
            diff["relations"] = {"before": old_rels, "after": new_rels}

        if "genres" in payload and payload["genres"] is not None:
            old_genres = [g.genre for g in anime.genres]
            new_genres = list(dict.fromkeys(g.strip() for g in payload["genres"] if g.strip()))
            anime.genres = [AnimeGenre(genre=g) for g in new_genres]
            diff["genres"] = {"before": old_genres, "after": new_genres}

        if "tags" in payload and payload["tags"] is not None:
            old_tags = [t.name for t in anime.tags]
            new_tags = list(dict.fromkeys(t.strip() for t in payload["tags"] if t.strip()))
            anime.tags = [AnimeTag(name=t) for t in new_tags]
            diff["tags"] = {"before": old_tags, "after": new_tags}

        if "studios" in payload and payload["studios"] is not None:
            anime.studios = []
            await db.flush()
            unique_studios = list(dict.fromkeys(s.strip() for s in payload["studios"] if s.strip()))
            for clean in unique_studios:
                st_res = await db.execute(select(Studio).where(Studio.name == clean))
                studio = st_res.scalar_one_or_none()
                if not studio:
                    studio = Studio(name=clean, is_animation_studio=True)
                    db.add(studio)
                    await db.flush()
                db.add(AnimeStudio(anime_id=anime.id, studio_id=studio.id, is_main=True))
            diff["studios"] = {"after": unique_studios}

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.update",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Updated anime #{anime_id} ({anime.title_romaji})",
            changes=diff or {"no_changes": True},
            ip_address=ip_address,
        )
        await cache_service.delete(
            f"detail:{anime_id}",
            f"episodes:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        return await AdminService._reload_anime(db, anime_id)

    @staticmethod
    async def list_anime_relations(db: AsyncSession, anime_id: int) -> List[Dict[str, Any]]:
        """List parsed franchise relations for an anime."""
        anime = await AdminService._reload_anime(db, anime_id)
        if not getattr(anime, "relations_json", None):
            return []
        try:
            parsed = json.loads(anime.relations_json)
            return parsed if isinstance(parsed, list) else []
        except Exception:
            return []

    @staticmethod
    async def add_anime_relation(
        db: AsyncSession,
        anime_id: int,
        data: AnimeRelationUpsert,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        """Add a new franchise relation (Watch order, Canon, Sequence) to an anime."""
        anime = await AdminService._reload_anime(db, anime_id)
        rels: List[Dict[str, Any]] = []
        if getattr(anime, "relations_json", None):
            try:
                parsed = json.loads(anime.relations_json)
                if isinstance(parsed, list):
                    rels = parsed
            except Exception:
                rels = []

        rel_dict = data.model_dump()
        rels.append(rel_dict)
        anime.relations_json = json.dumps(rels)
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.relation.add",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Added relation '{data.title}' ({data.relation}) to anime #{anime_id}",
            changes=rel_dict,
            ip_address=ip_address,
        )
        await cache_service.delete(f"detail:{anime_id}", f"anime_ext:{anime_id}")
        await SyncVersionService.bump_domains(db, ["catalog"])
        return rels

    @staticmethod
    async def update_anime_relation(
        db: AsyncSession,
        anime_id: int,
        relation_index: int,
        data: AnimeRelationUpsert,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        """Update an existing franchise relation by its array index."""
        anime = await AdminService._reload_anime(db, anime_id)
        rels: List[Dict[str, Any]] = []
        if getattr(anime, "relations_json", None):
            try:
                parsed = json.loads(anime.relations_json)
                if isinstance(parsed, list):
                    rels = parsed
            except Exception:
                rels = []

        if relation_index < 0 or relation_index >= len(rels):
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Relation index {relation_index} out of range",
            )

        old_val = rels[relation_index]
        new_val = data.model_dump()
        rels[relation_index] = new_val
        anime.relations_json = json.dumps(rels)
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.relation.update",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Updated relation #{relation_index} for anime #{anime_id}",
            changes={"before": old_val, "after": new_val},
            ip_address=ip_address,
        )
        await cache_service.delete(f"detail:{anime_id}", f"anime_ext:{anime_id}")
        await SyncVersionService.bump_domains(db, ["catalog"])
        return rels

    @staticmethod
    async def delete_anime_relation(
        db: AsyncSession,
        anime_id: int,
        relation_index: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        """Remove a franchise relation by its array index."""
        anime = await AdminService._reload_anime(db, anime_id)
        rels: List[Dict[str, Any]] = []
        if getattr(anime, "relations_json", None):
            try:
                parsed = json.loads(anime.relations_json)
                if isinstance(parsed, list):
                    rels = parsed
            except Exception:
                rels = []

        if relation_index < 0 or relation_index >= len(rels):
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Relation index {relation_index} out of range",
            )

        removed = rels.pop(relation_index)
        anime.relations_json = json.dumps(rels) if rels else None
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.relation.delete",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Deleted relation #{relation_index} ('{removed.get('title')}') from anime #{anime_id}",
            changes={"removed": removed},
            ip_address=ip_address,
        )
        await cache_service.delete(f"detail:{anime_id}", f"anime_ext:{anime_id}")
        await SyncVersionService.bump_domains(db, ["catalog"])
        return rels

    @staticmethod
    async def import_from_anilist(
        db: AsyncSession,
        anilist_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Anime:
        """Import or re-fetch an anime entry from AniList by ID."""
        api_data = await anilist_client.get_anime_by_id(anilist_id)
        if not api_data:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"AniList ID {anilist_id} not found in AniList API",
            )
        anime = await AnimeService.upsert_from_anilist(db, api_data)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.import",
            target_type="anime",
            target_id=str(anime.id),
            summary=f"Imported AniList #{anilist_id} -> '{anime.title_romaji}'",
            changes={"anilist_id": anilist_id},
            ip_address=ip_address,
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        return await AdminService._reload_anime(db, anime.id)

    @staticmethod
    async def bulk_import_from_anilist(
        db: AsyncSession,
        anilist_ids: List[int],
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> BulkImportResponse:
        results: List[BulkImportResultItem] = []
        imported = 0
        failed = 0

        for aid in dict.fromkeys(anilist_ids):
            try:
                api_data = await anilist_client.get_anime_by_id(aid)
                if not api_data:
                    failed += 1
                    results.append(
                        BulkImportResultItem(
                            anilist_id=aid,
                            status="failed",
                            error="Not found in AniList API",
                        )
                    )
                    continue
                anime = await AnimeService.upsert_from_anilist(db, api_data)
                imported += 1
                results.append(
                    BulkImportResultItem(
                        anilist_id=aid,
                        status="imported",
                        anime_id=anime.id,
                        title=anime.title_english or anime.title_romaji,
                    )
                )
            except Exception as e:
                await db.rollback()
                failed += 1
                results.append(
                    BulkImportResultItem(anilist_id=aid, status="failed", error=str(e))
                )
            await asyncio.sleep(0.35)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.bulk_import",
            target_type="anime",
            target_id=None,
            summary=f"Bulk imported {imported}/{len(anilist_ids)} anime from AniList",
            changes={"anilist_ids": anilist_ids, "imported": imported, "failed": failed},
            ip_address=ip_address,
        )
        if imported > 0:
            await SyncVersionService.bump_domains(db, ["catalog"])
        return BulkImportResponse(
            total_requested=len(results),
            imported_count=imported,
            failed_count=failed,
            results=results,
        )

    @staticmethod
    async def repair_missing_assets(
        db: AsyncSession,
        limit: int = 10,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Re-fetch AniList metadata for entries missing covers or banners."""
        stmt = (
            select(Anime)
            .where(
                Anime.anilist_id.is_not(None),
                or_(
                    Anime.cover_image_large.is_(None),
                    Anime.cover_image_large == "",
                    Anime.banner_image.is_(None),
                    Anime.banner_image == "",
                ),
            )
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        targets = (await db.execute(stmt)).scalars().all()
        repaired = 0
        for anime in targets:
            try:
                api_data = await anilist_client.get_anime_by_id(anime.anilist_id)
                if api_data:
                    await AnimeService.upsert_from_anilist(db, api_data)
                    repaired += 1
                else:
                    # Update fetched_at so invalid/404 dummy records don't get selected repeatedly
                    anime.fetched_at = datetime.utcnow()
                    await db.commit()
            except Exception:
                await db.rollback()
                continue
            await asyncio.sleep(0.4)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.repair_assets",
            target_type="system",
            target_id=None,
            summary=f"Repaired missing covers/banners for {repaired}/{len(targets)} entries",
            ip_address=ip_address,
        )
        if repaired > 0:
            await SyncVersionService.bump_domains(db, ["catalog"])
        return {"scanned": len(targets), "repaired": repaired}

    @staticmethod
    async def delete_anime(
        db: AsyncSession,
        anime_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        """Permanently remove an anime entry."""
        stmt = select(Anime).where(Anime.id == anime_id)
        anime = (await db.execute(stmt)).scalar_one_or_none()
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )
        title = anime.title_romaji
        await db.delete(anime)
        await db.commit()

        await cache_service.delete(
            f"detail:{anime_id}",
            f"episodes:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
        )
        await SyncVersionService.bump_domains(db, ["catalog"])

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.delete",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Deleted anime #{anime_id} ({title})",
            ip_address=ip_address,
        )

    @staticmethod
    async def bulk_delete_anime(
        db: AsyncSession,
        anime_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        """Delete multiple anime records in one transaction with cascade cleanup."""
        unique_ids = list(dict.fromkeys(anime_ids))
        targets = (
            await db.execute(select(Anime).where(Anime.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        for anime in targets:
            deleted_ids.append(anime.id)
            await db.delete(anime)
        await db.commit()

        skipped = max(0, len(unique_ids) - len(deleted_ids))
        if deleted_ids:
            delete_keys = []
            for did in deleted_ids:
                delete_keys.extend([
                    f"detail:{did}",
                    f"episodes:{did}",
                    f"anime_ext:{did}",
                    f"anime_refresh_cd:{did}",
                ])
            await cache_service.delete(*delete_keys)
            await SyncVersionService.bump_domains(db, ["catalog"])

            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="anime.bulk_delete",
                target_type="anime",
                target_id=",".join(str(x) for x in deleted_ids[:20]),
                summary=f"Bulk deleted {len(deleted_ids)} anime entries",
                changes={"deleted_ids": deleted_ids},
                ip_address=ip_address,
            )
        return BulkDeleteResponse(
            deleted_count=len(deleted_ids),
            skipped_count=skipped,
            message=f"Deleted {len(deleted_ids)} anime entries",
        )

    @staticmethod
    async def upsert_episode(
        db: AsyncSession,
        anime_id: int,
        data: AdminEpisodeUpsert,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Episode:
        await AdminService._reload_anime(db, anime_id)
        stmt = select(Episode).where(
            Episode.anime_id == anime_id, Episode.number == data.number
        )
        ep = (await db.execute(stmt)).scalar_one_or_none()
        if ep:
            ep.title = data.title
            ep.air_date = data.air_date
            ep.is_filler = data.is_filler
            ep.is_recap = data.is_recap
            ep.synopsis = data.synopsis
            ep.thumbnail_url = data.thumbnail_url
        else:
            ep = Episode(
                anime_id=anime_id,
                number=data.number,
                title=data.title,
                air_date=data.air_date,
                is_filler=data.is_filler,
                is_recap=data.is_recap,
                synopsis=data.synopsis,
                thumbnail_url=data.thumbnail_url,
            )
            db.add(ep)
        await db.commit()
        await db.refresh(ep)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="episode.upsert",
            target_type="episode",
            target_id=f"{anime_id}:{ep.number}",
            summary=f"Saved Episode {ep.number} for anime #{anime_id}",
            ip_address=ip_address,
        )
        return ep

    @staticmethod
    async def delete_episode(
        db: AsyncSession,
        anime_id: int,
        episode_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        ep = (
            await db.execute(
                select(Episode).where(
                    Episode.id == episode_id, Episode.anime_id == anime_id
                )
            )
        ).scalar_one_or_none()
        if not ep:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Episode not found"
            )
        await db.delete(ep)
        await db.commit()
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="episode.delete",
            target_type="episode",
            target_id=str(episode_id),
            summary=f"Deleted episode #{episode_id} from anime #{anime_id}",
            ip_address=ip_address,
        )

    @staticmethod
    async def add_streaming_link(
        db: AsyncSession,
        anime_id: int,
        data: AdminStreamingLinkCreate,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> StreamingLink:
        await AdminService._reload_anime(db, anime_id)
        link = StreamingLink(
            anime_id=anime_id,
            site=data.site.strip(),
            url=data.url.strip(),
            color=data.color,
            type=data.type,
        )
        db.add(link)
        await db.commit()
        await db.refresh(link)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="streaming.create",
            target_type="streaming_link",
            target_id=str(link.id),
            summary=f"Added {link.site} link to anime #{anime_id}",
            ip_address=ip_address,
        )
        return link

    @staticmethod
    async def delete_streaming_link(
        db: AsyncSession,
        anime_id: int,
        link_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        link = (
            await db.execute(
                select(StreamingLink).where(
                    StreamingLink.id == link_id, StreamingLink.anime_id == anime_id
                )
            )
        ).scalar_one_or_none()
        if not link:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Streaming link not found"
            )
        await db.delete(link)
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="streaming.delete",
            target_type="streaming_link",
            target_id=str(link_id),
            summary=f"Removed streaming link #{link_id} from anime #{anime_id}",
            ip_address=ip_address,
        )

    @staticmethod
    async def list_anime_images(db: AsyncSession, anime_id: int) -> List[AnimeImage]:
        await AdminService._reload_anime(db, anime_id)
        stmt = (
            select(AnimeImage)
            .where(AnimeImage.anime_id == anime_id)
            .order_by(AnimeImage.is_custom.desc(), AnimeImage.created_at.desc())
        )
        res = await db.execute(stmt)
        return list(res.scalars().all())

    @staticmethod
    async def add_anime_image(
        db: AsyncSession,
        anime_id: int,
        data: AnimeImageCreate,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> AnimeImage:
        await AdminService._reload_anime(db, anime_id)
        image = AnimeImage(
            anime_id=anime_id,
            image_url=data.image_url.strip(),
            image_type=data.image_type.strip(),
            source=data.source.strip() or "admin",
            caption=data.caption.strip() if data.caption else None,
            is_custom=data.is_custom,
        )
        db.add(image)
        await db.commit()
        await db.refresh(image)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="image.create",
            target_type="anime_image",
            target_id=str(image.id),
            summary=f"Added {image.image_type} ({image.image_url[:60]}) to anime #{anime_id}",
            ip_address=ip_address,
        )
        await cache_service.delete(
            f"detail:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        return image

    @staticmethod
    async def delete_anime_image(
        db: AsyncSession,
        anime_id: int,
        image_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        image = (
            await db.execute(
                select(AnimeImage).where(
                    AnimeImage.id == image_id, AnimeImage.anime_id == anime_id
                )
            )
        ).scalar_one_or_none()
        if not image:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Anime image not found"
            )
        img_url = image.image_url
        await db.delete(image)
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="image.delete",
            target_type="anime_image",
            target_id=str(image_id),
            summary=f"Removed image #{image_id} ({img_url[:60]}) from anime #{anime_id}",
            ip_address=ip_address,
        )
        await cache_service.delete(
            f"detail:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
        )
        await SyncVersionService.bump_domains(db, ["catalog"])

    @staticmethod
    async def list_users(
        db: AsyncSession,
        *,
        q: Optional[str] = None,
        role: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
    ) -> AdminUserPagination:
        stmt = select(User)
        count_stmt = select(func.count(User.id))

        if q and q.strip():
            term = f"%{q.strip()}%"
            cond = or_(User.username.ilike(term), User.email.ilike(term))
            stmt = stmt.where(cond)
            count_stmt = count_stmt.where(cond)
        if role and role != "all":
            stmt = stmt.where(User.role == role)
            count_stmt = count_stmt.where(User.role == role)

        total = (await db.execute(count_stmt)).scalar_one()
        stmt = stmt.order_by(desc(User.created_at)).offset((page - 1) * per_page).limit(per_page)
        users = (await db.execute(stmt)).scalars().all()

        user_ids = [u.id for u in users]
        wl_counts: Dict[int, int] = {}
        rt_counts: Dict[int, int] = {}
        if user_ids:
            wl_rows = (
                await db.execute(
                    select(Watchlist.user_id, func.count(Watchlist.id))
                    .where(Watchlist.user_id.in_(user_ids))
                    .group_by(Watchlist.user_id)
                )
            ).all()
            wl_counts = {r[0]: r[1] for r in wl_rows}

            rt_rows = (
                await db.execute(
                    select(AnimeRating.user_id, func.count(AnimeRating.id))
                    .where(AnimeRating.user_id.in_(user_ids))
                    .group_by(AnimeRating.user_id)
                )
            ).all()
            rt_counts = {r[0]: r[1] for r in rt_rows}

        items = [
            AdminService.serialize_user_item(
                u,
                watchlist_count=wl_counts.get(u.id, 0),
                ratings_count=rt_counts.get(u.id, 0),
            )
            for u in users
        ]
        return AdminUserPagination(
            items=items,
            total=total,
            page=page,
            per_page=per_page,
            total_pages=max(1, math.ceil(total / per_page)),
        )

    @staticmethod
    def serialize_user_item(
        user: User,
        *,
        watchlist_count: int = 0,
        ratings_count: int = 0,
    ) -> AdminUserItem:
        return AdminUserItem(
            id=user.id,
            email=user.email,
            username=user.username,
            role=user.role,
            is_active=user.is_active,
            is_verified=user.is_verified,
            permissions=user.permissions,
            has_custom_permissions=user.custom_permissions_json is not None,
            watchlist_count=watchlist_count,
            ratings_count=ratings_count,
            created_at=user.created_at,
        )

    @staticmethod
    async def create_user(
        db: AsyncSession,
        data: AdminUserCreateRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminUserItem:
        existing_email = (
            await db.execute(select(User).where(User.email == data.email))
        ).scalar_one_or_none()
        if existing_email:
            raise HTTPException(status_code=409, detail="Email already registered")

        existing_username = (
            await db.execute(select(User).where(User.username == data.username))
        ).scalar_one_or_none()
        if existing_username:
            raise HTTPException(status_code=409, detail="Username already taken")

        normalized_perms = normalize_permissions(data.permissions)
        custom_json = json.dumps(normalized_perms) if normalized_perms is not None else None

        user = User(
            email=data.email,
            username=data.username,
            hashed_password=hash_password(data.password),
            role=data.role,
            is_active=data.is_active,
            is_verified=data.is_verified,
            custom_permissions_json=custom_json,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="user.create",
            target_type="user",
            target_id=str(user.id),
            summary=f"Created user '{user.username}' ({user.role})",
            changes={
                "role": user.role,
                "is_active": user.is_active,
                "permissions": user.permissions,
            },
            ip_address=ip_address,
        )
        return AdminService.serialize_user_item(user)

    @staticmethod
    async def update_user_permissions(
        db: AsyncSession,
        user_id: int,
        permissions: Optional[List[str]],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminUserItem:
        user = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        if user.id == actor.id:
            raise HTTPException(
                status_code=400, detail="Cannot modify your own active account permissions"
            )
        if actor.role != "super_admin" and ROLE_RANK.get(user.role, 0) >= ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient privileges to customize permissions for this account",
            )

        before = user.permissions
        normalized = normalize_permissions(permissions)
        user.custom_permissions_json = json.dumps(normalized) if normalized is not None else None
        await db.commit()
        await db.refresh(user)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="user.permissions_update",
            target_type="user",
            target_id=str(user.id),
            summary=f"Updated permissions for '{user.username}' ({len(user.permissions)} granted)",
            changes={"before": before, "after": user.permissions},
            ip_address=ip_address,
        )
        return AdminService.serialize_user_item(user)

    @staticmethod
    async def bulk_user_action(
        db: AsyncSession,
        user_ids: List[int],
        action: str,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminBulkActionResponse:
        unique_ids = list(dict.fromkeys(user_ids))
        targets = (
            await db.execute(select(User).where(User.id.in_(unique_ids)))
        ).scalars().all()

        total_sa = (
            await db.execute(
                select(func.count(User.id)).where(User.role == "super_admin", User.is_active.is_(True))
            )
        ).scalar_one()

        affected: List[int] = []
        skipped = max(0, len(unique_ids) - len(targets))
        remaining_active_sa = total_sa

        for target in targets:
            if target.id == actor.id:
                skipped += 1
                continue
            if action in ("suspend", "delete") and target.role == "super_admin" and target.is_active:
                if remaining_active_sa <= 1:
                    skipped += 1
                    continue
                remaining_active_sa -= 1

            if action == "activate":
                target.is_active = True
            elif action == "suspend":
                target.is_active = False
            elif action == "delete":
                await db.delete(target)
            affected.append(target.id)

        await db.commit()
        if affected:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action=f"user.bulk_{action}",
                target_type="user",
                target_id=",".join(str(x) for x in affected[:20]),
                summary=f"Bulk {action} applied to {len(affected)} users (skipped {skipped})",
                changes={"action": action, "affected_ids": affected, "skipped": skipped},
                ip_address=ip_address,
            )
        return AdminBulkActionResponse(
            affected_count=len(affected),
            skipped_count=skipped,
            message=f"{action.capitalize()} applied to {len(affected)} users",
        )

    @staticmethod
    async def update_user_role(
        db: AsyncSession,
        user_id: int,
        new_role: str,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> User:
        user = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        if user.id == actor.id and new_role != user.role:
            raise HTTPException(
                status_code=400, detail="Cannot modify the role of your own active admin account"
            )
        if new_role == "super_admin" and actor.role != "super_admin":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only super_admin accounts can assign the super_admin role",
            )
        if actor.role != "super_admin" and ROLE_RANK.get(user.role, 0) >= ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient privileges to modify this account's role",
            )
        if actor.role != "super_admin" and ROLE_RANK.get(new_role, 0) > ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot assign a role higher than your own",
            )
        if user.role == "super_admin" and new_role != "super_admin":
            sa_count = (
                await db.execute(select(func.count(User.id)).where(User.role == "super_admin"))
            ).scalar_one()
            if sa_count <= 1:
                raise HTTPException(
                    status_code=400, detail="Cannot demote the last remaining super_admin account"
                )
        old_role = user.role
        user.role = new_role
        await db.commit()
        await db.refresh(user)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="user.role_change",
            target_type="user",
            target_id=str(user.id),
            summary=f"Changed role of '{user.username}' from '{old_role}' to '{new_role}'",
            changes={"before": old_role, "after": new_role},
            ip_address=ip_address,
        )
        return user

    @staticmethod
    async def update_user_status(
        db: AsyncSession,
        user_id: int,
        is_active: bool,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> User:
        user = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        if user.id == actor.id and not is_active:
            raise HTTPException(
                status_code=400, detail="Cannot suspend your own active admin account"
            )
        if actor.role != "super_admin" and ROLE_RANK.get(user.role, 0) >= ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient privileges to modify this account's status",
            )
        if user.role == "super_admin" and not is_active:
            active_sa_count = (
                await db.execute(
                    select(func.count(User.id)).where(
                        User.role == "super_admin",
                        User.is_active.is_(True),
                    )
                )
            ).scalar_one()
            if active_sa_count <= 1:
                raise HTTPException(
                    status_code=400, detail="Cannot suspend the last active super_admin account"
                )
        old_status = user.is_active
        user.is_active = is_active
        await db.commit()
        await db.refresh(user)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="user.status_change",
            target_type="user",
            target_id=str(user.id),
            summary=f"{'Activated' if is_active else 'Suspended'} user '{user.username}'",
            changes={"before": old_status, "after": is_active},
            ip_address=ip_address,
        )
        return user

    @staticmethod
    async def list_ratings(
        db: AsyncSession,
        *,
        q: Optional[str] = None,
        user_id: Optional[int] = None,
        page: int = 1,
        per_page: int = 20,
    ) -> AdminRatingPagination:
        stmt = (
            select(AnimeRating, User, Anime)
            .join(User, AnimeRating.user_id == User.id)
            .join(Anime, AnimeRating.anime_id == Anime.id)
        )
        count_stmt = (
            select(func.count(AnimeRating.id))
            .join(User, AnimeRating.user_id == User.id)
            .join(Anime, AnimeRating.anime_id == Anime.id)
        )

        if user_id is not None:
            stmt = stmt.where(AnimeRating.user_id == user_id)
            count_stmt = count_stmt.where(AnimeRating.user_id == user_id)

        if q and q.strip():
            term = f"%{q.strip()}%"
            cond = or_(
                User.username.ilike(term),
                Anime.title_romaji.ilike(term),
                Anime.title_english.ilike(term),
            )
            stmt = stmt.where(cond)
            count_stmt = count_stmt.where(cond)

        total = (await db.execute(count_stmt)).scalar_one()
        stmt = (
            stmt.order_by(desc(AnimeRating.created_at))
            .offset((page - 1) * per_page)
            .limit(per_page)
        )
        rows = (await db.execute(stmt)).all()

        items = [
            AdminRatingItem(
                id=rating.id,
                user_id=user.id,
                username=user.username,
                user_email=user.email,
                anime_id=anime.id,
                anime_title=anime.title_english or anime.title_romaji,
                rating=rating.rating,
                created_at=rating.created_at,
            )
            for rating, user, anime in rows
        ]
        return AdminRatingPagination(
            items=items,
            total=total,
            page=page,
            per_page=per_page,
            total_pages=max(1, math.ceil(total / per_page)),
        )

    @staticmethod
    async def delete_rating(
        db: AsyncSession,
        rating_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        rating = (
            await db.execute(select(AnimeRating).where(AnimeRating.id == rating_id))
        ).scalar_one_or_none()
        if not rating:
            raise HTTPException(status_code=404, detail="Rating not found")
        anime_id = rating.anime_id
        user_id = rating.user_id
        score = rating.rating
        await db.delete(rating)
        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="rating.delete",
            target_type="rating",
            target_id=str(rating_id),
            summary=f"Moderated rating #{rating_id} (score {score}/10) by user #{user_id} on anime #{anime_id}",
            ip_address=ip_address,
        )

    @staticmethod
    async def bulk_delete_ratings(
        db: AsyncSession,
        rating_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        unique_ids = list(dict.fromkeys(rating_ids))
        targets = (
            await db.execute(select(AnimeRating).where(AnimeRating.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        for rating in targets:
            deleted_ids.append(rating.id)
            await db.delete(rating)
        await db.commit()

        skipped = max(0, len(unique_ids) - len(deleted_ids))
        if deleted_ids:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="rating.bulk_delete",
                target_type="rating",
                target_id=",".join(str(x) for x in deleted_ids[:20]),
                summary=f"Bulk moderated {len(deleted_ids)} ratings",
                changes={"deleted_ids": deleted_ids},
                ip_address=ip_address,
            )
        return BulkDeleteResponse(
            deleted_count=len(deleted_ids),
            skipped_count=skipped,
            message=f"Deleted {len(deleted_ids)} ratings",
        )

    @staticmethod
    async def bulk_delete_posts(
        db: AsyncSession,
        post_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        unique_ids = list(dict.fromkeys(post_ids))
        targets = (
            await db.execute(select(FeedPost).where(FeedPost.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        for post in targets:
            deleted_ids.append(post.id)
            await db.delete(post)
        await db.commit()

        skipped = max(0, len(unique_ids) - len(deleted_ids))
        if deleted_ids:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="post.bulk_delete",
                target_type="post",
                target_id=",".join(str(x) for x in deleted_ids[:20]),
                summary=f"Bulk deleted {len(deleted_ids)} community posts",
                changes={"deleted_ids": deleted_ids},
                ip_address=ip_address,
            )
        return BulkDeleteResponse(
            deleted_count=len(deleted_ids),
            skipped_count=skipped,
            message=f"Deleted {len(deleted_ids)} posts",
        )

    @staticmethod
    async def list_curations(
        db: AsyncSession, surface: Optional[str] = None
    ) -> List[EditorialCurationItem]:
        stmt = select(EditorialCuration, Anime).join(
            Anime, EditorialCuration.anime_id == Anime.id
        )
        if surface:
            stmt = stmt.where(EditorialCuration.surface == surface)
        stmt = stmt.order_by(
            EditorialCuration.surface.asc(),
            EditorialCuration.slot_key.asc(),
            EditorialCuration.priority.asc(),
        )
        rows = (await db.execute(stmt)).all()
        return [
            EditorialCurationItem(
                id=c.id,
                surface=c.surface,
                slot_key=c.slot_key,
                anime_id=c.anime_id,
                anime_title=a.title_english or a.title_romaji,
                anime_cover=a.cover_image_large or a.cover_image_medium,
                priority=c.priority,
                custom_title=c.custom_title,
                custom_subtitle=c.custom_subtitle,
                custom_banner=c.custom_banner,
                is_active=c.is_active,
                updated_at=c.updated_at,
            )
            for c, a in rows
        ]

    @staticmethod
    async def _invalidate_curation_caches(db: AsyncSession) -> None:
        try:
            await cache_service.delete("catalog:featured")
            await cache_service.delete_prefix("catalog:discover_bundle:")
            await SyncVersionService.bump_domains(db, ["catalog"])
        except Exception:
            pass

    @staticmethod
    async def create_curation(
        db: AsyncSession,
        data: EditorialCurationCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> EditorialCurationItem:
        anime = (
            await db.execute(select(Anime).where(Anime.id == data.anime_id))
        ).scalar_one_or_none()
        if not anime:
            raise HTTPException(status_code=404, detail="Anime not found")

        curation = EditorialCuration(
            surface=data.surface,
            slot_key=data.slot_key.strip(),
            anime_id=data.anime_id,
            priority=data.priority,
            custom_title=data.custom_title,
            custom_subtitle=data.custom_subtitle,
            custom_banner=data.custom_banner,
            is_active=data.is_active,
        )
        db.add(curation)
        await db.commit()
        await db.refresh(curation)

        await AdminService._invalidate_curation_caches(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.create",
            target_type="curation",
            target_id=str(curation.id),
            summary=f"Pinned '{anime.title_romaji}' to {curation.surface}:{curation.slot_key} (priority {curation.priority})",
            ip_address=ip_address,
        )
        return EditorialCurationItem(
            id=curation.id,
            surface=curation.surface,
            slot_key=curation.slot_key,
            anime_id=curation.anime_id,
            anime_title=anime.title_english or anime.title_romaji,
            anime_cover=anime.cover_image_large or anime.cover_image_medium,
            priority=curation.priority,
            custom_title=curation.custom_title,
            custom_subtitle=curation.custom_subtitle,
            custom_banner=curation.custom_banner,
            is_active=curation.is_active,
            updated_at=curation.updated_at,
        )

    @staticmethod
    async def update_curation(
        db: AsyncSession,
        curation_id: int,
        data: EditorialCurationUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> EditorialCurationItem:
        stmt = (
            select(EditorialCuration, Anime)
            .join(Anime, EditorialCuration.anime_id == Anime.id)
            .where(EditorialCuration.id == curation_id)
        )
        row = (await db.execute(stmt)).first()
        if not row:
            raise HTTPException(status_code=404, detail="Curation not found")
        curation, anime = row

        changes: dict[str, object] = {}
        if data.slot_key is not None:
            curation.slot_key = data.slot_key.strip()
            changes["slot_key"] = curation.slot_key
        if data.priority is not None:
            curation.priority = data.priority
            changes["priority"] = curation.priority
        if data.custom_title is not None:
            curation.custom_title = data.custom_title.strip() if data.custom_title.strip() else None
            changes["custom_title"] = curation.custom_title
        if data.custom_subtitle is not None:
            curation.custom_subtitle = data.custom_subtitle.strip() if data.custom_subtitle.strip() else None
            changes["custom_subtitle"] = curation.custom_subtitle
        if data.custom_banner is not None:
            curation.custom_banner = data.custom_banner.strip() if data.custom_banner.strip() else None
            changes["custom_banner"] = curation.custom_banner
        if data.is_active is not None:
            curation.is_active = data.is_active
            changes["is_active"] = curation.is_active

        await db.commit()
        await db.refresh(curation)

        await AdminService._invalidate_curation_caches(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.update",
            target_type="curation",
            target_id=str(curation.id),
            summary=f"Updated curation #{curation.id} ({curation.surface}:{curation.slot_key})",
            changes=changes,
            ip_address=ip_address,
        )

        return EditorialCurationItem(
            id=curation.id,
            surface=curation.surface,
            slot_key=curation.slot_key,
            anime_id=curation.anime_id,
            anime_title=anime.title_english or anime.title_romaji,
            anime_cover=anime.cover_image_large or anime.cover_image_medium,
            priority=curation.priority,
            custom_title=curation.custom_title,
            custom_subtitle=curation.custom_subtitle,
            custom_banner=curation.custom_banner,
            is_active=curation.is_active,
            updated_at=curation.updated_at,
        )

    @staticmethod
    async def delete_curation(
        db: AsyncSession,
        curation_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        c = (
            await db.execute(
                select(EditorialCuration).where(EditorialCuration.id == curation_id)
            )
        ).scalar_one_or_none()
        if not c:
            raise HTTPException(status_code=404, detail="Curation not found")
        info = f"{c.surface}:{c.slot_key} anime #{c.anime_id}"
        await db.delete(c)
        await db.commit()

        await AdminService._invalidate_curation_caches(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.delete",
            target_type="curation",
            target_id=str(curation_id),
            summary=f"Removed curation #{curation_id} ({info})",
            ip_address=ip_address,
        )

    @staticmethod
    async def bulk_delete_curations(
        db: AsyncSession,
        curation_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        unique_ids = list(dict.fromkeys(curation_ids))
        targets = (
            await db.execute(select(EditorialCuration).where(EditorialCuration.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        for item in targets:
            deleted_ids.append(item.id)
            await db.delete(item)
        await db.commit()

        if deleted_ids:
            await AdminService._invalidate_curation_caches(db)

        skipped = max(0, len(unique_ids) - len(deleted_ids))
        if deleted_ids:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="curation.bulk_delete",
                target_type="curation",
                target_id=",".join(str(x) for x in deleted_ids[:20]),
                summary=f"Bulk removed {len(deleted_ids)} editorial curations",
                changes={"deleted_ids": deleted_ids},
                ip_address=ip_address,
            )
        return BulkDeleteResponse(
            deleted_count=len(deleted_ids),
            skipped_count=skipped,
            message=f"Removed {len(deleted_ids)} curations",
        )

    @staticmethod
    async def list_audit_logs(
        db: AsyncSession,
        *,
        action: Optional[str] = None,
        target_type: Optional[str] = None,
        page: int = 1,
        per_page: int = 25,
    ) -> AdminAuditLogPagination:
        stmt = select(AdminAuditLog)
        count_stmt = select(func.count(AdminAuditLog.id))

        if action and action != "all":
            stmt = stmt.where(AdminAuditLog.action.ilike(f"%{action}%"))
            count_stmt = count_stmt.where(AdminAuditLog.action.ilike(f"%{action}%"))
        if target_type and target_type != "all":
            stmt = stmt.where(AdminAuditLog.target_type == target_type)
            count_stmt = count_stmt.where(AdminAuditLog.target_type == target_type)

        total = (await db.execute(count_stmt)).scalar_one()
        stmt = (
            stmt.order_by(desc(AdminAuditLog.created_at), desc(AdminAuditLog.id))
            .offset((page - 1) * per_page)
            .limit(per_page)
        )
        rows = (await db.execute(stmt)).scalars().all()
        return AdminAuditLogPagination(
            items=[AdminAuditLogItem.model_validate(r) for r in rows],
            total=total,
            page=page,
            per_page=per_page,
            total_pages=max(1, math.ceil(total / per_page)),
        )

    @staticmethod
    async def list_settings(db: AsyncSession) -> List[SystemSettingItem]:
        rows = (
            await db.execute(
                select(SystemSetting).where(~SystemSetting.key.like("sync_meta:%"))
            )
        ).scalars().all()
        existing = {r.key: r for r in rows}
        created_any = False
        for key, meta in DEFAULT_SYSTEM_SETTINGS.items():
            if key not in existing:
                setting = SystemSetting(
                    key=key,
                    value_json=json.dumps(meta["value"]),
                    description=meta["description"],
                    updated_by="system",
                )
                db.add(setting)
                existing[key] = setting
                created_any = True
        if created_any:
            await db.commit()

        result: List[SystemSettingItem] = []
        for key in sorted(existing.keys()):
            s = existing[key]
            try:
                val = json.loads(s.value_json)
            except Exception:
                val = s.value_json
            cat = DEFAULT_SYSTEM_SETTINGS.get(s.key, {}).get("category", "core")
            result.append(
                SystemSettingItem(
                    key=s.key,
                    value=val,
                    description=s.description,
                    category=cat,
                    updated_by=s.updated_by,
                    updated_at=s.updated_at or datetime.utcnow(),
                )
            )
        return result

    @staticmethod
    async def get_public_flags(db: AsyncSession) -> PublicFeatureFlagsResponse:
        settings = await AdminService.list_settings(db)
        flags: Dict[str, Any] = {}
        latest_update = datetime.min
        for s in settings:
            flags[s.key] = s.value
            if s.updated_at and s.updated_at > latest_update:
                latest_update = s.updated_at
        if latest_update == datetime.min:
            latest_update = datetime.utcnow()
        return PublicFeatureFlagsResponse(flags=flags, updated_at=latest_update)

    @staticmethod
    async def update_setting(
        db: AsyncSession,
        key: str,
        data: SystemSettingUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> SystemSettingItem:
        if key.startswith("sync_meta:"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Internal synchronization metadata keys cannot be modified directly",
            )
        if key in DEFAULT_SYSTEM_SETTINGS:
            expected = DEFAULT_SYSTEM_SETTINGS[key]["value"]
            if isinstance(expected, bool) and not isinstance(data.value, bool):
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail=f"Setting '{key}' requires a boolean value",
                )
            if isinstance(expected, int) and not isinstance(expected, bool):
                if isinstance(data.value, bool) or not isinstance(data.value, int) or data.value < 1:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail=f"Setting '{key}' requires a positive integer value",
                    )

        setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == key))
        ).scalar_one_or_none()
        old_val = json.loads(setting.value_json) if setting else None
        if setting:
            setting.value_json = json.dumps(data.value)
            if data.description is not None:
                setting.description = data.description
            setting.updated_by = actor.username
        else:
            setting = SystemSetting(
                key=key,
                value_json=json.dumps(data.value),
                description=data.description,
                updated_by=actor.username,
            )
            db.add(setting)
        await db.commit()
        await db.refresh(setting)

        if key in ("discover_rails_config", "editorial_curation") or key.startswith("section_") or key.startswith("page_"):
            try:
                await cache_service.delete_prefix("catalog:")
                await SyncVersionService.bump_domains(db, ["catalog"], commit=True)
            except Exception:
                pass

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="setting.update",
            target_type="setting",
            target_id=key,
            summary=f"Updated setting '{key}'",
            changes={"before": old_val, "after": data.value},
            ip_address=ip_address,
        )
        cat = DEFAULT_SYSTEM_SETTINGS.get(setting.key, {}).get("category", "core")
        return SystemSettingItem(
            key=setting.key,
            value=data.value,
            description=setting.description,
            category=cat,
            updated_by=setting.updated_by,
            updated_at=setting.updated_at,
        )

    @staticmethod
    async def bulk_update_settings(
        db: AsyncSession,
        updates: Dict[str, Any],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> List[SystemSettingItem]:
        if not updates:
            return await AdminService.list_settings(db)

        # Pre-validate all settings before applying
        for key, val in updates.items():
            if key.startswith("sync_meta:"):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Internal synchronization metadata keys cannot be modified directly",
                )
            if key in DEFAULT_SYSTEM_SETTINGS:
                expected = DEFAULT_SYSTEM_SETTINGS[key]["value"]
                if isinstance(expected, bool) and not isinstance(val, bool):
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail=f"Setting '{key}' requires a boolean value",
                    )
                if isinstance(expected, int) and not isinstance(expected, bool):
                    if isinstance(val, bool) or not isinstance(val, int) or val < 1:
                        raise HTTPException(
                            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                            detail=f"Setting '{key}' requires a positive integer value",
                        )

        rows = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key.in_(list(updates.keys())))
            )
        ).scalars().all()
        existing = {r.key: r for r in rows}

        before_vals: Dict[str, Any] = {}
        for key, val in updates.items():
            s = existing.get(key)
            if s:
                try:
                    before_vals[key] = json.loads(s.value_json)
                except Exception:
                    before_vals[key] = s.value_json
                s.value_json = json.dumps(val)
                s.updated_by = actor.username
            else:
                desc = DEFAULT_SYSTEM_SETTINGS.get(key, {}).get("description")
                s = SystemSetting(
                    key=key,
                    value_json=json.dumps(val),
                    description=desc,
                    updated_by=actor.username,
                )
                db.add(s)
                before_vals[key] = None

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="setting.bulk_update",
            target_type="setting",
            target_id="bulk",
            summary=f"Bulk updated {len(updates)} system settings",
            changes={"before": before_vals, "after": updates},
            ip_address=ip_address,
        )

        return await AdminService.list_settings(db)

    @staticmethod
    async def trigger_sync(
        db: AsyncSession,
        job: str = "all",
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> Dict[str, str]:
        """Trigger immediate background sync of selected catalog jobs."""
        if job in ("all", "trending"):
            _track_background_task(sync_trending_anime())
        if job in ("all", "airing"):
            _track_background_task(sync_airing_anime())
        if job == "metadata":
            from app.db.database import async_session_factory

            async def _bg_repair():
                async with async_session_factory() as bg_db:
                    await AdminService.repair_missing_assets(bg_db, limit=15, actor=None)

            _track_background_task(_bg_repair())

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="sync.trigger",
            target_type="sync",
            target_id=job,
            summary=f"Manually triggered background sync job '{job}'",
            ip_address=ip_address,
        )
        return {"message": f"Sync job '{job}' triggered in background", "status": "QUEUED"}

    @staticmethod
    async def get_sync_logs(db: AsyncSession, limit: int = 20) -> List[SyncLogResponse]:
        """Retrieve historical sync execution logs."""
        stmt = select(SyncLog).order_by(desc(SyncLog.started_at)).limit(limit)
        logs = (await db.execute(stmt)).scalars().all()
        return [SyncLogResponse.model_validate(log) for log in logs]

    @staticmethod
    async def get_source_logs(
        db: AsyncSession,
        source: Optional[str] = None,
        status: Optional[str] = None,
        search: Optional[str] = None,
        page: int = 1,
        page_size: int = 50,
    ) -> SourceLogPagination:
        """Retrieve paginated upstream external request logs."""
        page = max(1, page)
        page_size = min(max(1, page_size), 200)

        query = select(ExternalSourceLog)
        count_query = select(func.count(ExternalSourceLog.id))

        filters = []
        if source and source.strip() and source.lower() != "all":
            filters.append(ExternalSourceLog.source == source.strip().lower())
        if status and status.strip() and status.upper() != "ALL":
            if status.upper() == "ERRORS":
                filters.append(ExternalSourceLog.status.in_(["FAILED", "TIMEOUT", "CIRCUIT_OPEN"]))
            elif status.upper() == "RATE_LIMITED":
                filters.append(ExternalSourceLog.status == "RATE_LIMITED")
            elif status.upper() == "SUCCESS":
                filters.append(ExternalSourceLog.status == "SUCCESS")
            else:
                filters.append(ExternalSourceLog.status == status.strip().upper())
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(ExternalSourceLog.item_identifier).like(term),
                    func.lower(ExternalSourceLog.action).like(term),
                    func.lower(ExternalSourceLog.error_message).like(term),
                )
            )

        if filters:
            query = query.where(*filters)
            count_query = count_query.where(*filters)

        total = (await db.execute(count_query)).scalar() or 0
        pages = max(1, math.ceil(total / page_size))

        query = (
            query.order_by(desc(ExternalSourceLog.created_at))
            .offset((page - 1) * page_size)
            .limit(page_size)
        )
        rows = (await db.execute(query)).scalars().all()
        items = [SourceLogItem.model_validate(row) for row in rows]

        return SourceLogPagination(
            items=items,
            total=total,
            page=page,
            page_size=page_size,
            pages=pages,
        )

    @staticmethod
    async def get_sources_health(db: AsyncSession) -> SourceHealthResponse:
        """Compute real-time health, breaker status, and recent diagnostic stats for all upstreams."""
        source_defs = [
            ("anilist", "AniList GraphQL"),
            ("imdb", "IMDb / OMDb Gateway"),
            ("jikan", "MyAnimeList (Jikan v4)"),
            ("kitsu", "Kitsu Anime API"),
            ("background_sync", "Internal Scheduler"),
        ]

        now = datetime.utcnow()
        cutoff_24h = now - timedelta(hours=24)
        items: List[SourceHealthItem] = []

        for name, label in source_defs:
            # Breaker info
            breaker_info = SourceLogger.get_circuit_breaker_status(name)
            is_open = breaker_info["is_open"]
            failures = breaker_info["failures"]
            failure_threshold = breaker_info["failure_threshold"]
            reset_timeout_seconds = breaker_info["reset_timeout_seconds"]

            # Query 24h stats
            stats_stmt = (
                select(
                    func.count(ExternalSourceLog.id).label("total"),
                    func.sum(
                        case((ExternalSourceLog.status == "SUCCESS", 1), else_=0)
                    ).label("successes"),
                    func.sum(
                        case(
                            (
                                ExternalSourceLog.status.in_(
                                    ["FAILED", "TIMEOUT", "CIRCUIT_OPEN"]
                                ),
                                1,
                            ),
                            else_=0,
                        )
                    ).label("errors"),
                    func.sum(
                        case((ExternalSourceLog.status == "RATE_LIMITED", 1), else_=0)
                    ).label("rate_limits"),
                    func.avg(
                        case(
                            (ExternalSourceLog.status == "SUCCESS", ExternalSourceLog.latency_ms),
                            else_=None,
                        )
                    ).label("avg_latency"),
                    func.max(ExternalSourceLog.created_at).label("last_request"),
                )
                .where(
                    ExternalSourceLog.source == name,
                    ExternalSourceLog.created_at >= cutoff_24h,
                )
            )
            res = (await db.execute(stats_stmt)).one_or_none()

            total_calls = int(res.total or 0) if res else 0
            successes = int(res.successes or 0) if res else 0
            errors = int(res.errors or 0) if res else 0
            rate_limits = int(res.rate_limits or 0) if res else 0
            avg_lat = round(float(res.avg_latency), 1) if (res and res.avg_latency is not None) else None
            last_req = res.last_request if res else None

            # Last error message
            last_err_stmt = (
                select(ExternalSourceLog.error_message)
                .where(
                    ExternalSourceLog.source == name,
                    ExternalSourceLog.error_message.is_not(None),
                )
                .order_by(desc(ExternalSourceLog.created_at))
                .limit(1)
            )
            last_err_row = (await db.execute(last_err_stmt)).scalar_one_or_none()

            # Success rate calculation
            success_rate = (
                round((successes / total_calls) * 100, 1) if total_calls > 0 else 100.0
            )

            # Determine composite status
            if is_open:
                health_status = "CIRCUIT_OPEN"
            elif rate_limits >= 3 or (total_calls >= 5 and success_rate < 75.0):
                health_status = "DEGRADED"
            else:
                health_status = "HEALTHY"

            items.append(
                SourceHealthItem(
                    name=name,
                    label=label,
                    status=health_status,
                    is_open=is_open,
                    failures=failures,
                    failure_threshold=failure_threshold,
                    reset_timeout_seconds=reset_timeout_seconds,
                    recent_success_rate=success_rate,
                    recent_total_calls=total_calls,
                    recent_error_count=errors,
                    recent_rate_limit_count=rate_limits,
                    avg_latency_ms=avg_lat,
                    last_request_at=last_req,
                    last_error_message=last_err_row,
                )
            )

        return SourceHealthResponse(sources=items, timestamp=now)

    @staticmethod
    async def reset_source_breaker(
        source: str,
        db: Optional[AsyncSession] = None,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> bool:
        """Manually reset a tripped circuit breaker for an external upstream."""
        source_clean = source.strip().lower()
        reset_ok = SourceLogger.reset_circuit_breaker(source_clean)
        if actor and db:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="RESET_CIRCUIT_BREAKER",
                target_type="source",
                target_id=source_clean,
                summary=f"Manually reset circuit breaker for source '{source_clean}'",
                ip_address=ip_address,
            )
        return reset_ok

    @staticmethod
    async def get_hall_of_fame_slots(
        db: AsyncSession,
        era: str = "2026",
    ) -> AdminHallOfFameResponse:
        """Fetch podium slots (ranks 1-3) for an era, indicating pinned vs natural placement."""
        available_eras = ["2026", "2025", "2024", "2023", "2022", "2021", "2020", "2010s", "Classics"]
        clean_era = era.strip()
        if not clean_era:
            clean_era = "2026"

        # 1. Fetch pinned curations for this era
        cur_stmt = (
            select(EditorialCuration, Anime)
            .join(Anime, EditorialCuration.anime_id == Anime.id)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            )
            .where(
                EditorialCuration.surface == "podium",
                EditorialCuration.slot_key == clean_era,
                EditorialCuration.is_active.is_(True),
            )
            .order_by(EditorialCuration.priority.asc())
        )
        pinned_rows = (await db.execute(cur_stmt)).all()

        pinned_by_rank: Dict[int, tuple[EditorialCuration, Anime]] = {}
        pinned_anime_ids: Set[int] = set()
        for c, a in pinned_rows:
            r = max(1, min(3, c.priority))
            if r not in pinned_by_rank:
                pinned_by_rank[r] = (c, a)
                pinned_anime_ids.add(a.id)

        # 2. Query natural algorithmic candidates by score
        base_query = (
            select(Anime)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            )
            .where(Anime.avg_score.is_not(None))
        )
        if clean_era.isdigit():
            base_query = base_query.where(Anime.season_year == int(clean_era))
        elif clean_era.lower() in ["2010s", "10s"]:
            base_query = base_query.where(Anime.season_year >= 2010, Anime.season_year <= 2019)
        elif clean_era.lower() in ["classic", "classics", "2000s"]:
            base_query = base_query.where(Anime.season_year < 2010)

        base_query = base_query.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(10)
        natural_animes = [a for a in (await db.execute(base_query)).scalars().all() if a.id not in pinned_anime_ids]

        # 3. Construct slots 1, 2, 3
        slots: List[AdminHallOfFameSlotItem] = []
        natural_idx = 0
        used_anime_ids: Set[int] = set()

        for rank in (1, 2, 3):
            if rank in pinned_by_rank:
                c, a = pinned_by_rank[rank]
                used_anime_ids.add(a.id)
                slots.append(
                    AdminHallOfFameSlotItem(
                        rank=rank,
                        anime=AnimeService._to_list_item(a),
                        is_pinned=True,
                        curation_id=c.id,
                        custom_title=c.custom_title,
                    )
                )
            else:
                assigned_anime = None
                while natural_idx < len(natural_animes):
                    cand = natural_animes[natural_idx]
                    natural_idx += 1
                    if cand.id not in used_anime_ids:
                        assigned_anime = cand
                        used_anime_ids.add(cand.id)
                        break

                slots.append(
                    AdminHallOfFameSlotItem(
                        rank=rank,
                        anime=AnimeService._to_list_item(assigned_anime) if assigned_anime else None,
                        is_pinned=False,
                        curation_id=None,
                        custom_title=None,
                    )
                )

        return AdminHallOfFameResponse(
            era=clean_era,
            slots=slots,
            available_eras=available_eras,
        )

    @staticmethod
    async def set_hall_of_fame_slot(
        db: AsyncSession,
        data: AdminHallOfFameSlotUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminHallOfFameResponse:
        """Assign or override an anime in a specific Hall of Fame podium rank."""
        clean_era = data.era.strip()
        anime = (await db.execute(select(Anime).where(Anime.id == data.anime_id))).scalar_one_or_none()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {data.anime_id} not found")

        # Clear existing pin for this specific rank slot in this era
        await db.execute(
            delete(EditorialCuration).where(
                EditorialCuration.surface == "podium",
                EditorialCuration.slot_key == clean_era,
                EditorialCuration.priority == data.rank,
            )
        )

        curation = EditorialCuration(
            surface="podium",
            slot_key=clean_era,
            anime_id=data.anime_id,
            priority=data.rank,
            custom_title=data.custom_title.strip() if data.custom_title and data.custom_title.strip() else None,
            is_active=True,
        )
        db.add(curation)
        await db.commit()

        await cache_service.delete(f"catalog:top_by_year:{clean_era}")
        await SyncVersionService.bump_domains(db, ["catalog"])

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.podium_pin",
            target_type="curation",
            target_id=str(curation.id),
            summary=f"Pinned #{data.rank} in '{clean_era}' Hall of Fame to '{anime.title_romaji}'",
            changes={"era": clean_era, "rank": data.rank, "anime_id": data.anime_id},
            ip_address=ip_address,
        )

        return await AdminService.get_hall_of_fame_slots(db, clean_era)

    @staticmethod
    async def clear_hall_of_fame_slot(
        db: AsyncSession,
        curation_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminHallOfFameResponse:
        """Remove a manual pin and revert the slot to algorithmic score ranking."""
        c = (
            await db.execute(
                select(EditorialCuration).where(EditorialCuration.id == curation_id)
            )
        ).scalar_one_or_none()
        if not c:
            raise HTTPException(status_code=404, detail="Curation not found")

        era = c.slot_key
        rank = c.priority
        anime_id = c.anime_id
        await db.delete(c)
        await db.commit()

        await cache_service.delete(f"catalog:top_by_year:{era}")
        await SyncVersionService.bump_domains(db, ["catalog"])

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.podium_unpin",
            target_type="curation",
            target_id=str(curation_id),
            summary=f"Reverted #{rank} in '{era}' Hall of Fame to natural score ranking",
            changes={"era": era, "rank": rank, "anime_id": anime_id},
            ip_address=ip_address,
        )

        return await AdminService.get_hall_of_fame_slots(db, era)

    @staticmethod
    async def broadcast_webhook(
        db: AsyncSession,
        req: WebhookBroadcastRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> WebhookBroadcastResponse:
        import uuid
        import httpx

        broadcast_id = f"bc_{uuid.uuid4().hex[:8]}"
        timestamp = datetime.utcnow().isoformat()
        results: List[WebhookBroadcastResult] = []

        anime_title = None
        anime_cover = None
        anime_banner = None
        if req.anime_id:
            anime = (
                await db.execute(select(Anime).where(Anime.id == req.anime_id))
            ).scalar_one_or_none()
            if anime:
                anime_title = anime.title_romaji or anime.title_english
                anime_cover = anime.cover_image_large or anime.cover_image_medium
                anime_banner = anime.banner_image

        discord_setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "discord_webhook_url"))
        ).scalar_one_or_none()
        discord_url = ""
        if discord_setting:
            try:
                parsed = json.loads(discord_setting.value_json)
                discord_url = parsed if isinstance(parsed, str) else ""
            except Exception:
                discord_url = ""

        telegram_token_setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "telegram_bot_token"))
        ).scalar_one_or_none()
        telegram_token = ""
        if telegram_token_setting:
            try:
                parsed = json.loads(telegram_token_setting.value_json)
                telegram_token = parsed if isinstance(parsed, str) else ""
            except Exception:
                telegram_token = ""

        telegram_channel_setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "telegram_channel_id"))
        ).scalar_one_or_none()
        telegram_channel = ""
        if telegram_channel_setting:
            try:
                parsed = json.loads(telegram_channel_setting.value_json)
                telegram_channel = parsed if isinstance(parsed, str) else ""
            except Exception:
                telegram_channel = ""

        for platform in req.target_platforms:
            plat_lower = platform.lower().strip()
            if plat_lower == "discord":
                if req.test_mode or not discord_url:
                    status_text = "simulated" if req.test_mode else "skipped"
                    detail = (
                        "Test mode simulated Discord broadcast successfully"
                        if req.test_mode
                        else "Discord webhook URL is not configured in settings"
                    )
                    results.append(WebhookBroadcastResult(platform="discord", status=status_text, detail=detail))
                else:
                    try:
                        clean_color = req.embed_color.lstrip("#") if req.embed_color else "6366F1"
                        color_int = int(clean_color, 16)
                    except ValueError:
                        color_int = 0x6366F1

                    embed: Dict[str, Any] = {
                        "title": req.title,
                        "description": req.message,
                        "color": color_int,
                        "footer": {"text": "AniTrack Social Broadcaster • Automated System"},
                    }
                    if anime_title:
                        embed["fields"] = [{"name": "Featured Anime", "value": anime_title, "inline": True}]
                    if anime_cover:
                        embed["thumbnail"] = {"url": anime_cover}
                    if anime_banner:
                        embed["image"] = {"url": anime_banner}

                    payload = {
                        "username": "AniTrack Broadcaster",
                        "embeds": [embed],
                    }
                    try:
                        async with httpx.AsyncClient(timeout=10.0) as client:
                            resp = await client.post(discord_url, json=payload)
                            if resp.status_code in (200, 204):
                                results.append(
                                    WebhookBroadcastResult(
                                        platform="discord",
                                        status="success",
                                        detail=f"Dispatched Discord webhook embed (HTTP {resp.status_code})",
                                    )
                                )
                            else:
                                results.append(
                                    WebhookBroadcastResult(
                                        platform="discord",
                                        status="error",
                                        detail=f"Discord webhook failed with HTTP {resp.status_code}: {resp.text[:100]}",
                                    )
                                )
                    except Exception as e:
                        results.append(
                            WebhookBroadcastResult(
                                platform="discord",
                                status="error",
                                detail=f"Discord dispatch error: {str(e)}",
                            )
                        )

            elif plat_lower == "telegram":
                if req.test_mode or not telegram_token or not telegram_channel:
                    status_text = "simulated" if req.test_mode else "skipped"
                    detail = (
                        "Test mode simulated Telegram broadcast successfully"
                        if req.test_mode
                        else "Telegram bot token or channel ID not configured in settings"
                    )
                    results.append(WebhookBroadcastResult(platform="telegram", status=status_text, detail=detail))
                else:
                    text_msg = f"📢 *{req.title}*\n\n{req.message}"
                    if anime_title:
                        text_msg += f"\n\n📺 *Featured Anime*: {anime_title}"
                    try:
                        async with httpx.AsyncClient(timeout=10.0) as client:
                            tg_url = f"https://api.telegram.org/bot{telegram_token}/sendMessage"
                            resp = await client.post(
                                tg_url,
                                json={
                                    "chat_id": telegram_channel,
                                    "text": text_msg,
                                    "parse_mode": "Markdown",
                                },
                            )
                            if resp.status_code == 200:
                                results.append(
                                    WebhookBroadcastResult(
                                        platform="telegram",
                                        status="success",
                                        detail=f"Sent Telegram message to {telegram_channel}",
                                    )
                                )
                            else:
                                results.append(
                                    WebhookBroadcastResult(
                                        platform="telegram",
                                        status="error",
                                        detail=f"Telegram API returned HTTP {resp.status_code}: {resp.text[:100]}",
                                    )
                                )
                    except Exception as e:
                        results.append(
                            WebhookBroadcastResult(
                                platform="telegram",
                                status="error",
                                detail=f"Telegram dispatch error: {str(e)}",
                            )
                        )

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="webhook.broadcast",
            target_type="social_broadcast",
            target_id=broadcast_id,
            summary=f"Social broadcast '{req.title}' dispatched to {', '.join(req.target_platforms)}",
            changes={
                "title": req.title,
                "anime_id": req.anime_id,
                "test_mode": req.test_mode,
                "results": [r.model_dump() for r in results],
            },
            ip_address=ip_address,
        )

        return WebhookBroadcastResponse(
            success=True,
            broadcast_id=broadcast_id,
            timestamp=timestamp,
            results=results,
        )

    @staticmethod
    async def get_storage_config_masked(db: AsyncSession) -> StorageConfigPayload:
        config = await get_storage_config(db)
        config_copy = dict(config)
        config_copy["secret_access_key"] = mask_secret(config_copy.get("secret_access_key"))
        return StorageConfigPayload(**config_copy)

    @staticmethod
    async def update_storage_config(
        db: AsyncSession,
        payload: StorageConfigPayload,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> StorageConfigPayload:
        saved_config = await get_storage_config(db)
        updated = payload.model_dump()

        # Secret protection: retain existing secret if submitted as masked or omitted
        if not updated.get("secret_access_key") or updated["secret_access_key"].startswith("••••"):
            updated["secret_access_key"] = saved_config.get("secret_access_key", "")

        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "storage_config"))
        ).scalar_one_or_none()

        if not row:
            row = SystemSetting(
                key="storage_config",
                value_json=json.dumps(updated),
                description="Cloudflare R2 and S3 object storage configuration for zero-egress image caching.",
                updated_by=actor.username,
            )
            db.add(row)
        else:
            row.value_json = json.dumps(updated)
            row.updated_by = actor.username
            row.updated_at = datetime.utcnow()

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="storage.config_update",
            target_type="storage_config",
            target_id=updated.get("provider", "r2"),
            summary=f"Updated storage configuration (provider: {updated.get('provider')}, enabled: {updated.get('enabled')})",
            changes={
                "provider": updated.get("provider"),
                "enabled": updated.get("enabled"),
                "bucket_name": updated.get("bucket_name"),
                "public_base_url": updated.get("public_base_url"),
            },
            ip_address=ip_address,
        )

        response_dict = dict(updated)
        response_dict["secret_access_key"] = mask_secret(response_dict.get("secret_access_key"))
        return StorageConfigPayload(**response_dict)

    @staticmethod
    async def test_storage_connection(
        db: AsyncSession,
        req: StorageTestRequest,
        actor: User,
    ) -> StorageTestResponse:
        saved_config = await get_storage_config(db)
        test_dict = dict(saved_config)

        test_dict["provider"] = req.provider or saved_config.get("provider", "r2")
        if req.bucket_name is not None and req.bucket_name.strip():
            test_dict["bucket_name"] = req.bucket_name.strip()
        if req.account_id is not None:
            test_dict["account_id"] = req.account_id.strip()
        if req.endpoint_url is not None:
            test_dict["endpoint_url"] = req.endpoint_url.strip()
        if req.access_key_id is not None and req.access_key_id.strip():
            test_dict["access_key_id"] = req.access_key_id.strip()
        if req.region is not None:
            test_dict["region"] = req.region.strip()
        if req.public_base_url is not None:
            test_dict["public_base_url"] = req.public_base_url.strip()

        # Handle secret: if omitted or masked, use saved secret
        if req.secret_access_key and not req.secret_access_key.startswith("••••"):
            test_dict["secret_access_key"] = req.secret_access_key.strip()

        provider = create_storage_provider(test_dict)
        test_result = provider.test_connection()

        # Update saved test status in db
        saved_config["last_tested_at"] = datetime.utcnow().isoformat()
        saved_config["last_test_status"] = "success" if test_result.success else "error"
        saved_config["last_test_message"] = test_result.message
        saved_config["last_test_latency_ms"] = test_result.latency_ms

        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "storage_config"))
        ).scalar_one_or_none()
        if row:
            row.value_json = json.dumps(saved_config)
            row.updated_at = datetime.utcnow()
            await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="storage.test",
            target_type="storage_config",
            target_id=req.provider,
            summary=f"Storage diagnostic test {'passed' if test_result.success else 'failed'} for {req.provider}",
            changes={"checks": test_result.checks, "latency_ms": test_result.latency_ms},
        )

        return StorageTestResponse(
            success=test_result.success,
            latency_ms=test_result.latency_ms,
            checks=test_result.checks,
            message=test_result.message,
            error_detail=test_result.error_detail,
        )

    @staticmethod
    async def get_storage_stats(db: AsyncSession) -> StorageStatsResponse:
        config = await get_storage_config(db)
        public_base = config.get("public_base_url")

        total_anime = (await db.execute(select(func.count(Anime.id)))).scalar_one()

        clauses_cover = [
            Anime.cover_image_large.like("%.r2.dev%"),
            Anime.cover_image_large.like("%r2.cloudflarestorage.com%"),
            Anime.cover_image_large.like("%media/cached/%"),
        ]
        if public_base and public_base.strip():
            clauses_cover.append(Anime.cover_image_large.like(f"{public_base.strip()}%"))

        cached_covers_stmt = select(func.count(Anime.id)).where(or_(*clauses_cover))
        cached_covers = (await db.execute(cached_covers_stmt)).scalar_one()

        clauses_banner = [
            Anime.banner_image.like("%.r2.dev%"),
            Anime.banner_image.like("%r2.cloudflarestorage.com%"),
            Anime.banner_image.like("%media/cached/%"),
        ]
        if public_base and public_base.strip():
            clauses_banner.append(Anime.banner_image.like(f"{public_base.strip()}%"))

        cached_banners_stmt = select(func.count(Anime.id)).where(or_(*clauses_banner))
        cached_banners = (await db.execute(cached_banners_stmt)).scalar_one()

        uncached_anime = max(0, total_anime - cached_covers)

        return StorageStatsResponse(
            total_anime=total_anime,
            cached_covers=cached_covers,
            cached_banners=cached_banners,
            uncached_anime=uncached_anime,
            active_provider=config.get("provider", "r2"),
            caching_enabled=bool(config.get("enabled", False)),
            public_base_url=public_base,
        )

    @staticmethod
    async def batch_cache_storage_images(
        db: AsyncSession,
        limit: int = 50,
        force_refresh: bool = False,
        actor: Optional[User] = None,
    ) -> StorageBatchCacheResponse:
        res = await batch_cache_anime_images(db, limit=limit, force_refresh=force_refresh)
        if actor:
            await AdminService.record_audit_log(
                db,
                actor=actor,
                action="storage.cache_batch",
                target_type="anime_images",
                target_id="batch",
                summary=res["message"],
                changes=res,
            )
        return StorageBatchCacheResponse(**res)

    @staticmethod
    async def get_auth_email_raw_config(db: AsyncSession) -> Dict[str, Any]:
        """Fetch raw unmasked auth_email_config dictionary from DB or defaults."""
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_email_config"))
        ).scalar_one_or_none()
        default_val = DEFAULT_SYSTEM_SETTINGS["auth_email_config"]["value"]
        if not row:
            cfg = dict(default_val)
        else:
            try:
                cfg = json.loads(row.value_json)
            except Exception:
                cfg = dict(default_val)

        # Fallback to .env values if unset
        if not cfg.get("smtp_host") and settings.SMTP_HOST:
            cfg["smtp_host"] = settings.SMTP_HOST
        if not cfg.get("smtp_port") and settings.SMTP_PORT:
            cfg["smtp_port"] = settings.SMTP_PORT
        if not cfg.get("smtp_username") and settings.SMTP_USERNAME:
            cfg["smtp_username"] = settings.SMTP_USERNAME
        if not cfg.get("smtp_password") and settings.SMTP_PASSWORD:
            cfg["smtp_password"] = settings.SMTP_PASSWORD
        if not cfg.get("smtp_from_email") and settings.SMTP_FROM_EMAIL:
            cfg["smtp_from_email"] = settings.SMTP_FROM_EMAIL
        if not cfg.get("smtp_from_name") and settings.SMTP_FROM_NAME:
            cfg["smtp_from_name"] = settings.SMTP_FROM_NAME
        return cfg

    @staticmethod
    async def get_auth_oauth_raw_config(db: AsyncSession) -> Dict[str, Any]:
        """Fetch raw unmasked auth_oauth_config dictionary from DB or defaults."""
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_oauth_config"))
        ).scalar_one_or_none()
        default_val = DEFAULT_SYSTEM_SETTINGS["auth_oauth_config"]["value"]
        if not row:
            cfg = dict(default_val)
        else:
            try:
                cfg = json.loads(row.value_json)
            except Exception:
                cfg = dict(default_val)

        # Fallback to .env values if unset
        if not cfg.get("google_client_id") and settings.GOOGLE_CLIENT_ID:
            cfg["google_client_id"] = settings.GOOGLE_CLIENT_ID
            cfg["google_enabled"] = True
        return cfg

    @staticmethod
    async def get_auth_security_config(db: AsyncSession) -> AuthSecurityConfigPayload:
        email_raw = await AdminService.get_auth_email_raw_config(db)
        oauth_raw = await AdminService.get_auth_oauth_raw_config(db)

        # Mask secrets
        email_masked = dict(email_raw)
        email_masked["smtp_password"] = mask_secret(email_masked.get("smtp_password"))

        oauth_masked = dict(oauth_raw)
        oauth_masked["google_client_secret"] = mask_secret(oauth_masked.get("google_client_secret"))
        oauth_masked["github_client_secret"] = mask_secret(oauth_masked.get("github_client_secret"))
        oauth_masked["discord_client_secret"] = mask_secret(oauth_masked.get("discord_client_secret"))

        return AuthSecurityConfigPayload(
            email=EmailAuthConfig(**email_masked),
            oauth=OAuthConfig(**oauth_masked),
        )

    @staticmethod
    async def update_auth_security_config(
        db: AsyncSession,
        payload: AuthSecurityConfigPayload,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AuthSecurityConfigPayload:
        saved_email = await AdminService.get_auth_email_raw_config(db)
        saved_oauth = await AdminService.get_auth_oauth_raw_config(db)

        email_data = payload.email.model_dump()
        oauth_data = payload.oauth.model_dump()

        # Secret protection: retain existing secret if submitted as masked or omitted
        if not email_data.get("smtp_password") or str(email_data["smtp_password"]).startswith("••••"):
            email_data["smtp_password"] = saved_email.get("smtp_password") or ""

        if not oauth_data.get("google_client_secret") or str(oauth_data["google_client_secret"]).startswith("••••"):
            oauth_data["google_client_secret"] = saved_oauth.get("google_client_secret") or ""

        if not oauth_data.get("github_client_secret") or str(oauth_data["github_client_secret"]).startswith("••••"):
            oauth_data["github_client_secret"] = saved_oauth.get("github_client_secret") or ""

        if not oauth_data.get("discord_client_secret") or str(oauth_data["discord_client_secret"]).startswith("••••"):
            oauth_data["discord_client_secret"] = saved_oauth.get("discord_client_secret") or ""

        # Upsert auth_email_config
        row_email = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_email_config"))
        ).scalar_one_or_none()
        if not row_email:
            row_email = SystemSetting(
                key="auth_email_config",
                value_json=json.dumps(email_data),
                description=DEFAULT_SYSTEM_SETTINGS["auth_email_config"]["description"],
                updated_by=actor.username,
            )
            db.add(row_email)
        else:
            row_email.value_json = json.dumps(email_data)
            row_email.updated_by = actor.username
            row_email.updated_at = datetime.utcnow()

        # Upsert auth_oauth_config
        row_oauth = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_oauth_config"))
        ).scalar_one_or_none()
        if not row_oauth:
            row_oauth = SystemSetting(
                key="auth_oauth_config",
                value_json=json.dumps(oauth_data),
                description=DEFAULT_SYSTEM_SETTINGS["auth_oauth_config"]["description"],
                updated_by=actor.username,
            )
            db.add(row_oauth)
        else:
            row_oauth.value_json = json.dumps(oauth_data)
            row_oauth.updated_by = actor.username
            row_oauth.updated_at = datetime.utcnow()

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="auth_security.update",
            target_type="auth_security_config",
            target_id="global",
            summary="Updated Auth & Identity security configuration (Email OTP & OAuth)",
            changes={
                "otp_enabled": email_data.get("otp_enabled"),
                "require_verification_to_login": email_data.get("require_verification_to_login"),
                "google_enabled": oauth_data.get("google_enabled"),
                "github_enabled": oauth_data.get("github_enabled"),
                "discord_enabled": oauth_data.get("discord_enabled"),
            },
            ip_address=ip_address,
        )

        return await AdminService.get_auth_security_config(db)

    @staticmethod
    async def test_email_delivery(
        db: AsyncSession,
        req: AuthSecurityTestEmailRequest,
        actor: User,
    ) -> AuthSecurityTestEmailResponse:
        saved_email = await AdminService.get_auth_email_raw_config(db)
        test_cfg = dict(saved_email)
        if req.smtp_config:
            candidate = req.smtp_config.model_dump()
            for k, v in candidate.items():
                if v is not None and v != "":
                    if k == "smtp_password" and str(v).startswith("••••"):
                        continue
                    test_cfg[k] = v

        res = await asyncio.to_thread(EmailService.test_connection_sync, req.to_email, test_cfg)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="auth_security.test_email",
            target_type="email_delivery",
            target_id=req.to_email,
            summary=f"SMTP diagnostic test {'passed' if res['success'] else 'failed'} for recipient {req.to_email}",
            changes={"checks": res["checks"], "latency_ms": res.get("latency_ms")},
        )

        return AuthSecurityTestEmailResponse(**res)

    @staticmethod
    async def get_auth_security_stats(db: AsyncSession) -> AuthSecurityStatsResponse:
        total_users = (await db.execute(select(func.count(User.id)))).scalar_one() or 0
        verified_users = (
            await db.execute(select(func.count(User.id)).where(User.is_verified.is_(True)))
        ).scalar_one() or 0
        unverified_users = max(0, total_users - verified_users)
        verified_pct = round((verified_users / total_users * 100), 1) if total_users > 0 else 0.0

        oauth_users = (
            await db.execute(select(func.count(func.distinct(OAuthAccount.user_id))))
        ).scalar_one() or 0
        password_users = max(0, total_users - oauth_users)

        now = datetime.utcnow()
        pending_otps = (
            await db.execute(
                select(func.count(EmailOTP.id)).where(
                    EmailOTP.consumed_at.is_(None),
                    EmailOTP.expires_at > now,
                )
            )
        ).scalar_one() or 0

        return AuthSecurityStatsResponse(
            total_users=total_users,
            verified_users=verified_users,
            unverified_users=unverified_users,
            verified_percentage=verified_pct,
            oauth_users=oauth_users,
            password_users=password_users,
            pending_otps=pending_otps,
        )

    # -------------------------------------------------------------------------
    # Distributed Redis & High-Performance Cache Service
    # -------------------------------------------------------------------------

    @staticmethod
    async def get_redis_config_raw(db: AsyncSession) -> dict:
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "redis_config"))
        ).scalar_one_or_none()
        if row and row.value_json:
            try:
                data = json.loads(row.value_json)
                if isinstance(data, dict):
                    return data
            except Exception:
                pass
        return {
            "redis_url": settings.REDIS_URL or "",
            "enabled": True if settings.REDIS_URL else False,
            "key_prefix": "anitrack:",
            "default_ttl": 300,
            "_source": "environment" if settings.REDIS_URL else "default",
        }

    @staticmethod
    async def get_redis_config_masked(db: AsyncSession) -> RedisConfigResponse:
        raw = await AdminService.get_redis_config_raw(db)
        is_conn = await cache_service.is_connected()
        masked_url = mask_redis_url(raw.get("redis_url"))
        source = raw.get("_source", "database")
        return RedisConfigResponse(
            redis_url=masked_url,
            enabled=bool(raw.get("enabled", True)),
            key_prefix=str(raw.get("key_prefix") or "anitrack:"),
            default_ttl=int(raw.get("default_ttl") or 300),
            source=source,
            is_connected=is_conn,
        )

    @staticmethod
    async def update_redis_config(
        db: AsyncSession,
        payload: RedisConfigPayload,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> RedisConfigResponse:
        saved = await AdminService.get_redis_config_raw(db)
        updated = payload.model_dump()

        # If incoming redis_url is masked or contains '••••', retain existing unmasked password
        candidate_url = (updated.get("redis_url") or "").strip()
        saved_url = (saved.get("redis_url") or "").strip()
        if "••••" in candidate_url and saved_url:
            from urllib.parse import urlsplit, urlunsplit
            try:
                saved_parts = urlsplit(saved_url)
                cand_parts = urlsplit(candidate_url)
                if saved_parts.password and cand_parts.password:
                    cand_netloc = cand_parts.netloc.replace(f":{cand_parts.password}@", f":{saved_parts.password}@")
                    updated["redis_url"] = urlunsplit((cand_parts.scheme, cand_netloc, cand_parts.path, cand_parts.query, cand_parts.fragment))
            except Exception:
                updated["redis_url"] = saved_url

        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "redis_config"))
        ).scalar_one_or_none()

        if not row:
            row = SystemSetting(
                key="redis_config",
                value_json=json.dumps(updated),
                description="Distributed Redis caching, rate-limiting, and singleflight synchronization settings.",
                updated_by=actor.username,
            )
            db.add(row)
        else:
            row.value_json = json.dumps(updated)
            row.updated_by = actor.username

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="system.redis_config_update",
            target_type="system_setting",
            target_id="redis_config",
            summary=f"Updated distributed Redis cache config: enabled={updated.get('enabled')}, url={mask_redis_url(updated.get('redis_url'))}",
            changes={"enabled": updated.get("enabled"), "url": mask_redis_url(updated.get("redis_url"))},
            ip_address=ip_address,
        )
        await db.commit()

        # Hot-reload runtime cache engine immediately
        await cache_service.reconfigure(
            redis_url=updated.get("redis_url"),
            enabled=bool(updated.get("enabled", True)),
            key_prefix=updated.get("key_prefix") or "anitrack:",
            default_ttl=int(updated.get("default_ttl") or 300),
        )

        return await AdminService.get_redis_config_masked(db)

    @staticmethod
    async def test_redis_connection(
        db: AsyncSession,
        req: RedisTestRequest,
    ) -> RedisTestResponse:
        url_to_test = req.redis_url
        if not url_to_test or "••••" in url_to_test:
            saved = await AdminService.get_redis_config_raw(db)
            url_to_test = saved.get("redis_url")

        res = await cache_service.test_connection(url_to_test)
        return RedisTestResponse(**res)

    @staticmethod
    async def get_redis_stats(db: AsyncSession) -> RedisStatsResponse:
        stats = await cache_service.get_stats()
        return RedisStatsResponse(**stats)




