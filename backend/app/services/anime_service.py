import asyncio
from datetime import date, datetime, timedelta
import logging
import re
from typing import Any, Dict, List, Optional, Tuple, Union
from urllib.parse import urlparse
from sqlalchemy import delete, desc, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.cache import cache_service
from app.models.admin import EditorialCuration
from app.models.anime import Anime, AnimeGenre, AnimeImage, AnimeStudio, AnimeTag, Studio
from app.models.character import Character, VoiceActor
from app.models.episode import Episode
from app.models.rating import AnimeRating
from app.models.streaming import StreamingLink
from app.models.watchlist import Watchlist
from app.schemas.anime import (
    AnimeListItem,
    AnimePagination,
    GenreCountItem,
    HeroSlideItem,
    TagCountItem,
    TopByYearGroup,
    UpcomingBundleResponse,
    UpcomingRailItem,
)
from app.schemas.rating import AniTrackRatingResponse
from app.services.sync.anilist_client import anilist_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync_version_service import SyncVersionService
from app.services.hindi_dub_service import HindiDubService
from app.services.storage.manager import (
    create_storage_provider,
    get_storage_config,
    cache_image_asset,
    is_already_cached,
    trigger_auto_cache,
)
from fastapi import HTTPException, status

logger = logging.getLogger(__name__)

_refresh_lock_dict: Dict[int, asyncio.Lock] = {}
_refresh_global_lock = asyncio.Lock()

async def _get_anime_refresh_lock(anime_id: int) -> asyncio.Lock:
    """Provide a thread/coroutine-safe lock per anime to serialize concurrent upstream syncs."""
    async with _refresh_global_lock:
        if anime_id not in _refresh_lock_dict:
            _refresh_lock_dict[anime_id] = asyncio.Lock()
        return _refresh_lock_dict[anime_id]

def _clean_short_description(description: Optional[str], max_len: int = 160) -> Optional[str]:
    if not description:
        return None
    clean = re.sub(r"<[^>]+>", "", description).strip()
    clean = " ".join(clean.split())
    if len(clean) > max_len:
        return clean[:max_len].rsplit(" ", 1)[0] + "..."
    return clean

def _normalize_franchise(title: Optional[str]) -> str:
    if not title:
        return ""
    t = title.strip().lower()
    t = re.sub(
        r'[:\-–—]\s*(season\s*\d+|part\s*\d+|the final.*|shippuuden|shippuden|sennen kessen.*|2nd season|3rd season|4th season|second season|.*arc|.*stage|the movie.*|edgerunners.*)',
        '',
        t,
        flags=re.IGNORECASE,
    )
    t = re.sub(
        r'\s+(season\s*\d+|\d+(st|nd|rd|th)\s+season|second\s+season|\bii\b|\biii\b|\biv\b|\bv\b|\b\d+\b)$',
        '',
        t,
        flags=re.IGNORECASE,
    )
    return t.strip()

CACHE_TTL_AIRING = timedelta(hours=6)
CACHE_TTL_FINISHED = timedelta(days=7)
CACHE_TTL_UPCOMING = timedelta(hours=24)


class AnimeService:
    @staticmethod
    def _is_cache_stale(anime: Anime) -> bool:
        """Determine whether the cached anime entry needs a fresh fetch from AniList."""
        if anime.is_custom:
            return False  # Custom anime created by user is never overwritten by API
        if not anime.fetched_at:
            return True

        age = datetime.utcnow() - anime.fetched_at
        if anime.status == "RELEASING":
            return age > CACHE_TTL_AIRING
        elif anime.status == "FINISHED":
            return age > CACHE_TTL_FINISHED
        else:
            return age > CACHE_TTL_UPCOMING

    @staticmethod
    async def _apply_genres(
        anime: Anime, raw_genres: List[str], db: Optional[AsyncSession] = None
    ) -> None:
        """Append any missing genres onto an Anime instance safely querying DB for concurrency resilience."""
        if not raw_genres:
            return
        existing_genres = {g.genre for g in (anime.genres or [])}
        if db is not None and anime.id:
            try:
                res = await db.execute(select(AnimeGenre.genre).where(AnimeGenre.anime_id == anime.id))
                existing_genres.update(res.scalars().all())
            except Exception as e:
                logger.debug(f"Failed querying existing genres for anime {anime.id}: {e}")
        for g_name in raw_genres:
            if g_name and g_name not in existing_genres:
                existing_genres.add(g_name)
                anime.genres.append(AnimeGenre(anime_id=anime.id, genre=g_name))

    @staticmethod
    async def _apply_tags(
        anime: Anime, raw_tags: List[Dict[str, Any]], db: Optional[AsyncSession] = None
    ) -> None:
        """Append up to 15 missing tags onto an Anime instance safely querying DB for concurrency resilience."""
        if not raw_tags:
            return
        existing_tags = {t.name.strip().lower() for t in (anime.tags or []) if t.name}
        if db is not None and anime.id:
            try:
                res = await db.execute(select(AnimeTag.name).where(AnimeTag.anime_id == anime.id))
                existing_tags.update(t.strip().lower() for t in res.scalars().all() if t)
            except Exception as e:
                logger.debug(f"Failed querying existing tags for anime {anime.id}: {e}")
        for tag in raw_tags[:15]:
            t_name = (tag.get("name") or "").strip()
            if t_name and t_name.lower() not in existing_tags:
                existing_tags.add(t_name.lower())
                anime.tags.append(
                    AnimeTag(
                        name=t_name,
                        rank=tag.get("rank"),
                        is_spoiler=tag.get("isMediaSpoiler", False),
                    )
                )

    @staticmethod
    async def upsert_from_provider(
        db: AsyncSession, data: Dict[str, Any], commit: bool = False
    ) -> Anime:
        """Persist or update a normalized catalog item from Jikan or Kitsu without duplicating existing entries."""
        title_romaji = (data.get("title_romaji") or data.get("title_english") or "").strip()
        if not title_romaji:
            raise ValueError("Provider payload missing anime title")

        mal_id = data.get("mal_id")
        anime: Optional[Anime] = None
        load_opts = (selectinload(Anime.genres), selectinload(Anime.tags))

        if mal_id:
            res = await db.execute(select(Anime).where(Anime.mal_id == mal_id).options(*load_opts))
            anime = res.scalar_one_or_none()

        if not anime:
            title_filters = [func.lower(Anime.title_romaji) == title_romaji.lower()]
            title_english = (data.get("title_english") or "").strip()
            if title_english:
                title_filters.append(func.lower(Anime.title_english) == title_english.lower())
            res = await db.execute(select(Anime).where(or_(*title_filters)).options(*load_opts).limit(1))
            anime = res.scalar_one_or_none()

        if not anime:
            anime = Anime(
                anilist_id=data.get("anilist_id"),
                mal_id=mal_id,
                title_romaji=title_romaji,
                title_english=data.get("title_english"),
                title_native=data.get("title_native"),
                description=data.get("description"),
                cover_image_large=data.get("cover_image_large"),
                cover_image_medium=data.get("cover_image_medium"),
                banner_image=data.get("banner_image"),
                status=data.get("status"),
                format=data.get("format"),
                episodes=data.get("episodes"),
                duration=data.get("duration"),
                season=data.get("season"),
                season_year=data.get("season_year"),
                avg_score=data.get("avg_score"),
                popularity=data.get("popularity"),
                source=data.get("source") or "jikan",
                is_custom=False,
                fetched_at=datetime.utcnow(),
            )
            anime.genres = []
            anime.tags = []
            db.add(anime)
            await db.flush()
        elif not anime.is_custom:
            anime.mal_id = anime.mal_id or mal_id
            anime.title_english = anime.title_english or data.get("title_english")
            anime.title_native = anime.title_native or data.get("title_native")
            anime.description = anime.description or data.get("description")
            if not is_already_cached(anime.cover_image_large):
                anime.cover_image_large = anime.cover_image_large or data.get("cover_image_large")
            if not is_already_cached(anime.cover_image_medium):
                anime.cover_image_medium = anime.cover_image_medium or data.get("cover_image_medium")
            if not is_already_cached(anime.banner_image):
                anime.banner_image = anime.banner_image or data.get("banner_image")
            anime.status = data.get("status") or anime.status
            anime.format = data.get("format") or anime.format
            anime.episodes = data.get("episodes") or anime.episodes
            anime.duration = data.get("duration") or anime.duration
            anime.season = data.get("season") or anime.season
            anime.season_year = data.get("season_year") or anime.season_year
            anime.avg_score = data.get("avg_score") if data.get("avg_score") is not None else anime.avg_score
            anime.popularity = data.get("popularity") or anime.popularity
            anime.fetched_at = datetime.utcnow()

        await AnimeService._apply_genres(anime, data.get("genres") or [], db=db)
        await AnimeService._apply_tags(anime, data.get("tags") or [], db=db)
        try:
            await db.flush()
        except IntegrityError:
            pass
        if commit:
            await db.commit()
        trigger_auto_cache(anime.id)
        return anime

    @staticmethod
    async def upsert_from_anilist(
        db: AsyncSession, data: Dict[str, Any], commit: bool = True
    ) -> Anime:
        """Parse AniList GraphQL Media payload and persist/update in database."""
        anilist_id = data.get("id")
        if not anilist_id:
            raise ValueError("AniList payload missing Media id")

        # Find existing anime record by anilist_id
        stmt = (
            select(Anime)
            .where(Anime.anilist_id == anilist_id)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.streaming_links),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
            )
        )
        res = await db.execute(stmt)
        anime = res.scalar_one_or_none()

        title_data = data.get("title", {})
        title_romaji = title_data.get("romaji") or title_data.get("english") or "Unknown"
        title_english = title_data.get("english")
        title_native = title_data.get("native")

        cover = data.get("coverImage", {})
        cover_large = cover.get("large")
        cover_medium = cover.get("medium")

        def _parse_fuzzy_date(d: Any) -> Optional[date]:
            if not d or not isinstance(d, dict):
                return None
            year = d.get("year")
            if not year or not isinstance(year, int) or year < 1900:
                return None
            month = d.get("month") or 1
            day = d.get("day") or 1
            try:
                return date(year, month, day)
            except (ValueError, TypeError):
                return None

        al_start_date = _parse_fuzzy_date(data.get("startDate"))
        al_end_date = _parse_fuzzy_date(data.get("endDate"))

        if not anime:
            anime = Anime(
                anilist_id=anilist_id,
                mal_id=data.get("idMal"),
                title_romaji=title_romaji,
                title_english=title_english,
                title_native=title_native,
                description=data.get("description"),
                cover_image_large=cover_large,
                cover_image_medium=cover_medium,
                banner_image=data.get("bannerImage"),
                status=data.get("status"),
                format=data.get("format"),
                episodes=data.get("episodes"),
                duration=data.get("duration"),
                season=data.get("season"),
                season_year=data.get("seasonYear"),
                start_date=al_start_date,
                end_date=al_end_date,
                avg_score=(data.get("averageScore") / 10.0) if data.get("averageScore") else None,
                popularity=data.get("popularity"),
                trending=data.get("trending"),
                source="anilist",
                is_custom=False,
                fetched_at=datetime.utcnow(),
            )
            anime.genres = []
            anime.tags = []
            anime.characters = []
            anime.streaming_links = []
            anime.studios = []
            anime.episodes_list = []
            db.add(anime)
            await db.flush()
        else:
            # Update dynamic and missing structural fields
            anime.mal_id = anime.mal_id or data.get("idMal")
            anime.title_romaji = title_romaji
            anime.title_english = title_english or anime.title_english
            anime.title_native = title_native or anime.title_native
            anime.description = data.get("description") or anime.description
            if not is_already_cached(anime.cover_image_large):
                anime.cover_image_large = cover_large or anime.cover_image_large
            if not is_already_cached(anime.cover_image_medium):
                anime.cover_image_medium = cover_medium or anime.cover_image_medium
            if not is_already_cached(anime.banner_image):
                anime.banner_image = data.get("bannerImage") or anime.banner_image
            anime.status = data.get("status") or anime.status
            anime.format = data.get("format") or anime.format
            anime.episodes = data.get("episodes") or anime.episodes
            anime.duration = data.get("duration") or anime.duration
            anime.season = data.get("season") or anime.season
            anime.season_year = data.get("seasonYear") or anime.season_year
            if al_start_date:
                anime.start_date = al_start_date
            if al_end_date:
                anime.end_date = al_end_date
            anime.avg_score = (data.get("averageScore") / 10.0) if data.get("averageScore") else anime.avg_score
            anime.popularity = data.get("popularity") or anime.popularity
            anime.trending = data.get("trending") or anime.trending
            anime.fetched_at = datetime.utcnow()

        await AnimeService._apply_genres(anime, data.get("genres", []) or [], db=db)
        await AnimeService._apply_tags(anime, data.get("tags", []) or [], db=db)
        try:
            async with db.begin_nested():
                await db.flush()
        except IntegrityError:
            pass

        # Update Streaming Links
        raw_links = data.get("externalLinks", [])
        if raw_links:
            existing_by_site = {s.site: s for s in anime.streaming_links}
            for link in raw_links:
                site = link.get("site")
                url = link.get("url")
                link_type = link.get("type", "STREAMING")
                if not site or not url:
                    continue
                if site in existing_by_site:
                    existing_by_site[site].type = link_type or existing_by_site[site].type
                    existing_by_site[site].url = url
                else:
                    new_link = StreamingLink(
                        anime_id=anime.id,
                        site=site,
                        url=url,
                        icon_url=link.get("icon"),
                        color=link.get("color"),
                        type=link_type,
                    )
                    existing_by_site[site] = new_link
                    anime.streaming_links.append(new_link)

        # Update Characters and Voice Actors (safely check existing characters in DB)
        char_data = data.get("characters", {}).get("edges", [])
        if char_data:
            stmt_chars = select(Character).where(Character.anime_id == anime.id)
            res_chars = await db.execute(stmt_chars)
            existing_chars = list(res_chars.scalars().all())
            existing_chars_by_cid: Dict[int, Character] = {
                c.anilist_char_id: c for c in existing_chars if c.anilist_char_id
            }

            char_ids = [c.id for c in existing_chars if c.id]
            vas_by_char_id: Dict[int, Set[Tuple[str, str]]] = {}
            if char_ids:
                stmt_vas = select(VoiceActor).where(VoiceActor.character_id.in_(char_ids))
                res_vas = await db.execute(stmt_vas)
                for va in res_vas.scalars().all():
                    vas_by_char_id.setdefault(va.character_id, set()).add(
                        (va.name_full.lower().strip(), (va.language or "").lower().strip())
                    )

            for edge in char_data:
                node = edge.get("node", {})
                cid = node.get("id")
                role = edge.get("role", "SUPPORTING")
                c_name = node.get("name", {})
                char_full_name = c_name.get("full", "Unknown")

                char = existing_chars_by_cid.get(cid) if cid else None
                if not char:
                    char = Character(
                        anilist_char_id=cid,
                        anime_id=anime.id,
                        name_full=char_full_name,
                        name_native=c_name.get("native"),
                        image_url=node.get("image", {}).get("large"),
                        role=role,
                        favorites=node.get("favourites", 0),
                    )
                    try:
                        async with db.begin_nested():
                            db.add(char)
                            await db.flush()
                        if cid:
                            existing_chars_by_cid[cid] = char
                        vas_by_char_id[char.id] = set()
                    except IntegrityError:
                        continue

                existing_vas = vas_by_char_id.setdefault(char.id, set())

                for va in edge.get("voiceActors", []):
                    va_name = va.get("name", {})
                    va_full = va_name.get("full", "Unknown")
                    va_lang = va.get("languageV2", "Japanese")
                    key = (va_full.lower().strip(), va_lang.lower().strip())
                    if key not in existing_vas:
                        voice_actor = VoiceActor(
                            character_id=char.id,
                            name_full=va_full,
                            image_url=va.get("image", {}).get("large"),
                            language=va_lang,
                        )
                        db.add(voice_actor)
                        existing_vas.add(key)

        # Enrich with verified official regional dubs (e.g. Hindi)
        try:
            await HindiDubService.enrich_anime(db, anime)
        except Exception as e:
            logger.warning(f"Failed HindiDubService enrichment during upsert: {e}")

        # Update Studios (deduplicated by studio.id)
        studio_data = data.get("studios", {}).get("edges", [])
        if studio_data:
            stmt_studios = select(AnimeStudio.studio_id).where(AnimeStudio.anime_id == anime.id)
            res_studios = await db.execute(stmt_studios)
            seen_studio_ids = set(res_studios.scalars().all())
            for s_edge in studio_data:
                s_node = s_edge.get("node", {})
                s_name = s_node.get("name")
                if s_name:
                    stmt_st = select(Studio).where(Studio.name == s_name)
                    st_res = await db.execute(stmt_st)
                    studio = st_res.scalar_one_or_none()
                    if not studio:
                        studio = Studio(
                            name=s_name,
                            is_animation_studio=s_node.get("isAnimationStudio", True),
                        )
                        db.add(studio)
                        await db.flush()

                    if studio.id not in seen_studio_ids:
                        seen_studio_ids.add(studio.id)
                        anime.studios.append(
                            AnimeStudio(
                                anime_id=anime.id,
                                studio_id=studio.id,
                                is_main=s_edge.get("isMain", False),
                            )
                        )
                    elif s_edge.get("isMain", False):
                        # Upgrade to is_main if this edge marks it as main animation studio
                        for a_studio in anime.studios:
                            if a_studio.studio_id == studio.id:
                                a_studio.is_main = True

        # Ingest Franchise Relations (relations_json)
        raw_relations = data.get("relations", {}).get("edges", [])
        if raw_relations and not anime.is_custom:
            relations_list = []
            seen_rel_keys = set()
            for edge in raw_relations:
                node = edge.get("node") or {}
                if not node or node.get("type") not in (None, "ANIME"):
                    continue
                t_obj = node.get("title") or {}
                rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                al_id = node.get("id")
                c_obj = node.get("coverImage") or {}
                avg_sc = node.get("averageScore")
                score_10 = round(avg_sc / 10.0, 1) if avg_sc else None
                key = (rel_type.upper(), al_id or rel_title.lower())
                if key in seen_rel_keys:
                    continue
                seen_rel_keys.add(key)

                upper_rel = rel_type.upper()
                if "PREQUEL" in upper_rel:
                    weight = -2
                elif "PARENT" in upper_rel:
                    weight = -1
                elif "SEQUEL" in upper_rel:
                    weight = 2
                elif "SIDE" in upper_rel or "SPIN" in upper_rel:
                    weight = 1
                elif "SUMMARY" in upper_rel or "COMPILATION" in upper_rel:
                    weight = 3
                else:
                    weight = 4
                is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])

                relations_list.append({
                    "relation": rel_type,
                    "title": rel_title,
                    "anilist_id": al_id,
                    "mal_id": node.get("idMal"),
                    "type": node.get("format"),
                    "status": node.get("status"),
                    "season_year": node.get("seasonYear"),
                    "episodes": node.get("episodes"),
                    "avg_score": score_10,
                    "cover_image": c_obj.get("large") or c_obj.get("medium"),
                    "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                    "story_order_weight": weight,
                    "is_canon": is_canon,
                })
            if relations_list:
                import json
                anime.relations_json = json.dumps(relations_list)

        await db.flush()
        if commit:
            await db.commit()
            trigger_auto_cache(anime.id)
            stmt_reload = (
                select(Anime)
                .where(Anime.id == anime.id)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.tags),
                    selectinload(Anime.characters).selectinload(Character.voice_actors),
                    selectinload(Anime.streaming_links),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                    selectinload(Anime.episodes_list),
                )
            )
            reload_res = await db.execute(stmt_reload)
            return reload_res.scalar_one()
        trigger_auto_cache(anime.id)
        return anime

    @staticmethod
    async def get_or_sync_by_anilist_id(db: AsyncSession, anilist_id: int) -> Optional[Anime]:
        """Fetch anime from local DB; if missing or stale, fetch from AniList."""
        stmt = (
            select(Anime)
            .where(Anime.anilist_id == anilist_id)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.streaming_links),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
            )
        )
        res = await db.execute(stmt)
        anime = res.scalar_one_or_none()

        if not anime or AnimeService._is_cache_stale(anime):
            api_data = await anilist_client.get_anime_by_id(anilist_id)
            if api_data:
                anime = await AnimeService.upsert_from_anilist(db, api_data)

        return anime

    @staticmethod
    async def get_anime_by_id(db: AsyncSession, anime_id: int) -> Optional[Anime]:
        """Fetch anime detail from DB by primary key ID or AniList ID; dynamically sync if missing."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )

        # 1. Lookup by primary key ID first
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        res = await db.execute(stmt)
        anime = res.scalars().first()

        # 2. Fallback to AniList ID
        if not anime:
            stmt_anilist = select(Anime).where(Anime.anilist_id == anime_id).options(*base_options)
            res_anilist = await db.execute(stmt_anilist)
            anime = res_anilist.scalars().first()

        # If not found in local DB and anime_id > 0, attempt on-demand fetch
        if not anime and anime_id > 0:
            try:
                api_data = await anilist_client.get_anime_by_id(anime_id)
                if api_data:
                    anime = await AnimeService.upsert_from_anilist(db, api_data)
                    await db.commit()
            except Exception as e:
                logger.warning(f"Failed on-demand AniList fetch for anime_id {anime_id}: {e}")

        if anime and AnimeService._anime_needs_enrichment(anime):
            refreshed = await AnimeService.force_refresh_anime(
                db, anime.id, respect_cooldown=True
            )
            if refreshed:
                anime = refreshed

        if anime:
            try:
                await HindiDubService.enrich_anime(db, anime)
            except Exception as e:
                logger.warning(f"Failed HindiDubService enrichment in get_anime_by_id: {e}")

        return anime

    @staticmethod
    def _anime_needs_enrichment(anime: Anime) -> bool:
        """Return True when a non-custom anime has stale or missing core metadata."""
        if anime.is_custom:
            return False
        has_dead_cover = bool(
            anime.cover_image_large and "lawMgsuXDxIC" in anime.cover_image_large
        )
        return (
            AnimeService._is_cache_stale(anime)
            or not anime.description
            or not anime.cover_image_large
            or has_dead_cover
            or not anime.banner_image
            or not anime.genres
            or not anime.studios
            or not anime.mal_id
            or not anime.characters
            or len(anime.characters) <= 1
        )

    @staticmethod
    async def _resolve_missing_anilist_id(
        db: AsyncSession, anime: Anime
    ) -> Optional[int]:
        """Find and bind an AniList ID for Jikan/Kitsu-seeded records missing one."""
        if anime.is_custom or anime.anilist_id is not None:
            return anime.anilist_id

        query = anime.title_english or anime.title_romaji
        if not query or len(query.strip()) < 2:
            return None

        try:
            candidates = await anilist_client.search(query.strip(), page=1, per_page=5)
        except Exception as e:
            logger.debug(f"AniList ID resolution search failed for anime {anime.id}: {e}")
            return None

        if not candidates:
            return None

        norm_targets = {
            t.strip().lower()
            for t in (anime.title_romaji, anime.title_english)
            if isinstance(t, str) and t.strip()
        }
        matched_id: Optional[int] = None
        if anime.mal_id:
            for cand in candidates:
                if cand.get("idMal") == anime.mal_id and cand.get("id"):
                    matched_id = int(cand["id"])
                    break
        if matched_id is None:
            for cand in candidates:
                title_obj = cand.get("title") or {}
                cand_titles = {
                    t.strip().lower()
                    for t in (title_obj.get("romaji"), title_obj.get("english"))
                    if isinstance(t, str) and t.strip()
                }
                if cand.get("id") and (norm_targets & cand_titles):
                    matched_id = int(cand["id"])
                    break

        if matched_id is None:
            return None

        # Guard against unique constraint conflict if another record already owns this anilist_id
        existing_res = await db.execute(
            select(Anime.id).where(Anime.anilist_id == matched_id, Anime.id != anime.id)
        )
        if existing_res.scalar_one_or_none() is not None:
            return None

        anime.anilist_id = matched_id
        await db.flush()
        return matched_id

    @staticmethod
    async def force_refresh_anime(
        db: AsyncSession,
        anime_id: int,
        respect_cooldown: bool = True,
    ) -> Optional[Anime]:
        """Force live synchronization from AniList, IMDb, and Kitsu with per-anime cooldown."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )

        refresh_lock = await _get_anime_refresh_lock(anime_id)
        async with refresh_lock:
            stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
            res = await db.execute(stmt)
            anime = res.scalars().first()
            if not anime:
                stmt_al = select(Anime).where(Anime.anilist_id == anime_id).options(*base_options)
                res_al = await db.execute(stmt_al)
                anime = res_al.scalars().first()

            if anime and respect_cooldown:
                cd_key = f"anime_refresh_cd:{anime.id}"
                if await cache_service.get_raw(cd_key):
                    return anime

            if anime and anime.is_custom:
                target_anilist_id = None
            elif anime and anime.anilist_id is None:
                target_anilist_id = await AnimeService._resolve_missing_anilist_id(db, anime)
            else:
                target_anilist_id = anime.anilist_id if anime else anime_id

            api_data = (
                await anilist_client.get_anime_by_id(target_anilist_id)
                if target_anilist_id
                else None
            )

            if api_data:
                # Clear old characters only when fresh character data is present
                if anime and (api_data.get("characters", {}).get("edges")):
                    await db.execute(delete(Character).where(Character.anime_id == anime.id))
                    await db.flush()
                anime = await AnimeService.upsert_from_anilist(db, api_data, commit=False)

            if anime:
                # Enrich with IMDb rating, votes, and ID
                try:
                    search_title = anime.title_english or anime.title_romaji
                    imdb_res = await imdb_client.get_imdb_details(search_title, anime.season_year)
                    if isinstance(imdb_res, dict):
                        if imdb_res.get("imdb_id"):
                            anime.imdb_id = imdb_res["imdb_id"]
                        if imdb_res.get("imdb_rating") is not None:
                            anime.imdb_rating = imdb_res["imdb_rating"]
                        if imdb_res.get("imdb_votes"):
                            anime.imdb_votes = imdb_res["imdb_votes"]
                except Exception as e:
                    logger.warning(f"Failed to fetch IMDb details during refresh for {anime.id}: {e}")

                # Heal missing banner/cover images from Kitsu when AniList lacks them
                if not anime.is_custom and (
                    not anime.banner_image
                    or not anime.cover_image_large
                    or "lawMgsuXDxIC" in anime.cover_image_large
                ):
                    try:
                        search_title = anime.title_english or anime.title_romaji
                        k_info = await asyncio.wait_for(
                            kitsu_client.get_anime_info(search_title), timeout=2.5
                        )
                        if k_info:
                            if not anime.banner_image and k_info.get("cover_image"):
                                anime.banner_image = k_info["cover_image"]
                            if (
                                not anime.cover_image_large
                                or "lawMgsuXDxIC" in anime.cover_image_large
                            ) and k_info.get("poster_image"):
                                anime.cover_image_large = k_info["poster_image"]
                    except Exception as e:
                        logger.debug(f"Kitsu visual repair skipped for {anime.id}: {e}")

                anime.fetched_at = datetime.utcnow()
                await db.commit()

                await cache_service.set_raw(f"anime_refresh_cd:{anime.id}", "1", ttl_seconds=30)
                await cache_service.delete(f"anime_ext:{anime.id}")
                await SyncVersionService.bump_domains(db, ["catalog"])

                # Reload with all relationships from DB so identity-map cache stays fresh
                stmt_reload = (
                    select(Anime)
                    .where(Anime.id == anime.id)
                    .options(*base_options)
                    .execution_options(populate_existing=True)
                )
                reload_res = await db.execute(stmt_reload)
                return reload_res.scalar_one()

            return anime

    @staticmethod
    def _to_list_item(anime: Anime) -> AnimeListItem:
        """Convert an Anime model to an AnimeListItem schema."""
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
            short_description=_clean_short_description(anime.description),
            genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
        )

    @staticmethod
    async def list_anime(
        db: AsyncSession,
        page: int = 1,
        per_page: int = 20,
        status: Optional[str] = None,
        format: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        genre: Optional[str] = None,
        tags: Optional[Union[str, List[str]]] = None,
        sort: str = "popularity",
    ) -> AnimePagination:
        """List and filter anime stored in local database with multi-genre & tag union matching."""
        query = select(Anime).options(selectinload(Anime.genres))

        if status:
            query = query.where(Anime.status == status.upper())
        if format:
            query = query.where(Anime.format == format.upper())
        if season:
            query = query.where(Anime.season == season.upper())
        if season_year:
            query = query.where(Anime.season_year == season_year)

        filter_clauses = []
        if genre:
            g_clean = genre.strip().lower()
            candidates = {g_clean}
            if g_clean.endswith("s") and len(g_clean) > 3:
                candidates.add(g_clean[:-1])
            elif not g_clean.endswith("s"):
                candidates.add(f"{g_clean}s")

            filter_clauses.extend([
                func.lower(AnimeGenre.genre).in_(candidates),
                func.lower(AnimeTag.name).in_(candidates),
                func.lower(AnimeTag.name).like(f"%{g_clean}%"),
                func.lower(AnimeGenre.genre).like(f"%{g_clean}%"),
            ])

        if tags:
            if isinstance(tags, str):
                tag_list = [t.strip() for t in tags.split(",") if t.strip()]
            else:
                tag_list = [t.strip() for t in tags if t and t.strip()]
            for t_item in tag_list:
                t_clean = t_item.lower()
                filter_clauses.extend([
                    func.lower(AnimeTag.name).like(f"%{t_clean}%"),
                    func.lower(AnimeGenre.genre).like(f"%{t_clean}%"),
                ])

        if filter_clauses:
            query = (
                query.outerjoin(Anime.genres)
                .outerjoin(Anime.tags)
                .where(or_(*filter_clauses))
                .distinct()
            )

        # Sorting
        if sort == "score":
            query = query.order_by(desc(Anime.avg_score))
        elif sort == "trending":
            query = query.order_by(desc(Anime.trending))
        else:
            query = query.order_by(desc(Anime.popularity))

        # Total count
        count_stmt = select(func.count()).select_from(query.subquery())
        total_res = await db.execute(count_stmt)
        total = total_res.scalar_one()

        # Pagination / Unlimited Handling
        is_unlimited = per_page <= 0
        if is_unlimited:
            page_query = query
            res = await db.execute(page_query)
            animes = res.scalars().all()
            total_pages = 1
            anilist_has_next = False
        else:
            offset = (page - 1) * per_page
            page_query = query.offset(offset).limit(per_page)
            res = await db.execute(page_query)
            animes = res.scalars().all()
            anilist_has_next = False

            if total == 0 or offset >= total:
                # Enrich from AniList if local DB has 0 matches or user requested past local cached offset
                anilist_sort = ["POPULARITY_DESC"]
                if sort == "score":
                    anilist_sort = ["SCORE_DESC"]
                elif sort == "trending":
                    anilist_sort = ["TRENDING_DESC"]

                try:
                    # Fetch current page (and up to 2 lookahead pages if overlap with cached rows leaves page short)
                    fetch_page = page
                    for _ in range(3):
                        catalog_media, anilist_has_next = await anilist_client.get_catalog_page(
                            page=fetch_page,
                            per_page=per_page,
                            genre=genre,
                            format=format,
                            status=status,
                            season=season,
                            season_year=season_year,
                            sort=anilist_sort,
                        )
                        if not catalog_media:
                            break
                        for m in catalog_media:
                            try:
                                await AnimeService.upsert_from_anilist(db, m)
                            except Exception as e:
                                await db.rollback()
                                logger.warning(f"Failed to upsert catalog anime: {e}")

                        total_res = await db.execute(count_stmt)
                        total = total_res.scalar_one()
                        res = await db.execute(page_query)
                        animes = res.scalars().all()

                        if len(animes) >= per_page or not anilist_has_next:
                            break
                        fetch_page += 1
                except Exception as e:
                    logger.warning(f"Catalog enrichment failed: {e}")

            total_pages = (total + per_page - 1) // per_page if total > 0 else 1

        has_next = (page < total_pages) or anilist_has_next
        effective_per_page = per_page if per_page > 0 else (total or 1)

        return AnimePagination(
            items=[AnimeService._to_list_item(a) for a in animes],
            total=total,
            page=page,
            per_page=effective_per_page,
            total_pages=total_pages,
            has_next=has_next,
        )

    @staticmethod
    async def get_trending(db: AsyncSession, page: int = 1, per_page: int = 20) -> List[AnimeListItem]:
        """Fetch trending anime. Filters for active/modern anime and deduplicates franchises."""
        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(
                Anime.trending.is_not(None),
                or_(
                    Anime.status.in_(["RELEASING", "NOT_YET_RELEASED"]),
                    Anime.season_year >= 2024,
                ),
            )
            .order_by(desc(Anime.trending))
            .limit(max(100, per_page * 4))
        )
        res = await db.execute(stmt)
        animes = res.scalars().all()

        total_catalog_count = (await db.execute(select(func.count(Anime.id)))).scalar() or 0
        if total_catalog_count == 0 or len(animes) < per_page:
            try:
                trending_media = await anilist_client.get_trending(page=page, per_page=per_page)
                for m in trending_media:
                    try:
                        await AnimeService.upsert_from_anilist(db, m)
                    except Exception as e:
                        await db.rollback()
                        logger.warning(f"Failed to upsert trending anime: {e}")

                res = await db.execute(stmt)
                animes = res.scalars().all()
            except Exception as e:
                logger.warning(f"Trending anime enrichment failed: {e}")

        seen_franchises: set[str] = set()
        deduped: List[Anime] = []
        for a in animes:
            title = a.title_english or a.title_romaji or ""
            f_key = _normalize_franchise(title)
            if f_key and f_key in seen_franchises:
                continue
            if f_key:
                seen_franchises.add(f_key)
            deduped.append(a)

        offset = (page - 1) * per_page
        paged = deduped[offset : offset + per_page]
        return [AnimeService._to_list_item(a) for a in paged]

    @staticmethod
    async def get_featured(db: AsyncSession) -> List[HeroSlideItem]:
        """Fetch curated hero slideshow items for the home screen (Editorial Pins, Trending, Top Rated, etc.)."""
        featured: List[HeroSlideItem] = []
        seen_ids = set()

        # 0. Admin-Pinned Editorial Hero Curations
        try:
            pin_stmt = (
                select(EditorialCuration, Anime)
                .join(Anime, EditorialCuration.anime_id == Anime.id)
                .options(selectinload(Anime.genres))
                .where(
                    EditorialCuration.surface == "hero",
                    EditorialCuration.is_active.is_(True),
                )
                .order_by(EditorialCuration.priority.asc())
            )
            pin_rows = (await db.execute(pin_stmt)).all()
            for cur, anime in pin_rows:
                if anime.id not in seen_ids:
                    seen_ids.add(anime.id)
                    featured.append(
                        HeroSlideItem(
                            id=anime.id,
                            title=cur.custom_title or anime.title_english or anime.title_romaji,
                            title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                            short_description=cur.custom_subtitle or _clean_short_description(anime.description),
                            banner_image=cur.custom_banner or anime.banner_image or anime.cover_image_large,
                            cover_image=anime.cover_image_large,
                            avg_score=anime.avg_score,
                            category="CURATED",
                            badge_label="EDITOR'S PICK",
                            format=anime.format,
                            episodes=anime.episodes,
                            genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                        )
                    )
        except Exception:
            pass

        # 1. Trending Now
        stmt_trend = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.trending), desc(Anime.popularity))
            .limit(3)
        )
        res_trend = await db.execute(stmt_trend)
        for anime in res_trend.scalars().all():
            if anime.id not in seen_ids:
                seen_ids.add(anime.id)
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=anime.title_english or anime.title_romaji,
                        title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="TRENDING",
                        badge_label="TRENDING NOW",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                    )
                )

        # 2. Highest Rated of All Time
        stmt_top = (
            select(Anime)
            .where(Anime.avg_score.is_not(None))
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.avg_score), desc(Anime.popularity))
            .limit(3)
        )
        res_top = await db.execute(stmt_top)
        for anime in res_top.scalars().all():
            if anime.id not in seen_ids:
                seen_ids.add(anime.id)
                score_str = f"{anime.avg_score:.1f}" if anime.avg_score else "Top"
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=anime.title_english or anime.title_romaji,
                        title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="TOP_RATED",
                        badge_label=f"{score_str} HIGHEST RATED",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                    )
                )

        # 3. New Episodes Airing
        stmt_airing = (
            select(Anime)
            .where(Anime.status == "RELEASING")
            .options(selectinload(Anime.genres), selectinload(Anime.episodes_list))
            .order_by(desc(Anime.popularity))
            .limit(3)
        )
        res_airing = await db.execute(stmt_airing)
        for anime in res_airing.scalars().all():
            if anime.id not in seen_ids:
                seen_ids.add(anime.id)
                latest_ep = len(anime.episodes_list) if hasattr(anime, "episodes_list") and anime.episodes_list else anime.episodes
                ep_label = f"EP {latest_ep} NEW" if latest_ep else "NEW EPISODE"
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=anime.title_english or anime.title_romaji,
                        title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="NEW_EPISODE",
                        badge_label=ep_label,
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                    )
                )

        # 4. Latest Seasonal
        stmt_latest = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.season_year), desc(Anime.created_at))
            .limit(3)
        )
        res_latest = await db.execute(stmt_latest)
        for anime in res_latest.scalars().all():
            if anime.id not in seen_ids:
                seen_ids.add(anime.id)
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=anime.title_english or anime.title_romaji,
                        title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="LATEST",
                        badge_label="LATEST RELEASE",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                    )
                )

        return featured[:8]

    @staticmethod
    def _compute_upcoming_release_tag(anime: Anime) -> Tuple[str, str]:
        """Compute human-friendly release tag and machine status for upcoming anime."""
        if anime.season_year:
            if anime.season:
                s_name = anime.season.capitalize()
                return f"{s_name} {anime.season_year}", "scheduled"
            return str(anime.season_year), "scheduled"

        title = (anime.title_english or anime.title_romaji or "").lower()
        is_sequel_or_high_profile = any(
            k in title
            for k in [
                "season", "2nd", "3rd", "4th", "part", "movie", "arc",
                "shippuden", "final", "brotherhood", "re:", "ii", "iii"
            ]
        ) or (anime.format == "MOVIE") or (anime.popularity is not None and anime.popularity >= 15000)

        if is_sequel_or_high_profile:
            return "In Production", "in_production"
        return "Just Announced", "just_announced"

    @staticmethod
    async def sync_upcoming_anime_if_needed(db: AsyncSession, min_count: int = 40) -> int:
        """Fetch and seed upcoming anticipated anime from AniList if local catalog has few records."""
        count_stmt = select(func.count(Anime.id)).where(Anime.status == "NOT_YET_RELEASED")
        res = await db.execute(count_stmt)
        current_count = res.scalar() or 0

        if current_count >= min_count:
            return 0

        logger.info(f"Upcoming anime count ({current_count}) below threshold ({min_count}). Syncing from AniList...")
        synced = 0
        try:
            for page in [1, 2]:
                items = await anilist_client.get_catalog(
                    status="NOT_YET_RELEASED",
                    sort=["POPULARITY_DESC"],
                    page=page,
                    per_page=30,
                )
                if not items:
                    break
                for item in items:
                    try:
                        await AnimeService.upsert_from_anilist(db, item, commit=False)
                        synced += 1
                    except Exception as e:
                        logger.warning(f"Failed upserting upcoming anime: {e}")
            if synced > 0:
                await db.commit()
                logger.info(f"Successfully synced {synced} upcoming anime titles from AniList.")
            return synced
        except Exception as e:
            logger.error(f"Failed syncing upcoming anime from AniList: {e}")
            return 0

    @staticmethod
    async def get_upcoming_bundle(
        db: AsyncSession, force_refresh: bool = False
    ) -> UpcomingBundleResponse:
        """Fetch structured rails, hero spotlights, and categorized upcoming anime."""
        if force_refresh:
            try:
                items = await anilist_client.get_catalog(
                    status="NOT_YET_RELEASED",
                    sort=["POPULARITY_DESC"],
                    page=1,
                    per_page=35,
                )
                for item in (items or []):
                    try:
                        await AnimeService.upsert_from_anilist(db, item, commit=False)
                    except Exception:
                        pass
                await db.commit()
            except Exception as e:
                logger.warning(f"Failed force refresh upcoming anime: {e}")
        else:
            await AnimeService.sync_upcoming_anime_if_needed(db, min_count=40)

        # Query all NOT_YET_RELEASED anime from local DB
        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(Anime.status == "NOT_YET_RELEASED")
            .order_by(
                desc(Anime.popularity),
                desc(Anime.trending),
                desc(Anime.id),
            )
        )
        res = await db.execute(stmt)
        all_upcoming = res.scalars().all()

        formatted_items: List[AnimeListItem] = []
        for anime in all_upcoming:
            tag, status_key = AnimeService._compute_upcoming_release_tag(anime)
            item = AnimeListItem(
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
                short_description=_clean_short_description(anime.description),
                genres=[g.genre for g in (anime.genres or [])],
                release_tag=tag,
                release_status=status_key,
            )
            formatted_items.append(item)

        # 1. Top 5 for Hero Slides
        hero_slides: List[HeroSlideItem] = []
        for item in formatted_items[:5]:
            banner = item.banner_image or item.cover_image_large
            badge = item.release_tag or "Upcoming"
            hero_slides.append(
                HeroSlideItem(
                    id=item.id,
                    title=item.title_english or item.title_romaji,
                    title_secondary=item.title_romaji if item.title_english else None,
                    short_description=item.short_description or "Anticipated upcoming release.",
                    banner_image=banner,
                    cover_image=item.cover_image_large,
                    avg_score=item.avg_score,
                    category="Upcoming Spotlight",
                    badge_label=badge,
                    format=item.format,
                    episodes=item.episodes,
                    genres=item.genres,
                )
            )

        # 2. Discovery Rails
        rails: List[UpcomingRailItem] = []

        # Rail 1: Most Anticipated
        rails.append(
            UpcomingRailItem(
                id="most_anticipated",
                title="Most Anticipated",
                subtitle="Top upcoming anime ranked by community bookmarks & hype",
                icon="trending_up",
                tag="All",
                items=formatted_items[:18],
            )
        )

        # Rail 2: Scheduled Premieres (has season_year)
        scheduled_items = [
            it for it in formatted_items if it.release_status == "scheduled"
        ]
        scheduled_items.sort(key=lambda x: (x.season_year or 9999, x.season or ""))
        if scheduled_items:
            rails.append(
                UpcomingRailItem(
                    id="scheduled_premieres",
                    title="Confirmed Premieres",
                    subtitle="Anime with officially locked release years and seasons",
                    icon="calendar_month",
                    tag="Scheduled",
                    items=scheduled_items[:18],
                )
            )

        # Rail 3: In Active Production
        in_prod_items = [
            it for it in formatted_items if it.release_status == "in_production"
        ]
        if in_prod_items:
            rails.append(
                UpcomingRailItem(
                    id="in_production",
                    title="In Production",
                    subtitle="Animation studios actively producing new episodes and sequels",
                    icon="video_settings",
                    tag="In Production",
                    items=in_prod_items[:18],
                )
            )

        # Rail 4: Just Announced
        just_announced_items = [
            it for it in formatted_items if it.release_status == "just_announced"
        ]
        if just_announced_items:
            rails.append(
                UpcomingRailItem(
                    id="just_announced",
                    title="Just Announced",
                    subtitle="Fresh greenlights and teasers awaiting release windows",
                    icon="campaign",
                    tag="Just Announced",
                    items=just_announced_items[:18],
                )
            )

        # Rail 5: Theatrical Movies
        movie_items = [
            it for it in formatted_items if it.format == "MOVIE"
        ]
        if movie_items:
            rails.append(
                UpcomingRailItem(
                    id="upcoming_movies",
                    title="Theatrical Movies",
                    subtitle="Cinematic anime features heading to theaters & IMAX",
                    icon="theaters",
                    tag="Movies",
                    items=movie_items[:18],
                )
            )

        return UpcomingBundleResponse(
            hero_slides=hero_slides,
            rails=rails,
            total_upcoming=len(formatted_items),
        )

    @staticmethod
    async def get_seasonal(
        db: AsyncSession,
        season: str,
        year: int,
        page: int = 1,
        per_page: int = 20,
    ) -> List[AnimeListItem]:
        """Fetch seasonal anime."""
        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(
                Anime.season == season.upper(),
                Anime.season_year == year,
            )
            .order_by(desc(Anime.popularity))
            .offset((page - 1) * per_page)
            .limit(per_page)
        )
        res = await db.execute(stmt)
        animes = res.scalars().all()

        total_catalog_count = (await db.execute(select(func.count(Anime.id)))).scalar() or 0
        if total_catalog_count == 0:
            # Seed from AniList only if local DB has 0 anime
            try:
                seasonal_media = await anilist_client.get_seasonal(season, year, page=page, per_page=per_page)
                for m in seasonal_media:
                    try:
                        await AnimeService.upsert_from_anilist(db, m)
                    except Exception as e:
                        logger.warning(f"Failed to upsert seasonal anime: {e}")

                res = await db.execute(stmt)
                animes = res.scalars().all()
            except Exception as e:
                logger.warning(f"Seasonal anime seeding failed: {e}")

        return [AnimeService._to_list_item(a) for a in animes]

    @staticmethod
    def _parse_iso_date(raw: Optional[str]) -> Optional[date]:
        if not raw:
            return None
        try:
            return date.fromisoformat(raw[:10])
        except Exception:
            return None

    _NON_STREAMING_SITES = {
        "official site",
        "twitter",
        "x",
        "instagram",
        "facebook",
        "tiktok",
        "discord",
        "reddit",
        "wikipedia",
        "myanimelist",
        "anilist",
        "anidb",
        "anime news network",
        "ann",
        "kitsu",
        "imdb",
        "tumblr",
    }

    _NON_STREAMING_DOMAINS = (
        "twitter.com",
        "x.com",
        "instagram.com",
        "facebook.com",
        "tiktok.com",
        "discord.gg",
        "discord.com",
        "reddit.com",
        "wikipedia.org",
        "myanimelist.net",
        "anilist.co",
        "anidb.net",
        "animenewsnetwork.com",
        "imdb.com",
    )

    @classmethod
    def is_watch_streaming_link(
        cls,
        site: Optional[str],
        url: Optional[str],
        link_type: Optional[str] = None,
    ) -> bool:
        """Return True only for actual streaming watch links, excluding social/info sites."""
        norm_type = (link_type or "").strip().upper()
        if norm_type in {"SOCIAL", "INFO"}:
            return False

        norm_site = (site or "").strip().lower()
        norm_url = (url or "").strip().lower()
        if not norm_url or norm_site in cls._NON_STREAMING_SITES:
            return False
        host = (urlparse(norm_url).hostname or "").removeprefix("www.")
        if host and any(host == d or host.endswith(f".{d}") for d in cls._NON_STREAMING_DOMAINS):
            return False
        return True

    @staticmethod
    def _is_placeholder_episode_title(title: Optional[str], number: int) -> bool:
        if not title or not title.strip():
            return True
        return title.strip().lower() == f"episode {number}"

    @staticmethod
    async def get_episodes(
        db: AsyncSession,
        anime_id: int,
        page: int = 1,
        per_page: int = 50,
        force_refresh: bool = False,
    ) -> List[Episode]:
        """Fetch episodes from local DB; enriches from Kitsu (thumbnails/synopses) and Jikan (canon/filler)."""
        anime_res = await db.execute(select(Anime).where(Anime.id == anime_id))
        anime = anime_res.scalars().first()
        if not anime:
            anime_res = await db.execute(select(Anime).where(Anime.anilist_id == anime_id))
            anime = anime_res.scalars().first()
        if not anime:
            return []

        stmt = (
            select(Episode)
            .where(Episode.anime_id == anime.id)
            .order_by(Episode.number)
            .offset((page - 1) * per_page)
            .limit(per_page)
        )
        res = await db.execute(stmt)
        episodes = list(res.scalars().all())

        has_placeholder_title = bool(episodes) and any(
            AnimeService._is_placeholder_episode_title(ep.title, ep.number)
            for ep in episodes
        )
        missing_all_thumbnails = bool(episodes) and all(
            ep.thumbnail_url is None for ep in episodes
        )
        needs_enrichment = (
            page == 1
            and (
                force_refresh
                or (
                    not anime.is_custom
                    and (
                        not episodes
                        or has_placeholder_title
                        or missing_all_thumbnails
                    )
                )
            )
        )

        if needs_enrichment:
            async def _fetch_jikan_eps():
                if not anime.mal_id:
                    return []
                try:
                    return await asyncio.wait_for(jikan_client.get_episodes(anime.mal_id, page=1), timeout=6.0)
                except Exception:
                    return []

            async def _fetch_kitsu_eps():
                primary_title = anime.title_english or anime.title_romaji
                alt_titles = [t for t in (anime.title_romaji, anime.title_english) if t and t != primary_title]
                try:
                    return await asyncio.wait_for(
                        kitsu_client.get_episodes_data(
                            primary_title,
                            limit=max(per_page, 50),
                            alt_titles=alt_titles,
                            expected_episodes=anime.episodes,
                        ),
                        timeout=8.0,
                    )
                except Exception:
                    return []

            jikan_eps, kitsu_eps = await asyncio.gather(_fetch_jikan_eps(), _fetch_kitsu_eps())

            jikan_map: Dict[int, Dict[str, Any]] = {}
            for ep in jikan_eps:
                num = ep.get("mal_id")
                if num:
                    jikan_map[int(num)] = ep

            kitsu_map: Dict[int, Dict[str, Any]] = {
                int(ep["number"]): ep for ep in kitsu_eps if ep.get("number")
            }

            all_numbers = sorted(set(jikan_map.keys()) | set(kitsu_map.keys()))
            if all_numbers:
                existing_res = await db.execute(select(Episode).where(Episode.anime_id == anime.id))
                existing_by_num = {ep.number: ep for ep in existing_res.scalars().all()}

                for num in all_numbers:
                    j = jikan_map.get(num, {})
                    k = kitsu_map.get(num, {})
                    title_val = k.get("title") or j.get("title")
                    air_date_val = AnimeService._parse_iso_date(k.get("air_date") or j.get("aired"))
                    synopsis_val = k.get("synopsis") or j.get("synopsis")
                    thumb_val = k.get("thumbnail_url")
                    filler_val = bool(j.get("filler", False))
                    recap_val = bool(j.get("recap", False))

                    if num in existing_by_num:
                        ep_row = existing_by_num[num]
                        if title_val and AnimeService._is_placeholder_episode_title(ep_row.title, num):
                            ep_row.title = title_val
                        if air_date_val and not ep_row.air_date:
                            ep_row.air_date = air_date_val
                        if synopsis_val and not ep_row.synopsis:
                            ep_row.synopsis = synopsis_val
                        if thumb_val and not ep_row.thumbnail_url:
                            ep_row.thumbnail_url = thumb_val
                        if filler_val:
                            ep_row.is_filler = True
                        if recap_val:
                            ep_row.is_recap = True
                    else:
                        db.add(
                            Episode(
                                anime_id=anime.id,
                                number=num,
                                title=title_val,
                                air_date=air_date_val,
                                is_filler=filler_val,
                                is_recap=recap_val,
                                synopsis=synopsis_val,
                                thumbnail_url=thumb_val,
                            )
                        )

                try:
                    await db.commit()
                    await SyncVersionService.bump_domains(db, ["catalog"])
                except Exception as e:
                    logger.warning(f"Failed committing enriched episodes for {anime.id}: {e}")
                    await db.rollback()

                res = await db.execute(stmt)
                episodes = list(res.scalars().all())

        return episodes

    @staticmethod
    async def get_airing_schedule(db: AsyncSession, day_offset: int = 0) -> List[Dict[str, Any]]:
        """Fetch airing schedule for a given day offset (0=today, 1=tomorrow, up to 6=week)."""
        now = datetime.utcnow()
        start_of_day = datetime(now.year, now.month, now.day) + timedelta(days=day_offset)
        end_of_day = start_of_day + timedelta(days=1)

        start_ts = int(start_of_day.timestamp())
        end_ts = int(end_of_day.timestamp())

        raw_schedules = await anilist_client.get_airing_schedule(start_ts, end_ts, page=1, per_page=40)

        results = []
        for item in raw_schedules:
            media = item.get("media", {})
            anilist_id = media.get("id")
            if not anilist_id:
                continue

            stmt = select(Anime).where(Anime.anilist_id == anilist_id)
            res = await db.execute(stmt)
            anime = res.scalar_one_or_none()
            if not anime:
                try:
                    anime = await AnimeService.upsert_from_anilist(db, media)
                except Exception as e:
                    logger.warning(f"Could not upsert schedule anime {anilist_id}: {e}")
                    continue

            title_obj = media.get("title", {})
            title_romaji = title_obj.get("romaji") or title_obj.get("english") or "Unknown"
            cover = media.get("coverImage", {})

            avg_score = None
            if media.get("averageScore"):
                avg_score = media["averageScore"] / 10.0

            results.append({
                "id": item.get("id"),
                "anime_id": anime.id,
                "anilist_id": anilist_id,
                "title_romaji": title_romaji,
                "title_english": title_obj.get("english"),
                "cover_image_large": cover.get("large"),
                "cover_image_medium": cover.get("medium"),
                "banner_image": media.get("bannerImage"),
                "episode": item.get("episode", 1),
                "airing_at": item.get("airingAt", 0),
                "time_until_airing": item.get("timeUntilAiring", 0),
                "format": media.get("format"),
                "avg_score": avg_score,
                "genres": media.get("genres", []),
            })

        try:
            await db.commit()
        except Exception:
            pass

        return results

    @staticmethod
    async def get_genres(db: AsyncSession) -> List[GenreCountItem]:
        """Fetch all genres in the database sorted by anime count."""
        stmt = (
            select(AnimeGenre.genre, func.count(AnimeGenre.anime_id).label("count"))
            .group_by(AnimeGenre.genre)
            .order_by(desc("count"))
        )
        res = await db.execute(stmt)
        return [GenreCountItem(genre=row[0], count=row[1]) for row in res.all()]

    @staticmethod
    async def get_tags(db: AsyncSession, limit: int = 35) -> List[TagCountItem]:
        """Fetch top narrative/character tags sorted by frequency."""
        stmt = (
            select(AnimeTag.name, func.count(AnimeTag.anime_id).label("count"))
            .group_by(AnimeTag.name)
            .order_by(desc("count"))
            .limit(limit)
        )
        res = await db.execute(stmt)
        return [TagCountItem(tag=row[0], count=row[1]) for row in res.all()]

    @staticmethod
    async def get_top_by_year(db: AsyncSession, year_or_era: str) -> TopByYearGroup:
        """Fetch top 3 podium anime for a specific year or era."""
        base_query = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(Anime.avg_score.is_not(None))
        )
        if year_or_era.isdigit():
            y = int(year_or_era)
            base_query = base_query.where(Anime.season_year == y)
        elif year_or_era.lower() in ["2010s", "10s"]:
            base_query = base_query.where(Anime.season_year >= 2010, Anime.season_year <= 2019)
        elif year_or_era.lower() in ["classic", "classics", "2000s"]:
            base_query = base_query.where(Anime.season_year < 2010)

        # 0. Check Admin-Pinned Podium Curations for this era
        pinned_animes: List[Anime] = []
        pinned_ids = set()
        try:
            cur_stmt = (
                select(Anime)
                .join(EditorialCuration, EditorialCuration.anime_id == Anime.id)
                .options(selectinload(Anime.genres))
                .where(
                    EditorialCuration.surface == "podium",
                    EditorialCuration.slot_key == year_or_era,
                    EditorialCuration.is_active.is_(True),
                )
                .order_by(EditorialCuration.priority.asc())
                .limit(3)
            )
            pinned_animes = list((await db.execute(cur_stmt)).scalars().all())
            pinned_ids = {a.id for a in pinned_animes}
        except Exception:
            pinned_animes = []
            pinned_ids = set()

        stmt = base_query.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(6)
        res = await db.execute(stmt)
        animes = [a for a in res.scalars().all() if a.id not in pinned_ids]
        combined = (pinned_animes + animes)[:3]

        total_catalog_count = (await db.execute(select(func.count(Anime.id)))).scalar() or 0
        if total_catalog_count == 0 and len(combined) < 3:
            # Dynamically fetch top masterworks from AniList only if database is empty
            query_year = None
            if year_or_era.isdigit():
                query_year = int(year_or_era)
            elif year_or_era.lower() in ["2010s", "10s"]:
                query_year = 2016
            elif year_or_era.lower() in ["classic", "classics", "2000s"]:
                query_year = 2006

            remote_items = await anilist_client.get_catalog(
                page=1,
                per_page=12,
                season_year=query_year,
                sort=["SCORE_DESC", "POPULARITY_DESC"],
            )
            for m in remote_items:
                try:
                    await AnimeService.upsert_from_anilist(db, m)
                except Exception:
                    pass
            try:
                await db.commit()
            except Exception:
                pass

            # Re-execute query to return top 3
            res = await db.execute(stmt)
            animes = [a for a in res.scalars().all() if a.id not in pinned_ids]
            combined = (pinned_animes + animes)[:3]

        podium = [AnimeService._to_list_item(a) for a in combined]
        return TopByYearGroup(year_or_era=year_or_era, podium=podium)

    @staticmethod
    async def get_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: Optional[int] = None,
    ) -> AniTrackRatingResponse:
        """Fetch community AniTrack rating and optional current user's rating."""
        anime = await AnimeService.get_anime_by_id(db, anime_id)
        real_anime_id = anime.id if anime else None

        if not real_anime_id:
            return AniTrackRatingResponse(
                anime_id=anime_id,
                anitrack_rating=None,
                total_ratings=0,
                user_rating=None,
            )

        # Community aggregate
        stmt_agg = (
            select(
                func.avg(AnimeRating.rating).label("avg_rating"),
                func.count(AnimeRating.id).label("total_ratings"),
            )
            .where(AnimeRating.anime_id == real_anime_id)
        )
        agg_res = (await db.execute(stmt_agg)).first()
        raw_avg = agg_res[0] if agg_res else None
        total = agg_res[1] if agg_res else 0
        avg_score = round(float(raw_avg), 1) if raw_avg is not None else None

        # User rating
        user_score: Optional[int] = None
        if user_id:
            stmt_user = (
                select(AnimeRating.rating)
                .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
            )
            user_score = await db.scalar(stmt_user)

        return AniTrackRatingResponse(
            anime_id=anime_id,
            anitrack_rating=avg_score,
            total_ratings=total,
            user_rating=user_score,
        )

    @staticmethod
    async def set_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: int,
        rating: int,
    ) -> AniTrackRatingResponse:
        """Upsert a user's AniTrack rating (1 to 10) for an anime."""
        anime = await AnimeService.get_anime_by_id(db, anime_id)
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )

        real_anime_id = anime.id

        # Upsert rating in anime_ratings
        stmt_existing = (
            select(AnimeRating)
            .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
        )
        existing_rating = (await db.execute(stmt_existing)).scalar_one_or_none()

        if existing_rating:
            existing_rating.rating = rating
            existing_rating.updated_at = datetime.utcnow()
        else:
            new_rating = AnimeRating(
                user_id=user_id,
                anime_id=real_anime_id,
                rating=rating,
            )
            db.add(new_rating)

        # Synchronize with Watchlist.score if a watchlist entry exists
        stmt_wl = (
            select(Watchlist)
            .where(Watchlist.anime_id == real_anime_id, Watchlist.user_id == user_id)
        )
        wl_entry = (await db.execute(stmt_wl)).scalar_one_or_none()
        if wl_entry:
            wl_entry.score = float(rating)

        await db.commit()

        return await AnimeService.get_anitrack_rating(db, anime_id, user_id)

    @staticmethod
    async def delete_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: int,
    ) -> AniTrackRatingResponse:
        """Remove a user's AniTrack rating for an anime."""
        anime = await AnimeService.get_anime_by_id(db, anime_id)
        real_anime_id = anime.id if anime else None
        if real_anime_id:
            stmt_del = (
                select(AnimeRating)
                .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
            )
            existing = (await db.execute(stmt_del)).scalar_one_or_none()
            if existing:
                await db.delete(existing)
                await db.commit()

        return await AnimeService.get_anitrack_rating(db, anime_id, user_id)
    @staticmethod
    async def get_cache_status(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """Audit and compute exact cache status of an anime."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        config = await get_storage_config(db)
        public_base = config.get("public_base_url")

        # Artwork
        cover_large_cached = is_already_cached(anime.cover_image_large, public_base)
        cover_med_cached = is_already_cached(anime.cover_image_medium, public_base)
        banner_cached = is_already_cached(anime.banner_image, public_base) if anime.banner_image else True
        artwork_ok = cover_large_cached and (banner_cached or not anime.banner_image)

        # Screenshots
        stills_count = len(getattr(anime, "images", []) or [])
        screenshots_ok = stills_count >= 3 or (stills_count > 0 and anime.is_custom)

        # Episodes
        eps_count = len(getattr(anime, "episodes_list", []) or [])
        expected_eps = anime.episodes
        episodes_ok = eps_count >= (expected_eps or 1)

        # Characters
        chars_count = len(getattr(anime, "characters", []) or [])
        characters_ok = chars_count >= 4 or (chars_count > 0 and anime.is_custom)

        # Relations
        has_relations = False
        relations_count = 0
        if getattr(anime, "relations_json", None):
            try:
                import json
                parsed_rels = json.loads(anime.relations_json)
                if isinstance(parsed_rels, list):
                    relations_count = len(parsed_rels)
                    has_relations = relations_count > 0
            except Exception:
                pass

        # Streaming
        streams_count = len(getattr(anime, "streaming_links", []) or [])
        streaming_ok = streams_count > 0

        is_fully_cached = bool(
            artwork_ok
            and (screenshots_ok or anime.is_custom)
            and (episodes_ok or anime.is_custom)
            and (characters_ok or anime.is_custom)
            and (has_relations or anime.is_custom)
        )

        return {
            "anime_id": anime.id,
            "title": anime.title_english or anime.title_romaji,
            "artwork": {
                "cover_large_cached": cover_large_cached,
                "cover_medium_cached": cover_med_cached,
                "banner_cached": banner_cached,
                "cover_large_url": anime.cover_image_large,
                "banner_url": anime.banner_image,
                "is_cached": artwork_ok,
            },
            "screenshots": {
                "total_cached": stills_count,
                "expected": 12,
                "is_cached": screenshots_ok,
            },
            "episodes": {
                "total_cached": eps_count,
                "expected": expected_eps,
                "is_cached": episodes_ok,
            },
            "characters": {
                "total_cached": chars_count,
                "expected": None,
                "is_cached": characters_ok,
            },
            "relations": {
                "total_cached": relations_count,
                "expected": None,
                "is_cached": has_relations,
            },
            "streaming": {
                "total_cached": streams_count,
                "expected": None,
                "is_cached": streaming_ok,
            },
            "dynamic_metrics": {
                "avg_score": anime.avg_score,
                "imdb_rating": anime.imdb_rating,
                "imdb_votes": anime.imdb_votes,
                "popularity": anime.popularity,
                "trending": anime.trending,
                "status": anime.status,
                "episodes": anime.episodes,
                "last_synced_at": anime.fetched_at,
            },
            "is_fully_cached": is_fully_cached,
        }

    @staticmethod
    async def catch_everything(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """
        Catch Everything Pipeline:
        Permanently ingests, backs up, and caches ALL data for an anime:
        - Covers & Banner into storage & DB
        - Characters & Voice Cast (including profile photos) into storage & DB
        - Full episode guide (synopsis, titles, thumbnails, air dates, fillers) into DB
        - Screenshots & stills (Kitsu, IMDb, Jikan) into storage & DB
        - Franchise relations into DB (relations_json & anime_relations)
        - Theme songs & IMDb ratings/votes into DB
        """
        import hashlib
        import httpx
        import json

        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        config = await get_storage_config(db)
        provider = create_storage_provider(config)
        public_base = config.get("public_base_url")

        # 1. Full AniList details (if anilist_id present) to enrich characters, voice actors, streaming links
        if anime.anilist_id and not anime.is_custom:
            try:
                al_data = await anilist_client.get_anime_by_id(anime.anilist_id)
                if al_data:
                    await AnimeService.upsert_from_anilist(db, al_data, commit=False)
            except Exception as e:
                logger.warning(f"AniList detail fetch error during catch_everything: {e}")

        # 2. Episode guide data (titles, synopses, air dates, filler flags, thumbnails)
        if not anime.is_custom:
            try:
                await AnimeService.get_episodes(db=db, anime_id=anime.id, force_refresh=True)
            except Exception as e:
                logger.warning(f"Episode guide fetch error during catch_everything: {e}")

        # 3. External Screenshots, Stills & IMDb enrichment
        new_images = []
        if not anime.is_custom:
            try:
                k_shots = await kitsu_client.get_screenshots(anime.title_romaji)
                for s in (k_shots or []):
                    if s:
                        new_images.append({"image_url": s, "source": "kitsu", "image_type": "screenshot"})
            except Exception:
                pass

            try:
                search_title = anime.title_english or anime.title_romaji
                imdb_info = await imdb_client.get_imdb_details(search_title, anime.season_year)
                if isinstance(imdb_info, dict):
                    if imdb_info.get("imdb_id"):
                        anime.imdb_id = imdb_info["imdb_id"]
                    if imdb_info.get("imdb_rating") is not None:
                        anime.imdb_rating = imdb_info["imdb_rating"]
                    if imdb_info.get("imdb_votes"):
                        anime.imdb_votes = imdb_info["imdb_votes"]
                    for st in (imdb_info.get("stills") or []):
                        if st:
                            new_images.append({"image_url": st, "source": "imdb", "image_type": "still"})
            except Exception:
                pass

            if anime.mal_id:
                try:
                    j_pics = await jikan_client.get_pictures(anime.mal_id)
                    for jp in (j_pics or [])[:12]:
                        if jp:
                            new_images.append({"image_url": jp, "source": "jikan", "image_type": "screenshot"})
                except Exception:
                    pass

                try:
                    j_themes = await jikan_client.get_themes(anime.mal_id)
                    if j_themes:
                        anime.themes_json = json.dumps(j_themes)
                except Exception:
                    pass

        # Persist new stills to anime_images
        existing_imgs = {img.image_url for img in (anime.images or []) if img.image_url}
        for img_dict in new_images:
            u = img_dict.get("image_url")
            if u and u not in existing_imgs:
                existing_imgs.add(u)
                new_img_record = AnimeImage(
                    anime_id=anime.id,
                    image_url=u,
                    image_type=img_dict.get("image_type", "screenshot"),
                    source=img_dict.get("source", "external"),
                    is_custom=False,
                )
                db.add(new_img_record)
                anime.images.append(new_img_record)

        # 4. Franchise Watch Order & Relations
        if not anime.is_custom:
            try:
                relations_list = []
                seen_rel_keys = set()
                if anime.anilist_id:
                    al_extra = await anilist_client.get_relations_and_airing(anime.anilist_id)
                    al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                    for edge in al_edges:
                        node = edge.get("node") or {}
                        if not node or node.get("type") not in (None, "ANIME"):
                            continue
                        t_obj = node.get("title") or {}
                        rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                        rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                        al_id = node.get("id")
                        c_obj = node.get("coverImage") or {}
                        avg_sc = node.get("averageScore")
                        key = (rel_type.upper(), al_id or rel_title.lower())
                        if key not in seen_rel_keys:
                            seen_rel_keys.add(key)
                            relations_list.append({
                                "relation": rel_type,
                                "title": rel_title,
                                "anilist_id": al_id,
                                "mal_id": node.get("idMal"),
                                "type": node.get("format"),
                                "status": node.get("status"),
                                "season_year": node.get("seasonYear"),
                                "episodes": node.get("episodes"),
                                "avg_score": round(avg_sc / 10.0, 1) if avg_sc else None,
                                "cover_image": c_obj.get("large") or c_obj.get("medium"),
                                "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                            })
                if anime.mal_id:
                    j_rels = await jikan_client.get_relations(anime.mal_id)
                    for r in (j_rels or []):
                        rel_type = r.get("relation", "Related")
                        for entry in r.get("entry", []):
                            mal_rel_id = entry.get("mal_id")
                            if mal_rel_id and not any(x.get("mal_id") == mal_rel_id for x in relations_list):
                                relations_list.append({
                                    "relation": rel_type,
                                    "title": entry.get("name", "Unknown"),
                                    "mal_id": mal_rel_id,
                                    "type": entry.get("type"),
                                    "url": entry.get("url"),
                                })
                if relations_list:
                    anime.relations_json = json.dumps(relations_list)
            except Exception as rel_err:
                logger.warning(f"Relations build error during catch_everything: {rel_err}")

        # 5. Download and cache all images into storage (Cover, Banner, Stills, Characters, Voice Actors)
        async with httpx.AsyncClient(timeout=20.0, follow_redirects=True) as http_client:
            # Large Cover
            if anime.cover_image_large and not is_already_cached(anime.cover_image_large, public_base):
                new_cover = await cache_image_asset(anime.cover_image_large, f"covers/{anime.id}_large.jpg", provider, http_client)
                if new_cover:
                    anime.cover_image_large = new_cover

            # Medium Cover
            if anime.cover_image_medium and not is_already_cached(anime.cover_image_medium, public_base):
                if anime.cover_image_medium == anime.cover_image_large:
                    anime.cover_image_medium = anime.cover_image_large
                else:
                    new_med = await cache_image_asset(anime.cover_image_medium, f"covers/{anime.id}_medium.jpg", provider, http_client)
                    if new_med:
                        anime.cover_image_medium = new_med

            # Banner
            if anime.banner_image and not is_already_cached(anime.banner_image, public_base):
                new_banner = await cache_image_asset(anime.banner_image, f"banners/{anime.id}.jpg", provider, http_client)
                if new_banner:
                    anime.banner_image = new_banner

            # Characters & Voice Actors (top 30)
            for char in (anime.characters or [])[:30]:
                if char.image_url and not is_already_cached(char.image_url, public_base):
                    new_c_url = await cache_image_asset(char.image_url, f"characters/{char.id}.jpg", provider, http_client)
                    if new_c_url:
                        char.image_url = new_c_url
                        db.add(char)
                for va in (char.voice_actors or []):
                    if va.image_url and not is_already_cached(va.image_url, public_base):
                        new_va_url = await cache_image_asset(va.image_url, f"voice_actors/{va.id}.jpg", provider, http_client)
                        if new_va_url:
                            va.image_url = new_va_url
                            db.add(va)

            # Stills in anime_images
            for img in (anime.images or []):
                if img.image_url and not is_already_cached(img.image_url, public_base):
                    img_hash = hashlib.md5(img.image_url.encode("utf-8")).hexdigest()[:12]
                    new_img_url = await cache_image_asset(img.image_url, f"stills/{anime.id}_{img_hash}.jpg", provider, http_client)
                    if new_img_url:
                        img.image_url = new_img_url
                        db.add(img)

        anime.fetched_at = datetime.utcnow()
        db.add(anime)
        await db.commit()

        # Invalidate public Redis cache for this anime
        await cache_service.delete(f"anime_ext:{anime.id}")
        await cache_service.delete(f"anime_detail:{anime.id}")

        return await AnimeService.get_cache_status(db, anime.id)

    @staticmethod
    async def backfill_relations(db: AsyncSession, limit: int = 50) -> Dict[str, Any]:
        """Backfill relations_json for catalog titles that currently lack franchise relations."""
        import json
        from app.services.sync.anilist_client import anilist_client
        stmt = (
            select(Anime)
            .where(Anime.relations_json.is_(None), Anime.anilist_id.is_not(None), Anime.is_custom.is_(False))
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        res = await db.execute(stmt)
        candidates = res.scalars().all()
        scanned = len(candidates)
        filled = 0

        for anime in candidates:
            try:
                al_extra = await anilist_client.get_relations_and_airing(anime.anilist_id)
                al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                rels = []
                seen = set()
                for edge in al_edges:
                    node = edge.get("node") or {}
                    if not node or node.get("type") not in (None, "ANIME"):
                        continue
                    t_obj = node.get("title") or {}
                    rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                    rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                    al_id = node.get("id")
                    key = (rel_type.upper(), al_id or rel_title.lower())
                    if key in seen:
                        continue
                    seen.add(key)
                    upper_rel = rel_type.upper()
                    weight = -2 if "PREQUEL" in upper_rel else (-1 if "PARENT" in upper_rel else (2 if "SEQUEL" in upper_rel else (1 if "SIDE" in upper_rel or "SPIN" in upper_rel else (3 if "SUMMARY" in upper_rel or "COMPILATION" in upper_rel else 4))))
                    is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])
                    rels.append({
                        "relation": rel_type,
                        "title": rel_title,
                        "anilist_id": al_id,
                        "mal_id": node.get("idMal"),
                        "type": node.get("format"),
                        "status": node.get("status"),
                        "season_year": node.get("seasonYear"),
                        "episodes": node.get("episodes"),
                        "avg_score": round(node.get("averageScore") / 10.0, 1) if node.get("averageScore") else None,
                        "cover_image": (node.get("coverImage") or {}).get("large") or (node.get("coverImage") or {}).get("medium"),
                        "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                        "story_order_weight": weight,
                        "is_canon": is_canon,
                    })
                if rels:
                    anime.relations_json = json.dumps(rels)
                    db.add(anime)
                    filled += 1
            except Exception as e:
                logger.warning(f"Error backfilling relations for anime {anime.id}: {e}")

        if filled > 0:
            await db.commit()

        return {"scanned": scanned, "filled": filled}

    @staticmethod
    async def refresh_dynamic_metrics(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """
        Lightweight fast dynamic metrics refresh:
        Refreshes live scores, popularity, trending rank, IMDb ratings, and broadcast schedules
        WITHOUT touching or re-downloading any media assets.
        """
        stmt = select(Anime).where(Anime.id == anime_id)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        # 1. Fetch fresh scores from AniList
        if anime.anilist_id and not anime.is_custom:
            try:
                al_data = await anilist_client.get_anime_by_id(anime.anilist_id)
                if al_data:
                    avg_sc = al_data.get("averageScore")
                    if avg_sc:
                        anime.avg_score = avg_sc / 10.0
                    anime.popularity = al_data.get("popularity") or anime.popularity
                    anime.trending = al_data.get("trending") or anime.trending
                    anime.status = al_data.get("status") or anime.status
                    anime.episodes = al_data.get("episodes") or anime.episodes
            except Exception as al_err:
                logger.warning(f"Failed AniList dynamic refresh for {anime.id}: {al_err}")

        # 2. Fetch fresh IMDb rating & votes
        if not anime.is_custom:
            try:
                search_title = anime.title_english or anime.title_romaji
                imdb_info = await imdb_client.get_imdb_details(search_title, anime.season_year)
                if isinstance(imdb_info, dict):
                    if imdb_info.get("imdb_id"):
                        anime.imdb_id = imdb_info["imdb_id"]
                    if imdb_info.get("imdb_rating") is not None:
                        anime.imdb_rating = imdb_info["imdb_rating"]
                    if imdb_info.get("imdb_votes"):
                        anime.imdb_votes = imdb_info["imdb_votes"]
            except Exception as imdb_err:
                logger.warning(f"Failed IMDb dynamic refresh for {anime.id}: {imdb_err}")

        # 3. If currently releasing, check for new episode releases
        if anime.status == "RELEASING":
            try:
                await AnimeService.get_episodes(db=db, anime_id=anime.id, force_refresh=True)
            except Exception:
                pass

        anime.fetched_at = datetime.utcnow()
        db.add(anime)
        await db.commit()

        await cache_service.delete(f"anime_detail:{anime.id}")

        return await AnimeService.get_cache_status(db, anime.id)

