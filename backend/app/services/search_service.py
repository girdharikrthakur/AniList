import asyncio
import logging
import re
from typing import Any, Awaitable, Callable, Dict, List, Optional, Tuple
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.cache import cache_service
from app.models.anime import Anime, AnimeGenre, AnimeStudio, AnimeTag
from app.models.admin import SearchTelemetry
from app.schemas.anime import AnimeListItem
from app.schemas.search import (
    QuickIndexItem,
    QuickIndexResponse,
    SearchDiscoveryResponse,
    SearchResponse,
    SearchSuggestion,
    VibeAnimeResult,
    VibeSearchRequest,
    VibeSearchResponse,
)
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client

logger = logging.getLogger(__name__)

_ANILIST_SORT_MAP: Dict[str, List[str]] = {
    "score": ["SCORE_DESC"],
    "trending": ["TRENDING_DESC"],
    "year": ["START_DATE_DESC"],
    "title": ["TITLE_ROMAJI"],
}

_search_semaphore = asyncio.Semaphore(15)
_quick_index_cache_key = "catalog:quick_search_index"


class SearchService:
    @staticmethod
    def _resolve_anilist_sort(sort: str, has_query: bool) -> List[str]:
        if sort in _ANILIST_SORT_MAP:
            return _ANILIST_SORT_MAP[sort]
        return ["SEARCH_MATCH"] if has_query else ["POPULARITY_DESC"]

    @staticmethod
    async def _upsert_remote_batch(
        db: AsyncSession,
        remote_items: List[Dict[str, Any]],
        upsert_fn: Callable[..., Awaitable[Anime]],
    ) -> List[int]:
        """Persist remote search results individually via savepoints so one bad row does not abort the batch."""
        synced_ids: List[int] = []
        for item in remote_items:
            try:
                async with db.begin_nested():
                    anime = await upsert_fn(db, item, commit=False)
                if anime.id and anime.id not in synced_ids:
                    synced_ids.append(anime.id)
            except Exception as e:
                logger.warning(f"Failed to upsert search result anime into DB: {e}")

        if synced_ids:
            try:
                await db.commit()
            except Exception as e:
                await db.rollback()
                logger.warning(f"Failed to commit synced search results: {e}")
                return []
        return synced_ids

    @staticmethod
    async def _fetch_and_sync_remote(
        db: AsyncSession,
        query: Optional[str],
        page: int,
        per_page: int,
        genre: Optional[str],
        parsed_genres: List[str],
        tag: Optional[str],
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
        sort: str,
    ) -> Tuple[List[int], bool]:
        """Query remote anime providers in priority order: AniList -> Jikan -> Kitsu."""
        clean_query = query.strip() if query and query.strip() else None

        # 1. Primary provider: AniList GraphQL
        try:
            anilist_items, has_next = await anilist_client.get_catalog_page(
                search=clean_query,
                genre=genre,
                genres=parsed_genres or None,
                tag=tag,
                format=format,
                status=status,
                season=season,
                season_year=year,
                min_score=min_score,
                sort=SearchService._resolve_anilist_sort(sort, bool(clean_query)),
                page=page,
                per_page=per_page,
            )
            if anilist_items:
                synced_ids = await SearchService._upsert_remote_batch(
                    db, anilist_items, AnimeService.upsert_from_anilist
                )
                return synced_ids, has_next
        except Exception as e:
            logger.warning(f"AniList search enrichment failed: {e}")

        # 2. Secondary fallback: Jikan (MyAnimeList)
        try:
            jikan_items, has_next = await jikan_client.search_anime(
                query=clean_query,
                page=page,
                per_page=per_page,
                format=format,
                status=status,
                min_score=min_score,
                sort=sort,
            )
            if jikan_items:
                synced_ids = await SearchService._upsert_remote_batch(
                    db, jikan_items, AnimeService.upsert_from_provider
                )
                return synced_ids, has_next
        except Exception as e:
            logger.warning(f"Jikan search fallback failed: {e}")

        # 3. Tertiary fallback: Kitsu
        try:
            kitsu_items, has_next = await kitsu_client.search_anime(
                query=clean_query,
                page=page,
                per_page=per_page,
                format=format,
                status=status,
                season=season,
                year=year,
            )
            if kitsu_items:
                synced_ids = await SearchService._upsert_remote_batch(
                    db, kitsu_items, AnimeService.upsert_from_provider
                )
                return synced_ids, has_next
        except Exception as e:
            logger.warning(f"Kitsu search fallback failed: {e}")

        return [], False

    @staticmethod
    def _matches_remote_fallback_filters(
        anime: Anime,
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
    ) -> bool:
        """Filter out fallback items whose known metadata explicitly conflicts with active filters."""
        if format and anime.format and anime.format.upper() != format.upper():
            return False
        if status and anime.status and anime.status.upper() != status.upper():
            return False
        if season and anime.season and anime.season.upper() != season.upper():
            return False
        if year is not None and anime.season_year is not None and anime.season_year != year:
            return False
        if min_score is not None and anime.avg_score is not None and anime.avg_score < min_score:
            return False
        return True

    @staticmethod
    async def get_quick_index(db: AsyncSession, limit: int = 1200) -> QuickIndexResponse:
        """Return a lightweight in-memory catalog index of top popular anime for 0ms client-side search."""
        try:
            cached = await cache_service.get_json(_quick_index_cache_key)
            if cached:
                return QuickIndexResponse(**cached)
        except Exception:
            pass

        async with _search_semaphore:
            stmt = (
                select(Anime)
                .options(selectinload(Anime.genres))
                .order_by(desc(Anime.popularity))
                .limit(limit)
            )
            res = await db.execute(stmt)
            animes = res.scalars().all()

            items = [
                QuickIndexItem(
                    id=a.id,
                    anilist_id=a.anilist_id,
                    title_romaji=a.title_romaji,
                    title_english=a.title_english,
                    cover_image_medium=a.cover_image_medium,
                    cover_image_large=a.cover_image_large,
                    format=a.format,
                    season_year=a.season_year,
                    avg_score=a.avg_score,
                    genres=[g.genre for g in (a.genres or [])],
                )
                for a in animes
            ]
            resp = QuickIndexResponse(items=items, total=len(items))
            try:
                await cache_service.set_json(_quick_index_cache_key, resp.model_dump(mode="json"), ttl_seconds=300)
            except Exception:
                pass
            return resp

    @staticmethod
    async def search(
        db: AsyncSession,
        query: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
        genre: Optional[str] = None,
        genres: Optional[str] = None,
        tag: Optional[str] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        min_score: Optional[float] = None,
        year: Optional[int] = None,
        sort: str = "popularity",
    ) -> SearchResponse:
        """Search anime across local DB and remote providers (AniList, Jikan, Kitsu) with anti-DDoS concurrency guards."""
        clean_query = query.strip()[:60] if query and query.strip() else None
        cache_key = f"search_cache:{clean_query}:{page}:{per_page}:{genre}:{genres}:{tag}:{format}:{status}:{season}:{min_score}:{year}:{sort}"
        try:
            cached_result = await cache_service.get_json(cache_key)
            if cached_result:
                return SearchResponse(**cached_result)
        except Exception:
            pass

        async with _search_semaphore:
            base_stmt = select(Anime).options(selectinload(Anime.genres))

            if clean_query:
                term = f"%{clean_query}%"
                base_stmt = base_stmt.where(
                    or_(
                        Anime.title_romaji.ilike(term),
                        Anime.title_english.ilike(term),
                        Anime.title_native.ilike(term),
                        Anime.genres.any(AnimeGenre.genre.ilike(term)),
                        Anime.tags.any(AnimeTag.name.ilike(term)),
                    )
                )

            parsed_genres = [x.strip() for x in genres.split(",") if x.strip()] if genres and genres.strip() else []
            if parsed_genres:
                for g in parsed_genres:
                    base_stmt = base_stmt.where(Anime.genres.any(AnimeGenre.genre.ilike(f"%{g}%")))
            elif genre and genre.strip():
                base_stmt = base_stmt.where(Anime.genres.any(AnimeGenre.genre.ilike(f"%{genre.strip()}%")))

            if tag and tag.strip():
                base_stmt = base_stmt.where(Anime.tags.any(AnimeTag.name.ilike(f"%{tag.strip()}%")))

            if format:
                base_stmt = base_stmt.where(Anime.format == format.upper())
            if status:
                base_stmt = base_stmt.where(Anime.status == status.upper())
            if season:
                base_stmt = base_stmt.where(Anime.season == season.upper())
            if min_score is not None:
                base_stmt = base_stmt.where(Anime.avg_score >= min_score)
            if year is not None:
                base_stmt = base_stmt.where(Anime.season_year == year)

            sort_orders = {
                "score": desc(Anime.avg_score),
                "trending": desc(Anime.trending),
                "year": desc(Anime.season_year),
                "title": Anime.title_romaji.asc(),
            }
            order_clause = sort_orders.get(sort, desc(Anime.popularity))

            count_stmt = select(func.count()).select_from(base_stmt.subquery())
            count_res = await db.execute(count_stmt)
            total = count_res.scalar_one()

            offset = (page - 1) * per_page
            search_stmt = base_stmt.order_by(order_clause).offset(offset).limit(per_page)
            res = await db.execute(search_stmt)
            animes: List[Anime] = list(res.scalars().all())

            remote_has_next = False
            if total == 0 or offset >= total or len(animes) < per_page:
                synced_ids, remote_has_next = await SearchService._fetch_and_sync_remote(
                    db=db,
                    query=clean_query,
                    page=page,
                    per_page=per_page,
                    genre=genre,
                    parsed_genres=parsed_genres,
                    tag=tag,
                    format=format,
                    status=status,
                    season=season,
                    min_score=min_score,
                    year=year,
                    sort=sort,
                )

                # Re-execute SQL search after remote sync attempt to ensure fresh, attached instances
                count_res = await db.execute(count_stmt)
                total = count_res.scalar_one()
                res = await db.execute(search_stmt)
                animes = list(res.scalars().all())

                if synced_ids:
                    # Preserve provider matches that matched via remote synonyms/aliases rather than SQL ILIKE
                    seen_ids = {a.id for a in animes}
                    missing_synced_ids = [aid for aid in synced_ids if aid not in seen_ids]
                    if missing_synced_ids and len(animes) < per_page:
                        synced_res = await db.execute(
                            select(Anime)
                            .where(Anime.id.in_(missing_synced_ids))
                            .options(selectinload(Anime.genres))
                        )
                        by_id = {a.id: a for a in synced_res.scalars().all()}
                        for aid in missing_synced_ids:
                            candidate = by_id.get(aid)
                            if candidate and SearchService._matches_remote_fallback_filters(
                                candidate, format=format, status=status, season=season, min_score=min_score, year=year
                            ):
                                animes.append(candidate)
                                seen_ids.add(candidate.id)
                                if len(animes) >= per_page:
                                    break

                    total = max(total, offset + len(animes))

            total_pages = (total + per_page - 1) // per_page if total > 0 else 1
            has_next = (page < total_pages) or remote_has_next

            response = SearchResponse(
                query=clean_query or "",
                items=[AnimeService._to_list_item(a) for a in animes],
                total=total,
                page=page,
                per_page=per_page,
                total_pages=total_pages,
                has_next=has_next,
            )
            if len(animes) > 0:
                try:
                    await cache_service.set_json(cache_key, response.model_dump(mode="json"), ttl_seconds=60)
                except Exception:
                    pass

            return response

    @staticmethod
    async def get_suggestions(db: AsyncSession, query: str, limit: int = 5) -> List[SearchSuggestion]:
        """Fast autocomplete suggestions using local DB with in-memory caching and fallback."""
        if not query or len(query.strip()) < 2:
            return []

        clean_query = query.strip()[:60]
        cache_key = f"sugg_cache:{clean_query}:{limit}"
        try:
            cached = await cache_service.get_json(cache_key)
            if cached:
                return [SearchSuggestion(**item) for item in cached]
        except Exception:
            pass

        term = f"%{clean_query}%"
        stmt = (
            select(Anime)
            .where(
                or_(
                    Anime.title_romaji.ilike(term),
                    Anime.title_english.ilike(term),
                )
            )
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        res = await db.execute(stmt)
        animes: List[Anime] = list(res.scalars().all())

        if len(animes) == 0:
            synced_ids: List[int] = []
            try:
                remote_items = await anilist_client.search(clean_query, page=1, per_page=limit)
                if remote_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, remote_items, AnimeService.upsert_from_anilist
                    )
            except Exception as e:
                logger.debug(f"AniList suggestions fallback failed for '{clean_query}': {e}")

            if not synced_ids:
                try:
                    jikan_items, _ = await jikan_client.search_anime(
                        query=clean_query, page=1, per_page=limit
                    )
                    if jikan_items:
                        synced_ids = await SearchService._upsert_remote_batch(
                            db, jikan_items, AnimeService.upsert_from_provider
                        )
                except Exception as e:
                    logger.debug(f"Jikan suggestions fallback failed for '{clean_query}': {e}")

            if synced_ids:
                missing_ids = synced_ids
                extra_res = await db.execute(select(Anime).where(Anime.id.in_(missing_ids)))
                animes = list(extra_res.scalars().all())

        results = [
            SearchSuggestion(
                id=a.id,
                anilist_id=a.anilist_id,
                title_romaji=a.title_romaji,
                title_english=a.title_english,
                cover_image_medium=a.cover_image_medium,
                format=a.format,
                season_year=a.season_year,
            )
            for a in animes[:limit]
        ]
        if results:
            try:
                await cache_service.set_json(cache_key, [r.model_dump(mode="json") for r in results], ttl_seconds=180)
            except Exception:
                pass
        return results

    @staticmethod
    async def get_discovery_metadata(db: AsyncSession) -> SearchDiscoveryResponse:
        """Aggregate trending search terms, top genres, and popular tags from live DB records."""
        trending_terms: List[str] = []
        seen_terms: set[str] = set()

        # 1. Top recent non-empty search telemetry queries that produced results
        telemetry_res = await db.execute(
            select(SearchTelemetry.query, func.count(SearchTelemetry.id).label("cnt"))
            .where(SearchTelemetry.result_count > 0)
            .group_by(SearchTelemetry.query)
            .order_by(desc("cnt"))
            .limit(10)
        )
        for query_str, _ in telemetry_res.all():
            clean = (query_str or "").strip()
            if not clean or len(clean) < 3 or len(clean) > 50:
                continue
            if re.search(
                r'(\b(select|union|drop|table|from|where|insert|delete|update|alert|script|admin)\b|--|\'|"|<|>|;|=|\btest\b)',
                clean,
                re.IGNORECASE,
            ):
                continue
            key = clean.lower()
            if key not in seen_terms:
                seen_terms.add(key)
                trending_terms.append(clean)

        # 2. Supplement up to 10 items with highest-popularity catalog titles
        if len(trending_terms) < 10:
            pop_res = await db.execute(
                select(Anime.title_english, Anime.title_romaji)
                .order_by(desc(Anime.trending), desc(Anime.popularity))
                .limit(20)
            )
            for title_en, title_ro in pop_res.all():
                title = (title_en or title_ro or "").strip()
                key = title.lower()
                if title and key not in seen_terms:
                    seen_terms.add(key)
                    trending_terms.append(title)
                    if len(trending_terms) >= 10:
                        break

        # 3. Distinct genres ordered by catalog frequency
        genre_res = await db.execute(
            select(AnimeGenre.genre, func.count(AnimeGenre.anime_id).label("cnt"))
            .group_by(AnimeGenre.genre)
            .order_by(desc("cnt"), AnimeGenre.genre.asc())
            .limit(24)
        )
        genres = [row[0] for row in genre_res.all() if row[0]]

        # 4. Popular tags ordered by catalog frequency
        tag_res = await db.execute(
            select(AnimeTag.name, func.count(AnimeTag.anime_id).label("cnt"))
            .group_by(AnimeTag.name)
            .order_by(desc("cnt"), AnimeTag.name.asc())
            .limit(24)
        )
        popular_tags = [row[0] for row in tag_res.all() if row[0]]

        return SearchDiscoveryResponse(
            trending_terms=trending_terms,
            genres=genres,
            popular_tags=popular_tags,
        )

    @staticmethod
    async def vibe_search(
        db: AsyncSession,
        req: VibeSearchRequest,
    ) -> VibeSearchResponse:
        """Find anime matching conversational vibes, emotional moods, and aesthetic atmospheres."""
        raw_vibe = (req.vibe or "").strip()
        vibe_lower = raw_vibe.lower()
        mood_tags = [m.strip().lower() for m in (req.mood_tags or []) if m.strip()]
        combined_text = f"{vibe_lower} {' '.join(mood_tags)}"

        clusters = [
            {
                "id": "cyberpunk",
                "keywords": ["cyberpunk", "neon", "future", "dystop", "matrix", "hacker", "android", "synth", "sci-fi"],
                "genres": ["Sci-Fi", "Action"],
                "tags": ["Cyberpunk", "Dystopian", "Artificial Intelligence", "Post-Apocalyptic"],
                "descriptor": "Neon Dystopia & Cyberpunk Resonance",
            },
            {
                "id": "cozy",
                "keywords": ["cozy", "chill", "wholesome", "comfort", "warm", "coffee", "rain", "iyashikei", "relax", "peaceful", "rural", "found family"],
                "genres": ["Slice of Life", "Comedy"],
                "tags": ["Iyashikei", "Food", "Found Family", "Rural", "Work"],
                "descriptor": "Comforting Soul Food & Warm Found Family",
            },
            {
                "id": "dark_psychological",
                "keywords": ["dark", "psychological", "mind", "thriller", "mystery", "conspiracy", "death", "detective", "suspense", "twisted"],
                "genres": ["Psychological", "Mystery", "Thriller"],
                "tags": ["Mind Games", "Conspiracy", "Detective", "Philosophy", "Crime"],
                "descriptor": "High-Stakes Psychological Mind Games",
            },
            {
                "id": "adrenaline",
                "keywords": ["adrenaline", "hype", "fight", "battle", "shonen", "power", "tournament", "action", "epic", "combative"],
                "genres": ["Action", "Adventure"],
                "tags": ["Martial Arts", "Super Power", "Shounen", "Cultivation"],
                "descriptor": "Pure Adrenaline & Kinetic Hype",
            },
            {
                "id": "melancholy",
                "keywords": ["sad", "tear", "melanchol", "emotional", "cry", "heartbreak", "tragedy", "bittersweet", "lonely"],
                "genres": ["Drama", "Romance"],
                "tags": ["Tragedy", "Coming of Age", "Unrequited Love", "Melodrama"],
                "descriptor": "Bittersweet Tearjerker & Emotional Longing",
            },
            {
                "id": "fantasy_isekai",
                "keywords": ["isekai", "reborn", "another world", "game", "dungeon", "level", "magic", "fantasy", "guild", "sword"],
                "genres": ["Fantasy", "Adventure"],
                "tags": ["Isekai", "Magic", "Reincarnation", "Virtual World", "Monsters"],
                "descriptor": "Epic Otherworldly Odyssey & Magic Realms",
            },
            {
                "id": "romance_fluff",
                "keywords": ["romance", "love", "crush", "fluff", "couple", "dating", "high school", "blushing"],
                "genres": ["Romance", "Comedy"],
                "tags": ["School", "Romantic Subplot", "Love Polygon"],
                "descriptor": "Heartflutter Romance & Wholesome Chemistry",
            },
        ]

        matched_clusters = []
        for c in clusters:
            if any(kw in combined_text for kw in c["keywords"]):
                matched_clusters.append(c)

        if not matched_clusters:
            # Fallback to the first cluster or a generic blend
            matched_clusters = [clusters[1]]

        target_genres = list({g for c in matched_clusters for g in c["genres"]})
        target_tags = list({t for c in matched_clusters for t in c["tags"]})
        primary_descriptor = matched_clusters[0]["descriptor"]

        stmt = (
            select(Anime)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            )
            .distinct()
        )
        if target_genres:
            stmt = stmt.join(Anime.genres).filter(AnimeGenre.genre.in_(target_genres))

        stmt = stmt.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(max(req.limit * 3, 20))
        result = await db.execute(stmt)
        candidates = result.scalars().all()

        if len(candidates) < req.limit:
            # Fallback: query general catalog to fill up results
            fallback_stmt = (
                select(Anime)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.tags),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                )
                .order_by(desc(Anime.popularity))
                .limit(req.limit * 2)
            )
            fb_res = await db.execute(fallback_stmt)
            for a in fb_res.scalars().all():
                if not any(c.id == a.id for c in candidates):
                    candidates.append(a)

        vibe_results: List[VibeAnimeResult] = []
        for a in candidates:
            anime_genres = {g.genre for g in a.genres}
            anime_tags = {t.name for t in a.tags}

            genre_overlap = anime_genres.intersection(set(target_genres))
            tag_overlap = anime_tags.intersection(set(target_tags))

            base_score = 75
            base_score += min(len(genre_overlap) * 7, 14)
            base_score += min(len(tag_overlap) * 5, 10)
            if a.avg_score and a.avg_score >= 8.0:
                base_score += min(int((a.avg_score - 8.0) * 10), 5)

            match_score = min(max(base_score, 70), 99)

            reasons: List[str] = []
            if genre_overlap:
                reasons.append(f"Shares genre: {', '.join(list(genre_overlap)[:2])}")
            if tag_overlap:
                reasons.append(f"Aesthetic match: {', '.join(list(tag_overlap)[:2])}")
            if a.avg_score:
                reasons.append(f"Acclaimed rating: {a.avg_score:.1f}/10")
            if not reasons:
                reasons.append("Matches overall atmospheric vibe profile")

            item = AnimeService._to_list_item(a)
            vibe_results.append(
                VibeAnimeResult(
                    anime=item,
                    match_score=match_score,
                    vibe_descriptor=f"{match_score}% {primary_descriptor}",
                    reasons=reasons,
                )
            )

        vibe_results.sort(key=lambda r: r.match_score, reverse=True)
        final_results = vibe_results[: req.limit]

        return VibeSearchResponse(
            interpreted_vibe=raw_vibe or (mood_tags[0] if mood_tags else "Eclectic Anime Vibe"),
            dominant_genres=target_genres[:4],
            matched_tags=target_tags[:4],
            results=final_results,
        )

