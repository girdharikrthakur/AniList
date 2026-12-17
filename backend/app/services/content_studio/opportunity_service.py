"""Content Opportunity Intelligence Service.

Deterministic aggregation and ranking engine for creator intelligence.
Analyzes first-party behavior events, search telemetry, external catalog signals,
and existing content coverage to discover and score high-value anime & character topics.
"""

from __future__ import annotations

import json
import logging
import math
from datetime import timedelta
from typing import Any, Dict, List, Optional, Set, Tuple

from sqlalchemy import and_, case, desc, func, or_, select

from app.core.time_utils import utc_now
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import joinedload, selectinload

from app.db.query_utils import escape_like
from app.models.admin import SearchTelemetry
from app.models.analytics import BehaviorEvent
from app.models.anime import Anime
from app.models.character import Character
from app.models.content_studio import (
    ContentOpportunity,
    GeneratedContentItem,
)
from app.schemas.content_studio import (
    ContentOpportunityCreate,
    ContentOpportunityFilter,
    ContentOpportunityUpdate,
)

logger = logging.getLogger("anitrack.content_studio.opportunity_service")

# Signal Weights (Sum to 1.00 / 100%)
WEIGHT_INTERNAL = 0.25    # 25% First-party engagement (views, dwell, ratings, watchlist)
WEIGHT_MOMENTUM = 0.20    # 20% Week-over-week velocity & acceleration
WEIGHT_EXTERNAL = 0.20    # 20% Global popularity, avg score, trending rank
WEIGHT_SEARCH = 0.10      # 10% In-app search queries & unmet demand
WEIGHT_GAP = 0.15         # 15% Content gap (demand vs existing studio coverage)
WEIGHT_FRESHNESS = 0.10   # 10% Currently releasing status, air dates, seasonal recency


def _clamp(val: float, low: float = 0.0, high: float = 100.0) -> float:
    """Clamp float score strictly between low and high."""
    return max(low, min(high, val))


def _calculate_external_score(anime: Anime) -> float:
    """Calculate normalized external score (0.0-100.0) from anime metadata."""
    # Score component (anime.avg_score is typically 0.0 - 10.0 or 0 - 100)
    score_val = anime.avg_score or 7.0
    if score_val <= 10.0:
        score_norm = score_val * 10.0
    else:
        score_norm = score_val

    # Popularity component (log-scaled up to 1,000,000 members)
    pop = anime.popularity or 1000
    pop_norm = min(100.0, (math.log10(max(1, pop)) / 6.0) * 100.0)

    # Trending rank component (lower rank is better, e.g. 1 is top)
    if anime.trending and anime.trending > 0:
        trend_norm = max(15.0, 100.0 - (anime.trending * 0.4))
    else:
        trend_norm = 50.0

    # IMDb rating if present
    if anime.imdb_rating and anime.imdb_rating > 0:
        imdb_norm = anime.imdb_rating * 10.0
        return _clamp(0.40 * score_norm + 0.25 * pop_norm + 0.20 * trend_norm + 0.15 * imdb_norm)

    return _clamp(0.45 * score_norm + 0.35 * pop_norm + 0.20 * trend_norm)


def _calculate_freshness_score(anime: Anime) -> float:
    """Calculate freshness score based on release status, seasonal timing, and air dates."""
    base = 40.0
    status = (anime.status or "").upper()

    if status == "RELEASING":
        base = 85.0
    elif status == "NOT_YET_RELEASED":
        base = 75.0
    elif status == "FINISHED":
        base = 45.0

    # Year recency bonus
    curr_year = utc_now().year
    anime_year = anime.season_year or (anime.start_date.year if anime.start_date else None)
    if anime_year:
        if anime_year >= curr_year:
            base += 15.0
        elif anime_year == curr_year - 1:
            base += 5.0
        elif anime_year < curr_year - 10:
            base -= 10.0

    # Start date recency within last 90 days
    if anime.start_date:
        days_since_start = (utc_now().date() - anime.start_date).days
        if 0 <= days_since_start <= 90:
            base += 10.0

    return _clamp(base)


def _calculate_content_gap(
    internal_score: float,
    search_score: float,
    existing_content_count: int,
) -> float:
    """Calculate content gap score: High audience appetite with low existing creator coverage."""
    demand = 0.60 * internal_score + 0.40 * search_score
    if existing_content_count == 0:
        return _clamp(max(45.0, demand * 1.15))
    elif existing_content_count == 1:
        return _clamp(demand * 0.75)
    elif existing_content_count == 2:
        return _clamp(demand * 0.50)
    else:
        # Diminishing returns as existing coverage increases
        return _clamp(demand / (1.0 + 0.7 * existing_content_count), low=10.0)


def _calculate_momentum_score(recent_events: int, prior_events: int, anime_trending: Optional[int]) -> float:
    """Calculate velocity / momentum score comparing recent 4-day window vs prior 4-day window."""
    if recent_events > 0 and prior_events > 0:
        ratio = recent_events / prior_events
        if ratio >= 2.5:
            return 95.0
        elif ratio >= 1.5:
            return 85.0
        elif ratio >= 1.1:
            return 70.0
        elif ratio >= 0.8:
            return 55.0
        elif ratio >= 0.5:
            return 40.0
        else:
            return 25.0
    elif recent_events >= 5 and prior_events == 0:
        # Statistically significant breakout surge
        return 90.0
    elif 0 < recent_events < 5 and prior_events == 0:
        # Emerging low-sample breakout signal
        return 50.0 + (recent_events * 7.0)
    elif recent_events == 0 and prior_events > 0:
        return 20.0
    else:
        # Fallback to catalog trending rank
        if anime_trending and 0 < anime_trending <= 50:
            return 75.0
        elif anime_trending and anime_trending <= 150:
            return 60.0
        elif anime_trending and anime_trending <= 300:
            return 45.0
        return 35.0


def _build_explainability_rationale(
    anime: Anime,
    character: Optional[Character],
    signals: Dict[str, float],
    existing_content_count: int,
    total_events: int,
    search_hits: int,
    recent_events: int,
    prior_events: int,
) -> Dict[str, Any]:
    """Generate transparent explainability rationale and platform-specific fit."""
    title = anime.title_english or anime.title_romaji
    char_name = character.name_full if character else None
    topic_subject = f"{char_name} ({title})" if char_name else title

    why_selected: List[str] = []
    recent_changes: List[str] = []

    # Internal reasons
    if total_events > 0:
        why_selected.append(
            f"Strong first-party engagement: {total_events} active viewer interactions recorded."
        )
    else:
        why_selected.append("Selected from high-affinity catalog discovery signals.")

    # Momentum reasons
    if recent_events > prior_events and prior_events > 0:
        pct_increase = int(((recent_events - prior_events) / prior_events) * 100)
        recent_changes.append(
            f"Viewer velocity surged +{pct_increase}% in the recent 4-day window ({recent_events} vs {prior_events} prior)."
        )
        why_selected.append(f"Accelerating audience momentum (+{pct_increase}% week-over-week).")
    elif recent_events > 0 and prior_events == 0:
        recent_changes.append(f"Breakout audience interest with {recent_events} new interactions.")
        why_selected.append("Breakout velocity with new inbound interest.")
    else:
        recent_changes.append("Steady audience dwell pattern across catalog.")

    # External reasons
    score_display = round(anime.avg_score or 8.0, 1)
    if anime.popularity:
        why_selected.append(
            f"High global reception: {score_display}/10 average rating with {anime.popularity:,} tracking members."
        )

    # Search interest
    if search_hits > 0:
        why_selected.append(f"Search demand detected: {search_hits} targeted in-app queries recorded.")
        recent_changes.append(f"High search query frequency matching '{title}'.")

    # Content gap
    if existing_content_count == 0:
        why_selected.append("Unmet creator coverage: 0 existing studio items for this topic (maximum opportunity gap).")
    else:
        why_selected.append(f"Existing studio coverage: {existing_content_count} content item(s).")

    # Freshness
    if (anime.status or "").upper() == "RELEASING":
        why_selected.append(f"Currently broadcasting ({anime.season or ''} {anime.season_year or ''}).")
    elif anime.season_year and anime.season_year >= utc_now().year:
        why_selected.append(f"Recent seasonal release ({anime.season_year}).")

    # Platform Fit
    platform_fit = {
        "youtube": (
            f"Ideal for 8-15 minute deep dive documentary or arc retrospective on {topic_subject}."
        ),
        "shorts": (
            f"High-impact 30-60s breakdown highlighting peak moments or character revelations of {topic_subject}."
        ),
        "tiktok": (
            f"Fast-paced hook with visual sound synchronization debating {topic_subject}."
        ),
        "reels": (
            f"Cinematic aesthetic showcase emphasizing character animation and quote highlights."
        ),
        "carousel": (
            f"10-slide educational breakdown: lore, timeline breakdown, or top 5 facts about {topic_subject}."
        ),
        "x_thread": (
            f"Engaging 7-post thread analyzing thematic nuances and inciting fan discussion on {topic_subject}."
        ),
        "facebook": (
            f"Community question and nostalgic reflection prompt regarding {topic_subject}."
        ),
    }

    # Recommended formats & angles
    if character:
        suggested_angles = [
            f"Why {character.name_full}'s Ideology Conflicts With {title}'s World",
            f"The Psychological Evolution of {character.name_full}: From Introduction to Peak",
            f"Power Scaling & Combat Analysis: How Formidable Is {character.name_full} Really?",
            f"Hidden Details & Foreshadowing Around {character.name_full} That Fans Missed",
        ]
        target_platforms = ["shorts", "tiktok", "youtube", "carousel", "x_thread"]
        recommended_formats = ["short_form_video", "deep_dive_script", "carousel_slides", "thread"]
        summary = (
            f"High character affinity for {character.name_full} with {signals.get('momentum', 0):.0f}% momentum "
            f"and {existing_content_count} existing coverage pieces makes this a prime short-form and deep-dive topic."
        )
    else:
        suggested_angles = [
            f"{title} Arc Analysis: What Makes Its Climax Unforgettable",
            f"5 Hidden Thematic Clues in {title} You Completely Overlooked",
            f"Is {title} Still Peak Anime? A Comprehensive Retrospective",
            f"Everything You Need to Know Before the Next Arc of {title}",
        ]
        target_platforms = ["youtube", "shorts", "carousel", "x_thread", "tiktok"]
        recommended_formats = ["deep_dive_script", "short_form_video", "carousel_slides", "thread"]
        summary = (
            f"Strong internal viewer engagement ({total_events} events) paired with {signals.get('external_signals', 0):.0f}% "
            f"external acclaim and {existing_content_count} studio items gives {title} an exceptional composite opportunity score of {signals.get('score', 0):.1f}."
        )

    data_evidence = [
        {
            "label": "First-Party Interactions",
            "value": f"{total_events:,} events",
            "change": f"+{int(((recent_events - prior_events) / max(1, prior_events)) * 100)}%" if prior_events > 0 else "New Inbound",
        },
        {
            "label": "Recent 4-Day Velocity",
            "value": f"{recent_events} views",
            "change": f"vs {prior_events} prior",
        },
        {
            "label": "Search In-App Queries",
            "value": f"{search_hits} queries",
            "change": "Targeted interest",
        },
        {
            "label": "Existing Content Inventory",
            "value": f"{existing_content_count} items",
            "change": "Gap: Maximum" if existing_content_count == 0 else "Covered",
        },
    ]

    return {
        "summary": summary,
        "why_selected": summary,
        "why_selected_list": why_selected,
        "key_drivers": why_selected,
        "data_evidence": data_evidence,
        "key_signals": signals,
        "recent_changes": recent_changes,
        "platform_fit": platform_fit,
        "audience_fit": f"High resonance with {anime.format or 'TV'} anime enthusiasts, lore researchers, and seasonal viewers.",
        "audience_appeal": f"High resonance with {anime.format or 'TV'} anime enthusiasts and manga theory readers.",
        "recommended_angle": suggested_angles[0] if suggested_angles else f"In-depth analysis of {title}.",
        "suggested_angles": suggested_angles,
        "target_platforms": target_platforms,
        "recommended_formats": recommended_formats,
    }


async def _aggregate_behavior_metrics(
    db: AsyncSession,
    cutoff: datetime,
    w1_start: datetime,
    w2_start: datetime,
) -> Dict[int, Dict[str, Any]]:
    """Aggregate real behavior events grouped by anime_id."""
    stmt = (
        select(
            BehaviorEvent.anime_id,
            func.count(BehaviorEvent.id).label("total_events"),
            func.sum(
                case(
                    (BehaviorEvent.event_name.in_(["watchlist_add", "anime.watchlist.added", "anime.watchlist.add"]), 5.0),
                    (BehaviorEvent.event_name.in_(["anime_rating", "anime.rated", "anime.rating.submitted"]), 4.0),
                    (BehaviorEvent.event_name.in_(["search_result_click", "anime.search.result_clicked"]), 3.0),
                    (BehaviorEvent.event_name.in_(["recommendation_click", "anime.recommendation.clicked"]), 2.5),
                    (BehaviorEvent.event_name.in_(["anime_view", "anime.viewed", "anime.details.viewed"]), 1.5),
                    else_=1.0,
                )
            ).label("weighted_score"),
            func.sum(
                case(
                    (BehaviorEvent.created_at >= w1_start, 1),
                    else_=0,
                )
            ).label("recent_events"),
            func.sum(
                case(
                    (and_(BehaviorEvent.created_at >= w2_start, BehaviorEvent.created_at < w1_start), 1),
                    else_=0,
                )
            ).label("prior_events"),
            func.sum(func.coalesce(BehaviorEvent.duration_ms, 0)).label("total_duration_ms"),
        )
        .where(BehaviorEvent.anime_id.is_not(None))
        .where(BehaviorEvent.created_at >= cutoff)
        .group_by(BehaviorEvent.anime_id)
    )

    result = await db.execute(stmt)
    metrics: Dict[int, Dict[str, Any]] = {}
    for row in result.all():
        anime_id = row[0]
        metrics[anime_id] = {
            "total_events": int(row[1] or 0),
            "weighted_score": float(row[2] or 0.0),
            "recent_events": int(row[3] or 0),
            "prior_events": int(row[4] or 0),
            "total_duration_ms": int(row[5] or 0),
        }
    return metrics


async def _aggregate_search_queries(db: AsyncSession) -> List[Tuple[str, int, int]]:
    """Retrieve top search queries and result counts from search telemetry."""
    stmt = (
        select(
            SearchTelemetry.query,
            func.count(SearchTelemetry.id).label("search_count"),
            func.sum(SearchTelemetry.result_count).label("total_results"),
        )
        .group_by(SearchTelemetry.query)
        .order_by(desc("search_count"))
        .limit(100)
    )
    res = await db.execute(stmt)
    return [(row[0].strip().lower(), int(row[1] or 0), int(row[2] or 0)) for row in res.all()]


async def _aggregate_existing_content_counts(db: AsyncSession) -> Dict[Tuple[Optional[int], Optional[int]], int]:
    """Retrieve existing GeneratedContentItem counts grouped by (anime_id, character_id)."""
    stmt = (
        select(
            GeneratedContentItem.anime_id,
            GeneratedContentItem.character_id,
            func.count(GeneratedContentItem.id).label("cnt"),
        )
        .group_by(GeneratedContentItem.anime_id, GeneratedContentItem.character_id)
    )
    res = await db.execute(stmt)
    counts: Dict[Tuple[Optional[int], Optional[int]], int] = {}
    for row in res.all():
        counts[(row[0], row[1])] = int(row[2] or 0)
    return counts


async def _fetch_candidate_anime(db: AsyncSession, active_anime_ids: Set[int]) -> List[Anime]:
    """Fetch top candidate anime based on active behavior, trending, popularity, and releasing status."""
    conditions = []
    if active_anime_ids:
        conditions.append(Anime.id.in_(active_anime_ids))
    conditions.append(Anime.status == "RELEASING")
    conditions.append(Anime.season_year == utc_now().year)

    stmt = (
        select(Anime)
        .where(or_(*conditions) if conditions else True)
        .order_by(
            Anime.trending.asc().nullslast(),
            Anime.popularity.desc().nullslast(),
            Anime.avg_score.desc().nullslast(),
        )
        .limit(60)
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def _fetch_top_characters_for_anime(db: AsyncSession, anime_ids: List[int]) -> Dict[int, List[Character]]:
    """Fetch top characters for candidate anime list."""
    if not anime_ids:
        return {}
    stmt = (
        select(Character)
        .where(Character.anime_id.in_(anime_ids))
        .where(Character.role == "MAIN")
        .order_by(Character.favorites.desc().nullslast())
    )
    res = await db.execute(stmt)
    chars_by_anime: Dict[int, List[Character]] = {}
    for char in res.scalars().all():
        chars_by_anime.setdefault(char.anime_id, []).append(char)
    return chars_by_anime


def _match_search_interest(
    anime: Anime,
    character: Optional[Character],
    search_queries: List[Tuple[str, int, int]],
) -> Tuple[float, int]:
    """Match search queries with anime titles and character names to compute search score and hit count."""
    titles = [
        t.lower()
        for t in [anime.title_romaji, anime.title_english, anime.title_native]
        if t
    ]
    char_names = [character.name_full.lower()] if character and character.name_full else []

    total_hits = 0
    raw_search_score = 0.0

    for query, search_count, total_results in search_queries:
        if len(query) < 2:
            continue

        matched = False
        # Check character match first
        for cname in char_names:
            if query in cname or cname in query:
                matched = True
                break

        # Check anime titles
        if not matched:
            for title in titles:
                if query in title or (len(query) >= 4 and any(word in title for word in query.split())):
                    matched = True
                    break

        if matched:
            total_hits += search_count
            # Bonus for unmet search demand (low result count)
            unmet_multiplier = 1.6 if total_results <= 5 else 1.0
            raw_search_score += search_count * 10.0 * unmet_multiplier

    if total_hits > 0:
        score = _clamp(25.0 + math.log1p(raw_search_score) * 15.0)
    else:
        # Fallback to catalog popularity baseline
        pop = anime.popularity or 1000
        score = _clamp((math.log10(max(1, pop)) / 6.0) * 35.0, low=10.0)

    return score, total_hits


# ==========================================
# Core Public API Functions
# ==========================================

async def discover_opportunities(
    db: AsyncSession,
    limit: int = 20,
    force_refresh: bool = False,
    min_score: float = 0.0,
    weights: Optional[Dict[str, float]] = None,
) -> List[ContentOpportunity]:
    """Discover, score, and rank content opportunities deterministically from real platform data.

    Uses configured percentage/fractional weights or falls back to default ratios:
    - 25% Internal Interest
    - 20% Momentum
    - 20% External Signals
    - 10% Search Interest
    - 15% Content Gap
    - 10% Freshness

    Generates transparent explainability rationale, platform fit, and persists opportunities.
    """
    def _norm_w(raw_val: Optional[float], default_w: float) -> float:
        if raw_val is None:
            return default_w
        return raw_val / 100.0 if raw_val > 1.0 else raw_val

    w_internal = _norm_w((weights or {}).get("internal_interest"), WEIGHT_INTERNAL)
    w_momentum = _norm_w((weights or {}).get("momentum"), WEIGHT_MOMENTUM)
    w_external = _norm_w((weights or {}).get("external_signals"), WEIGHT_EXTERNAL)
    w_search = _norm_w((weights or {}).get("search_interest"), WEIGHT_SEARCH)
    w_gap = _norm_w((weights or {}).get("content_gap"), WEIGHT_GAP)
    w_freshness = _norm_w((weights or {}).get("freshness"), WEIGHT_FRESHNESS)

    now = utc_now()
    cutoff_30d = now - timedelta(days=30)
    w1_start = now - timedelta(days=4)
    w2_start = now - timedelta(days=8)

    # 1. If not forcing refresh, check if recently discovered opportunities exist
    if not force_refresh:
        recent_cutoff = now - timedelta(hours=6)
        stmt = (
            select(ContentOpportunity)
            .options(
                joinedload(ContentOpportunity.anime),
                joinedload(ContentOpportunity.character),
            )
            .where(ContentOpportunity.status == "discovered")
            .where(ContentOpportunity.updated_at >= recent_cutoff)
            .where(ContentOpportunity.score >= min_score)
            .order_by(desc(ContentOpportunity.score))
            .limit(limit)
        )
        cached = (await db.execute(stmt)).scalars().all()
        if len(cached) >= limit:
            logger.info("Returning %d cached content opportunities", len(cached))
            return list(cached)

    # 2. Query real data streams
    behavior_metrics = await _aggregate_behavior_metrics(db, cutoff_30d, w1_start, w2_start)
    search_queries = await _aggregate_search_queries(db)
    existing_content_counts = await _aggregate_existing_content_counts(db)

    # 3. Candidate anime pool
    active_anime_ids = set(behavior_metrics.keys())
    candidate_anime = await _fetch_candidate_anime(db, active_anime_ids)
    candidate_anime_ids = [a.id for a in candidate_anime]
    chars_by_anime = await _fetch_top_characters_for_anime(db, candidate_anime_ids)

    # Max weighted score across candidates for normalization
    max_weighted_events = max(
        [m["weighted_score"] for m in behavior_metrics.values()] or [1.0]
    )

    scored_candidates: List[Dict[str, Any]] = []

    # 4. Evaluate each candidate anime and its top characters
    for anime in candidate_anime:
        b_metric = behavior_metrics.get(anime.id, {
            "total_events": 0,
            "weighted_score": 0.0,
            "recent_events": 0,
            "prior_events": 0,
            "total_duration_ms": 0,
        })

        # Calculate anime-level signals
        # 1. Internal Interest (25%)
        raw_weighted = b_metric["weighted_score"]
        if raw_weighted > 0:
            internal_interest = _clamp(
                20.0 + (raw_weighted / max_weighted_events) * 75.0 + math.log1p(b_metric["total_duration_ms"] / 1000) * 1.5
            )
        else:
            # Baseline from popularity
            pop = anime.popularity or 1000
            internal_interest = _clamp((math.log10(max(1, pop)) / 6.0) * 40.0, low=15.0)

        # 2. Momentum (20%)
        momentum = _calculate_momentum_score(
            b_metric["recent_events"],
            b_metric["prior_events"],
            anime.trending,
        )

        # 3. External Signals (20%)
        external_signals = _calculate_external_score(anime)

        # 4. Search Interest (10%)
        search_interest, search_hits = _match_search_interest(anime, None, search_queries)

        # 5. Content Gap (15%)
        existing_anime_items = sum(
            cnt for (aid, _), cnt in existing_content_counts.items() if aid == anime.id
        )
        content_gap = _calculate_content_gap(internal_interest, search_interest, existing_anime_items)

        # 6. Freshness (10%)
        freshness = _calculate_freshness_score(anime)

        # Composite Score (100.0 max)
        score = _clamp(
            w_internal * internal_interest
            + w_momentum * momentum
            + w_external * external_signals
            + w_search * search_interest
            + w_gap * content_gap
            + w_freshness * freshness
        )

        title = anime.title_english or anime.title_romaji
        topic = f"{title} - Arc Analysis & Lore Breakdown"

        signals_dict = {
            "internal_interest": round(internal_interest, 1),
            "momentum": round(momentum, 1),
            "external_signals": round(external_signals, 1),
            "search_interest": round(search_interest, 1),
            "content_gap": round(content_gap, 1),
            "freshness": round(freshness, 1),
            "score": round(score, 1),
        }

        rationale = _build_explainability_rationale(
            anime=anime,
            character=None,
            signals=signals_dict,
            existing_content_count=existing_anime_items,
            total_events=b_metric["total_events"],
            search_hits=search_hits,
            recent_events=b_metric["recent_events"],
            prior_events=b_metric["prior_events"],
        )

        scored_candidates.append({
            "topic": topic,
            "anime_id": anime.id,
            "character_id": None,
            "score": round(score, 1),
            "internal_interest": round(internal_interest, 1),
            "momentum": round(momentum, 1),
            "external_signals": round(external_signals, 1),
            "search_interest": round(search_interest, 1),
            "content_gap": round(content_gap, 1),
            "freshness": round(freshness, 1),
            "rationale": rationale,
            "target_platforms": rationale["target_platforms"],
            "recommended_formats": rationale["recommended_formats"],
        })

        # Evaluate top character opportunity if present
        characters = chars_by_anime.get(anime.id, [])
        if characters:
            top_char = characters[0]
            char_search_interest, char_search_hits = _match_search_interest(anime, top_char, search_queries)
            char_existing_items = existing_content_counts.get((anime.id, top_char.id), 0)

            # Character internal interest scales with favorites
            char_favs = top_char.favorites or 100
            char_internal_interest = _clamp(internal_interest * 0.85 + (math.log10(max(1, char_favs)) / 5.0) * 15.0)
            char_momentum = _clamp(momentum * 0.95 + 5.0)
            char_content_gap = _calculate_content_gap(char_internal_interest, char_search_interest, char_existing_items)

            char_score = _clamp(
                w_internal * char_internal_interest
                + w_momentum * char_momentum
                + w_external * external_signals
                + w_search * char_search_interest
                + w_gap * char_content_gap
                + w_freshness * freshness
            )

            char_topic = f"{top_char.name_full} ({title}) - Character Study & Ideology Analysis"

            char_signals_dict = {
                "internal_interest": round(char_internal_interest, 1),
                "momentum": round(char_momentum, 1),
                "external_signals": round(external_signals, 1),
                "search_interest": round(char_search_interest, 1),
                "content_gap": round(char_content_gap, 1),
                "freshness": round(freshness, 1),
                "score": round(char_score, 1),
            }

            char_rationale = _build_explainability_rationale(
                anime=anime,
                character=top_char,
                signals=char_signals_dict,
                existing_content_count=char_existing_items,
                total_events=b_metric["total_events"],
                search_hits=char_search_hits,
                recent_events=b_metric["recent_events"],
                prior_events=b_metric["prior_events"],
            )

            scored_candidates.append({
                "topic": char_topic,
                "anime_id": anime.id,
                "character_id": top_char.id,
                "score": round(char_score, 1),
                "internal_interest": round(char_internal_interest, 1),
                "momentum": round(char_momentum, 1),
                "external_signals": round(external_signals, 1),
                "search_interest": round(char_search_interest, 1),
                "content_gap": round(char_content_gap, 1),
                "freshness": round(freshness, 1),
                "rationale": char_rationale,
                "target_platforms": char_rationale["target_platforms"],
                "recommended_formats": char_rationale["recommended_formats"],
            })

    # 5. Deduplicate candidates by topic and sort by score descending
    unique_by_topic: Dict[str, Dict[str, Any]] = {}
    for cand in scored_candidates:
        topic_key = cand["topic"]
        if topic_key not in unique_by_topic or cand["score"] > unique_by_topic[topic_key]["score"]:
            unique_by_topic[topic_key] = cand

    filtered_candidates = [c for c in unique_by_topic.values() if c["score"] >= min_score]
    filtered_candidates.sort(key=lambda x: x["score"], reverse=True)
    top_candidates = filtered_candidates[:limit]

    # 6. Upsert opportunities into content_opportunities table
    existing_opps_res = await db.execute(
        select(ContentOpportunity).where(
            ContentOpportunity.topic.in_([c["topic"] for c in top_candidates])
        )
    )
    existing_by_topic: Dict[str, ContentOpportunity] = {
        opp.topic: opp for opp in existing_opps_res.scalars().all()
    }

    persisted_opportunities: List[ContentOpportunity] = []
    for cand in top_candidates:
        topic = cand["topic"]
        existing = existing_by_topic.get(topic)

        rationale_str = json.dumps(cand["rationale"])
        platforms_str = json.dumps(cand["target_platforms"])
        formats_str = json.dumps(cand["recommended_formats"])

        if existing:
            existing.anime_id = cand["anime_id"]
            existing.character_id = cand["character_id"]
            existing.score = cand["score"]
            existing.internal_interest = cand["internal_interest"]
            existing.momentum = cand["momentum"]
            existing.external_signals = cand["external_signals"]
            existing.search_interest = cand["search_interest"]
            existing.content_gap = cand["content_gap"]
            existing.freshness = cand["freshness"]
            existing.rationale_json = rationale_str
            existing.target_platforms_json = platforms_str
            existing.recommended_formats_json = formats_str
            existing.updated_at = now
            persisted_opportunities.append(existing)
        else:
            new_opp = ContentOpportunity(
                topic=topic,
                anime_id=cand["anime_id"],
                character_id=cand["character_id"],
                score=cand["score"],
                internal_interest=cand["internal_interest"],
                momentum=cand["momentum"],
                external_signals=cand["external_signals"],
                search_interest=cand["search_interest"],
                content_gap=cand["content_gap"],
                freshness=cand["freshness"],
                rationale_json=rationale_str,
                target_platforms_json=platforms_str,
                recommended_formats_json=formats_str,
                status="discovered",
                created_at=now,
                updated_at=now,
            )
            db.add(new_opp)
            persisted_opportunities.append(new_opp)

    await db.commit()

    # Re-fetch with relationships loaded
    persisted_ids = [opp.id for opp in persisted_opportunities if opp.id is not None]
    if not persisted_ids:
        return []
    stmt_final = (
        select(ContentOpportunity)
        .options(
            joinedload(ContentOpportunity.anime),
            joinedload(ContentOpportunity.character),
        )
        .where(ContentOpportunity.id.in_(persisted_ids))
        .order_by(desc(ContentOpportunity.score))
    )
    res_final = await db.execute(stmt_final)
    return list(res_final.scalars().all())


async def get_opportunity_by_id(
    db: AsyncSession,
    opportunity_id: int,
) -> Optional[ContentOpportunity]:
    """Retrieve a single content opportunity by ID with full relations."""
    stmt = (
        select(ContentOpportunity)
        .options(
            joinedload(ContentOpportunity.anime),
            joinedload(ContentOpportunity.character),
            selectinload(ContentOpportunity.research_records),
            selectinload(ContentOpportunity.generated_items),
        )
        .where(ContentOpportunity.id == opportunity_id)
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def update_opportunity_status(
    db: AsyncSession,
    opportunity_id: int,
    status: str,
) -> Optional[ContentOpportunity]:
    """Update the status of an opportunity (e.g. discovered -> saved, generating, completed, dismissed)."""
    opp = await get_opportunity_by_id(db, opportunity_id)
    if not opp:
        return None
    opp.status = status
    opp.updated_at = utc_now()
    await db.commit()
    await db.refresh(opp)
    return opp


async def list_opportunities(
    db: AsyncSession,
    filter_params: Optional[ContentOpportunityFilter] = None,
) -> Tuple[List[ContentOpportunity], int]:
    """Filter, sort, and paginate stored content opportunities."""
    params = filter_params or ContentOpportunityFilter()
    stmt = select(ContentOpportunity).options(
        joinedload(ContentOpportunity.anime),
        joinedload(ContentOpportunity.character),
    )

    if params.status:
        stmt = stmt.where(ContentOpportunity.status == params.status)
    if params.anime_id:
        stmt = stmt.where(ContentOpportunity.anime_id == params.anime_id)
    if params.character_id:
        stmt = stmt.where(ContentOpportunity.character_id == params.character_id)
    if params.min_score is not None:
        stmt = stmt.where(ContentOpportunity.score >= params.min_score)
    if params.search and params.search.strip():
        search_term = f"%{escape_like(params.search.strip())}%"
        stmt = stmt.where(ContentOpportunity.topic.ilike(search_term, escape="\\"))
    if params.platform and params.platform.strip():
        platform_term = f"%{escape_like(params.platform.strip())}%"
        stmt = stmt.where(ContentOpportunity.target_platforms_json.ilike(platform_term, escape="\\"))

    # Total count query
    count_stmt = select(func.count()).select_from(stmt.subquery())
    total_res = await db.execute(count_stmt)
    total = total_res.scalar_one()

    # Ordering
    order_col = getattr(ContentOpportunity, params.order_by, ContentOpportunity.score)
    if params.order_desc:
        stmt = stmt.order_by(desc(order_col))
    else:
        stmt = stmt.order_by(order_col.asc())

    stmt = stmt.offset(params.offset).limit(params.limit)
    res = await db.execute(stmt)
    return list(res.scalars().all()), total


async def create_opportunity(
    db: AsyncSession,
    create_data: ContentOpportunityCreate,
) -> ContentOpportunity:
    """Manually create or inject a content opportunity."""
    now = utc_now()
    rationale_str = (
        json.dumps(create_data.rationale)
        if create_data.rationale
        else create_data.rationale_json
    )
    platforms_str = (
        json.dumps(create_data.target_platforms)
        if create_data.target_platforms
        else create_data.target_platforms_json
    )
    formats_str = (
        json.dumps(create_data.recommended_formats)
        if create_data.recommended_formats
        else create_data.recommended_formats_json
    )

    opp = ContentOpportunity(
        topic=create_data.topic,
        anime_id=create_data.anime_id,
        character_id=create_data.character_id,
        score=create_data.score,
        internal_interest=create_data.internal_interest,
        momentum=create_data.momentum,
        external_signals=create_data.external_signals,
        search_interest=create_data.search_interest,
        content_gap=create_data.content_gap,
        freshness=create_data.freshness,
        rationale_json=rationale_str,
        target_platforms_json=platforms_str,
        recommended_formats_json=formats_str,
        status=create_data.status or "discovered",
        created_at=now,
        updated_at=now,
    )
    db.add(opp)
    await db.commit()
    await db.refresh(opp)
    return opp


async def update_opportunity(
    db: AsyncSession,
    opportunity_id: int,
    update_data: ContentOpportunityUpdate,
) -> Optional[ContentOpportunity]:
    """Update fields on an existing content opportunity."""
    opp = await get_opportunity_by_id(db, opportunity_id)
    if not opp:
        return None

    update_dict = update_data.model_dump(exclude_unset=True)
    for field, val in update_dict.items():
        setattr(opp, field, val)

    opp.updated_at = utc_now()
    await db.commit()
    await db.refresh(opp)
    return opp


async def delete_opportunity(
    db: AsyncSession,
    opportunity_id: int,
) -> bool:
    """Delete a content opportunity by ID."""
    opp = await get_opportunity_by_id(db, opportunity_id)
    if not opp:
        return False
    await db.delete(opp)
    await db.commit()
    return True
