import asyncio
import json
import logging
import math
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional, Set
from fastapi import HTTPException, status
from sqlalchemy import asc, case, delete, desc, func, nullslast, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.auth.crypto import decrypt_setting_secret, encrypt_setting_secret
from app.auth.password import hash_password
from app.auth.permissions import VALID_PERMISSION_SET, normalize_permissions
from app.core.cache import cache_service
from app.core.network import is_safe_external_url
from app.core.time_utils import ensure_utc, format_utc_iso, utc_now
from app.db.query_utils import escape_like
from app.services.sync.http_pool import build_ssl_context
from app.models.admin import (
    AdminAuditLog,
    EditorialCuration,
    SearchTelemetry,
    SystemSetting,
)
from app.models.anime import (
    AiringScheduleEntry,
    Anime,
    AnimeGenre,
    AnimeImage,
    AnimeStudio,
    AnimeTag,
    Studio,
)
from app.models.audio_track import AnimeAudioTrack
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
from app.schemas.anime import AnimeImageCreate, AnimeRelationItem, GenreCountItem
from app.config import BACKEND_DIR, settings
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
    AuthSecurityTestOAuthRequest,
    AuthSecurityTestSmsRequest,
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
    ServiceDeliveryLogPagination,
    ServiceHealthCheckAllResponse,
    ServiceVerificationOverviewResponse,
    ServiceVerificationProbeResponse,
    SmsAuthConfig,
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
    CacheShieldingStats,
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
from app.auth.oauth import probe_oauth_provider
from app.services.anime_service import AnimeService
from app.services.service_verification_service import (
    ServiceVerificationService,
    mask_email_target,
    mask_phone_target,
)
from app.services.sms_service import SMSService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.request_manager import RequestPriority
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


_SECRET_SUBFIELDS = frozenset(
    {
        "smtp_password",
        "twilio_auth_token",
        "webhook_secret",
        "google_client_secret",
        "github_client_secret",
        "discord_client_secret",
        "secret_access_key",
        "access_key_id",
        "llm_api_key",
        "telegram_bot_token",
        "discord_webhook_url",
    }
)


def _redact_setting_value(key: str, val: Any) -> Any:
    """Recursively mask any credential fields before returning SystemSettings rows."""
    if isinstance(val, dict):
        redacted: Dict[str, Any] = {}
        for k, v in val.items():
            low_k = str(k).lower()
            if k in _SECRET_SUBFIELDS or any(
                tok in low_k for tok in ("secret", "password", "token", "api_key", "webhook")
            ):
                if isinstance(v, str) and v:
                    plain = decrypt_setting_secret(v)
                    redacted[k] = mask_secret(plain)
                else:
                    redacted[k] = ""
            elif k == "redis_url" and isinstance(v, str) and v:
                redacted[k] = mask_redis_url(decrypt_setting_secret(v))
            else:
                redacted[k] = _redact_setting_value(k, v)
        return redacted
    if isinstance(val, str) and AdminService._is_private_setting_key(key):
        if key in ("discord_webhook_url", "telegram_bot_token"):
            plain = decrypt_setting_secret(val)
            return mask_secret(plain)
    return val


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
    "feature_detail_sidebar_ad_enabled": {
        "value": True,
        "description": "Display sponsor/ad card inside the Anime Detail right sidebar (bottom on mobile).",
        "category": "core",
    },
    "detail_sidebar_ad_payload": {
        "value": {
            "title": "AniTrack Supporter Pro",
            "subtitle": "Unlock custom workspace themes, priority sync alerts, and ad-free community perks.",
            "image_url": "https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80",
            "action_label": "Explore Perks",
            "action_url": "https://github.com",
            "badge_label": "Sponsored",
        },
        "description": "Primary JSON payload (#1) defining the Anime Detail sidebar sponsor/ad card.",
        "category": "core",
    },
    "detail_sidebar_ad_secondary_payload": {
        "value": {
            "title": "AniTrack Desktop Companion",
            "subtitle": "Auto-scrobble local anime playback from mpv & VLC directly to your AniList & AniTrack watchlist.",
            "image_url": "https://images.unsplash.com/photo-1542751371-adc38448a05e?w=800&auto=format&fit=crop&q=80",
            "action_label": "Get Companion",
            "action_url": "https://github.com",
            "badge_label": "Featured",
        },
        "description": "Secondary JSON payload (#2) defining an alternate Anime Detail sidebar sponsor/ad card.",
        "category": "core",
    },
    "detail_sidebar_ad_default_slot": {
        "value": "primary",
        "description": "Default ad creative displayed on the Anime Detail page ('primary', 'secondary', or 'builtin').",
        "category": "core",
    },
    "community_social_links": {
        "value": [
            {"id": "slot_1", "name": "Discord", "icon": "discord", "url": "https://discord.com", "enabled": True},
            {"id": "slot_2", "name": "X / Twitter", "icon": "x", "url": "https://x.com", "enabled": True},
            {"id": "slot_3", "name": "YouTube", "icon": "youtube", "url": "https://youtube.com", "enabled": True},
            {"id": "slot_4", "name": "Instagram", "icon": "instagram", "url": "https://instagram.com", "enabled": True},
            {"id": "slot_5", "name": "Reddit", "icon": "reddit", "url": "https://reddit.com", "enabled": True},
            {"id": "slot_6", "name": "Telegram", "icon": "telegram", "url": "https://t.me", "enabled": True},
        ],
        "description": "6 configurable social link slots (3x2 grid) displayed in the Anime Detail sidebar and footer.",
        "category": "core",
    },

    "mvp_mode": {
        "value": False,
        "description": "Focus app navigation and detail views on core MVP flows (AniList sync, Search, Schedule, Audio, Continuation).",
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
    "page_goblin_list_enabled": {
        "value": True,
        "description": "Show the Goblin List weekly curated recommendations tab in main navigation.",
        "category": "pages",
    },
    "page_goblin_conspiracy_enabled": {
        "value": True,
        "description": "Show the Goblin Conspiracy puzzle game and gag dossiers tab in main navigation.",
        "category": "pages",
    },
    # Goblin Module Granular Sub-Sections
    "goblin_list_hero_enabled": {
        "value": True,
        "description": "Display the weekly Chief's Spotlight hero card in Goblin List.",
        "category": "goblin_sections",
    },
    "goblin_list_weekly_picks_enabled": {
        "value": True,
        "description": "Display weekly pick, binge trap, and zero-filler recommendation cards in Goblin List.",
        "category": "goblin_sections",
    },
    "goblin_list_hidden_gems_enabled": {
        "value": True,
        "description": "Display hidden gem and midnight chaos picks in Goblin List.",
        "category": "goblin_sections",
    },
    "goblin_list_archives_enabled": {
        "value": True,
        "description": "Allow browsing past weekly drop editions inside Goblin List.",
        "category": "goblin_sections",
    },
    "goblin_conspiracy_game_enabled": {
        "value": True,
        "description": "Enable the interactive Red-Yarn Deduction corkboard puzzle game.",
        "category": "goblin_sections",
    },
    "goblin_conspiracy_daily_challenge_enabled": {
        "value": True,
        "description": "Enable the timed Daily Conspiracy Case spotlight and streak tracker.",
        "category": "goblin_sections",
    },
    "goblin_conspiracy_stories_enabled": {
        "value": True,
        "description": "Display admin-authored intercepted Goblin gag memos and dossiers.",
        "category": "goblin_sections",
    },
    "goblin_conspiracy_reactions_enabled": {
        "value": True,
        "description": "Allow Credible and Tin-Foil reaction voting on Goblin Conspiracy memos.",
        "category": "goblin_sections",
    },

    # Community Granular Feature Flags & Moderation Controls
    "community_hub_subnav_enabled": {
        "value": True,
        "description": "Show unified Community launcher pills for Tournaments, Tier Lists, and Watch Party inside Community Hub.",
        "category": "pages",
    },
    "community_polls_enabled": {
        "value": True,
        "description": "Allow creating and voting on interactive polls inside Community posts.",
        "category": "community",
    },
    "community_comment_likes_enabled": {
        "value": True,
        "description": "Allow liking and upvoting comments on Community posts.",
        "category": "community",
    },
    "community_comment_editing_enabled": {
        "value": True,
        "description": "Allow authors to edit their own comments after posting.",
        "category": "community",
    },
    "community_comment_edit_window_minutes": {
        "value": 15,
        "description": "Time window in minutes during which authors may edit their own comment (0 = unlimited).",
        "category": "community",
    },
    "community_comment_pinning_enabled": {
        "value": True,
        "description": "Allow post authors and moderators to pin standout discussion comments.",
        "category": "community",
    },
    "community_user_blocking_enabled": {
        "value": True,
        "description": "Allow users to mute/block other accounts across Feed, Social, Tier Lists, and Watch Party.",
        "category": "community",
    },
    "community_reporting_enabled": {
        "value": True,
        "description": "Expose in-app reporting shortcuts on Community posts, comments, tier lists, and watch rooms.",
        "category": "community",
    },
    "community_tier_list_social_enabled": {
        "value": True,
        "description": "Enable likes, bookmarks, comments, and Clone/Remix templates on public Tier Lists.",
        "category": "community",
    },
    "community_tier_list_creation_enabled": {
        "value": True,
        "description": "Allow users to publish new Tier Lists in Community (read-only when disabled).",
        "category": "community",
    },
    "community_watch_party_ws_enabled": {
        "value": True,
        "description": "Use real-time WebSocket synchronization for Watch Party playback and chat (falls back to REST polling when disabled).",
        "category": "community",
    },
    "community_watch_party_embeds_enabled": {
        "value": True,
        "description": "Allow optional YouTube companion/trailer playback embeds inside Watch Party rooms.",
        "category": "community",
    },
    "community_gif_chat_enabled": {
        "value": True,
        "description": "Allow attaching animated GIFs and rich Anime cards in Watch Party live chat and post comment replies.",
        "category": "community",
    },
    "community_video_posts_enabled": {
        "value": True,
        "description": "Allow uploading and embedding MP4/WebM videos inside Community social posts and carousels.",
        "category": "community",
    },
    "community_link_previews_enabled": {
        "value": True,
        "description": "Fetch and render Open Graph site preview cards for links shared in Community posts.",
        "category": "community",
    },
    "community_public_profiles_enabled": {
        "value": True,
        "description": "Enable X-style visitable creator public profiles, profile tabs, and follower graphs.",
        "category": "community",
    },
    "community_profile_banners_enabled": {
        "value": True,
        "description": "Allow members to upload and customize 3:1 cover banners on their public profile.",
        "category": "community",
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
    "section_new_episodes_rail_enabled": {
        "value": True,
        "description": "Display recently dropped new episodes rail on Discover and enable the /new-episodes page shortcut.",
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

    # Anime Detail Page Sections (Client App Visibility Toggles)
    "detail_section_trailer_enabled": {
        "value": True,
        "description": "Show Watch Trailer button & video preview card on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_ratings_enabled": {
        "value": True,
        "description": "Show Community Score, External Rating, Taste Match, and 10-point rating bar.",
        "category": "detail_features",
    },
    "detail_section_audio_tracks_enabled": {
        "value": True,
        "description": "Show Spoken Audio / Dub Languages strip on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_specs_enabled": {
        "value": True,
        "description": "Show Key Specs grid, metadata chips, and Genres strip on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_alt_titles_enabled": {
        "value": True,
        "description": "Show Alternative Titles & Synonyms section on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_synopsis_enabled": {
        "value": True,
        "description": "Show Synopsis / Storyline section on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_tags_enabled": {
        "value": True,
        "description": "Show Popular Tags cloud on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_gallery_enabled": {
        "value": True,
        "description": "Show Screenshots & Stills gallery strip on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_streaming_enabled": {
        "value": True,
        "description": "Show Where to Watch streaming platforms section on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_characters_enabled": {
        "value": True,
        "description": "Show Characters & Voice Cast section on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_episode_guide_enabled": {
        "value": True,
        "description": "Show Smart Episode Guide (episodes, canon/filler, stills) on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_staff_enabled": {
        "value": True,
        "description": "Show Production Staff & Studios section on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_recommendations_enabled": {
        "value": True,
        "description": "Show Recommended For You grid on Anime Detail.",
        "category": "detail_features",
    },
    "detail_section_social_links_enabled": {
        "value": True,
        "description": "Show Our Social Links community grid on Anime Detail.",
        "category": "detail_features",
    },

    # Granular Notification Controls & Kill Switches
    "feature_notifications_enabled": {
        "value": True,
        "description": "Master switch for all app notifications, inbox, card bells, and reminder jobs.",
        "category": "notifications",
    },
    "feature_notifications_os_enabled": {
        "value": True,
        "description": "Allow OS/desktop/mobile native notification popups across platforms.",
        "category": "notifications",
    },
    "feature_notifications_card_bell_enabled": {
        "value": True,
        "description": "Display reminder bell buttons on Anime Cards, Airing Schedule, and Detail pages.",
        "category": "notifications",
    },
    "feature_notifications_watchlist_enabled": {
        "value": True,
        "description": "Send episode airing and premiere alerts for users' Watchlist titles.",
        "category": "notifications",
    },
    "feature_notifications_interests_enabled": {
        "value": True,
        "description": "Send personalized anime recommendations matching user taste & interests.",
        "category": "notifications",
    },
    "feature_notifications_posts_enabled": {
        "value": True,
        "description": "Send alerts when official News articles or featured Blog posts are published.",
        "category": "notifications",
    },
    "feature_notifications_schedule_enabled": {
        "value": True,
        "description": "Allow explicit per-anime airing schedule bell reminders.",
        "category": "notifications",
    },
    "notifications_default_lead_minutes": {
        "value": 15,
        "description": "Default reminder lead window in minutes before airing.",
        "category": "notifications",
    },
    "notifications_interest_daily_cap": {
        "value": 2,
        "description": "Maximum interest-match recommendation notifications per user per day.",
        "category": "notifications",
    },
    "notifications_retention_days": {
        "value": 30,
        "description": "Number of days to retain notification history before cleanup.",
        "category": "notifications",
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
            "allow_dev_simulation": True,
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
    "auth_sms_config": {
        "value": {
            "enabled": False,
            "provider": "console",
            "twilio_account_sid": None,
            "twilio_auth_token": None,
            "twilio_from_number": None,
            "webhook_url": None,
            "webhook_secret": None,
            "allow_dev_simulation": True,
            "otp_expire_minutes": 5,
            "otp_resend_cooldown_seconds": 60,
        },
        "description": "SMS OTP gateway provider and 2FA/phone verification delivery settings.",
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
            "anilist_enabled": False,
            "anilist_client_id": None,
            "anilist_client_secret": None,
            "anilist_redirect_uri": None,
        },
        "description": "OAuth 2.0 social identity providers and client credentials.",
        "category": "auth",
    },
    "admin_max_concurrent_sessions": {
        "value": 5,
        "description": "Maximum concurrent active sessions allowed per admin/staff account (1 = strict single login lock, up to 5). Older sessions are revoked on new login.",
        "category": "auth",
    },

    # Runtime Operational & Budget Overrides
    "rate_limit_enabled": {
        "value": bool(settings.RATE_LIMIT_ENABLED),
        "description": "Enforce distributed IP sliding-window API throttling across public and auth routes.",
        "category": "operations",
    },
    "jikan_enabled": {
        "value": bool(settings.JIKAN_ENABLED),
        "description": "Enable secondary Jikan (MyAnimeList) metadata & episode enrichment fallback queries.",
        "category": "operations",
    },
    "sync_airing_hours": {
        "value": int(settings.AIRING_SYNC_HOURS),
        "description": "Interval in hours between scheduled background currently-airing catalog sync passes.",
        "category": "operations",
    },
    "sync_finished_days": {
        "value": int(settings.FINISHED_SYNC_DAYS),
        "description": "Cadence in days before finished/older catalog entries are queued for background re-sync.",
        "category": "operations",
    },
    "max_daily_llm_tokens": {
        "value": int(settings.MAX_DAILY_LLM_TOKENS),
        "description": "Daily financial budget ceiling for Content Studio and AI vibe search token consumption.",
        "category": "operations",
    },
    "max_daily_email_dispatches": {
        "value": int(settings.MAX_DAILY_EMAIL_DISPATCHES),
        "description": "Daily cap for transactional OTP and security email dispatches.",
        "category": "auth",
    },
}

# Settings strictly excluded from the unauthenticated /api/v1/system/flags response.
_PRIVATE_PUBLIC_FLAG_KEYS: Set[str] = {
    "storage_config",
    "auth_email_config",
    "auth_sms_config",
    "auth_oauth_config",
    "redis_config",
    "content_studio_settings",
    "gif_provider_config",
    "discord_webhook_url",
    "telegram_bot_token",
    "telegram_channel_id",
    "admin_max_concurrent_sessions",
    "rate_limit_enabled",
    "jikan_enabled",
    "sync_airing_hours",
    "sync_finished_days",
    "max_daily_llm_tokens",
    "max_daily_email_dispatches",
}

_SENSITIVE_KEY_TOKENS = ("secret", "token", "password", "api_key", "webhook")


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
                selectinload(Anime.audio_tracks),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
                selectinload(Anime.images),
            )
            .execution_options(populate_existing=True)
        )
        res = await db.execute(stmt)
        anime = res.scalar_one_or_none()
        if not anime or anime.is_deleted:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )
        return anime

    @staticmethod
    async def get_dashboard_stats(db: AsyncSession) -> AdminDashboardStats:
        """Get aggregate operational stats for administrative dashboard with singleflight cache."""
        cache_key = "admin:dashboard_stats"
        cached_dict = await cache_service.get_json(cache_key)
        if cached_dict and isinstance(cached_dict, dict):
            try:
                stats = AdminDashboardStats.model_validate(cached_dict)
                stats.in_flight_requests = metrics_registry.in_flight
                return stats
            except Exception:
                pass

        async def _compute_stats() -> dict:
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

            res = AdminDashboardStats(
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
                in_flight_requests=0,
            )
            return res.model_dump(mode="json")

        raw_dict = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=30,
            factory=_compute_stats,
        )
        stats = AdminDashboardStats.model_validate(raw_dict)
        stats.in_flight_requests = metrics_registry.in_flight
        return stats

    @staticmethod
    async def get_analytics_overview(db: AsyncSession) -> AdminAnalyticsOverview:
        """Compute BI time-series, breakdowns, and search gap telemetry with singleflight cache."""
        cache_key = "admin:analytics_overview"

        async def _compute_overview() -> dict:
            stats = await AdminService.get_dashboard_stats(db)
            since = utc_now() - timedelta(days=13)

            # Daily signups (last 14 days, SQL GROUP BY)
            user_day_rows = (
                await db.execute(
                    select(func.date(User.created_at), func.count(User.id))
                    .where(User.created_at >= since)
                    .group_by(func.date(User.created_at))
                )
            ).all()
            signup_buckets: Dict[str, int] = defaultdict(int)
            for raw_date, cnt in user_day_rows:
                if raw_date is not None:
                    label = raw_date.strftime("%m-%d") if hasattr(raw_date, "strftime") else str(raw_date)[-5:]
                    signup_buckets[label] += int(cnt)

            # Daily ratings (last 14 days, SQL GROUP BY)
            rating_day_rows = (
                await db.execute(
                    select(func.date(AnimeRating.created_at), func.count(AnimeRating.id))
                    .where(AnimeRating.created_at >= since)
                    .group_by(func.date(AnimeRating.created_at))
                )
            ).all()
            rating_buckets: Dict[str, int] = defaultdict(int)
            for raw_date, cnt in rating_day_rows:
                if raw_date is not None:
                    label = raw_date.strftime("%m-%d") if hasattr(raw_date, "strftime") else str(raw_date)[-5:]
                    rating_buckets[label] += int(cnt)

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

            overview_obj = AdminAnalyticsOverview(
                stats=stats,
                daily_signups=daily_signups,
                daily_ratings=daily_ratings,
                format_breakdown=format_breakdown,
                top_genres=top_genres,
                zero_result_searches=zero_result_searches,
            )
            return overview_obj.model_dump(mode="json")

        raw_dict = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=60,
            factory=_compute_overview,
        )
        res = AdminAnalyticsOverview.model_validate(raw_dict)
        res.stats.in_flight_requests = metrics_registry.in_flight
        return res

    @staticmethod
    async def list_genres(db: AsyncSession) -> List[GenreCountItem]:
        """Return distinct genres present in non-deleted local catalog anime sorted by count."""
        stmt = (
            select(AnimeGenre.genre, func.count(func.distinct(AnimeGenre.anime_id)).label("count"))
            .join(Anime, Anime.id == AnimeGenre.anime_id)
            .where(Anime.is_deleted.is_(False))
            .group_by(AnimeGenre.genre)
            .order_by(desc("count"), asc(AnimeGenre.genre))
        )
        rows = (await db.execute(stmt)).all()
        return [GenreCountItem(genre=row[0], count=int(row[1])) for row in rows if row[0]]

    async def list_anime(
        db: AsyncSession,
        *,
        q: Optional[str] = None,
        filter_by: str = "all",
        genre: Optional[str] = None,
        sort_by: str = "updated",
        page: int = 1,
        per_page: int = 20,
    ) -> AdminAnimePagination:
        stmt = select(Anime).options(selectinload(Anime.genres))
        count_stmt = select(func.count(Anime.id))

        conditions = []
        if q and q.strip():
            term = f"%{escape_like(q.strip())}%"
            cond = or_(
                Anime.title_romaji.ilike(term, escape="\\"),
                Anime.title_english.ilike(term, escape="\\"),
                Anime.title_native.ilike(term, escape="\\"),
            )
            conditions.append(cond)

        if filter_by == "trash":
            conditions.append(Anime.is_deleted.is_(True))
        else:
            conditions.append(Anime.is_deleted.is_(False))
            if filter_by == "trending":
                conditions.append(Anime.trending.is_not(None))
                conditions.append(Anime.trending > 0)
            elif filter_by == "custom":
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

        if genre and genre.strip():
            genre_subq = select(AnimeGenre.anime_id).where(
                func.lower(AnimeGenre.genre) == genre.strip().lower()
            )
            conditions.append(Anime.id.in_(genre_subq))

        for c in conditions:
            stmt = stmt.where(c)
            count_stmt = count_stmt.where(c)

        total = (await db.execute(count_stmt)).scalar_one()

        if sort_by in ("trending_desc", "trending"):
            stmt = stmt.order_by(nullslast(desc(Anime.trending)), nullslast(desc(Anime.popularity)), desc(Anime.id))
        elif sort_by in ("score_desc", "score"):
            stmt = stmt.order_by(nullslast(desc(Anime.avg_score)), desc(Anime.id))
        elif sort_by in ("score_asc",):
            stmt = stmt.order_by(nullslast(asc(Anime.avg_score)), asc(Anime.id))
        elif sort_by in ("popularity_desc", "popularity"):
            stmt = stmt.order_by(nullslast(desc(Anime.popularity)), desc(Anime.id))
        elif sort_by in ("popularity_asc",):
            stmt = stmt.order_by(nullslast(asc(Anime.popularity)), asc(Anime.id))
        elif sort_by in ("year_desc", "year"):
            stmt = stmt.order_by(nullslast(desc(Anime.season_year)), nullslast(desc(Anime.start_date)), desc(Anime.id))
        elif sort_by in ("year_asc",):
            stmt = stmt.order_by(nullslast(asc(Anime.season_year)), nullslast(asc(Anime.start_date)), asc(Anime.id))
        elif sort_by in ("title_asc", "title"):
            stmt = stmt.order_by(asc(func.lower(func.coalesce(Anime.title_english, Anime.title_romaji))), desc(Anime.id))
        elif sort_by in ("title_desc",):
            stmt = stmt.order_by(desc(func.lower(func.coalesce(Anime.title_english, Anime.title_romaji))), desc(Anime.id))
        elif sort_by in ("updated_asc",):
            stmt = stmt.order_by(nullslast(asc(Anime.updated_at)), asc(Anime.id))
        elif filter_by == "trending":
            stmt = stmt.order_by(nullslast(desc(Anime.trending)), nullslast(desc(Anime.popularity)), desc(Anime.id))
        else:
            stmt = stmt.order_by(nullslast(desc(Anime.updated_at)), desc(Anime.id))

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
                is_deleted=bool(a.is_deleted),
                deleted_at=a.deleted_at,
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
    async def invalidate_anime_caches(
        db: AsyncSession,
        anime_id: int,
        anilist_id: Optional[int] = None,
    ) -> None:
        """Clear all backend detail/list/search/schedule caches for a mutated anime and bump sync_version."""
        keys = [
            f"detail:{anime_id}",
            f"episodes:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
            "admin:dashboard_stats",
        ]
        if anilist_id is not None:
            keys.append(f"detail:al:{anilist_id}")
        await cache_service.delete(*keys)
        await cache_service.delete_prefix(f"anime:detail:{anime_id}")
        await cache_service.delete_prefix("search:")
        await cache_service.delete_prefix("catalog:discover_bundle:")
        await cache_service.delete_prefix("catalog:featured:")
        from app.services.search_service import SearchService
        from app.services.upcoming_schedule_service import UpcomingScheduleService

        SearchService.invalidate_title_corpus()
        await UpcomingScheduleService.invalidate_caches()
        await SyncVersionService.bump_domains(db, ["catalog"])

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

        synonyms_clean = [s.strip() for s in (data.synonyms or []) if isinstance(s, str) and s.strip()]
        synonyms_payload = json.dumps(list(dict.fromkeys(synonyms_clean))) if synonyms_clean else None
        staff_payload = json.dumps(data.staff) if data.staff else None
        themes_payload = None
        if data.themes and (data.themes.openings or data.themes.endings):
            themes_payload = json.dumps(data.themes.model_dump())

        next_airing_payload = None
        if data.next_airing_at is not None or data.next_airing_episode is not None:
            ep_val = data.next_airing_episode or 1
            air_val = data.next_airing_at or 0
            now_ts = int(utc_now().timestamp())
            next_airing_payload = json.dumps(
                {
                    "episode": ep_val,
                    "airingAt": air_val,
                    "timeUntilAiring": max(0, air_val - now_ts) if air_val else 0,
                }
            )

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
            popularity=data.popularity,
            trending=data.trending,
            imdb_id=data.imdb_id,
            imdb_rating=data.imdb_rating,
            imdb_votes=data.imdb_votes,
            age_rating=data.age_rating,
            age_rating_guide=data.age_rating_guide,
            country_of_origin=data.country_of_origin,
            original_source=data.original_source,
            broadcast_day=data.broadcast_day,
            broadcast_time=data.broadcast_time,
            trailer_url=data.trailer_url,
            trailer_site=data.trailer_site,
            trailer_thumbnail=data.trailer_thumbnail,
            synonyms_json=synonyms_payload,
            staff_json=staff_payload,
            themes_json=themes_payload,
            next_airing_episode_json=next_airing_payload,
            manga_source_type=data.manga_source_type,
            manga_start_chapter=data.manga_start_chapter,
            manga_start_volume=data.manga_start_volume,
            manga_adapted_range=data.manga_adapted_range,
            manga_adaptation_notes=data.manga_adaptation_notes,
            manga_skipped_notes=data.manga_skipped_notes,
            manga_read_url=data.manga_read_url,
            manga_source_anilist_id=data.manga_source_anilist_id,
            manga_verification_source=data.manga_verification_source,
            relations_json=relations_payload,
            source="custom",
            is_custom=True,
            fetched_at=utc_now(),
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

        for tr in data.audio_tracks or []:
            lang = tr.language.strip()
            if not lang:
                continue
            db.add(
                AnimeAudioTrack(
                    anime_id=anime.id,
                    language=lang,
                    dub_status=tr.dub_status,
                    platform=tr.platform.strip(),
                    verified_source="admin",
                )
            )

        from app.services.audio_streaming_service import _FREE_AD_SUPPORTED_SITES

        for link_item in data.streaming_links or []:
            site_clean = link_item.site.strip()
            if not site_clean or not link_item.url.strip():
                continue
            is_free = (
                link_item.is_free_with_ads
                if link_item.is_free_with_ads is not None
                else (site_clean.lower() in _FREE_AD_SUPPORTED_SITES)
            )
            audio_csv = (
                ",".join(
                    dict.fromkeys(l.strip() for l in link_item.audio_languages if l and l.strip())
                )
                or None
            )
            db.add(
                StreamingLink(
                    anime_id=anime.id,
                    site=site_clean,
                    url=link_item.url.strip(),
                    icon_url=link_item.icon_url,
                    color=link_item.color,
                    type=link_item.type,
                    region_codes=(link_item.region_codes or "").strip() or None,
                    is_free_with_ads=is_free,
                    audio_languages_csv=audio_csv,
                )
            )

        for shot_url in dict.fromkeys(s.strip() for s in (data.screenshots or []) if s and s.strip()):
            db.add(
                AnimeImage(
                    anime_id=anime.id,
                    image_url=shot_url,
                    image_type="screenshot",
                    source="admin",
                    is_custom=True,
                )
            )

        if data.next_airing_at is not None and data.next_airing_at > 0:
            db.add(
                AiringScheduleEntry(
                    anime_id=anime.id,
                    anilist_id=anime.anilist_id,
                    episode=data.next_airing_episode or 1,
                    airing_at=data.next_airing_at,
                    is_custom_override=True,
                    source="admin",
                    synced_at=utc_now(),
                )
            )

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
        await AdminService.invalidate_anime_caches(db, anime.id, anime.anilist_id)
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
            "trending",
            "imdb_id",
            "imdb_rating",
            "imdb_votes",
            "age_rating",
            "age_rating_guide",
            "country_of_origin",
            "original_source",
            "broadcast_day",
            "broadcast_time",
            "trailer_url",
            "trailer_site",
            "trailer_thumbnail",
            "manga_source_type",
            "manga_start_chapter",
            "manga_start_volume",
            "manga_adapted_range",
            "manga_adaptation_notes",
            "manga_skipped_notes",
            "manga_read_url",
            "manga_source_anilist_id",
            "manga_verification_source",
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

        if "synonyms" in payload:
            syns = payload["synonyms"] or []
            clean_syns = list(dict.fromkeys(s.strip() for s in syns if isinstance(s, str) and s.strip()))
            new_syns_json = json.dumps(clean_syns) if clean_syns else None
            diff["synonyms"] = {"before": anime.synonyms_json, "after": new_syns_json}
            anime.synonyms_json = new_syns_json

        if "staff" in payload:
            staff_items = payload["staff"] or []
            new_staff_json = json.dumps(staff_items) if staff_items else None
            diff["staff"] = {"before": anime.staff_json, "after": new_staff_json}
            anime.staff_json = new_staff_json

        if "themes" in payload:
            raw_themes = payload["themes"]
            if raw_themes and (raw_themes.get("openings") or raw_themes.get("endings")):
                new_themes_json = json.dumps(raw_themes)
            else:
                new_themes_json = None
            diff["themes"] = {"before": anime.themes_json, "after": new_themes_json}
            anime.themes_json = new_themes_json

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

        if payload.get("clear_next_airing"):
            anime.next_airing_episode_json = None
            diff["next_airing_episode"] = {"before": "set", "after": None}
        elif "next_airing_episode" in payload or "next_airing_at" in payload:
            cur_ep, cur_at = 1, 0
            if anime.next_airing_episode_json:
                try:
                    cur_obj = json.loads(anime.next_airing_episode_json)
                    cur_ep = int(cur_obj.get("episode") or 1)
                    cur_at = int(cur_obj.get("airingAt") or cur_obj.get("airing_at") or 0)
                except Exception:
                    pass
            new_ep = payload.get("next_airing_episode") or cur_ep
            new_at = payload["next_airing_at"] if payload.get("next_airing_at") is not None else cur_at
            now_ts = int(utc_now().timestamp())
            anime.next_airing_episode_json = json.dumps(
                {
                    "episode": new_ep,
                    "airingAt": new_at,
                    "timeUntilAiring": max(0, new_at - now_ts) if new_at else 0,
                }
            )
            diff["next_airing_episode"] = {"episode": new_ep, "airing_at": new_at}
            if new_at > 0:
                existing_slot = (
                    await db.execute(
                        select(AiringScheduleEntry).where(
                            AiringScheduleEntry.anime_id == anime_id,
                            AiringScheduleEntry.episode == new_ep,
                        )
                    )
                ).scalar_one_or_none()
                if existing_slot:
                    existing_slot.airing_at = new_at
                    existing_slot.is_custom_override = True
                    existing_slot.source = "admin"
                    existing_slot.synced_at = utc_now()
                else:
                    db.add(
                        AiringScheduleEntry(
                            anime_id=anime_id,
                            anilist_id=anime.anilist_id,
                            episode=new_ep,
                            airing_at=new_at,
                            is_custom_override=True,
                            source="admin",
                            synced_at=utc_now(),
                        )
                    )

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
        await AdminService.invalidate_anime_caches(db, anime_id, anime.anilist_id)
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
        """Remove a franchise relation by its array index (Admin or Super Admin only)."""
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting franchise relations requires Admin or Super Admin role",
            )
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
        from app.services.upcoming_schedule_service import UpcomingScheduleService

        await UpcomingScheduleService.invalidate_caches()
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
                api_data = await anilist_client.get_anime_by_id(aid, priority=RequestPriority.ADMIN)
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
                api_data = await anilist_client.get_anime_by_id(anime.anilist_id, priority=RequestPriority.ADMIN)
                if api_data:
                    await AnimeService.upsert_from_anilist(db, api_data)
                    repaired += 1
                else:
                    # Update fetched_at so invalid/404 dummy records don't get selected repeatedly
                    anime.fetched_at = utc_now()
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
        """Soft-delete an anime entry to trash (Admin or Super Admin only)."""
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting anime records requires Admin or Super Admin role",
            )
        stmt = select(Anime).where(Anime.id == anime_id)
        anime = (await db.execute(stmt)).scalar_one_or_none()
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )
        title = anime.title_romaji
        anime.is_deleted = True
        anime.deleted_at = utc_now()
        anime.deleted_by_id = actor.id if actor else None
        await db.commit()

        await cache_service.delete(
            f"detail:{anime_id}",
            f"episodes:{anime_id}",
            f"anime_ext:{anime_id}",
            f"anime_refresh_cd:{anime_id}",
            "admin:dashboard_stats",
        )
        from app.services.search_service import SearchService

        SearchService.invalidate_title_corpus()
        await cache_service.delete_prefix(f"anime:detail:{anime_id}")
        await cache_service.delete_prefix("search:")
        await SyncVersionService.bump_domains(db, ["catalog"])

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.soft_delete",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Soft-deleted anime #{anime_id} ({title}) to trash",
            ip_address=ip_address,
        )

    @staticmethod
    async def restore_anime(
        db: AsyncSession,
        anime_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> AdminAnimeRow:
        """Restore a soft-deleted anime record back to active catalog."""
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Restoring anime records requires Admin or Super Admin role",
            )
        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(Anime.id == anime_id)
        )
        anime = (await db.execute(stmt)).scalar_one_or_none()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        anime.is_deleted = False
        anime.deleted_at = None
        anime.deleted_by_id = None
        await db.commit()
        await db.refresh(anime)

        from app.services.search_service import SearchService

        SearchService.invalidate_title_corpus()
        await cache_service.delete(
            f"detail:{anime_id}",
            f"episodes:{anime_id}",
            f"anime_ext:{anime_id}",
            "admin:dashboard_stats",
        )
        await cache_service.delete_prefix(f"anime:detail:{anime_id}")
        await cache_service.delete_prefix("search:")
        await SyncVersionService.bump_domains(db, ["catalog"])

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="anime.restore",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Restored anime #{anime_id} ({anime.title_romaji}) from trash",
            ip_address=ip_address,
        )
        return AdminAnimeRow(
            id=anime.id,
            anilist_id=anime.anilist_id,
            mal_id=anime.mal_id,
            title_romaji=anime.title_romaji,
            title_english=anime.title_english,
            cover_image_large=anime.cover_image_large,
            banner_image=anime.banner_image,
            status=anime.status,
            format=anime.format,
            episodes=anime.episodes,
            season_year=anime.season_year,
            avg_score=anime.avg_score,
            popularity=anime.popularity,
            source=anime.source,
            is_custom=anime.is_custom,
            is_deleted=anime.is_deleted,
            deleted_at=anime.deleted_at,
            genres=[g.genre for g in anime.genres],
            updated_at=anime.updated_at,
        )

    @staticmethod
    async def bulk_delete_anime(
        db: AsyncSession,
        anime_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        """Soft-delete multiple anime records in one transaction to trash (Admin or Super Admin only)."""
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Bulk deleting anime records requires Admin or Super Admin role",
            )
        unique_ids = list(dict.fromkeys(anime_ids))
        targets = (
            await db.execute(select(Anime).where(Anime.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        now = utc_now()
        for anime in targets:
            deleted_ids.append(anime.id)
            anime.is_deleted = True
            anime.deleted_at = now
            anime.deleted_by_id = actor.id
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
        raw_ct = (data.canon_type or "").strip().lower() or None
        resolved_recap = bool(data.is_recap) or raw_ct == "recap"
        resolved_filler = bool(data.is_filler) or raw_ct == "filler"
        if not raw_ct:
            raw_ct = "recap" if resolved_recap else ("filler" if resolved_filler else "canon")

        stmt = select(Episode).where(
            Episode.anime_id == anime_id, Episode.number == data.number
        )
        ep = (await db.execute(stmt)).scalar_one_or_none()
        if ep:
            ep.title = data.title
            ep.air_date = data.air_date
            ep.is_filler = resolved_filler
            ep.is_recap = resolved_recap
            ep.canon_type = raw_ct
            ep.synopsis = data.synopsis
            ep.thumbnail_url = data.thumbnail_url
        else:
            ep = Episode(
                anime_id=anime_id,
                number=data.number,
                title=data.title,
                air_date=data.air_date,
                is_filler=resolved_filler,
                is_recap=resolved_recap,
                canon_type=raw_ct,
                synopsis=data.synopsis,
                thumbnail_url=data.thumbnail_url,
            )
            db.add(ep)
        await db.commit()
        await db.refresh(ep)
        await AdminService.invalidate_anime_caches(db, anime_id)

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
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting episodes requires Admin or Super Admin role",
            )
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
        await AdminService.invalidate_anime_caches(db, anime_id)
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
        from app.services.audio_streaming_service import _FREE_AD_SUPPORTED_SITES

        await AdminService._reload_anime(db, anime_id)
        site_clean = data.site.strip()
        is_free = (
            data.is_free_with_ads
            if data.is_free_with_ads is not None
            else (site_clean.lower() in _FREE_AD_SUPPORTED_SITES)
        )
        audio_csv = (
            ",".join(
                dict.fromkeys(l.strip() for l in data.audio_languages if l and l.strip())
            )
            or None
        )
        link = StreamingLink(
            anime_id=anime_id,
            site=site_clean,
            url=data.url.strip(),
            color=data.color,
            type=data.type,
            region_codes=(data.region_codes or "").strip() or None,
            is_free_with_ads=is_free,
            audio_languages_csv=audio_csv,
        )
        db.add(link)
        await db.commit()
        await db.refresh(link)
        await AdminService.invalidate_anime_caches(db, anime_id)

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
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting streaming links requires Admin or Super Admin role",
            )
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
        await AdminService.invalidate_anime_caches(db, anime_id)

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
        await AdminService.invalidate_anime_caches(db, anime_id)
        return image

    @staticmethod
    async def delete_anime_image(
        db: AsyncSession,
        anime_id: int,
        image_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting anime images requires Admin or Super Admin role",
            )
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
        db.expire_all()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="image.delete",
            target_type="anime_image",
            target_id=str(image_id),
            summary=f"Removed image #{image_id} ({img_url[:60]}) from anime #{anime_id}",
            ip_address=ip_address,
        )
        await AdminService.invalidate_anime_caches(db, anime_id)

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
            term = f"%{escape_like(q.strip())}%"
            cond = or_(
                User.username.ilike(term, escape="\\"),
                User.email.ilike(term, escape="\\"),
            )
            stmt = stmt.where(cond)
            count_stmt = count_stmt.where(cond)
        if role and role != "all":
            if role == "staff":
                staff_roles = ["super_admin", "admin", "moderator", "catalog_editor", "analyst"]
                stmt = stmt.where(User.role.in_(staff_roles))
                count_stmt = count_stmt.where(User.role.in_(staff_roles))
            elif role == "regular":
                stmt = stmt.where(User.role == "user")
                count_stmt = count_stmt.where(User.role == "user")
            else:
                stmt = stmt.where(User.role == role)
                count_stmt = count_stmt.where(User.role == role)

        total = (await db.execute(count_stmt)).scalar_one()

        staff_roles = ["super_admin", "admin", "moderator", "catalog_editor", "analyst"]
        staff_count = (
            await db.execute(select(func.count(User.id)).where(User.role.in_(staff_roles)))
        ).scalar_one()
        regular_count = (
            await db.execute(select(func.count(User.id)).where(User.role == "user"))
        ).scalar_one()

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
            staff_count=staff_count,
            regular_count=regular_count,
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
            is_pro=bool(getattr(user, "is_pro", False)),
            is_active=user.is_active,
            is_verified=user.is_verified,
            permissions=user.permissions,
            has_custom_permissions=user.custom_permissions_json is not None,
            watchlist_count=watchlist_count,
            ratings_count=ratings_count,
            is_two_factor_enabled=bool(getattr(user, "is_two_factor_enabled", False)),
            country_code=getattr(user, "country_code", None),
            created_at=user.created_at,
        )

    @staticmethod
    async def create_user(
        db: AsyncSession,
        data: AdminUserCreateRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AdminUserItem:
        # SEC-01: Vertical privilege escalation prevention
        if data.role == "super_admin" and actor.role != "super_admin":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only super administrators can create super administrator accounts",
            )
        if actor.role != "super_admin" and ROLE_RANK.get(data.role, 0) >= ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot create an account with equal or higher role privileges than your own",
            )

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

        if data.permissions is not None:
            invalid_keys = [p for p in data.permissions if p not in VALID_PERMISSION_SET]
            if invalid_keys:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Invalid permission keys: {', '.join(invalid_keys)}",
                )

        normalized_perms = normalize_permissions(data.permissions)
        # SEC-02: Prevent delegating permissions the actor does not hold
        if actor.role != "super_admin" and normalized_perms:
            actor_perms = set(actor.permissions)
            if not set(normalized_perms).issubset(actor_perms):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Cannot assign permissions that your own account does not possess",
                )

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

        if permissions is not None:
            invalid_keys = [p for p in permissions if p not in VALID_PERMISSION_SET]
            if invalid_keys:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Invalid permission keys: {', '.join(invalid_keys)}",
                )

        before = user.permissions
        normalized = normalize_permissions(permissions)
        # SEC-02: Prevent delegating permissions the actor does not hold
        if actor.role != "super_admin" and normalized:
            actor_perms = set(actor.permissions)
            if not set(normalized).issubset(actor_perms):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Cannot grant permissions that your own account does not possess",
                )

        user.custom_permissions_json = json.dumps(normalized) if normalized is not None else None
        await db.commit()
        await db.refresh(user)

        # SEC-04: Authorization cache eviction
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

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
        if action == "delete" and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting user accounts requires Admin or Super Admin role",
            )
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
            # SEC-03: Enforce role rank hierarchy
            if actor.role != "super_admin" and ROLE_RANK.get(target.role, 0) >= ROLE_RANK.get(actor.role, 0):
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
        # SEC-04: Evict auth cache for all affected users
        from app.dependencies import invalidate_user_auth_cache
        for uid in affected:
            await invalidate_user_auth_cache(uid)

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
        if actor.role != "super_admin" and ROLE_RANK.get(new_role, 0) >= ROLE_RANK.get(actor.role, 0):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot assign a role equal to or higher than your own",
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

        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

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

        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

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
            term = f"%{escape_like(q.strip())}%"
            cond = or_(
                User.username.ilike(term, escape="\\"),
                Anime.title_romaji.ilike(term, escape="\\"),
                Anime.title_english.ilike(term, escape="\\"),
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
        db: AsyncSession,
        surface: Optional[str] = None,
        include_deleted: bool = False,
    ) -> List[EditorialCurationItem]:
        stmt = (
            select(EditorialCuration, Anime)
            .join(Anime, EditorialCuration.anime_id == Anime.id)
        )
        if not include_deleted:
            stmt = stmt.where(EditorialCuration.is_deleted.is_(False))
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
                is_deleted=bool(c.is_deleted),
                updated_at=c.updated_at,
            )
            for c, a in rows
        ]

    @staticmethod
    async def _invalidate_curation_caches(db: AsyncSession) -> None:
        try:
            await cache_service.delete_prefix("catalog:featured:")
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
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Deleting curations requires Admin or Super Admin role",
            )
        c = (
            await db.execute(
                select(EditorialCuration).where(EditorialCuration.id == curation_id)
            )
        ).scalar_one_or_none()
        if not c:
            raise HTTPException(status_code=404, detail="Curation not found")
        info = f"{c.surface}:{c.slot_key} anime #{c.anime_id}"
        c.is_deleted = True
        c.is_active = False
        c.deleted_at = utc_now()
        c.deleted_by_id = actor.id
        await db.commit()

        await AdminService._invalidate_curation_caches(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.soft_delete",
            target_type="curation",
            target_id=str(curation_id),
            summary=f"Soft-deleted curation #{curation_id} ({info})",
            ip_address=ip_address,
        )

    @staticmethod
    async def restore_curation(
        db: AsyncSession,
        curation_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> EditorialCurationItem:
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Restoring curations requires Admin or Super Admin role",
            )
        c = (
            await db.execute(
                select(EditorialCuration).where(EditorialCuration.id == curation_id)
            )
        ).scalar_one_or_none()
        if not c:
            raise HTTPException(status_code=404, detail="Curation not found")

        c.is_deleted = False
        c.is_active = True
        c.deleted_at = None
        c.deleted_by_id = None
        await db.commit()
        await db.refresh(c)
        await AdminService._invalidate_curation_caches(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="curation.restore",
            target_type="curation",
            target_id=str(curation_id),
            summary=f"Restored curation #{curation_id} ({c.surface}:{c.slot_key})",
            ip_address=ip_address,
        )
        return await AdminService._to_curation_item(db, c)

    @staticmethod
    async def bulk_delete_curations(
        db: AsyncSession,
        curation_ids: List[int],
        actor: User,
        ip_address: Optional[str] = None,
    ) -> BulkDeleteResponse:
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Bulk deleting curations requires Admin or Super Admin role",
            )
        unique_ids = list(dict.fromkeys(curation_ids))
        targets = (
            await db.execute(select(EditorialCuration).where(EditorialCuration.id.in_(unique_ids)))
        ).scalars().all()
        deleted_ids: List[int] = []
        now = utc_now()
        for item in targets:
            deleted_ids.append(item.id)
            item.is_deleted = True
            item.is_active = False
            item.deleted_at = now
            item.deleted_by_id = actor.id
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
            act_like = f"%{escape_like(action.strip())}%"
            stmt = stmt.where(AdminAuditLog.action.ilike(act_like, escape="\\"))
            count_stmt = count_stmt.where(AdminAuditLog.action.ilike(act_like, escape="\\"))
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
    async def list_settings(
        db: AsyncSession,
        *,
        redact_secrets: bool = True,
    ) -> List[SystemSettingItem]:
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
            AdminService._apply_runtime_setting(s.key, val)
            if redact_secrets:
                val = _redact_setting_value(s.key, val)
            cat = DEFAULT_SYSTEM_SETTINGS.get(s.key, {}).get("category", "core")
            result.append(
                SystemSettingItem(
                    key=s.key,
                    value=val,
                    description=s.description,
                    category=cat,
                    updated_by=s.updated_by,
                    updated_at=ensure_utc(s.updated_at) or utc_now(),
                )
            )
        return result

    @staticmethod
    async def _invalidate_catalog_and_flags(db: AsyncSession) -> None:
        """Invalidate cached discover bundles and public flags and bump catalog sync version."""
        try:
            await cache_service.delete_prefix("catalog:")
            await cache_service.delete_prefix("goblin:")
            await cache_service.delete("system:flags")
            await cache_service.delete("sys:maintenance_mode")
            await SyncVersionService.bump_domains(db, ["catalog"], commit=True)
        except Exception:
            pass

    @staticmethod
    def _apply_runtime_setting(key: str, val: Any) -> None:
        """Apply operational DB overrides cleanly onto runtime config and scheduler."""
        try:
            if key == "rate_limit_enabled" and isinstance(val, bool):
                settings.RATE_LIMIT_ENABLED = val
            elif key == "jikan_enabled" and isinstance(val, bool):
                settings.JIKAN_ENABLED = val
            elif key == "sync_airing_hours" and isinstance(val, int) and not isinstance(val, bool) and val >= 1:
                settings.AIRING_SYNC_HOURS = val
                from app.services.sync.scheduler import reschedule_airing_sync_job

                reschedule_airing_sync_job(val)
            elif key == "sync_finished_days" and isinstance(val, int) and not isinstance(val, bool) and val >= 1:
                settings.FINISHED_SYNC_DAYS = val
            elif key == "max_daily_llm_tokens" and isinstance(val, int) and not isinstance(val, bool) and val >= 1:
                settings.MAX_DAILY_LLM_TOKENS = val
            elif key == "max_daily_email_dispatches" and isinstance(val, int) and not isinstance(val, bool) and val >= 1:
                settings.MAX_DAILY_EMAIL_DISPATCHES = val
        except Exception:
            pass

    @staticmethod
    def _is_private_setting_key(key: str) -> bool:
        if key in _PRIVATE_PUBLIC_FLAG_KEYS:
            return True
        low = key.lower()
        return any(tok in low for tok in _SENSITIVE_KEY_TOKENS)

    @staticmethod
    async def get_public_flags(db: AsyncSession) -> PublicFeatureFlagsResponse:
        settings_list = await AdminService.list_settings(db)
        flags: Dict[str, Any] = {}
        latest_update: Optional[datetime] = None
        for s in settings_list:
            if AdminService._is_private_setting_key(s.key):
                continue
            flags[s.key] = s.value
            if s.updated_at:
                s_updated = ensure_utc(s.updated_at)
                if latest_update is None or s_updated > latest_update:
                    latest_update = s_updated
        if latest_update is None:
            latest_update = utc_now()
        return PublicFeatureFlagsResponse(flags=flags, updated_at=latest_update)

    @staticmethod
    def _validate_setting_value(key: str, val: Any) -> None:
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
                min_allowed = 0 if key == "community_comment_edit_window_minutes" else 1
                if isinstance(val, bool) or not isinstance(val, int) or val < min_allowed:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail=(
                            f"Setting '{key}' requires a non-negative integer value"
                            if min_allowed == 0
                            else f"Setting '{key}' requires a positive integer value"
                        ),
                    )

    @staticmethod
    def _normalize_and_encrypt_setting(key: str, raw_value: Any) -> tuple[Any, Any]:
        """Validate, normalize, and encrypt secret settings consistently across single and bulk writes."""
        AdminService._validate_setting_value(key, raw_value)
        normalized = raw_value

        if key == "community_social_links":
            from urllib.parse import urlparse

            if not isinstance(normalized, list) or len(normalized) > 6:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="community_social_links must be a list of up to 6 link objects",
                )
            sanitized_links = []
            for idx, item in enumerate(normalized):
                if not isinstance(item, dict):
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="Each social link entry must be an object",
                    )
                url_val = str(item.get("url") or "").strip()
                if url_val:
                    parsed_u = urlparse(url_val)
                    if parsed_u.scheme.lower() not in {"http", "https"} or not parsed_u.netloc:
                        raise HTTPException(
                            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                            detail=f"Social link #{idx + 1} URL must use http:// or https://",
                        )
                sanitized_links.append({
                    "id": str(item.get("id") or f"slot_{idx + 1}")[:32],
                    "name": str(item.get("name") or f"Social {idx + 1}").strip()[:40],
                    "icon": str(item.get("icon") or "globe").strip()[:32],
                    "url": url_val,
                    "enabled": bool(item.get("enabled", True)),
                })
            normalized = sanitized_links

        if key in (
            "detail_sidebar_ad_payload",
            "detail_sidebar_ad_secondary_payload",
            "launch_ad_payload",
        ) and isinstance(normalized, dict):
            from urllib.parse import urlparse

            for url_field in ("image_url", "action_url"):
                u_val = str(normalized.get(url_field) or "").strip()
                if u_val:
                    parsed_u = urlparse(u_val)
                    if parsed_u.scheme.lower() not in {"http", "https"} or not parsed_u.netloc:
                        raise HTTPException(
                            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                            detail=f"{url_field} must use http:// or https://",
                        )

        if key == "detail_sidebar_ad_default_slot":
            slot_val = str(normalized or "").strip().lower()
            if slot_val not in {"primary", "secondary", "builtin"}:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="detail_sidebar_ad_default_slot must be 'primary', 'secondary', or 'builtin'",
                )
            normalized = slot_val

        persisted = normalized
        if key in ("discord_webhook_url", "telegram_bot_token") and isinstance(normalized, str) and normalized.strip():
            persisted = encrypt_setting_secret(normalized.strip())
        return normalized, persisted

    @staticmethod
    async def update_setting(
        db: AsyncSession,
        key: str,
        data: SystemSettingUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> SystemSettingItem:
        normalized_val, persisted_val = AdminService._normalize_and_encrypt_setting(key, data.value)
        data.value = normalized_val

        setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == key))
        ).scalar_one_or_none()
        old_val = json.loads(setting.value_json) if setting else None
        if setting:
            setting.value_json = json.dumps(persisted_val)
            if data.description is not None:
                setting.description = data.description
            setting.updated_by = actor.username
        else:
            setting = SystemSetting(
                key=key,
                value_json=json.dumps(persisted_val),
                description=data.description,
                updated_by=actor.username,
            )
            db.add(setting)
        await db.commit()
        await db.refresh(setting)

        if not key.startswith("sync_meta:"):
            AdminService._apply_runtime_setting(key, normalized_val)
            await AdminService._invalidate_catalog_and_flags(db)

        redacted_old = _redact_setting_value(key, old_val)
        redacted_new = _redact_setting_value(key, normalized_val)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="setting.update",
            target_type="setting",
            target_id=key,
            summary=f"Updated setting '{key}'",
            changes={"before": redacted_old, "after": redacted_new},
            ip_address=ip_address,
        )
        cat = DEFAULT_SYSTEM_SETTINGS.get(setting.key, {}).get("category", "core")
        return SystemSettingItem(
            key=setting.key,
            value=redacted_new,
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

        # Pre-validate, normalize, and encrypt all settings identically to update_setting
        prepared: Dict[str, tuple[Any, Any]] = {}
        for key, val in updates.items():
            prepared[key] = AdminService._normalize_and_encrypt_setting(key, val)

        rows = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key.in_(list(updates.keys())))
            )
        ).scalars().all()
        existing = {r.key: r for r in rows}

        redacted_before: Dict[str, Any] = {}
        redacted_after: Dict[str, Any] = {}
        for key, (norm_val, persisted_val) in prepared.items():
            s = existing.get(key)
            if s:
                try:
                    raw_old = json.loads(s.value_json)
                except Exception:
                    raw_old = s.value_json
                redacted_before[key] = _redact_setting_value(key, raw_old)
                s.value_json = json.dumps(persisted_val)
                s.updated_by = actor.username
            else:
                desc = DEFAULT_SYSTEM_SETTINGS.get(key, {}).get("description")
                s = SystemSetting(
                    key=key,
                    value_json=json.dumps(persisted_val),
                    description=desc,
                    updated_by=actor.username,
                )
                db.add(s)
                redacted_before[key] = None
            redacted_after[key] = _redact_setting_value(key, norm_val)

        await db.commit()

        for key, (norm_val, _) in prepared.items():
            if not key.startswith("sync_meta:"):
                AdminService._apply_runtime_setting(key, norm_val)
        if any(not k.startswith("sync_meta:") for k in prepared):
            await AdminService._invalidate_catalog_and_flags(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="setting.bulk_update",
            target_type="setting",
            target_id="bulk",
            summary=f"Bulk updated {len(prepared)} system settings",
            changes={"before": redacted_before, "after": redacted_after},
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
        if job in ("all", "upcoming_schedule"):
            from app.db.database import async_session_factory
            from app.services.upcoming_schedule_service import UpcomingScheduleService

            async def _bg_upcoming_schedule():
                async with async_session_factory() as bg_db:
                    await UpcomingScheduleService.run_daily_sync(
                        bg_db, force=(job == "upcoming_schedule"), actor=None
                    )

            _track_background_task(_bg_upcoming_schedule())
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
        cached: Optional[bool] = None,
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
        if cached is not None:
            filters.append(ExternalSourceLog.is_cached == cached)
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
            term = f"%{escape_like(search.strip().lower())}%"
            filters.append(
                or_(
                    func.lower(ExternalSourceLog.item_identifier).like(term, escape="\\"),
                    func.lower(ExternalSourceLog.action).like(term, escape="\\"),
                    func.lower(ExternalSourceLog.error_message).like(term, escape="\\"),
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
            ("local_db", "Local DB & Cache"),
        ]

        now = utc_now()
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
                        case((ExternalSourceLog.status.in_(["SUCCESS", "NOT_FOUND"]), 1), else_=0)
                    ).label("successes"),
                    func.sum(
                        case(
                            (
                                ExternalSourceLog.status.in_(["FAILED", "TIMEOUT"]),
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
                            (ExternalSourceLog.status.in_(["SUCCESS", "NOT_FOUND"]), ExternalSourceLog.latency_ms),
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

            # Success rate calculation: based on active attempts (successes, errors, rate limits)
            active_calls = successes + errors + rate_limits
            success_rate = (
                round((successes / active_calls) * 100, 1) if active_calls > 0 else 100.0
            )

            # Determine composite status
            if name == "jikan" and not getattr(settings, "JIKAN_ENABLED", False):
                health_status = "STANDBY"
                success_rate = 100.0
                errors = 0
                is_open = False
                failures = 0
            elif name == "local_db":
                health_status = "HEALTHY" if errors == 0 else "DEGRADED"
                is_open = False
                failures = 0
            elif is_open:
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

        total_cached_stmt = select(func.count(Anime.id))
        total_cached_titles = (await db.execute(total_cached_stmt)).scalar() or 0
        total_external_calls = sum(s.recent_total_calls for s in items if s.name not in ("background_sync", "local_db"))

        cache_shielding = CacheShieldingStats(
            total_cached_titles=total_cached_titles,
            cache_hit_rate=round(100.0 if total_external_calls == 0 else max(90.0, 100.0 - (total_external_calls / (total_cached_titles or 1))), 1),
            total_upstream_calls_24h=total_external_calls,
            shielding_status="ACTIVE_SHIELDING",
        )

        return SourceHealthResponse(sources=items, timestamp=now, cache_shielding=cache_shielding)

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
        natural_candidates = list((await db.execute(base_query)).scalars().all())

        # 3. Construct slots 1, 2, 3 with fixed natural rank defaults and replacement logic
        slots: List[AdminHallOfFameSlotItem] = []
        used_anime_ids: Set[int] = {a.id for _, a in pinned_by_rank.values()}

        for rank in (1, 2, 3):
            default_cand = natural_candidates[rank - 1] if (rank - 1) < len(natural_candidates) else None
            default_item = AnimeService._to_list_item(default_cand) if default_cand else None

            if rank in pinned_by_rank:
                c, a = pinned_by_rank[rank]
                slots.append(
                    AdminHallOfFameSlotItem(
                        rank=rank,
                        anime=AnimeService._to_list_item(a),
                        is_pinned=True,
                        curation_id=c.id,
                        custom_title=c.custom_title,
                        default_anime=default_item,
                    )
                )
            else:
                assigned_anime = None
                target_idx = rank - 1
                if target_idx < len(natural_candidates) and natural_candidates[target_idx].id not in used_anime_ids:
                    assigned_anime = natural_candidates[target_idx]
                    used_anime_ids.add(assigned_anime.id)
                else:
                    for cand in natural_candidates:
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
                        default_anime=default_item,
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
        """Remove a manual pin and revert the slot to algorithmic score ranking (Admin or Super Admin only)."""
        if actor and actor.role not in ("admin", "super_admin"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Removing Hall of Fame podium slots requires Admin or Super Admin role",
            )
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
        timestamp = format_utc_iso(utc_now())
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
        discord_url = decrypt_setting_secret(discord_url)

        telegram_token_setting = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "telegram_bot_token"))
        ).scalar_one_or_none()
        telegram_token = ""
        if telegram_token_setting:
            try:
                parsed = json.loads(telegram_token_setting.value_json)
                telegram_token = decrypt_setting_secret(parsed) if isinstance(parsed, str) else ""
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
                        if not is_safe_external_url(discord_url):
                            results.append(
                                WebhookBroadcastResult(
                                    platform="discord",
                                    status="error",
                                    detail="Blocked unsafe Discord webhook URL by SSRF policy.",
                                )
                            )
                        else:
                            async with httpx.AsyncClient(
                                timeout=10.0, follow_redirects=False, verify=build_ssl_context()
                            ) as client:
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
                        async with httpx.AsyncClient(timeout=10.0, verify=build_ssl_context()) as client:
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

        for r in results:
            mapped_status = (
                "sent"
                if r.status == "success"
                else ("simulated" if r.status == "simulated" else "failed")
            )
            if r.status != "skipped":
                await ServiceVerificationService.record_event(
                    db,
                    service_type=f"webhook_{r.platform}",
                    operation="webhook_broadcast",
                    provider=r.platform,
                    status=mapped_status,
                    user_id=actor.id,
                    target_masked=broadcast_id,
                    error_detail=None if mapped_status in {"sent", "simulated"} else r.detail,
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
        raw_secret = updated.get("secret_access_key")
        if not raw_secret or raw_secret.startswith("••••"):
            plain_secret = saved_config.get("secret_access_key", "")
        else:
            plain_secret = raw_secret

        persisted_storage = dict(updated)
        if plain_secret:
            persisted_storage["secret_access_key"] = encrypt_setting_secret(plain_secret)

        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "storage_config"))
        ).scalar_one_or_none()

        if not row:
            row = SystemSetting(
                key="storage_config",
                value_json=json.dumps(persisted_storage),
                description="Cloudflare R2 and S3 object storage configuration for zero-egress image caching.",
                updated_by=actor.username,
            )
            db.add(row)
        else:
            row.value_json = json.dumps(persisted_storage)
            row.updated_by = actor.username
            row.updated_at = utc_now()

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
        response_dict["secret_access_key"] = mask_secret(plain_secret)
        return StorageConfigPayload(**response_dict)

    @staticmethod
    async def test_storage_connection(
        db: AsyncSession,
        req: StorageTestRequest,
        actor: User,
    ) -> StorageTestResponse:
        saved_config = await get_storage_config(db)
        test_dict = dict(saved_config)

        custom_endpoint = req.endpoint_url.strip() if req.endpoint_url is not None else None
        saved_endpoint = (saved_config.get("endpoint_url") or "").strip()
        if custom_endpoint and custom_endpoint != saved_endpoint:
            from app.core.network import is_safe_external_url

            if not is_safe_external_url(custom_endpoint):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Blocked unsafe storage endpoint URL by SSRF policy.",
                )

        endpoint_changed = (
            (custom_endpoint is not None and custom_endpoint != saved_endpoint)
            or (req.account_id is not None and req.account_id.strip() != (saved_config.get("account_id") or "").strip())
            or (req.provider and req.provider != saved_config.get("provider"))
        )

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

        # Secret protection: never transmit saved storage secret to a different endpoint/account
        if req.secret_access_key and not req.secret_access_key.startswith("••••"):
            test_dict["secret_access_key"] = req.secret_access_key.strip()
        elif endpoint_changed:
            test_dict["secret_access_key"] = ""

        provider = create_storage_provider(test_dict)
        test_result = await asyncio.to_thread(provider.test_connection)

        # Update ONLY test status metadata on the stored row without wiping encrypted secret_access_key
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "storage_config"))
        ).scalar_one_or_none()
        if row:
            try:
                raw_stored = json.loads(row.value_json)
                if not isinstance(raw_stored, dict):
                    raw_stored = {}
            except Exception:
                raw_stored = {}
            if raw_stored.get("secret_access_key") and not str(raw_stored["secret_access_key"]).startswith("enc:"):
                raw_stored["secret_access_key"] = encrypt_setting_secret(str(raw_stored["secret_access_key"]))
            raw_stored["last_tested_at"] = format_utc_iso(utc_now())
            raw_stored["last_test_status"] = "success" if test_result.success else "error"
            raw_stored["last_test_message"] = test_result.message
            raw_stored["last_test_latency_ms"] = test_result.latency_ms
            row.value_json = json.dumps(raw_stored)
            row.updated_at = utc_now()
            await db.commit()

        eff_provider = str(test_dict.get("provider") or "local").lower()
        target_label = "local_disk" if eff_provider == "local" else (test_dict.get("bucket_name") or eff_provider)
        await ServiceVerificationService.record_event(
            db,
            service_type="media_storage",
            operation="health_probe",
            provider=eff_provider,
            status="verified" if test_result.success else "failed",
            user_id=actor.id,
            target_masked=str(target_label),
            latency_ms=test_result.latency_ms,
            error_code=None if test_result.success else "STORAGE_CHECK_FAILED",
            error_detail=None if test_result.success else (test_result.error_detail or test_result.message),
        )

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
    async def start_storage_backfill(
        rpm_limit: int = 120,
        chunk_size: int = 20,
        actor: Optional[User] = None,
    ) -> Dict[str, Any]:
        from app.services.storage.manager import StorageBackfillWorker
        worker = StorageBackfillWorker.get_instance()
        return await worker.start(rpm_limit=rpm_limit, chunk_size=chunk_size)

    @staticmethod
    def stop_storage_backfill() -> Dict[str, Any]:
        from app.services.storage.manager import StorageBackfillWorker
        worker = StorageBackfillWorker.get_instance()
        worker.stop()
        return worker.get_status()

    @staticmethod
    def get_storage_backfill_status() -> Dict[str, Any]:
        from app.services.storage.manager import StorageBackfillWorker
        worker = StorageBackfillWorker.get_instance()
        return worker.get_status()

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
        elif cfg.get("smtp_password"):
            cfg["smtp_password"] = decrypt_setting_secret(str(cfg["smtp_password"]))
        if not cfg.get("smtp_from_email") and settings.SMTP_FROM_EMAIL:
            cfg["smtp_from_email"] = settings.SMTP_FROM_EMAIL
        if not cfg.get("smtp_from_name") and settings.SMTP_FROM_NAME:
            cfg["smtp_from_name"] = settings.SMTP_FROM_NAME
        return cfg

    @staticmethod
    async def get_auth_sms_raw_config(db: AsyncSession) -> Dict[str, Any]:
        """Fetch raw unmasked auth_sms_config dictionary from DB or defaults."""
        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_sms_config"))
        ).scalar_one_or_none()
        default_val = DEFAULT_SYSTEM_SETTINGS["auth_sms_config"]["value"]
        if not row:
            return dict(default_val)
        try:
            parsed = json.loads(row.value_json)
            if isinstance(parsed, dict):
                merged = dict(default_val)
                merged.update(parsed)
                if merged.get("twilio_auth_token"):
                    merged["twilio_auth_token"] = decrypt_setting_secret(str(merged["twilio_auth_token"]))
                if merged.get("webhook_secret"):
                    merged["webhook_secret"] = decrypt_setting_secret(str(merged["webhook_secret"]))
                return merged
        except Exception:
            pass
        return dict(default_val)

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

        for secret_k in (
            "google_client_secret",
            "github_client_secret",
            "discord_client_secret",
            "anilist_client_secret",
        ):
            if cfg.get(secret_k):
                cfg[secret_k] = decrypt_setting_secret(str(cfg[secret_k]))
        # Fallback to .env values if unset
        if not cfg.get("google_client_id") and settings.GOOGLE_CLIENT_ID:
            cfg["google_client_id"] = settings.GOOGLE_CLIENT_ID
            cfg["google_enabled"] = True
        if not cfg.get("anilist_client_id") and settings.ANILIST_CLIENT_ID:
            cfg["anilist_client_id"] = settings.ANILIST_CLIENT_ID
        if not cfg.get("anilist_client_secret") and settings.ANILIST_CLIENT_SECRET:
            cfg["anilist_client_secret"] = settings.ANILIST_CLIENT_SECRET
        if not cfg.get("anilist_redirect_uri") and settings.ANILIST_REDIRECT_URI:
            cfg["anilist_redirect_uri"] = settings.ANILIST_REDIRECT_URI
        if cfg.get("anilist_client_id") and cfg.get("anilist_client_secret") and not row:
            cfg["anilist_enabled"] = True
        return cfg

    @staticmethod
    async def get_auth_security_config(db: AsyncSession) -> AuthSecurityConfigPayload:
        email_raw = await AdminService.get_auth_email_raw_config(db)
        sms_raw = await AdminService.get_auth_sms_raw_config(db)
        oauth_raw = await AdminService.get_auth_oauth_raw_config(db)

        # Mask secrets
        email_masked = dict(email_raw)
        email_masked["smtp_password"] = mask_secret(email_masked.get("smtp_password"))

        sms_masked = dict(sms_raw)
        sms_masked["twilio_auth_token"] = mask_secret(sms_masked.get("twilio_auth_token"))
        sms_masked["webhook_secret"] = mask_secret(sms_masked.get("webhook_secret"))

        oauth_masked = dict(oauth_raw)
        oauth_masked["google_client_secret"] = mask_secret(oauth_masked.get("google_client_secret"))
        oauth_masked["github_client_secret"] = mask_secret(oauth_masked.get("github_client_secret"))
        oauth_masked["discord_client_secret"] = mask_secret(oauth_masked.get("discord_client_secret"))
        oauth_masked["anilist_client_secret"] = mask_secret(oauth_masked.get("anilist_client_secret"))

        row_sessions = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key == "admin_max_concurrent_sessions")
            )
        ).scalar_one_or_none()
        max_sessions = 5
        if row_sessions and row_sessions.value_json:
            try:
                parsed_val = json.loads(row_sessions.value_json)
                if isinstance(parsed_val, int) and 1 <= parsed_val <= 5:
                    max_sessions = parsed_val
            except Exception:
                pass

        return AuthSecurityConfigPayload(
            email=EmailAuthConfig(**email_masked),
            sms=SmsAuthConfig(**sms_masked),
            oauth=OAuthConfig(**oauth_masked),
            admin_max_concurrent_sessions=max_sessions,
        )

    @staticmethod
    async def update_auth_security_config(
        db: AsyncSession,
        payload: AuthSecurityConfigPayload,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> AuthSecurityConfigPayload:
        saved_email = await AdminService.get_auth_email_raw_config(db)
        saved_sms = await AdminService.get_auth_sms_raw_config(db)
        saved_oauth = await AdminService.get_auth_oauth_raw_config(db)

        email_data = payload.email.model_dump()
        sms_data = payload.sms.model_dump()
        oauth_data = payload.oauth.model_dump()
        max_sessions = max(1, min(5, int(payload.admin_max_concurrent_sessions or 1)))

        # Secret protection: retain existing secret if submitted as masked or omitted
        if not email_data.get("smtp_password") or str(email_data["smtp_password"]).startswith("••••"):
            email_data["smtp_password"] = saved_email.get("smtp_password") or ""

        if not sms_data.get("twilio_auth_token") or str(sms_data["twilio_auth_token"]).startswith("••••"):
            sms_data["twilio_auth_token"] = saved_sms.get("twilio_auth_token") or ""

        if not sms_data.get("webhook_secret") or str(sms_data["webhook_secret"]).startswith("••••"):
            sms_data["webhook_secret"] = saved_sms.get("webhook_secret") or ""

        if not oauth_data.get("google_client_secret") or str(oauth_data["google_client_secret"]).startswith("••••"):
            oauth_data["google_client_secret"] = saved_oauth.get("google_client_secret") or ""

        if not oauth_data.get("github_client_secret") or str(oauth_data["github_client_secret"]).startswith("••••"):
            oauth_data["github_client_secret"] = saved_oauth.get("github_client_secret") or ""

        if not oauth_data.get("discord_client_secret") or str(oauth_data["discord_client_secret"]).startswith("••••"):
            oauth_data["discord_client_secret"] = saved_oauth.get("discord_client_secret") or ""

        if not oauth_data.get("anilist_client_secret") or str(oauth_data["anilist_client_secret"]).startswith("••••"):
            oauth_data["anilist_client_secret"] = saved_oauth.get("anilist_client_secret") or ""

        if email_data.get("smtp_password"):
            email_data["smtp_password"] = encrypt_setting_secret(str(email_data["smtp_password"]))
        if sms_data.get("twilio_auth_token"):
            sms_data["twilio_auth_token"] = encrypt_setting_secret(str(sms_data["twilio_auth_token"]))
        if sms_data.get("webhook_secret"):
            sms_data["webhook_secret"] = encrypt_setting_secret(str(sms_data["webhook_secret"]))
        for secret_k in (
            "google_client_secret",
            "github_client_secret",
            "discord_client_secret",
            "anilist_client_secret",
        ):
            if oauth_data.get(secret_k):
                oauth_data[secret_k] = encrypt_setting_secret(str(oauth_data[secret_k]))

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
            row_email.updated_at = utc_now()

        # Upsert auth_sms_config
        row_sms = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "auth_sms_config"))
        ).scalar_one_or_none()
        if not row_sms:
            row_sms = SystemSetting(
                key="auth_sms_config",
                value_json=json.dumps(sms_data),
                description=DEFAULT_SYSTEM_SETTINGS["auth_sms_config"]["description"],
                updated_by=actor.username,
            )
            db.add(row_sms)
        else:
            row_sms.value_json = json.dumps(sms_data)
            row_sms.updated_by = actor.username
            row_sms.updated_at = utc_now()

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
            row_oauth.updated_at = utc_now()

        # Upsert admin_max_concurrent_sessions
        row_sessions = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key == "admin_max_concurrent_sessions")
            )
        ).scalar_one_or_none()
        if not row_sessions:
            row_sessions = SystemSetting(
                key="admin_max_concurrent_sessions",
                value_json=json.dumps(max_sessions),
                description=DEFAULT_SYSTEM_SETTINGS["admin_max_concurrent_sessions"]["description"],
                updated_by=actor.username,
            )
            db.add(row_sessions)
        else:
            row_sessions.value_json = json.dumps(max_sessions)
            row_sessions.updated_by = actor.username
            row_sessions.updated_at = utc_now()

        await db.commit()

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="auth_security.update",
            target_type="auth_security_config",
            target_id="global",
            summary=f"Updated Auth & Identity security configuration (Email OTP, SMS ({sms_data.get('provider')}), OAuth, Admin Max Sessions: {max_sessions})",
            changes={
                "otp_enabled": email_data.get("otp_enabled"),
                "require_verification_to_login": email_data.get("require_verification_to_login"),
                "sms_enabled": sms_data.get("enabled"),
                "sms_provider": sms_data.get("provider"),
                "google_enabled": oauth_data.get("google_enabled"),
                "github_enabled": oauth_data.get("github_enabled"),
                "discord_enabled": oauth_data.get("discord_enabled"),
                "admin_max_concurrent_sessions": max_sessions,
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
        password_overridden = False
        if req.smtp_config:
            candidate = req.smtp_config.model_dump()
            for k, v in candidate.items():
                if v is not None and v != "":
                    if k == "smtp_password":
                        if str(v).startswith("••••"):
                            continue
                        password_overridden = True
                    test_cfg[k] = v

        target_host = str(test_cfg.get("smtp_host") or "").strip()
        target_port = int(test_cfg.get("smtp_port") or 587)
        target_user = str(test_cfg.get("smtp_username") or "").strip()
        saved_host = str(saved_email.get("smtp_host") or "").strip()
        saved_port = int(saved_email.get("smtp_port") or 587)
        saved_user = str(saved_email.get("smtp_username") or "").strip()

        if target_host and target_host != saved_host:
            from app.core.network import resolve_public_host_ips

            if not resolve_public_host_ips(target_host, target_port):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Blocked unsafe SMTP host by SSRF policy.",
                )

        if not password_overridden and (
            target_host != saved_host or target_port != saved_port or target_user != saved_user
        ):
            test_cfg["smtp_password"] = ""

        res = await asyncio.to_thread(EmailService.test_connection_sync, req.to_email, test_cfg)

        await ServiceVerificationService.record_event(
            db,
            service_type="email_smtp",
            operation="health_probe",
            provider="smtp",
            status="verified" if res.get("success") else "failed",
            user_id=actor.id,
            target_masked=mask_email_target(req.to_email),
            latency_ms=res.get("latency_ms"),
            error_detail=res.get("error_detail"),
            metadata={"checks": res.get("checks")},
        )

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
    async def test_sms_delivery(
        db: AsyncSession,
        req: AuthSecurityTestSmsRequest,
        actor: User,
    ) -> ServiceVerificationProbeResponse:
        saved_sms = await AdminService.get_auth_sms_raw_config(db)
        test_cfg = dict(saved_sms)
        overridden_secrets: set[str] = set()
        if req.sms_config:
            candidate = req.sms_config.model_dump()
            for k, v in candidate.items():
                if v is not None and v != "":
                    if k in {"twilio_auth_token", "webhook_secret"}:
                        if str(v).startswith("••••"):
                            continue
                        overridden_secrets.add(k)
                    test_cfg[k] = v

        target_webhook = str(test_cfg.get("webhook_url") or "").strip()
        saved_webhook = str(saved_sms.get("webhook_url") or "").strip()
        if target_webhook and target_webhook != saved_webhook:
            from app.core.network import is_safe_external_url

            if not is_safe_external_url(target_webhook):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Blocked unsafe SMS webhook URL by SSRF policy.",
                )
            if "webhook_secret" not in overridden_secrets:
                test_cfg["webhook_secret"] = ""
        if str(test_cfg.get("twilio_account_sid") or "") != str(saved_sms.get("twilio_account_sid") or ""):
            if "twilio_auth_token" not in overridden_secrets:
                test_cfg["twilio_auth_token"] = ""

        res = await SMSService.test_connection(to_phone=req.to_phone, config=test_cfg)

        await ServiceVerificationService.record_event(
            db,
            service_type="sms_gateway",
            operation="health_probe",
            provider=res.get("provider") or "console",
            status="verified" if res.get("success") else "failed",
            user_id=actor.id,
            target_masked=mask_phone_target(req.to_phone) or "credential_check",
            latency_ms=res.get("latency_ms"),
            error_detail=res.get("error_detail"),
            metadata={"checks": res.get("checks")},
        )

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="auth_security.test_sms",
            target_type="sms_delivery",
            target_id=mask_phone_target(req.to_phone) or "global",
            summary=f"SMS gateway probe ({res.get('provider')}) {'passed' if res['success'] else 'failed'}",
            changes={"checks": res.get("checks"), "latency_ms": res.get("latency_ms")},
        )

        return ServiceVerificationProbeResponse(**res)

    @staticmethod
    async def test_oauth_connectivity(
        db: AsyncSession,
        req: AuthSecurityTestOAuthRequest,
        actor: User,
    ) -> ServiceVerificationProbeResponse:
        saved_oauth = await AdminService.get_auth_oauth_raw_config(db)
        test_cfg = dict(saved_oauth)
        if req.oauth_config:
            candidate = req.oauth_config.model_dump()
            for k, v in candidate.items():
                if v is not None and v != "":
                    if k.endswith("_client_secret") and str(v).startswith("••••"):
                        continue
                    test_cfg[k] = v

        res = await probe_oauth_provider(req.provider, test_cfg)
        service_type = f"oauth_{req.provider}"

        await ServiceVerificationService.record_event(
            db,
            service_type=service_type,
            operation="health_probe",
            provider=req.provider,
            status="verified" if res.get("success") else "failed",
            user_id=actor.id,
            target_masked=f"{req.provider}_oauth_app",
            latency_ms=res.get("latency_ms"),
            error_detail=res.get("error_detail"),
            metadata={"checks": res.get("checks")},
        )

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="auth_security.test_oauth",
            target_type=service_type,
            target_id=req.provider,
            summary=f"OAuth provider probe ({req.provider}) {'passed' if res['success'] else 'failed'}",
            changes={"checks": res.get("checks"), "latency_ms": res.get("latency_ms")},
        )

        return ServiceVerificationProbeResponse(**res)

    @staticmethod
    async def _collect_service_configs(db: AsyncSession) -> Dict[str, Any]:
        email_cfg = await AdminService.get_auth_email_raw_config(db)
        sms_cfg = await AdminService.get_auth_sms_raw_config(db)
        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)
        redis_cfg = await AdminService.get_redis_config_raw(db)
        storage_cfg = await get_storage_config(db)

        setting_keys = [
            "discord_webhook_url",
            "telegram_bot_token",
            "telegram_channel_id",
            "content_studio_settings",
        ]
        setting_rows = (
            await db.execute(select(SystemSetting).where(SystemSetting.key.in_(setting_keys)))
        ).scalars().all()

        webhook_cfg: Dict[str, str] = {}
        llm_cfg: Dict[str, Any] = {}
        for row in setting_rows:
            try:
                parsed = json.loads(row.value_json)
                if row.key == "content_studio_settings" and isinstance(parsed, dict):
                    llm_cfg = parsed
                elif isinstance(parsed, str):
                    webhook_cfg[row.key] = parsed
            except Exception:
                pass

        return {
            "email_cfg": email_cfg,
            "sms_cfg": sms_cfg,
            "oauth_cfg": oauth_cfg,
            "webhook_cfg": webhook_cfg,
            "redis_cfg": redis_cfg,
            "storage_cfg": storage_cfg,
            "llm_cfg": llm_cfg,
        }

    @staticmethod
    async def get_service_verification_overview(
        db: AsyncSession,
        *,
        hours: int = 24,
    ) -> ServiceVerificationOverviewResponse:
        cfgs = await AdminService._collect_service_configs(db)
        data = await ServiceVerificationService.get_overview(
            db,
            hours=hours,
            email_cfg=cfgs["email_cfg"],
            sms_cfg=cfgs["sms_cfg"],
            oauth_cfg=cfgs["oauth_cfg"],
            webhook_cfg=cfgs["webhook_cfg"],
            redis_cfg=cfgs["redis_cfg"],
            storage_cfg=cfgs["storage_cfg"],
            llm_cfg=cfgs["llm_cfg"],
        )
        return ServiceVerificationOverviewResponse(**data)

    @staticmethod
    async def run_service_live_checks(
        db: AsyncSession,
        *,
        actor: User,
    ) -> ServiceHealthCheckAllResponse:
        cfgs = await AdminService._collect_service_configs(db)
        data = await ServiceVerificationService.run_live_checks(
            db,
            actor_id=actor.id,
            email_cfg=cfgs["email_cfg"],
            sms_cfg=cfgs["sms_cfg"],
            oauth_cfg=cfgs["oauth_cfg"],
            webhook_cfg=cfgs["webhook_cfg"],
            redis_cfg=cfgs["redis_cfg"],
            storage_cfg=cfgs["storage_cfg"],
            llm_cfg=cfgs["llm_cfg"],
        )
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="system.service_health_check_all",
            target_type="service_verification",
            target_id="all",
            summary=f"Ran live service diagnostics across configured backends ({data['probed_count']} active probe(s), {data['failed_probes']} failed)",
            changes={"probed_count": data["probed_count"], "failed_probes": data["failed_probes"]},
        )
        return ServiceHealthCheckAllResponse(
            checked_at=data["checked_at"],
            probed_count=data["probed_count"],
            failed_probes=data["failed_probes"],
            overview=ServiceVerificationOverviewResponse(**data["overview"]),
        )

    @staticmethod
    async def list_service_delivery_logs(
        db: AsyncSession,
        *,
        service_type: Optional[str] = None,
        status_filter: Optional[str] = None,
        search: Optional[str] = None,
        page: int = 1,
        per_page: int = 25,
    ) -> ServiceDeliveryLogPagination:
        data = await ServiceVerificationService.list_logs(
            db,
            service_type=service_type,
            status_filter=status_filter,
            search=search,
            page=page,
            per_page=per_page,
        )
        return ServiceDeliveryLogPagination(**data)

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

        now = utc_now()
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
                    if data.get("redis_url"):
                        data["redis_url"] = decrypt_setting_secret(str(data["redis_url"]))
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

        persisted_redis = dict(updated)
        if persisted_redis.get("redis_url"):
            persisted_redis["redis_url"] = encrypt_setting_secret(str(persisted_redis["redis_url"]))

        row = (
            await db.execute(select(SystemSetting).where(SystemSetting.key == "redis_config"))
        ).scalar_one_or_none()

        if not row:
            row = SystemSetting(
                key="redis_config",
                value_json=json.dumps(persisted_redis),
                description="Distributed Redis caching, rate-limiting, and singleflight synchronization settings.",
                updated_by=actor.username,
            )
            db.add(row)
        else:
            row.value_json = json.dumps(persisted_redis)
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
        elif url_to_test.strip():
            from urllib.parse import urlparse
            from app.core.network import resolve_public_host_ips

            saved = await AdminService.get_redis_config_raw(db)
            saved_url = (saved.get("redis_url") or "").strip()
            parsed_cand = urlparse(url_to_test.strip())
            parsed_saved = urlparse(saved_url) if saved_url else None
            same_host = bool(
                parsed_saved
                and (parsed_cand.hostname or "").lower() == (parsed_saved.hostname or "").lower()
            )
            if parsed_cand.scheme not in ("redis", "rediss") or not parsed_cand.hostname:
                raise HTTPException(status_code=400, detail="Invalid Redis URL scheme or host.")
            if not same_host and not resolve_public_host_ips(parsed_cand.hostname, parsed_cand.port or 6379):
                if (parsed_cand.hostname or "").lower() not in ("localhost", "127.0.0.1", "::1"):
                    raise HTTPException(status_code=400, detail="Blocked unsafe Redis host by SSRF policy.")

        res = await cache_service.test_connection(url_to_test)
        return RedisTestResponse(**res)

    @staticmethod
    async def get_redis_stats(db: AsyncSession) -> RedisStatsResponse:
        stats = await cache_service.get_stats()
        return RedisStatsResponse(**stats)

    @staticmethod
    def list_backups() -> List[Dict[str, Any]]:
        from app.services.backup_service import BackupService

        return BackupService.list_backups()

    @staticmethod
    def prune_old_backups(keep_count: int = 7) -> int:
        from app.services.backup_service import BackupService

        return BackupService.prune_old_backups(keep_count=keep_count)

    @staticmethod
    def create_managed_snapshot() -> Dict[str, Any]:
        from app.services.backup_service import BackupService

        snapshot = BackupService.create_sqlite_snapshot()
        snapshot.pop("path", None)
        return snapshot

    @staticmethod
    def verify_database_integrity() -> Dict[str, Any]:
        import os
        import sqlite3
        url = settings.resolved_database_url
        db_path = url.replace("sqlite+aiosqlite:///", "")
        if not os.path.exists(db_path):
            db_path = str((BACKEND_DIR / "anitrack.db").resolve())
        with sqlite3.connect(db_path) as conn:
            c = conn.cursor()
            c.execute("PRAGMA integrity_check;")
            integrity = c.fetchone()[0]
            c.execute("SELECT count(*) FROM anime;")
            anime_count = c.fetchone()[0]
            c.execute("SELECT count(*) FROM users;")
            user_count = c.fetchone()[0]
        return {
            "integrity": integrity,
            "anime_count": anime_count,
            "user_count": user_count,
            "verified_at": format_utc_iso(utc_now()),
        }




