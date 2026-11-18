import csv
import io
import json
import math
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple
from sqlalchemy import and_, delete, desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.admin import SearchTelemetry
from app.models.analytics import BehaviorEvent, UserBehaviorProfile
from app.models.anime import Anime, AnimeGenre
from app.models.community import FeedPost
from app.models.rating import AnimeRating
from app.models.user import User
from app.models.watchlist import Watchlist
from app.schemas.analytics import (
    ActionableInsightItem,
    BehaviorAnalyticsSummary,
    BehaviorEventBatchRequest,
    BehaviorEventBatchResponse,
    BehaviorFunnelStep,
    ClearHistoryResponse,
    CohortRetentionItem,
    CohortRetentionResponse,
    ContentPackRequest,
    ContentPackResponse,
    CreatorOpportunitiesResponse,
    CreatorOpportunityItem,
    DeviceBreakdownItem,
    FeatureAdoptionItem,
    LearnedAffinityItem,
    PersonalizedRecommendationItem,
    PersonalizedRecommendationsResponse,
    RawBehaviorEventItem,
    RawBehaviorEventsResponse,
    DeviceEnvironmentStatsResponse,
    SearchCtrItem,
    ShortFormScript,
    SocialThreadPack,
    UserBehaviorInsightsResponse,
    UserTimelineEventItem,
    UserTimelineResponse,
    YouTubePack,
)
from app.schemas.anime import AnimeListItem
from app.schemas.user import UserPreferencesData

_DISALLOWED_PROP_KEYS = {
    "email",
    "password",
    "token",
    "access_token",
    "refresh_token",
    "authorization",
    "otp",
    "code",
    "ip",
    "ip_address",
    "notes",
}

_TASTE_AXES = (
    "Psychological",
    "Adrenaline",
    "Emotion",
    "Worldbuilding",
    "Wholesome",
    "Classics",
)

_AXIS_GENRE_HINTS = {
    "Psychological": ("psych", "mystery", "thriller", "horror", "suspense"),
    "Adrenaline": ("action", "mecha", "sports", "martial"),
    "Emotion": ("drama", "romance", "music"),
    "Worldbuilding": ("fantasy", "sci-fi", "adventure", "supernatural", "mahou"),
    "Wholesome": ("comedy", "slice of life"),
}

_EVENT_BASE_WEIGHTS: Dict[str, float] = {
    "anime_completed": 3.2,
    "anime_rating": 2.6,
    "watchlist_add": 2.2,
    "watchlist_progress": 1.6,
    "streaming_click": 1.5,
    "trailer_click": 1.3,
    "anime_dwell": 1.2,
    "recommendation_click": 1.1,
    "anime_view": 0.9,
    "search_result_click": 0.8,
    "discover_click": 0.7,
    "feature_use": 0.5,
    "anime_dropped": -1.8,
}

_DECAY_HALF_LIFE_DAYS = 21.0
_DECAY_LAMBDA = math.log(2.0) / _DECAY_HALF_LIFE_DAYS


def _utc_now_naive() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _loads_dict(raw: Optional[str]) -> Dict[str, float]:
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
        if isinstance(parsed, dict):
            return {str(k): float(v) for k, v in parsed.items() if isinstance(v, (int, float))}
    except Exception:
        pass
    return {}


def _sanitize_properties(raw: Dict[str, Any]) -> Dict[str, Any]:
    clean: Dict[str, Any] = {}
    for key, val in list(raw.items())[:25]:
        k = str(key).strip().lower()[:40]
        if not k or k in _DISALLOWED_PROP_KEYS:
            continue
        if isinstance(val, (bool, int, float)):
            clean[k] = val
        elif isinstance(val, str):
            clean[k] = val.strip()[:180]
        elif isinstance(val, list):
            clean[k] = [str(x).strip()[:60] for x in val[:10]]
    return clean


def _era_bucket(season_year: Optional[int]) -> str:
    if not season_year:
        return "Timeless"
    if season_year >= 2020:
        return "2020s New Wave"
    if season_year >= 2012:
        return "2010s Modern Era"
    return "Classics (<2012)"


def _format_peak_window(hour_utc: Optional[int]) -> str:
    if hour_utc is None:
        return "Not enough activity yet"
    end_hour = (hour_utc + 2) % 24
    return f"{hour_utc:02d}:00–{end_hour:02d}:00 UTC"


def _to_anime_list_item(anime: Anime) -> AnimeListItem:
    return AnimeListItem(
        id=anime.id,
        anilist_id=anime.anilist_id,
        mal_id=anime.mal_id,
        title_romaji=anime.title_romaji,
        title_english=anime.title_english,
        title_native=anime.title_native,
        cover_image_large=anime.cover_image_large,
        cover_image_medium=anime.cover_image_medium,
        banner_image=anime.banner_image,
        status=anime.status,
        format=anime.format,
        episodes=anime.episodes,
        duration=anime.duration,
        season=anime.season,
        season_year=anime.season_year,
        avg_score=anime.avg_score,
        popularity=anime.popularity,
        short_description=anime.description[:220] if anime.description else None,
        genres=[g.genre for g in anime.genres] if anime.genres else [],
    )


def _anime_display_title(anime: Optional[Anime]) -> str:
    if not anime:
        return "Top Trending Anime"
    return anime.title_english or anime.title_romaji


def _axes_for_anime(genres: List[str], season_year: Optional[int]) -> Dict[str, float]:
    scores = {axis: 0.0 for axis in _TASTE_AXES}
    lower_genres = [g.lower() for g in genres]
    for g in lower_genres:
        for axis, hints in _AXIS_GENRE_HINTS.items():
            if any(h in g for h in hints):
                scores[axis] = min(1.0, scores[axis] + 0.5)
    if season_year is not None:
        if season_year < 2012:
            scores["Classics"] = 0.85
        elif season_year < 2018:
            scores["Classics"] = 0.40
        else:
            scores["Classics"] = 0.10
    return scores


class AnalyticsService:
    @staticmethod
    def _is_analytics_enabled(user: Optional[User]) -> bool:
        if user is None:
            return True
        prefs = UserPreferencesData.model_validate(user.preferences)
        return prefs.analytics_enabled

    @staticmethod
    async def ingest_event_batch(
        db: AsyncSession,
        *,
        batch: BehaviorEventBatchRequest,
        current_user: Optional[User],
    ) -> BehaviorEventBatchResponse:
        if current_user is not None and not AnalyticsService._is_analytics_enabled(current_user):
            return BehaviorEventBatchResponse(
                accepted=0,
                skipped_opt_out=True,
                profile_updated=False,
            )

        now = _utc_now_naive()
        anime_ids = {ev.anime_id for ev in batch.events if ev.anime_id is not None}
        existing_anime_map: Dict[int, Anime] = {}
        if anime_ids:
            rows = (
                await db.execute(
                    select(Anime)
                    .where(Anime.id.in_(anime_ids))
                    .options(selectinload(Anime.genres))
                )
            ).scalars().all()
            existing_anime_map = {a.id: a for a in rows}

        post_ids = {ev.post_id for ev in batch.events if ev.post_id is not None}
        existing_post_ids: set[int] = set()
        if post_ids:
            p_rows = (
                await db.execute(select(FeedPost.id).where(FeedPost.id.in_(post_ids)))
            ).scalars().all()
            existing_post_ids = set(p_rows)

        created_events: List[BehaviorEvent] = []
        for ev in batch.events:
            safe_props = _sanitize_properties(ev.properties)
            if ev.event_name == "search_executed":
                query_text = str(safe_props.get("query") or "").strip()
                res_count = int(ev.value or safe_props.get("result_count") or 0)
                if query_text:
                    safe_props["query"] = query_text[:120]
                    safe_props["result_count"] = res_count

            valid_anime_id = ev.anime_id if ev.anime_id in existing_anime_map else None
            valid_post_id = ev.post_id if ev.post_id in existing_post_ids else None
            client_ts = ev.client_timestamp
            if client_ts is not None and client_ts.tzinfo is not None:
                client_ts = client_ts.astimezone(timezone.utc).replace(tzinfo=None)

            row = BehaviorEvent(
                user_id=current_user.id if current_user else None,
                session_id=batch.session_id.strip()[:64],
                device_id=batch.device_id.strip()[:64] if batch.device_id else None,
                event_name=ev.event_name,
                category=ev.category,
                screen=ev.screen.strip()[:120] if ev.screen else None,
                anime_id=valid_anime_id,
                post_id=valid_post_id,
                duration_ms=ev.duration_ms,
                value=ev.value,
                device_class=ev.device_class.strip()[:24] if ev.device_class else None,
                platform=ev.platform.strip()[:24] if ev.platform else None,
                properties_json=json.dumps(safe_props) if safe_props else None,
                client_timestamp=client_ts,
                created_at=now,
            )
            db.add(row)
            created_events.append(row)

        profile_updated = False
        if current_user is not None and created_events:
            await AnalyticsService._apply_events_to_profile(
                db=db,
                user_id=current_user.id,
                events=created_events,
                anime_map=existing_anime_map,
                now=now,
            )
            profile_updated = True

        await db.commit()
        return BehaviorEventBatchResponse(
            accepted=len(created_events),
            skipped_opt_out=False,
            profile_updated=profile_updated,
        )

    @staticmethod
    async def _apply_events_to_profile(
        db: AsyncSession,
        *,
        user_id: int,
        events: List[BehaviorEvent],
        anime_map: Dict[int, Anime],
        now: datetime,
    ) -> UserBehaviorProfile:
        profile = (
            await db.execute(
                select(UserBehaviorProfile).where(UserBehaviorProfile.user_id == user_id)
            )
        ).scalar_one_or_none()
        if profile is None:
            profile = UserBehaviorProfile(
                user_id=user_id,
                total_events=0,
                total_dwell_seconds=0,
            )
            db.add(profile)

        genre_scores = _loads_dict(profile.genre_scores_json)
        format_scores = _loads_dict(profile.format_scores_json)
        era_scores = _loads_dict(profile.era_scores_json)
        axis_scores = _loads_dict(profile.axis_scores_json)
        active_hours = _loads_dict(profile.active_hours_json)
        device_counts = _loads_dict(profile.device_counts_json)
        feature_counts = _loads_dict(profile.feature_counts_json)

        if profile.last_event_at is not None:
            days_elapsed = max(0.0, (now - profile.last_event_at).total_seconds() / 86400.0)
            if days_elapsed > 0.05:
                decay = math.exp(-_DECAY_LAMBDA * days_elapsed)
                genre_scores = {k: round(v * decay, 4) for k, v in genre_scores.items() if abs(v * decay) >= 0.02}
                format_scores = {k: round(v * decay, 4) for k, v in format_scores.items() if abs(v * decay) >= 0.02}
                era_scores = {k: round(v * decay, 4) for k, v in era_scores.items() if abs(v * decay) >= 0.02}
                axis_scores = {k: round(v * decay, 4) for k, v in axis_scores.items() if abs(v * decay) >= 0.02}

        dwell_added = 0
        for ev in events:
            ts = ev.client_timestamp or ev.created_at or now
            hour_key = str(ts.hour)
            active_hours[hour_key] = active_hours.get(hour_key, 0.0) + 1.0

            if ev.device_class:
                device_counts[ev.device_class] = device_counts.get(ev.device_class, 0.0) + 1.0

            if ev.duration_ms and ev.duration_ms > 0 and ev.event_name.endswith("_dwell"):
                dwell_added += min(1800, int(ev.duration_ms // 1000))

            props = _loads_raw_props(ev.properties_json)
            feature_name = props.get("feature") or (ev.event_name if ev.category == "engagement" else None)
            if isinstance(feature_name, str) and feature_name:
                feature_counts[feature_name] = feature_counts.get(feature_name, 0.0) + 1.0

            weight = _EVENT_BASE_WEIGHTS.get(ev.event_name, 0.0)
            if ev.event_name == "anime_dwell" and ev.duration_ms:
                seconds = ev.duration_ms / 1000.0
                if seconds < 5:
                    weight = 0.2
                elif seconds >= 45:
                    weight = 1.8
            elif ev.event_name == "anime_rating" and ev.value is not None:
                if ev.value <= 4:
                    weight = -1.6
                elif ev.value >= 8:
                    weight = 3.0
                else:
                    weight = 1.1
            elif ev.event_name == "watchlist_add" and props.get("status") == "DROPPED":
                weight = -1.8

            if weight != 0.0 and ev.anime_id and ev.anime_id in anime_map:
                anime = anime_map[ev.anime_id]
                genres = [g.genre for g in anime.genres]
                for g in genres:
                    genre_scores[g] = round(max(-5.0, genre_scores.get(g, 0.0) + weight), 4)
                if anime.format:
                    format_scores[anime.format] = round(
                        max(0.0, format_scores.get(anime.format, 0.0) + max(0.0, weight)), 4
                    )
                era = _era_bucket(anime.season_year)
                era_scores[era] = round(max(0.0, era_scores.get(era, 0.0) + max(0.0, weight)), 4)

                anime_axes = _axes_for_anime(genres, anime.season_year)
                for axis, strength in anime_axes.items():
                    if strength > 0:
                        axis_scores[axis] = round(
                            max(0.0, axis_scores.get(axis, 0.0) + weight * strength),
                            4,
                        )
            elif weight != 0.0 and isinstance(props.get("genres"), list):
                for g in props["genres"]:
                    gs = str(g).strip()
                    if gs:
                        genre_scores[gs] = round(genre_scores.get(gs, 0.0) + weight, 4)

        profile.genre_scores_json = json.dumps(genre_scores)
        profile.format_scores_json = json.dumps(format_scores)
        profile.era_scores_json = json.dumps(era_scores)
        profile.axis_scores_json = json.dumps(axis_scores)
        profile.active_hours_json = json.dumps(active_hours)
        profile.device_counts_json = json.dumps(device_counts)
        profile.feature_counts_json = json.dumps(feature_counts)
        profile.total_events = (profile.total_events or 0) + len(events)
        profile.total_dwell_seconds = (profile.total_dwell_seconds or 0) + dwell_added
        profile.last_event_at = now
        profile.updated_at = now
        return profile

    @staticmethod
    async def get_user_behavior_insights(
        db: AsyncSession,
        *,
        user: User,
    ) -> UserBehaviorInsightsResponse:
        profile = (
            await db.execute(
                select(UserBehaviorProfile).where(UserBehaviorProfile.user_id == user.id)
            )
        ).scalar_one_or_none()

        enabled = AnalyticsService._is_analytics_enabled(user)
        if profile is None:
            return UserBehaviorInsightsResponse(
                user_id=user.id,
                username=user.username,
                email=user.email,
                lifecycle_tier="New User",
                analytics_enabled=enabled,
            )

        genre_scores = {k: v for k, v in _loads_dict(profile.genre_scores_json).items() if v > 0}
        format_scores = _loads_dict(profile.format_scores_json)
        era_scores = _loads_dict(profile.era_scores_json)
        axis_raw = _loads_dict(profile.axis_scores_json)
        hours = _loads_dict(profile.active_hours_json)
        devices = _loads_dict(profile.device_counts_json)
        features = _loads_dict(profile.feature_counts_json)

        def _top_items(source: Dict[str, float], limit: int = 5) -> List[LearnedAffinityItem]:
            total = sum(v for v in source.values() if v > 0) or 1.0
            ordered = sorted(source.items(), key=lambda x: x[1], reverse=True)[:limit]
            return [
                LearnedAffinityItem(
                    name=name,
                    score=round(val, 2),
                    share_percent=round((val / total) * 100.0, 1),
                )
                for name, val in ordered
                if val > 0
            ]

        max_axis = max(axis_raw.values()) if axis_raw else 1.0
        max_axis = max(max_axis, 1.0)
        normalized_axes = {
            axis: round(min(1.0, max(0.0, axis_raw.get(axis, 0.0) / max_axis)), 3)
            for axis in _TASTE_AXES
        }

        peak_hour: Optional[int] = None
        if hours:
            peak_hour = int(max(hours.items(), key=lambda x: x[1])[0])
        preferred_device = "Unknown"
        if devices:
            preferred_device = max(devices.items(), key=lambda x: x[1])[0]

        now = datetime.utcnow()
        lifecycle_tier = "New User"
        if profile.total_events > 0:
            if profile.last_event_at:
                days_since = (now - profile.last_event_at).days
                if profile.total_events >= 35 and days_since <= 2:
                    lifecycle_tier = "Power User"
                elif days_since <= 7:
                    lifecycle_tier = "Regular Explorer"
                elif days_since <= 21:
                    lifecycle_tier = "Casual / Declining"
                else:
                    lifecycle_tier = "Dormant / At-Risk"
            else:
                lifecycle_tier = "Casual Explorer"

        return UserBehaviorInsightsResponse(
            user_id=user.id,
            username=user.username,
            email=user.email,
            lifecycle_tier=lifecycle_tier,
            analytics_enabled=enabled,
            total_events=profile.total_events,
            total_dwell_minutes=round(profile.total_dwell_seconds / 60),
            peak_hour_utc=peak_hour,
            peak_window_label=_format_peak_window(peak_hour),
            preferred_device=preferred_device,
            top_genres=_top_items(genre_scores, limit=6),
            top_formats=_top_items(format_scores, limit=4),
            top_eras=_top_items(era_scores, limit=4),
            axis_scores=normalized_axes,
            top_features=_top_items(features, limit=5),
            last_event_at=profile.last_event_at,
        )

    @staticmethod
    async def get_user_activity_timeline(
        db: AsyncSession,
        *,
        user_id: int,
        limit: int = 50,
    ) -> UserTimelineResponse:
        from app.models.anime import Anime

        stmt = (
            select(
                BehaviorEvent,
                Anime.title_romaji.label("anime_title"),
            )
            .outerjoin(Anime, BehaviorEvent.anime_id == Anime.id)
            .where(BehaviorEvent.user_id == user_id)
            .order_by(BehaviorEvent.created_at.desc())
            .limit(limit)
        )
        res = await db.execute(stmt)
        rows = res.all()

        items = []
        for event, anime_title in rows:
            items.append(
                UserTimelineEventItem(
                    id=event.id,
                    event_name=event.event_name,
                    category=event.category,
                    screen=event.screen,
                    anime_id=event.anime_id,
                    anime_title=anime_title,
                    post_id=event.post_id,
                    duration_ms=event.duration_ms,
                    device_class=event.device_class,
                    platform=event.platform,
                    properties_json=event.properties_json,
                    created_at=event.created_at,
                )
            )

        return UserTimelineResponse(
            user_id=user_id,
            total_events_returned=len(items),
            events=items,
        )

    @staticmethod
    async def clear_user_history(
        db: AsyncSession,
        *,
        user: User,
    ) -> ClearHistoryResponse:
        count_stmt = select(func.count(BehaviorEvent.id)).where(BehaviorEvent.user_id == user.id)
        deleted_count = (await db.execute(count_stmt)).scalar_one()
        await db.execute(delete(BehaviorEvent).where(BehaviorEvent.user_id == user.id))
        await db.execute(
            delete(UserBehaviorProfile).where(UserBehaviorProfile.user_id == user.id)
        )
        await db.commit()
        return ClearHistoryResponse(deleted_events=deleted_count, profile_reset=True)

    @staticmethod
    async def get_personalized_recommendations(
        db: AsyncSession,
        *,
        current_user: Optional[User],
        limit: int = 12,
    ) -> PersonalizedRecommendationsResponse:
        genre_affinity: Dict[str, float] = defaultdict(float)
        format_affinity: Dict[str, float] = defaultdict(float)
        exclude_anime_ids: set[int] = set()
        analyzed_signals = 0
        has_watchlist = False
        has_behavior = False

        if current_user is not None:
            wl_rows = (
                await db.execute(
                    select(Watchlist)
                    .where(Watchlist.user_id == current_user.id)
                    .options(selectinload(Watchlist.anime).selectinload(Anime.genres))
                )
            ).scalars().all()
            for entry in wl_rows:
                exclude_anime_ids.add(entry.anime_id)
                if not entry.anime:
                    continue
                has_watchlist = True
                analyzed_signals += 1
                w = 1.8 if entry.status in {"COMPLETED", "WATCHING", "REWATCHING"} else 0.9
                if entry.status == "DROPPED":
                    w = -1.5
                elif entry.score and entry.score >= 8.0:
                    w += 1.2
                for g in entry.anime.genres:
                    genre_affinity[g.genre] += w
                if entry.anime.format and w > 0:
                    format_affinity[entry.anime.format] += w

            profile = (
                await db.execute(
                    select(UserBehaviorProfile).where(UserBehaviorProfile.user_id == current_user.id)
                )
            ).scalar_one_or_none()
            if profile and profile.total_events > 0:
                has_behavior = True
                analyzed_signals += profile.total_events
                for g, sc in _loads_dict(profile.genre_scores_json).items():
                    genre_affinity[g] += sc * 0.65
                for f, sc in _loads_dict(profile.format_scores_json).items():
                    format_affinity[f] += sc * 0.5

        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.avg_score), desc(Anime.popularity))
            .limit(120)
        )
        candidates = (await db.execute(stmt)).scalars().all()
        top_positive_genres = [
            g for g, v in sorted(genre_affinity.items(), key=lambda x: x[1], reverse=True) if v > 0
        ][:5]

        scored: List[Tuple[float, Anime, List[str]]] = []
        for anime in candidates:
            if anime.id in exclude_anime_ids:
                continue
            genres = [g.genre for g in anime.genres]
            matched_genres = [g for g in genres if genre_affinity.get(g, 0.0) > 0]
            affinity_score = sum(genre_affinity.get(g, 0.0) for g in genres)
            if anime.format:
                affinity_score += format_affinity.get(anime.format, 0.0) * 0.25
            quality_score = (anime.avg_score or 7.2) * 0.8 + math.log10(max(10, anime.popularity or 10)) * 0.35
            total_score = affinity_score * 1.4 + quality_score
            scored.append((total_score, anime, matched_genres))

        scored.sort(key=lambda x: x[0], reverse=True)

        items: List[PersonalizedRecommendationItem] = []
        seen_titles: set[str] = set()
        for total_score, anime, matched_genres in scored:
            title_key = (anime.title_english or anime.title_romaji or "").strip().lower()
            if title_key and title_key in seen_titles:
                continue
            if title_key:
                seen_titles.add(title_key)

            genres = [g.genre for g in anime.genres]
            axes = _axes_for_anime(genres, anime.season_year)
            primary_axis = max(axes.items(), key=lambda x: x[1])[0]

            raw_pct = 74 + min(24, int(max(0.0, total_score) * 2.1))
            if top_positive_genres and matched_genres:
                shown_genres = " & ".join(matched_genres[:2])
                if has_behavior and not has_watchlist:
                    reason = f"Learned from your {shown_genres} browsing & dwell activity"
                elif has_behavior and has_watchlist:
                    reason = f"Matches your {shown_genres} taste & recent exploring"
                else:
                    reason = f"Aligned with your {shown_genres} watchlist picks"
            else:
                reason = f"Community standout in {primary_axis} (rated {anime.avg_score or 8.0}/10)"

            signals: List[str] = []
            if has_watchlist:
                signals.append("watchlist")
            if has_behavior:
                signals.append("behavior_dwell")
            if not signals:
                signals.append("community_score")

            items.append(
                PersonalizedRecommendationItem(
                    anime=_to_anime_list_item(anime),
                    match_percent=min(99, max(62, raw_pct)),
                    reason=reason,
                    primary_axis=primary_axis,
                    signals_used=signals,
                )
            )
            if len(items) >= limit:
                break

        learning_source = (
            "hybrid"
            if (has_watchlist and has_behavior)
            else ("implicit_behavior" if has_behavior else ("watchlist" if has_watchlist else "popularity"))
        )
        return PersonalizedRecommendationsResponse(
            items=items,
            learning_source=learning_source,
            analyzed_signals=analyzed_signals,
        )

    @staticmethod
    async def get_platform_behavior_analytics(
        db: AsyncSession,
        *,
        window_days: int = 30,
    ) -> BehaviorAnalyticsSummary:
        now = _utc_now_naive()
        since = now - timedelta(days=window_days)
        since_1d = now - timedelta(days=1)
        since_7d = now - timedelta(days=7)

        events = (
            await db.execute(
                select(BehaviorEvent)
                .where(BehaviorEvent.created_at >= since)
                .order_by(BehaviorEvent.created_at.asc())
            )
        ).scalars().all()

        dau_actors = set()
        wau_actors = set()
        session_timestamps: Dict[str, List[datetime]] = defaultdict(list)
        device_events: Counter[str] = Counter()
        device_errors: Counter[str] = Counter()
        device_dwells: Dict[str, List[float]] = defaultdict(list)
        feature_sessions: Dict[str, set[str]] = defaultdict(set)
        feature_hits: Counter[str] = Counter()

        anime_views = 0
        wl_adds = 0
        wl_progress = 0
        wl_completed = 0
        post_opened = 0
        post_published = 0
        post_discarded = 0
        rec_impressions = 0
        rec_clicks = 0
        error_count = 0

        search_queries: Counter[str] = Counter()
        search_clicks: Counter[str] = Counter()
        search_ranks: Dict[str, List[float]] = defaultdict(list)

        for ev in events:
            actor_key = f"u:{ev.user_id}" if ev.user_id else f"s:{ev.session_id}"
            if ev.created_at >= since_1d:
                dau_actors.add(actor_key)
            if ev.created_at >= since_7d:
                wau_actors.add(actor_key)

            session_timestamps[ev.session_id].append(ev.created_at)
            dc = ev.device_class or "unknown"
            device_events[dc] += 1
            if ev.category == "error" or ev.event_name == "app_error":
                device_errors[dc] += 1
                error_count += 1
            if ev.duration_ms and ev.event_name.endswith("_dwell"):
                device_dwells[dc].append(ev.duration_ms / 1000.0)

            props = _loads_raw_props(ev.properties_json)
            if ev.event_name == "anime_view":
                anime_views += 1
            elif ev.event_name == "watchlist_add":
                wl_adds += 1
            elif ev.event_name == "watchlist_progress":
                wl_progress += 1
            elif ev.event_name == "anime_completed":
                wl_completed += 1
            elif ev.event_name == "post_editor_open":
                post_opened += 1
            elif ev.event_name == "post_publish":
                post_published += 1
            elif ev.event_name == "post_discard":
                post_discarded += 1
            elif ev.event_name == "recommendation_impression":
                rec_impressions += 1
            elif ev.event_name == "recommendation_click":
                rec_clicks += 1
            elif ev.event_name == "search_executed":
                q = str(props.get("query") or "").strip().lower()
                if q:
                    search_queries[q] += 1
            elif ev.event_name == "search_result_click":
                q = str(props.get("query") or "").strip().lower()
                if q:
                    search_clicks[q] += 1
                    if ev.value is not None:
                        search_ranks[q].append(float(ev.value))

            if ev.event_name in {"feature_use", "streaming_click", "trailer_click", "command_palette_open"}:
                feat = str(props.get("feature") or ev.event_name)
                feature_hits[feat] += 1
                feature_sessions[feat].add(ev.session_id)

        durations = [
            max(0.5, (max(ts_list) - min(ts_list)).total_seconds() / 60.0)
            for ts_list in session_timestamps.values()
            if len(ts_list) >= 2
        ]
        avg_session_min = round(sum(durations) / len(durations), 1) if durations else 0.0
        rec_ctr = round((rec_clicks / rec_impressions) * 100.0, 1) if rec_impressions > 0 else 0.0

        base_views = max(anime_views, 1)
        watchlist_funnel = [
            BehaviorFunnelStep(step="Anime Viewed", count=anime_views, conversion_percent=100.0 if anime_views else 0.0),
            BehaviorFunnelStep(step="Added to Watchlist", count=wl_adds, conversion_percent=round((wl_adds / base_views) * 100.0, 1)),
            BehaviorFunnelStep(step="Episode Progressed", count=wl_progress, conversion_percent=round((wl_progress / base_views) * 100.0, 1)),
            BehaviorFunnelStep(step="Series Completed", count=wl_completed, conversion_percent=round((wl_completed / base_views) * 100.0, 1)),
        ]

        base_posts = max(post_opened, 1)
        post_editor_funnel = [
            BehaviorFunnelStep(step="Editor Opened", count=post_opened, conversion_percent=100.0 if post_opened else 0.0),
            BehaviorFunnelStep(step="Published", count=post_published, conversion_percent=round((post_published / base_posts) * 100.0, 1)),
            BehaviorFunnelStep(step="Discarded Draft", count=post_discarded, conversion_percent=round((post_discarded / base_posts) * 100.0, 1)),
        ]

        device_breakdown = [
            DeviceBreakdownItem(
                device_class=dc,
                events=cnt,
                errors=device_errors.get(dc, 0),
                avg_dwell_seconds=round(
                    sum(device_dwells[dc]) / len(device_dwells[dc]), 1
                )
                if device_dwells[dc]
                else 0.0,
            )
            for dc, cnt in device_events.most_common(8)
        ]

        feature_adoption = [
            FeatureAdoptionItem(
                feature=feat,
                hits=cnt,
                unique_sessions=len(feature_sessions[feat]),
            )
            for feat, cnt in feature_hits.most_common(8)
        ]

        search_intelligence: List[SearchCtrItem] = []
        for q, count in search_queries.most_common(12):
            clicks = search_clicks.get(q, 0)
            ranks = search_ranks.get(q, [])
            search_intelligence.append(
                SearchCtrItem(
                    query=q,
                    searches=count,
                    clicks=clicks,
                    ctr_percent=round((clicks / count) * 100.0, 1),
                    avg_clicked_rank=round(sum(ranks) / len(ranks), 1) if ranks else None,
                )
            )

        insights: List[ActionableInsightItem] = []
        low_ctr_queries = [s for s in search_intelligence if s.searches >= 3 and s.ctr_percent < 20.0]
        if low_ctr_queries:
            top_miss = low_ctr_queries[0]
            insights.append(
                ActionableInsightItem(
                    severity="high",
                    category="Search Demand",
                    title=f"Low-CTR search topic: '{top_miss.query}'",
                    detail=f"{top_miss.searches} searches with only {top_miss.ctr_percent}% clicks — great candidate to import or cover in a YT Short.",
                    metric_badge=f"{top_miss.ctr_percent}% CTR",
                )
            )

        if post_opened >= 3 and post_discarded > post_published:
            insights.append(
                ActionableInsightItem(
                    severity="medium",
                    category="Community UX",
                    title="High Post Editor draft discard rate",
                    detail=f"{post_discarded} discarded vs {post_published} published. Check compact screen editor templates or quick prompts.",
                    metric_badge=f"{post_discarded} discards",
                )
            )

        for db_item in device_breakdown:
            if db_item.events >= 10 and (db_item.errors / db_item.events) >= 0.1:
                insights.append(
                    ActionableInsightItem(
                        severity="high",
                        category="Device Stability",
                        title=f"Elevated error rate on {db_item.device_class}",
                        detail=f"{db_item.errors} errors across {db_item.events} events on {db_item.device_class} layouts.",
                        metric_badge=f"{db_item.errors} errors",
                    )
                )

        if rec_impressions >= 5:
            insights.append(
                ActionableInsightItem(
                    severity="info",
                    category="Personalization",
                    title="Adaptive Recommendation CTR",
                    detail=f"'Picked For You' converted {rec_clicks} clicks out of {rec_impressions} impressions.",
                    metric_badge=f"{rec_ctr}% CTR",
                )
            )

        return BehaviorAnalyticsSummary(
            window_days=window_days,
            total_events=len(events),
            dau=len(dau_actors),
            wau=len(wau_actors),
            active_sessions=len(session_timestamps),
            avg_session_minutes=avg_session_min,
            recommendation_ctr_percent=rec_ctr,
            error_events_count=error_count,
            watchlist_funnel=watchlist_funnel,
            post_editor_funnel=post_editor_funnel,
            device_breakdown=device_breakdown,
            feature_adoption=feature_adoption,
            search_intelligence=search_intelligence,
            actionable_insights=insights,
        )

    @staticmethod
    async def get_cohort_retention(
        db: AsyncSession,
        *,
        weeks: int = 8,
    ) -> CohortRetentionResponse:
        now = _utc_now_naive()
        # Find start of current week (Monday 00:00:00)
        current_monday = (now - timedelta(days=now.weekday())).replace(
            hour=0, minute=0, second=0, microsecond=0
        )

        intervals: List[Tuple[datetime, datetime, str]] = []
        for i in range(weeks - 1, -1, -1):
            w_start = current_monday - timedelta(weeks=i)
            w_end = w_start + timedelta(days=7)
            w_label = f"{w_start.strftime('%b %d')} - {(w_end - timedelta(days=1)).strftime('%b %d')}"
            intervals.append((w_start, w_end, w_label))

        earliest_date = intervals[0][0]

        users_stmt = select(User.id, User.created_at).where(User.created_at >= earliest_date)
        users_res = await db.execute(users_stmt)
        user_rows = users_res.all()

        cohort_users: Dict[int, List[Tuple[int, datetime]]] = defaultdict(list)
        all_user_ids: List[int] = []
        for u_id, created_at in user_rows:
            all_user_ids.append(u_id)
            for idx, (w_start, w_end, _) in enumerate(intervals):
                if w_start <= created_at < w_end:
                    cohort_users[idx].append((u_id, created_at))
                    break

        user_events: Dict[int, List[datetime]] = defaultdict(list)
        if all_user_ids:
            ev_stmt = select(BehaviorEvent.user_id, BehaviorEvent.created_at).where(
                BehaviorEvent.user_id.in_(all_user_ids)
            )
            ev_res = await db.execute(ev_stmt)
            for u_id, ev_created in ev_res.all():
                if u_id:
                    user_events[u_id].append(ev_created)

        cohort_items: List[CohortRetentionItem] = []
        d1_pcts: List[float] = []
        d7_pcts: List[float] = []
        d14_pcts: List[float] = []
        d30_pcts: List[float] = []

        for idx, (w_start, _, w_label) in enumerate(intervals):
            members = cohort_users.get(idx, [])
            new_users = len(members)
            days_since_cohort_start = (now - w_start).total_seconds() / 86400.0

            if new_users == 0:
                cohort_items.append(
                    CohortRetentionItem(
                        cohort_week=w_label,
                        start_date=w_start.strftime("%Y-%m-%d"),
                        new_users=0,
                        day_1_pct=0.0 if days_since_cohort_start >= 1 else None,
                        day_7_pct=0.0 if days_since_cohort_start >= 7 else None,
                        day_14_pct=0.0 if days_since_cohort_start >= 14 else None,
                        day_30_pct=0.0 if days_since_cohort_start >= 30 else None,
                        day_1_count=0,
                        day_7_count=0,
                        day_14_count=0,
                        day_30_count=0,
                    )
                )
                continue

            d1_count = 0
            d7_count = 0
            d14_count = 0
            d30_count = 0

            for u_id, u_created in members:
                events = user_events.get(u_id, [])
                has_d1 = any((ev - u_created).total_seconds() >= 86400 for ev in events)
                has_d7 = any((ev - u_created).total_seconds() >= 7 * 86400 for ev in events)
                has_d14 = any((ev - u_created).total_seconds() >= 14 * 86400 for ev in events)
                has_d30 = any((ev - u_created).total_seconds() >= 30 * 86400 for ev in events)

                if has_d1:
                    d1_count += 1
                if has_d7:
                    d7_count += 1
                if has_d14:
                    d14_count += 1
                if has_d30:
                    d30_count += 1

            d1_pct = round((d1_count / new_users) * 100, 1) if days_since_cohort_start >= 1 else None
            d7_pct = round((d7_count / new_users) * 100, 1) if days_since_cohort_start >= 7 else None
            d14_pct = round((d14_count / new_users) * 100, 1) if days_since_cohort_start >= 14 else None
            d30_pct = round((d30_count / new_users) * 100, 1) if days_since_cohort_start >= 30 else None

            if d1_pct is not None:
                d1_pcts.append(d1_pct)
            if d7_pct is not None:
                d7_pcts.append(d7_pct)
            if d14_pct is not None:
                d14_pcts.append(d14_pct)
            if d30_pct is not None:
                d30_pcts.append(d30_pct)

            cohort_items.append(
                CohortRetentionItem(
                    cohort_week=w_label,
                    start_date=w_start.strftime("%Y-%m-%d"),
                    new_users=new_users,
                    day_1_pct=d1_pct,
                    day_7_pct=d7_pct,
                    day_14_pct=d14_pct,
                    day_30_pct=d30_pct,
                    day_1_count=d1_count if d1_pct is not None else None,
                    day_7_count=d7_count if d7_pct is not None else None,
                    day_14_count=d14_count if d14_pct is not None else None,
                    day_30_count=d30_count if d30_pct is not None else None,
                )
            )

        avg_d1 = round(sum(d1_pcts) / len(d1_pcts), 1) if d1_pcts else 0.0
        avg_d7 = round(sum(d7_pcts) / len(d7_pcts), 1) if d7_pcts else 0.0
        avg_d14 = round(sum(d14_pcts) / len(d14_pcts), 1) if d14_pcts else 0.0
        avg_d30 = round(sum(d30_pcts) / len(d30_pcts), 1) if d30_pcts else 0.0

        return CohortRetentionResponse(
            generated_at=now,
            weeks_analyzed=weeks,
            cohorts=cohort_items,
            avg_day_1_pct=avg_d1,
            avg_day_7_pct=avg_d7,
            avg_day_14_pct=avg_d14,
            avg_day_30_pct=avg_d30,
        )

    @staticmethod
    async def generate_analytics_csv(db: AsyncSession) -> str:
        summary = await AnalyticsService.get_platform_behavior_analytics(db, window_days=30)
        cohorts_data = await AnalyticsService.get_cohort_retention(db, weeks=8)

        output = io.StringIO()
        writer = csv.writer(output)

        # 1. Header
        writer.writerow(["# ANITRACK ENTERPRISE ANALYTICS EXPORT"])
        writer.writerow(["# Generated At", _utc_now_naive().isoformat()])
        writer.writerow([])

        # 2. Executive Overview
        writer.writerow(["--- 1. EXECUTIVE KPI OVERVIEW (30-DAY WINDOW) ---"])
        writer.writerow(["Metric", "Value"])
        writer.writerow(["Total Events Recorded", summary.total_events])
        writer.writerow(["Daily Active Users (DAU)", summary.dau])
        writer.writerow(["Weekly Active Users (WAU)", summary.wau])
        writer.writerow(["Active Sessions", summary.active_sessions])
        writer.writerow(["Avg Session Minutes", f"{summary.avg_session_minutes:.1f} min"])
        writer.writerow(["Personalized Rec CTR", f"{summary.recommendation_ctr_percent:.1f}%"])
        writer.writerow(["Error Events", summary.error_events_count])
        writer.writerow([])

        # 3. Funnel Drop-off
        writer.writerow(["--- 2. WATCHLIST CONVERSION FUNNEL ---"])
        writer.writerow(["Step Name", "Event Count", "Step Conversion %"])
        for s in summary.watchlist_funnel:
            writer.writerow([s.step, s.count, f"{s.conversion_percent}%"])
        writer.writerow([])

        # 4. Cohort Retention Matrix
        writer.writerow(["--- 3. COHORT RETENTION MATRIX (8 WEEKS) ---"])
        writer.writerow(["Cohort Week", "Start Date", "New Users", "Day 1 %", "Day 7 %", "Day 14 %", "Day 30 %"])
        for c in cohorts_data.cohorts:
            writer.writerow([
                c.cohort_week,
                c.start_date,
                c.new_users,
                f"{c.day_1_pct}%" if c.day_1_pct is not None else "Pending",
                f"{c.day_7_pct}%" if c.day_7_pct is not None else "Pending",
                f"{c.day_14_pct}%" if c.day_14_pct is not None else "Pending",
                f"{c.day_30_pct}%" if c.day_30_pct is not None else "Pending",
            ])
        writer.writerow([])

        # 5. Search Intelligence & CTR
        writer.writerow(["--- 4. SEARCH QUERIES & CTR INTELLIGENCE ---"])
        writer.writerow(["Search Query", "Search Volume", "Result Clicks", "CTR %", "Avg Click Rank"])
        for sq in summary.search_intelligence:
            writer.writerow([
                sq.query,
                sq.searches,
                sq.clicks,
                f"{sq.ctr_percent}%",
                f"{sq.avg_clicked_rank:.1f}" if sq.avg_clicked_rank is not None else "N/A",
            ])
        writer.writerow([])

        # 6. Device Breakdown
        writer.writerow(["--- 5. DEVICE DISTRIBUTION & RELIABILITY ---"])
        writer.writerow(["Device Class", "Events", "Errors", "Avg Dwell (sec)"])
        for d in summary.device_breakdown:
            writer.writerow([d.device_class, d.events, d.errors, f"{d.avg_dwell_seconds:.1f}s"])
        writer.writerow([])

        return output.getvalue()

    @staticmethod
    async def get_creator_opportunities(
        db: AsyncSession,
        *,
        limit: int = 8,
    ) -> CreatorOpportunitiesResponse:
        now = _utc_now_naive()
        since_7d = now - timedelta(days=7)

        recent_events = (
            await db.execute(
                select(BehaviorEvent).where(BehaviorEvent.created_at >= since_7d)
            )
        ).scalars().all()

        hour_counts: Counter[int] = Counter()
        anime_views_7d: Counter[int] = Counter()
        anime_wl_adds_7d: Counter[int] = Counter()
        anime_dwells_7d: Dict[int, List[float]] = defaultdict(list)

        for ev in recent_events:
            hour_counts[ev.created_at.hour] += 1
            if ev.anime_id:
                if ev.event_name in {"anime_view", "discover_click", "search_result_click"}:
                    anime_views_7d[ev.anime_id] += 1
                elif ev.event_name == "watchlist_add":
                    anime_wl_adds_7d[ev.anime_id] += 1
                elif ev.event_name == "anime_dwell" and ev.duration_ms:
                    anime_dwells_7d[ev.anime_id].append(ev.duration_ms / 1000.0)

        peak_hour = hour_counts.most_common(1)[0][0] if hour_counts else None
        peak_window = _format_peak_window(peak_hour)

        anime_rows = (
            await db.execute(
                select(Anime)
                .options(selectinload(Anime.genres))
                .order_by(desc(Anime.trending), desc(Anime.popularity))
                .limit(60)
            )
        ).scalars().all()
        anime_by_id = {a.id: a for a in anime_rows}

        missing_ids = [aid for aid in anime_views_7d if aid not in anime_by_id]
        if missing_ids:
            extra_rows = (
                await db.execute(
                    select(Anime)
                    .where(Anime.id.in_(missing_ids))
                    .options(selectinload(Anime.genres))
                )
            ).scalars().all()
            for a in extra_rows:
                anime_by_id[a.id] = a

        # Precompute watchlist completion rates & rating spread
        wl_stats_rows = (
            await db.execute(
                select(Watchlist.anime_id, Watchlist.status, func.count(Watchlist.id))
                .group_by(Watchlist.anime_id, Watchlist.status)
            )
        ).all()
        wl_totals: Counter[int] = Counter()
        wl_completed: Counter[int] = Counter()
        wl_dropped: Counter[int] = Counter()
        for aid, status_str, cnt in wl_stats_rows:
            wl_totals[aid] += cnt
            if status_str == "COMPLETED":
                wl_completed[aid] += cnt
            elif status_str == "DROPPED":
                wl_dropped[aid] += cnt

        rating_rows = (
            await db.execute(select(AnimeRating.anime_id, AnimeRating.rating))
        ).all()
        ratings_by_anime: Dict[int, List[int]] = defaultdict(list)
        for aid, score_val in rating_rows:
            ratings_by_anime[aid].append(score_val)

        opportunities: List[CreatorOpportunityItem] = []

        # 1. Breakout Rising Anime
        breakout_candidates = sorted(
            anime_by_id.values(),
            key=lambda a: (
                anime_views_7d[a.id] * 2.5
                + anime_wl_adds_7d[a.id] * 4.0
                + ((a.trending or 0) * 0.05)
                + ((a.avg_score or 7.0) * 0.8)
            ),
            reverse=True,
        )
        for a in breakout_candidates[:3]:
            views = anime_views_7d[a.id]
            adds = anime_wl_adds_7d[a.id]
            dwells = anime_dwells_7d[a.id]
            avg_dwell = round(sum(dwells) / len(dwells), 1) if dwells else 0.0
            total_wl = wl_totals.get(a.id, 0)
            comp_rate = round((wl_completed.get(a.id, 0) / total_wl) * 100.0, 1) if total_wl else 0.0
            score = round(min(99.0, 62.0 + views * 2.2 + adds * 3.5 + (a.avg_score or 7.5) * 1.4), 1)
            title_str = _anime_display_title(a)
            opportunities.append(
                CreatorOpportunityItem(
                    opportunity_id=f"breakout_{a.id}",
                    opportunity_type="breakout_rising",
                    badge_label="POST NOW · BREAKOUT",
                    title=f"Spotlight: {title_str}",
                    hook_angle=(
                        f"{views} recent views, {adds} watchlist adds & {avg_dwell}s avg dwell — viewers are actively discovering this."
                        if views > 0
                        else f"High trending momentum ({a.avg_score or 'Top'} score) ready for a fast Shorts breakdown."
                    ),
                    opportunity_score=score,
                    anime_id=a.id,
                    anime_title=title_str,
                    cover_image=a.cover_image_large or a.cover_image_medium,
                    banner_image=a.banner_image,
                    genres=[g.genre for g in a.genres],
                    avg_score=a.avg_score,
                    view_velocity_7d=views,
                    avg_dwell_seconds=avg_dwell,
                    watchlist_adds_7d=adds,
                    completion_rate_percent=comp_rate,
                    recommended_formats=["YouTube Shorts (35s)", "Instagram Reel", "YouTube Deep-Dive"],
                )
            )

        # 2. High-Demand Search Gaps (from SearchTelemetry)
        zero_rows = (
            await db.execute(
                select(SearchTelemetry.query, func.count(SearchTelemetry.id))
                .where(SearchTelemetry.result_count == 0)
                .group_by(SearchTelemetry.query)
                .order_by(desc(func.count(SearchTelemetry.id)))
                .limit(3)
            )
        ).all()
        for q_text, hits in zero_rows:
            opportunities.append(
                CreatorOpportunityItem(
                    opportunity_id=f"search_gap_{abs(hash(q_text)) % 100000}",
                    opportunity_type="search_gap",
                    badge_label="UNTAPPED DEMAND",
                    title=f"Search Gap: \"{q_text}\"",
                    hook_angle=f"Searched {hits} times with 0 catalog matches — viewers want answers or recommendations on this query.",
                    opportunity_score=round(min(97.0, 68.0 + hits * 4.5), 1),
                    search_hits=hits,
                    recommended_formats=["YouTube Shorts FAQ", "X / Threads Poll", "TikTok Answer"],
                )
            )

        # 3. Polarizing Debate & 4. Hidden Gems
        for a in anime_by_id.values():
            r_list = ratings_by_anime.get(a.id, [])
            total_wl = wl_totals.get(a.id, 0)
            drop_rate = (wl_dropped.get(a.id, 0) / total_wl) if total_wl else 0.0
            comp_rate = round((wl_completed.get(a.id, 0) / total_wl) * 100.0, 1) if total_wl else 0.0
            title_str = _anime_display_title(a)
            dwells = anime_dwells_7d[a.id]
            avg_dwell = round(sum(dwells) / len(dwells), 1) if dwells else 0.0

            spread = 0.0
            if len(r_list) >= 2:
                mean_r = sum(r_list) / len(r_list)
                spread = math.sqrt(sum((x - mean_r) ** 2 for x in r_list) / len(r_list))

            if spread >= 1.8 or drop_rate >= 0.25:
                opportunities.append(
                    CreatorOpportunityItem(
                        opportunity_id=f"debate_{a.id}",
                        opportunity_type="polarizing_debate",
                        badge_label="HIGH COMMENTS · DEBATE",
                        title=f"Debate: Is {title_str} Worth It?",
                        hook_angle=f"Split audience reception (drop rate {round(drop_rate * 100)}%, rating spread {spread:.1f}) drives strong comment engagement.",
                        opportunity_score=round(min(95.0, 66.0 + spread * 8.0 + drop_rate * 30.0), 1),
                        anime_id=a.id,
                        anime_title=title_str,
                        cover_image=a.cover_image_large or a.cover_image_medium,
                        banner_image=a.banner_image,
                        genres=[g.genre for g in a.genres],
                        avg_score=a.avg_score,
                        view_velocity_7d=anime_views_7d[a.id],
                        avg_dwell_seconds=avg_dwell,
                        watchlist_adds_7d=anime_wl_adds_7d[a.id],
                        completion_rate_percent=comp_rate,
                        recommended_formats=["YouTube Debate Short", "Instagram Carousel", "Community Poll"],
                    )
                )
            elif (a.avg_score or 0) >= 8.2 and (a.popularity or 0) < 120000:
                opportunities.append(
                    CreatorOpportunityItem(
                        opportunity_id=f"gem_{a.id}",
                        opportunity_type="hidden_gem",
                        badge_label="UNDERRATED GEM",
                        title=f"Hidden Gem: {title_str}",
                        hook_angle=f"Strong {a.avg_score}/10 rating & {comp_rate}% completion while still under-discussed — high save/bookmark potential.",
                        opportunity_score=round(min(94.0, 64.0 + (a.avg_score or 8.0) * 2.5), 1),
                        anime_id=a.id,
                        anime_title=title_str,
                        cover_image=a.cover_image_large or a.cover_image_medium,
                        banner_image=a.banner_image,
                        genres=[g.genre for g in a.genres],
                        avg_score=a.avg_score,
                        view_velocity_7d=anime_views_7d[a.id],
                        avg_dwell_seconds=avg_dwell,
                        watchlist_adds_7d=anime_wl_adds_7d[a.id],
                        completion_rate_percent=comp_rate,
                        recommended_formats=["Save-Worthy Reel", "Hidden Gems Compilation", "X Thread"],
                    )
                )

        # Deduplicate & sort
        seen_ids = set()
        unique_ops: List[CreatorOpportunityItem] = []
        for op in sorted(opportunities, key=lambda o: o.opportunity_score, reverse=True):
            if op.opportunity_id not in seen_ids:
                seen_ids.add(op.opportunity_id)
                unique_ops.append(op)

        summary = (
            f"Analyzed {len(recent_events)} behavior signals across {len(anime_by_id)} titles in the last 7 days."
            if recent_events
            else "Using live catalog & watchlist velocity; audience timing sharpens automatically as behavior events accumulate."
        )
        return CreatorOpportunitiesResponse(
            generated_at=now,
            peak_posting_window=peak_window,
            peak_hour_utc=peak_hour,
            audience_summary=summary,
            opportunities=unique_ops[:limit],
        )

    @staticmethod
    async def generate_content_pack(
        db: AsyncSession,
        *,
        req: ContentPackRequest,
    ) -> ContentPackResponse:
        now = _utc_now_naive()
        since_7d = now - timedelta(days=7)

        anime: Optional[Anime] = None
        if req.anime_id is not None:
            anime = (
                await db.execute(
                    select(Anime)
                    .where(Anime.id == req.anime_id)
                    .options(selectinload(Anime.genres))
                )
            ).scalar_one_or_none()

        # Peak hour & anime-specific metrics
        hour_rows = (
            await db.execute(
                select(BehaviorEvent.created_at).where(BehaviorEvent.created_at >= since_7d)
            )
        ).scalars().all()
        peak_hour = Counter(dt.hour for dt in hour_rows).most_common(1)[0][0] if hour_rows else None
        best_window = _format_peak_window(peak_hour)

        views_7d = 0
        wl_adds_7d = 0
        avg_dwell = 0.0
        comp_rate = 0.0
        if anime is not None:
            ev_rows = (
                await db.execute(
                    select(BehaviorEvent).where(
                        BehaviorEvent.anime_id == anime.id,
                        BehaviorEvent.created_at >= since_7d,
                    )
                )
            ).scalars().all()
            views_7d = sum(1 for e in ev_rows if e.event_name in {"anime_view", "discover_click", "search_result_click"})
            wl_adds_7d = sum(1 for e in ev_rows if e.event_name == "watchlist_add")
            dwells = [e.duration_ms / 1000.0 for e in ev_rows if e.event_name == "anime_dwell" and e.duration_ms]
            avg_dwell = round(sum(dwells) / len(dwells), 1) if dwells else 0.0

            wl_counts = (
                await db.execute(
                    select(Watchlist.status, func.count(Watchlist.id))
                    .where(Watchlist.anime_id == anime.id)
                    .group_by(Watchlist.status)
                )
            ).all()
            total_wl = sum(c for _, c in wl_counts)
            completed_wl = sum(c for st, c in wl_counts if st == "COMPLETED")
            comp_rate = round((completed_wl / total_wl) * 100.0, 1) if total_wl else 0.0

        subject = _anime_display_title(anime) if anime else (req.topic_query or "Trending Anime")
        genres = [g.genre for g in anime.genres] if anime else ["Anime", "Trending"]
        genre_tags = [g.replace(" ", "") for g in genres[:4]]
        score_text = f"{anime.avg_score}/10" if anime and anime.avg_score else "Top Rated"
        ep_text = f"{anime.episodes} episodes" if anime and anime.episodes else "ongoing run"

        stat_callouts = [
            f"Score: {score_text}",
            f"7d Views: {views_7d}" if views_7d else f"Genres: {', '.join(genres[:2])}",
            f"Completion: {comp_rate}%" if comp_rate else f"Format: {anime.format if anime else 'TV'}",
            f"Best Post Time: {best_window}",
        ]

        tone_prefix = {
            "hype": "Stop scrolling —",
            "analytical": "Looking at the actual viewer data —",
            "storytelling": "Here is why fans cannot let go of",
            "debate": "Unpopular opinion backed by viewer stats —",
        }[req.creator_tone]

        if req.opportunity_type == "search_gap" and req.topic_query:
            headline = f"Untapped Anime Topic: {req.topic_query}"
            yt_titles = [
                f"Everyone Is Searching '{req.topic_query}' — Here Are the Best Matches",
                f"{req.topic_query}: Why Fans Are Hype Right Now (Data Breakdown)",
                f"Don't Miss These Before '{req.topic_query}' Blows Up",
            ]
            hook_3s = f"{tone_prefix} people keep searching '{req.topic_query}' all week, and almost nobody is making a clear guide on it."
        else:
            headline = f"{subject} Creator Content Pack"
            yt_titles = [
                f"Why {subject} Is Surging Right Now ({score_text} Viewer Breakdown)",
                f"The Real Reason Fans Finish {subject} ({comp_rate or 80}% Hook Analysis)",
                f"Before You Start {subject}: What Viewer Data Actually Shows",
            ]
            hook_3s = f"{tone_prefix} {subject} holds a {score_text} score with {avg_dwell or 35}s+ average reader curiosity — here is what makes Episode 1 click."

        hook_60s = (
            f"'{subject}' isn't just another {', '.join(genres[:2])} title. Across {ep_text}, audience behavior shows "
            f"{views_7d or 'strong'} recent discovery hits and {wl_adds_7d or 'steady'} watchlist saves. "
            f"In the next few minutes, we break down the exact turning point, pacing vs filler, and who should watch it tonight."
        )
        chapters = [
            "00:00 Hook & Audience Momentum Stats",
            f"00:55 Premise & Core {', '.join(genres[:2])} Appeal",
            "02:30 Pacing, Episode Guide & Watch Order Tips",
            "04:15 Final Verdict: Watch, Wait, or Skip?",
        ]
        yt_desc = (
            f"{subject} breakdown powered by AniTrack viewer trends & rating analytics.\n\n"
            f"📊 Key Numbers:\n- Community Score: {score_text}\n- Format: {ep_text}\n- Genres: {', '.join(genres)}\n\n"
            f"What episode hooked you on {subject}? Drop your rating out of 10 below!\n\n"
            + " ".join([f"#{t}" for t in ["Anime", "AnimeRecommendations", *genre_tags]])
        )
        yt_tags = ["anime", "anime recommendations", subject.lower(), *genres[:4], "anitrack", "anime shorts"]

        shorts_beats = [
            f"Beat 1 (0–3s Hook): {hook_3s}",
            f"Beat 2 (3–18s Stat Proof): Show cover card with '{score_text}' and {', '.join(genres[:2])} vibes across {ep_text}.",
            f"Beat 3 (18–32s Value): Highlight the fastest binge pitch — zero fluff, high payoff.",
            f"Beat 4 (32–40s CTA): Ask viewers to comment their 1–10 score or save for tonight's watchlist.",
        ]
        captions = [
            f"{subject.upper()} IN 30 SECONDS",
            f"Score: {score_text} · {', '.join(genres[:2])}",
            "Save this for your weekend watchlist",
            "Rate it 1–10 in the comments",
        ]
        hashtags = ["#Anime", "#AnimeReels", "#AnimeShorts", "#Watchlist", *[f"#{t}" for t in genre_tags]]

        x_thread = [
            f"1/ Viewer data check on {subject} ({score_text}): people searching {', '.join(genres[:2])} keep lingering on this series. Mini breakdown 🧵",
            f"2/ Snapshot: {ep_text} · Genres: {', '.join(genres)}. Completion rate sits at {comp_rate}% with rising watchlist saves.",
            f"3/ Should you start {subject} tonight? If you love tight pacing and high-stakes payoffs, add Ep 1 immediately. Your 1–10 score?",
        ]
        ig_carousel = [
            f"Slide 1 (Cover): Why Everyone Is Checking Out {subject} ({score_text})",
            f"Slide 2 (Vibe Check): {', '.join(genres[:3])} across {ep_text}",
            f"Slide 3 (By The Numbers): {score_text} Rating · {comp_rate}% Completion",
            "Slide 4 (Verdict & CTA): Save to your Plan-To-Watch + tell us your favorite episode!",
        ]
        poll_q = f"Have you watched {subject} yet?"
        poll_opts = ["Masterpiece (9-10)", "Solid Watch (7-8)", "On My Watchlist", "Dropped It"]

        anitrack_post_title = yt_titles[0]
        anitrack_post_body = (
            f"{hook_60s}\n\n"
            f"Key Metrics:\n- Rating: {score_text}\n- Genres: {', '.join(genres)}\n- Format: {ep_text}\n\n"
            f"{poll_q}"
        )

        return ContentPackResponse(
            headline=headline,
            anime_id=anime.id if anime else None,
            anime_title=subject,
            cover_image=(anime.cover_image_large or anime.cover_image_medium) if anime else None,
            banner_image=anime.banner_image if anime else None,
            best_post_window=best_window,
            stat_callouts=stat_callouts,
            youtube=YouTubePack(
                titles=yt_titles,
                thumbnail_text=f"{score_text} MUST WATCH?" if anime else "SEARCHING THIS?",
                hook_60s=hook_60s,
                outline_chapters=chapters,
                description=yt_desc,
                tags=yt_tags,
            ),
            short_form=ShortFormScript(
                hook_3s=hook_3s,
                body_beats=shorts_beats,
                cta_outro="Follow for daily data-backed anime picks & drop your score below!",
                on_screen_captions=captions,
                hashtags=hashtags,
            ),
            social=SocialThreadPack(
                x_thread=x_thread,
                instagram_carousel=ig_carousel,
                poll_question=poll_q,
                poll_options=poll_opts,
            ),
            anitrack_post_title=anitrack_post_title,
            anitrack_post_body=anitrack_post_body,
        )

    @staticmethod
    async def get_raw_behavior_events(
        db: AsyncSession,
        q: Optional[str] = None,
        category: Optional[str] = None,
        event_name: Optional[str] = None,
        device_class: Optional[str] = None,
        platform: Optional[str] = None,
        user_id: Optional[int] = None,
        page: int = 1,
        per_page: int = 25,
    ) -> RawBehaviorEventsResponse:
        stmt = select(BehaviorEvent).outerjoin(User, BehaviorEvent.user_id == User.id)
        count_stmt = select(func.count(BehaviorEvent.id)).outerjoin(User, BehaviorEvent.user_id == User.id)

        filters = []
        if user_id:
            filters.append(BehaviorEvent.user_id == user_id)
        if category and category.upper() != "ALL":
            filters.append(BehaviorEvent.category == category.lower())
        if event_name and event_name.upper() != "ALL":
            filters.append(BehaviorEvent.event_name == event_name.lower())
        if device_class and device_class.upper() != "ALL":
            filters.append(BehaviorEvent.device_class == device_class.lower())
        if platform and platform.upper() != "ALL":
            filters.append(BehaviorEvent.platform == platform.lower())
        if q and q.strip():
            term = f"%{q.strip().lower()}%"
            filters.append(
                or_(
                    BehaviorEvent.event_name.ilike(term),
                    BehaviorEvent.category.ilike(term),
                    BehaviorEvent.screen.ilike(term),
                    BehaviorEvent.properties_json.ilike(term),
                    User.username.ilike(term),
                    User.email.ilike(term),
                )
            )

        if filters:
            stmt = stmt.where(and_(*filters))
            count_stmt = count_stmt.where(and_(*filters))

        total = (await db.execute(count_stmt)).scalar() or 0
        total_pages = max(1, (total + per_page - 1) // per_page)
        offset = (max(1, page) - 1) * per_page

        stmt = stmt.order_by(BehaviorEvent.created_at.desc()).offset(offset).limit(per_page)
        res = await db.execute(stmt)
        events = res.scalars().all()

        anime_ids = {e.anime_id for e in events if e.anime_id}
        user_ids = {e.user_id for e in events if e.user_id}

        anime_map: Dict[int, str] = {}
        if anime_ids:
            a_res = await db.execute(
                select(Anime.id, Anime.title_romaji, Anime.title_english).where(Anime.id.in_(anime_ids))
            )
            for row in a_res.all():
                anime_map[row[0]] = row[1] or row[2] or f"Anime #{row[0]}"

        user_map: Dict[int, str] = {}
        if user_ids:
            u_res = await db.execute(select(User.id, User.username).where(User.id.in_(user_ids)))
            for row in u_res.all():
                user_map[row[0]] = row[1]

        items = []
        for e in events:
            items.append(
                RawBehaviorEventItem(
                    id=e.id,
                    user_id=e.user_id,
                    username=user_map.get(e.user_id) if e.user_id else None,
                    session_id=e.session_id,
                    device_id=e.device_id,
                    event_name=e.event_name,
                    category=e.category,
                    screen=e.screen,
                    anime_id=e.anime_id,
                    anime_title=anime_map.get(e.anime_id) if e.anime_id else None,
                    post_id=e.post_id,
                    duration_ms=e.duration_ms,
                    value=e.value,
                    device_class=e.device_class,
                    platform=e.platform,
                    properties_json=e.properties_json,
                    client_timestamp=e.client_timestamp,
                    created_at=e.created_at,
                )
            )

        return RawBehaviorEventsResponse(
            total=total,
            page=page,
            per_page=per_page,
            total_pages=total_pages,
            items=items,
        )

    @staticmethod
    async def get_device_and_environment_stats(
        db: AsyncSession, window_days: int = 30
    ) -> DeviceEnvironmentStatsResponse:
        cutoff = _utc_now_naive() - timedelta(days=window_days)

        total_sample = (
            await db.execute(
                select(func.count(BehaviorEvent.id)).where(BehaviorEvent.created_at >= cutoff)
            )
        ).scalar() or 0

        d_stmt = (
            select(BehaviorEvent.device_class, func.count(BehaviorEvent.id))
            .where(BehaviorEvent.created_at >= cutoff)
            .group_by(BehaviorEvent.device_class)
        )
        d_res = await db.execute(d_stmt)
        device_breakdown = {
            (row[0] or "unknown").lower(): row[1] for row in d_res.all()
        }

        p_stmt = (
            select(BehaviorEvent.platform, func.count(BehaviorEvent.id))
            .where(BehaviorEvent.created_at >= cutoff)
            .group_by(BehaviorEvent.platform)
        )
        p_res = await db.execute(p_stmt)
        platform_breakdown = {
            (row[0] or "unknown").lower(): row[1] for row in p_res.all()
        }

        h_stmt = select(BehaviorEvent.created_at).where(BehaviorEvent.created_at >= cutoff).limit(5000)
        h_res = await db.execute(h_stmt)
        hourly_counts: Dict[str, int] = {str(h): 0 for h in range(24)}
        for row in h_res.scalars().all():
            if row:
                hr_str = str(row.hour)
                hourly_counts[hr_str] = hourly_counts.get(hr_str, 0) + 1

        s_stmt = (
            select(BehaviorEvent.screen, func.count(BehaviorEvent.id))
            .where(and_(BehaviorEvent.created_at >= cutoff, BehaviorEvent.screen.is_not(None)))
            .group_by(BehaviorEvent.screen)
            .order_by(func.count(BehaviorEvent.id).desc())
            .limit(10)
        )
        s_res = await db.execute(s_stmt)
        top_screens = [{"screen": row[0], "count": row[1]} for row in s_res.all()]

        return DeviceEnvironmentStatsResponse(
            total_events_sample=total_sample,
            device_breakdown=device_breakdown,
            platform_breakdown=platform_breakdown,
            hourly_distribution=hourly_counts,
            top_screens=top_screens,
        )


def _loads_raw_props(raw: Optional[str]) -> Dict[str, Any]:
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
        return parsed if isinstance(parsed, dict) else {}
    except Exception:
        return {}
