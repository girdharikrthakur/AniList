import json
import logging
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Set
from sqlalchemy import and_, delete, desc, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from app.models.admin import SystemSetting
from app.models.analytics import UserBehaviorProfile
from app.models.anime import Anime, AnimeGenre
from app.models.community import FeedPost
from app.models.notifications import (
    AnimeNotificationSubscription,
    UserDeviceToken,
    UserNotification,
)
from app.models.user import User
from app.models.watchlist import Watchlist
from app.schemas.notifications import (
    AdminNotificationBroadcastRequest,
    AdminNotificationDispatchResponse,
    AdminNotificationStatsResponse,
    DeviceTokenRegisterRequest,
    NotificationItemResponse,
    NotificationListResponse,
    NotificationSubscriptionItem,
    NotificationSubscriptionListResponse,
    NotificationSubscriptionUpsert,
)

logger = logging.getLogger("anitrack.notifications")

DEFAULT_NOTIFICATION_FLAGS: Dict[str, Any] = {
    "feature_notifications_enabled": True,
    "feature_notifications_os_enabled": True,
    "feature_notifications_card_bell_enabled": True,
    "feature_notifications_watchlist_enabled": True,
    "feature_notifications_interests_enabled": True,
    "feature_notifications_posts_enabled": True,
    "feature_notifications_schedule_enabled": True,
    "notifications_default_lead_minutes": 15,
    "notifications_interest_daily_cap": 2,
    "notifications_retention_days": 30,
}

_AXIS_GENRE_MAP: Dict[str, Set[str]] = {
    "mind_games": {"Psychological", "Mystery", "Thriller"},
    "action": {"Action", "Adventure", "Sci-Fi"},
    "emotion": {"Drama", "Romance", "Slice of Life"},
    "dark_fantasy": {"Fantasy", "Horror", "Supernatural", "Dark Fantasy"},
    "scifi_mecha": {"Sci-Fi", "Mecha"},
    "wholesome": {"Slice of Life", "Comedy", "Music"},
    "prestige_classic": {"Drama", "Psychological", "Mystery"},
}


class NotificationService:
    """Unified multi-platform notification inbox, reminder subscription, and producer service."""

    @staticmethod
    async def get_notification_flags(db: AsyncSession) -> Dict[str, Any]:
        flags = dict(DEFAULT_NOTIFICATION_FLAGS)
        try:
            res = await db.execute(
                select(SystemSetting).where(
                    SystemSetting.key.in_(list(DEFAULT_NOTIFICATION_FLAGS.keys()))
                )
            )
            for setting in res.scalars().all():
                try:
                    flags[setting.key] = json.loads(setting.value_json)
                except Exception:
                    pass
        except Exception as e:
            logger.debug(f"Failed reading notification flags, using defaults: {e}")
        return flags

    @staticmethod
    def _user_pref_enabled(user: User, pref_key: str, default: bool = True) -> bool:
        val = user.preferences.get(pref_key)
        return val if isinstance(val, bool) else default

    @staticmethod
    async def _create_notification_if_new(
        db: AsyncSession,
        *,
        user_id: int,
        category: str,
        title: str,
        body: str,
        dedupe_key: str,
        anime_id: Optional[int] = None,
        post_id: Optional[int] = None,
        route: Optional[str] = None,
        image_url: Optional[str] = None,
    ) -> Optional[UserNotification]:
        existing = (
            await db.execute(
                select(UserNotification.id).where(
                    UserNotification.user_id == user_id,
                    UserNotification.dedupe_key == dedupe_key,
                )
            )
        ).scalar_one_or_none()
        if existing is not None:
            return None

        row = UserNotification(
            user_id=user_id,
            category=category,
            title=title[:220],
            body=body[:1000],
            anime_id=anime_id,
            post_id=post_id,
            route=route,
            image_url=image_url,
            dedupe_key=dedupe_key[:160],
        )
        db.add(row)
        return row

    @staticmethod
    async def list_user_notifications(
        db: AsyncSession,
        user: User,
        *,
        category: Optional[str] = None,
        unread_only: bool = False,
        limit: int = 50,
    ) -> NotificationListResponse:
        flags = await NotificationService.get_notification_flags(db)
        if not bool(flags.get("feature_notifications_enabled", True)):
            return NotificationListResponse(
                items=[],
                total=0,
                unread_count=0,
                notifications_enabled=False,
            )

        filters = [UserNotification.user_id == user.id]
        if category and category != "all":
            filters.append(UserNotification.category == category)
        if unread_only:
            filters.append(UserNotification.is_read.is_(False))

        stmt = (
            select(UserNotification)
            .where(*filters)
            .order_by(desc(UserNotification.created_at), desc(UserNotification.id))
            .limit(max(1, min(limit, 100)))
        )
        rows = list((await db.execute(stmt)).scalars().all())

        # Hydrate missing cover URLs from Anime table for legacy/unhydrated rows
        missing_anime_ids = {
            r.anime_id
            for r in rows
            if r.anime_id is not None and not (r.image_url and r.image_url.strip())
        }
        cover_by_anime_id: Dict[int, str] = {}
        if missing_anime_ids:
            anime_cover_rows = (
                await db.execute(
                    select(
                        Anime.id,
                        Anime.cover_image_medium,
                        Anime.cover_image_large,
                    ).where(Anime.id.in_(missing_anime_ids))
                )
            ).all()
            for aid, med, large in anime_cover_rows:
                cover = med or large
                if cover:
                    cover_by_anime_id[int(aid)] = cover

        total = (
            await db.execute(
                select(func.count(UserNotification.id)).where(*filters)
            )
        ).scalar() or 0
        unread_count = (
            await db.execute(
                select(func.count(UserNotification.id)).where(
                    UserNotification.user_id == user.id,
                    UserNotification.is_read.is_(False),
                )
            )
        ).scalar() or 0

        hydrated_items: List[NotificationItemResponse] = []
        for r in rows:
            item = NotificationItemResponse.model_validate(r)
            updates: Dict[str, Any] = {}
            if not (item.image_url and item.image_url.strip()) and item.anime_id in cover_by_anime_id:
                updates["image_url"] = cover_by_anime_id[item.anime_id]
            if not (item.route and item.route.strip()) and item.anime_id is not None:
                updates["route"] = f"/anime/{item.anime_id}"
            hydrated_items.append(item.model_copy(update=updates) if updates else item)

        return NotificationListResponse(
            items=hydrated_items,
            total=int(total),
            unread_count=int(unread_count),
            notifications_enabled=True,
        )

    @staticmethod
    async def mark_read(db: AsyncSession, user: User, notification_id: int) -> bool:
        now = datetime.utcnow()
        res = await db.execute(
            update(UserNotification)
            .where(
                UserNotification.id == notification_id,
                UserNotification.user_id == user.id,
                UserNotification.is_read.is_(False),
            )
            .values(is_read=True, read_at=now)
        )
        await db.commit()
        return (res.rowcount or 0) > 0

    @staticmethod
    async def mark_all_read(db: AsyncSession, user: User) -> int:
        now = datetime.utcnow()
        res = await db.execute(
            update(UserNotification)
            .where(
                UserNotification.user_id == user.id,
                UserNotification.is_read.is_(False),
            )
            .values(is_read=True, read_at=now)
        )
        await db.commit()
        return int(res.rowcount or 0)

    @staticmethod
    async def delete_notification(db: AsyncSession, user: User, notification_id: int) -> bool:
        res = await db.execute(
            delete(UserNotification).where(
                UserNotification.id == notification_id,
                UserNotification.user_id == user.id,
            )
        )
        await db.commit()
        return (res.rowcount or 0) > 0

    @staticmethod
    async def list_subscriptions(
        db: AsyncSession, user: User
    ) -> NotificationSubscriptionListResponse:
        rows = (
            await db.execute(
                select(AnimeNotificationSubscription)
                .where(AnimeNotificationSubscription.user_id == user.id)
                .order_by(desc(AnimeNotificationSubscription.created_at))
            )
        ).scalars().all()
        return NotificationSubscriptionListResponse(
            items=[NotificationSubscriptionItem.model_validate(r) for r in rows]
        )

    @staticmethod
    async def upsert_subscription(
        db: AsyncSession,
        user: User,
        anime_id: int,
        payload: NotificationSubscriptionUpsert,
    ) -> NotificationSubscriptionItem:
        existing = (
            await db.execute(
                select(AnimeNotificationSubscription).where(
                    AnimeNotificationSubscription.user_id == user.id,
                    AnimeNotificationSubscription.anime_id == anime_id,
                )
            )
        ).scalar_one_or_none()
        if existing:
            existing.notify_episodes = payload.notify_episodes
            existing.notify_premiere = payload.notify_premiere
            existing.lead_minutes = payload.lead_minutes
            sub = existing
        else:
            sub = AnimeNotificationSubscription(
                user_id=user.id,
                anime_id=anime_id,
                notify_episodes=payload.notify_episodes,
                notify_premiere=payload.notify_premiere,
                lead_minutes=payload.lead_minutes,
            )
            db.add(sub)
        await db.commit()
        await db.refresh(sub)
        return NotificationSubscriptionItem.model_validate(sub)

    @staticmethod
    async def delete_subscription(db: AsyncSession, user: User, anime_id: int) -> bool:
        res = await db.execute(
            delete(AnimeNotificationSubscription).where(
                AnimeNotificationSubscription.user_id == user.id,
                AnimeNotificationSubscription.anime_id == anime_id,
            )
        )
        await db.commit()
        return (res.rowcount or 0) > 0

    @staticmethod
    async def register_device_token(
        db: AsyncSession, user: User, payload: DeviceTokenRegisterRequest
    ) -> None:
        existing = (
            await db.execute(
                select(UserDeviceToken).where(
                    UserDeviceToken.user_id == user.id,
                    UserDeviceToken.platform == payload.platform,
                    UserDeviceToken.push_token == payload.push_token,
                )
            )
        ).scalar_one_or_none()
        now = datetime.utcnow()
        if existing:
            existing.device_name = payload.device_name or existing.device_name
            existing.is_active = True
            existing.last_seen_at = now
        else:
            db.add(
                UserDeviceToken(
                    user_id=user.id,
                    platform=payload.platform,
                    push_token=payload.push_token,
                    device_name=payload.device_name,
                    is_active=True,
                    last_seen_at=now,
                )
            )
        await db.commit()

    @staticmethod
    async def notify_published_post(
        db: AsyncSession,
        post: FeedPost,
        *,
        notify_subscribers: bool = True,
    ) -> int:
        """Fan out notifications when an official news article or opted-in blog post publishes."""
        if not notify_subscribers or post.status != "published":
            return 0

        flags = await NotificationService.get_notification_flags(db)
        if not bool(flags.get("feature_notifications_enabled", True)) or not bool(
            flags.get("feature_notifications_posts_enabled", True)
        ):
            return 0

        users = (
            await db.execute(select(User).where(User.is_active.is_(True)))
        ).scalars().all()
        if not users:
            return 0

        # Prioritize users following this linked anime if present
        linked_watchers: Set[int] = set()
        if post.linked_anime_id is not None:
            w_res = await db.execute(
                select(Watchlist.user_id).where(Watchlist.anime_id == post.linked_anime_id)
            )
            linked_watchers.update(row[0] for row in w_res.all())

        is_news = post.post_type == "news"
        label = "Official News" if is_news else (post.category_tag or "Blog Post")
        title = post.title.strip() if post.title else f"New {label} Published"
        snippet = (post.body or "").strip().replace("\n", " ")
        if len(snippet) > 130:
            snippet = f"{snippet[:127].rstrip()}..."
        body = snippet or f"Read the latest {label.lower()} update on AniTrack."
        route = f"/community/post/{post.id}"

        created = 0
        for u in users:
            if u.id == post.author_id:
                continue
            if not NotificationService._user_pref_enabled(u, "notify_blog_news", True):
                continue
            # Regular social posts notify linked-anime watchers unless featured news/pinned
            if not is_news and not post.is_pinned and u.id not in linked_watchers:
                continue
            row = await NotificationService._create_notification_if_new(
                db,
                user_id=u.id,
                category="blog_news",
                title=f"{label}: {title}",
                body=body,
                dedupe_key=f"post:{post.id}:{u.id}",
                anime_id=post.linked_anime_id,
                post_id=post.id,
                route=route,
                image_url=post.cover_image_url,
            )
            if row is not None:
                created += 1

        if created:
            await db.commit()
        return created

    @staticmethod
    def _parse_next_airing(anime: Anime) -> tuple[Optional[int], Optional[int]]:
        """Extract (episode, airing_at_unix) from Anime.next_airing_episode_json."""
        if not anime.next_airing_episode_json:
            return None, None
        try:
            data = json.loads(anime.next_airing_episode_json)
            if isinstance(data, dict):
                ep = data.get("episode")
                air_at = data.get("airingAt") or data.get("airing_at")
                return (
                    int(ep) if ep is not None else None,
                    int(air_at) if air_at is not None else None,
                )
        except Exception:
            pass
        return None, None

    @staticmethod
    async def dispatch_watchlist_and_schedule_reminders(db: AsyncSession) -> int:
        """Create reminders for upcoming/recently aired episodes for watchlists & bell subscribers."""
        flags = await NotificationService.get_notification_flags(db)
        if not bool(flags.get("feature_notifications_enabled", True)):
            return 0
        watchlist_enabled = bool(flags.get("feature_notifications_watchlist_enabled", True))
        schedule_enabled = bool(flags.get("feature_notifications_schedule_enabled", True))
        if not watchlist_enabled and not schedule_enabled:
            return 0

        now_ts = int(datetime.now(timezone.utc).timestamp())
        horizon_ts = now_ts + 24 * 3600
        recent_floor_ts = now_ts - 24 * 3600

        candidates = (
            await db.execute(
                select(Anime).where(
                    Anime.is_deleted.is_(False),
                    Anime.next_airing_episode_json.is_not(None),
                )
            )
        ).scalars().all()

        airing_info: Dict[int, tuple[Anime, int, int]] = {}
        for anime in candidates:
            ep, air_at = NotificationService._parse_next_airing(anime)
            if ep is not None and air_at is not None and recent_floor_ts <= air_at <= horizon_ts:
                airing_info[anime.id] = (anime, ep, air_at)

        if not airing_info:
            return 0

        anime_ids = list(airing_info.keys())

        users_by_id: Dict[int, User] = {
            u.id: u
            for u in (
                await db.execute(select(User).where(User.is_active.is_(True)))
            ).scalars().all()
        }

        created = 0
        seen_pairs: Set[tuple[int, int]] = set()

        # 1. Explicit Anime Card / Schedule Bell Subscribers (higher specificity)
        if schedule_enabled:
            subs = (
                await db.execute(
                    select(AnimeNotificationSubscription).where(
                        AnimeNotificationSubscription.anime_id.in_(anime_ids),
                        or_(
                            AnimeNotificationSubscription.notify_episodes.is_(True),
                            AnimeNotificationSubscription.notify_premiere.is_(True),
                        ),
                    )
                )
            ).scalars().all()
            for sub in subs:
                user = users_by_id.get(sub.user_id)
                info = airing_info.get(sub.anime_id)
                if not user or not info:
                    continue
                anime, ep, air_at = info
                diff_mins = round((air_at - now_ts) / 60)
                if diff_mins > max(sub.lead_minutes, 60):
                    continue
                seen_pairs.add((user.id, anime.id))
                display_title = anime.title_english or anime.title_romaji
                if diff_mins <= 0:
                    row = await NotificationService._create_notification_if_new(
                        db,
                        user_id=user.id,
                        category="episode_drop",
                        title=f"{display_title} • Ep {ep} Dropped",
                        body=f"New episode drop: Episode {ep} is out now! Catch the new release.",
                        dedupe_key=f"ep_drop:{anime.id}:{ep}:{user.id}",
                        anime_id=anime.id,
                        route=f"/anime/{anime.id}",
                        image_url=anime.cover_image_medium or anime.cover_image_large,
                    )
                else:
                    row = await NotificationService._create_notification_if_new(
                        db,
                        user_id=user.id,
                        category="episode_reminder",
                        title=f"{display_title} • Ep {ep}",
                        body=f"Your scheduled reminder: Episode {ep} is airing soon.",
                        dedupe_key=f"sub_ep:{anime.id}:{ep}:{user.id}",
                        anime_id=anime.id,
                        route=f"/anime/{anime.id}",
                        image_url=anime.cover_image_medium or anime.cover_image_large,
                    )
                if row is not None:
                    created += 1

        # 2. Watchlist ('WATCHING' and premiere alerts for 'PLAN_TO_WATCH')
        if watchlist_enabled:
            wl_rows = (
                await db.execute(
                    select(Watchlist).where(
                        Watchlist.anime_id.in_(anime_ids),
                        Watchlist.status.in_(["WATCHING", "PLAN_TO_WATCH"]),
                    )
                )
            ).scalars().all()
            for wl in wl_rows:
                if (wl.user_id, wl.anime_id) in seen_pairs:
                    continue
                user = users_by_id.get(wl.user_id)
                info = airing_info.get(wl.anime_id)
                if not user or not info:
                    continue
                if not NotificationService._user_pref_enabled(
                    user, "notify_watchlist_episodes", True
                ):
                    continue
                anime, ep, air_at = info
                if wl.status == "PLAN_TO_WATCH" and ep != 1:
                    continue
                diff_mins = round((air_at - now_ts) / 60)
                lead_cap = int(user.preferences.get("notify_lead_minutes") or flags.get("notifications_default_lead_minutes", 15))
                if diff_mins > max(lead_cap, 60):
                    continue
                display_title = anime.title_english or anime.title_romaji
                if diff_mins <= 0:
                    row = await NotificationService._create_notification_if_new(
                        db,
                        user_id=user.id,
                        category="episode_drop",
                        title=f"{display_title} • Ep {ep} Dropped",
                        body=f"New episode drop: Episode {ep} is out now on your Watchlist.",
                        dedupe_key=f"ep_drop:{anime.id}:{ep}:{user.id}",
                        anime_id=anime.id,
                        route=f"/anime/{anime.id}",
                        image_url=anime.cover_image_medium or anime.cover_image_large,
                    )
                else:
                    row = await NotificationService._create_notification_if_new(
                        db,
                        user_id=user.id,
                        category="watchlist_airing",
                        title=f"{display_title} • Ep {ep}",
                        body=f"Watchlist update: Episode {ep} airs in {max(diff_mins, 1)}m.",
                        dedupe_key=f"wl_ep:{anime.id}:{ep}:{user.id}",
                        anime_id=anime.id,
                        route=f"/anime/{anime.id}",
                        image_url=anime.cover_image_medium or anime.cover_image_large,
                    )
                if row is not None:
                    created += 1

        if created:
            await db.commit()
        return created

    @staticmethod
    async def dispatch_interest_recommendations(db: AsyncSession) -> int:
        """Generate capped daily notifications matching user interest axes & behavior genres."""
        flags = await NotificationService.get_notification_flags(db)
        if not bool(flags.get("feature_notifications_enabled", True)) or not bool(
            flags.get("feature_notifications_interests_enabled", True)
        ):
            return 0

        daily_cap = max(1, min(int(flags.get("notifications_interest_daily_cap", 2) or 2), 10))
        today_start = datetime.utcnow().replace(hour=0, minute=0, second=0, microsecond=0)

        users = (
            await db.execute(select(User).where(User.is_active.is_(True)))
        ).scalars().all()
        if not users:
            return 0

        # Preload candidate trending / high-score / seasonal anime once
        cand_rows = (
            await db.execute(
                select(Anime, AnimeGenre.genre)
                .join(AnimeGenre, AnimeGenre.anime_id == Anime.id)
                .where(
                    Anime.is_deleted.is_(False),
                    Anime.avg_score.is_not(None),
                    Anime.avg_score >= 7.5,
                )
                .order_by(desc(Anime.trending), desc(Anime.popularity), desc(Anime.avg_score))
                .limit(240)
            )
        ).all()
        if not cand_rows:
            return 0

        anime_genres_by_id: Dict[int, Set[str]] = {}
        anime_objs: Dict[int, Anime] = {}
        for anime, genre in cand_rows:
            anime_objs[anime.id] = anime
            anime_genres_by_id.setdefault(anime.id, set()).add(genre)

        profiles: Dict[int, UserBehaviorProfile] = {
            p.user_id: p
            for p in (await db.execute(select(UserBehaviorProfile))).scalars().all()
        }

        created = 0
        for user in users:
            if not NotificationService._user_pref_enabled(user, "notify_interests", True):
                continue

            sent_today = (
                await db.execute(
                    select(func.count(UserNotification.id)).where(
                        UserNotification.user_id == user.id,
                        UserNotification.category == "interest_match",
                        UserNotification.created_at >= today_start,
                    )
                )
            ).scalar() or 0
            if sent_today >= daily_cap:
                continue

            preferred_genres: Set[str] = set()
            prof = profiles.get(user.id)
            if prof and prof.genre_scores_json:
                try:
                    raw_scores = json.loads(prof.genre_scores_json)
                    if isinstance(raw_scores, dict):
                        top_g = sorted(
                            raw_scores.items(), key=lambda kv: float(kv[1] or 0), reverse=True
                        )[:4]
                        preferred_genres.update(k for k, v in top_g if float(v or 0) > 0)
                except Exception:
                    pass
            for axis in user.preferences.get("taste_seed_axes", []) or []:
                preferred_genres.update(_AXIS_GENRE_MAP.get(axis, set()))
            if not preferred_genres:
                continue

            wl_ids = {
                row[0]
                for row in (
                    await db.execute(select(Watchlist.anime_id).where(Watchlist.user_id == user.id))
                ).all()
            }

            filter_18 = bool(user.preferences.get("filter_18_plus", True))
            remaining = daily_cap - int(sent_today)
            for aid, anime in anime_objs.items():
                if remaining <= 0:
                    break
                genres_set = anime_genres_by_id.get(aid, set())
                is_18 = (anime.age_rating or "").upper() in {"RX", "R18", "18+"} or "Hentai" in genres_set
                if aid in wl_ids or (filter_18 and is_18):
                    continue
                overlap = preferred_genres & genres_set
                if not overlap:
                    continue
                matched_genre = sorted(overlap)[0]
                display_title = anime.title_english or anime.title_romaji
                row = await NotificationService._create_notification_if_new(
                    db,
                    user_id=user.id,
                    category="interest_match",
                    title=f"Picked for you: {display_title}",
                    body=f"Matches your {matched_genre} interest profile (Score {anime.avg_score:.1f}).",
                    dedupe_key=f"interest:{aid}:{user.id}",
                    anime_id=aid,
                    route=f"/anime/{aid}",
                    image_url=anime.cover_image_medium or anime.cover_image_large,
                )
                if row is not None:
                    created += 1
                    remaining -= 1

        if created:
            await db.commit()
        return created

    @staticmethod
    async def cleanup_expired_notifications(db: AsyncSession) -> int:
        flags = await NotificationService.get_notification_flags(db)
        retention_days = max(1, int(flags.get("notifications_retention_days", 30) or 30))
        cutoff = datetime.utcnow() - timedelta(days=retention_days)
        res = await db.execute(
            delete(UserNotification).where(UserNotification.created_at < cutoff)
        )
        await db.commit()
        return int(res.rowcount or 0)

    @staticmethod
    async def run_periodic_dispatch(db: AsyncSession) -> AdminNotificationDispatchResponse:
        wl = await NotificationService.dispatch_watchlist_and_schedule_reminders(db)
        interests = await NotificationService.dispatch_interest_recommendations(db)
        cleaned = await NotificationService.cleanup_expired_notifications(db)
        return AdminNotificationDispatchResponse(
            watchlist_created=wl,
            interest_created=interests,
            cleaned_expired=cleaned,
        )

    @staticmethod
    async def admin_broadcast(
        db: AsyncSession,
        payload: AdminNotificationBroadcastRequest,
    ) -> int:
        flags = await NotificationService.get_notification_flags(db)
        if not bool(flags.get("feature_notifications_enabled", True)):
            return 0

        if payload.target_user_id is not None:
            target_ids = [payload.target_user_id]
        else:
            target_ids = [
                row[0]
                for row in (
                    await db.execute(select(User.id).where(User.is_active.is_(True)))
                ).all()
            ]
        if not target_ids:
            return 0

        stamp = int(datetime.now(timezone.utc).timestamp() * 1000)
        created = 0
        for uid in target_ids:
            row = await NotificationService._create_notification_if_new(
                db,
                user_id=uid,
                category=payload.category,
                title=payload.title.strip(),
                body=payload.body.strip(),
                dedupe_key=f"admin:{stamp}:{uid}",
                anime_id=payload.anime_id,
                route=payload.route,
            )
            if row is not None:
                created += 1

        if created:
            await db.commit()
        return created

    @staticmethod
    async def admin_get_stats(db: AsyncSession) -> AdminNotificationStatsResponse:
        total = (await db.execute(select(func.count(UserNotification.id)))).scalar() or 0
        unread = (
            await db.execute(
                select(func.count(UserNotification.id)).where(
                    UserNotification.is_read.is_(False)
                )
            )
        ).scalar() or 0
        cat_rows = (
            await db.execute(
                select(UserNotification.category, func.count(UserNotification.id)).group_by(
                    UserNotification.category
                )
            )
        ).all()
        subs = (
            await db.execute(select(func.count(AnimeNotificationSubscription.id)))
        ).scalar() or 0
        dev_rows = (
            await db.execute(
                select(UserDeviceToken.platform, func.count(UserDeviceToken.id))
                .where(UserDeviceToken.is_active.is_(True))
                .group_by(UserDeviceToken.platform)
            )
        ).all()
        flags = await NotificationService.get_notification_flags(db)

        return AdminNotificationStatsResponse(
            total_notifications=int(total),
            unread_notifications=int(unread),
            by_category={str(cat): int(cnt) for cat, cnt in cat_rows},
            active_subscriptions=int(subs),
            registered_devices_by_platform={str(plat): int(cnt) for plat, cnt in dev_rows},
            flags=flags,
        )
