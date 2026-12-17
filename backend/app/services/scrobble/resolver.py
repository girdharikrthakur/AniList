from dataclasses import dataclass, field
from difflib import SequenceMatcher
import json
import re
from typing import List, Optional, Tuple
from urllib.parse import urlparse

from sqlalchemy import and_, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.query_utils import escape_like
from app.models.anime import Anime
from app.models.scrobble import ScrobbleProviderMapping
from app.models.streaming import StreamingLink
from app.schemas.scrobble import ScrobbleCandidateItem


_BRACKET_RE = re.compile(r"\[[^\]]*\]|\([^)]*\)")
_SEASON_RE = re.compile(
    r"\b(?:season\s*(\d+)|s(\d+)(?:e\d+)?|(\d+)(?:st|nd|rd|th)\s+season|part\s*(\d+))\b",
    re.IGNORECASE,
)
_EPISODE_TAIL_RE = re.compile(
    r"(?:\s*[-–|:]\s*|\s+)(?:ep(?:isode)?\.?\s*\d+|\d+\s*(?:v\d+)?)$",
    re.IGNORECASE,
)
_NOISE_SUFFIX_RE = re.compile(
    r"\b(?:sub|dub|uncensored|simulcast|hd|1080p|720p|480p|hevc|x264|x265|bluray|bd|web-dl|webrip)\b",
    re.IGNORECASE,
)
_NON_ALNUM_RE = re.compile(r"[^a-z0-9\s]+")


def normalize_anime_title(raw_title: str) -> Tuple[str, Optional[int]]:
    """
    Clean raw streaming/filename title into a normalized search string and optional season hint.
    """
    season_hint: Optional[int] = None
    for m in _SEASON_RE.finditer(raw_title):
        for group in m.groups():
            if group and group.isdigit():
                season_hint = int(group)
                break
        if season_hint is not None:
            break

    cleaned = _BRACKET_RE.sub(" ", raw_title)
    cleaned = cleaned.replace("_", " ")
    cleaned = _EPISODE_TAIL_RE.sub(" ", cleaned)
    cleaned = _NOISE_SUFFIX_RE.sub(" ", cleaned)
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned, season_hint


def _norm_compare(value: str) -> str:
    lowered = value.lower().strip()
    lowered = _NON_ALNUM_RE.sub(" ", lowered)
    return re.sub(r"\s+", " ", lowered).strip()


def _extract_url_slug(url: str) -> str:
    parsed = urlparse(url)
    path = parsed.path.strip("/")
    return f"{parsed.netloc.lower().lstrip('www.')}/{path}" if parsed.netloc else path


@dataclass
class ResolutionResult:
    anime: Optional[Anime]
    confidence: float
    matched_by: str
    episode_offset: int = 0
    candidates: List[ScrobbleCandidateItem] = field(default_factory=list)


class ScrobbleResolverService:
    """Resolves provider metadata and raw titles to AniTrack Anime entries with a confidence gate."""

    AUTO_APPLY_CONFIDENCE = 0.85
    MIN_MARGIN_OVER_RUNNER_UP = 0.08

    @staticmethod
    async def resolve(
        db: AsyncSession,
        user_id: int,
        provider: str,
        raw_title: str,
        episode_number: int,
        provider_series_id: Optional[str] = None,
        provider_url: Optional[str] = None,
        season_number: Optional[int] = None,
        anime_id_hint: Optional[int] = None,
    ) -> ResolutionResult:
        norm_title, detected_season = normalize_anime_title(raw_title)
        effective_season = season_number or detected_season

        # 1. User-specific saved mapping
        if provider_series_id:
            user_map = (
                await db.execute(
                    select(ScrobbleProviderMapping).where(
                        ScrobbleProviderMapping.user_id == user_id,
                        ScrobbleProviderMapping.provider == provider,
                        ScrobbleProviderMapping.provider_series_id == provider_series_id,
                    )
                )
            ).scalar_one_or_none()
            if user_map:
                anime = await ScrobbleResolverService._load_active_anime(db, user_map.anime_id)
                if anime:
                    return ResolutionResult(
                        anime=anime,
                        confidence=1.0,
                        matched_by="user_mapping",
                        episode_offset=user_map.episode_offset,
                    )

            # 2. Global verified mapping
            global_map = (
                await db.execute(
                    select(ScrobbleProviderMapping).where(
                        ScrobbleProviderMapping.user_id.is_(None),
                        ScrobbleProviderMapping.provider == provider,
                        ScrobbleProviderMapping.provider_series_id == provider_series_id,
                        ScrobbleProviderMapping.verified_by_user.is_(True),
                    )
                )
            ).scalar_one_or_none()
            if global_map:
                anime = await ScrobbleResolverService._load_active_anime(db, global_map.anime_id)
                if anime:
                    return ResolutionResult(
                        anime=anime,
                        confidence=0.98,
                        matched_by="global_mapping",
                        episode_offset=global_map.episode_offset,
                    )

        # 3. Direct anime_id_hint (e.g. from AniTrack in-app WebView)
        if anime_id_hint is not None:
            anime = await ScrobbleResolverService._load_active_anime(db, anime_id_hint)
            if anime:
                return ResolutionResult(
                    anime=anime,
                    confidence=0.97,
                    matched_by="anime_id_hint",
                )

        # 4. StreamingLink URL match
        if provider_url:
            slug = _extract_url_slug(provider_url)
            if slug and len(slug) > 6:
                host = urlparse(provider_url).netloc.lower().lstrip("www.")
                link_stmt = (
                    select(StreamingLink)
                    .where(StreamingLink.url.ilike(f"%{escape_like(host)}%", escape="\\"))
                    .limit(50)
                )
                links = (await db.execute(link_stmt)).scalars().all()
                for link in links:
                    link_slug = _extract_url_slug(link.url)
                    if link_slug and (slug.startswith(link_slug) or link_slug in slug):
                        anime = await ScrobbleResolverService._load_active_anime(db, link.anime_id)
                        if anime:
                            return ResolutionResult(
                                anime=anime,
                                confidence=0.94,
                                matched_by="streaming_link",
                            )

        # 5. Normalized title + synonym candidate scoring
        candidates_scored = await ScrobbleResolverService._score_title_candidates(
            db=db,
            raw_query=norm_title or raw_title,
            season_hint=effective_season,
            episode_number=episode_number,
        )

        if not candidates_scored:
            return ResolutionResult(
                anime=None,
                confidence=0.0,
                matched_by="no_match",
                candidates=[],
            )

        top_anime, top_score = candidates_scored[0]
        second_score = candidates_scored[1][1] if len(candidates_scored) > 1 else 0.0
        margin_ok = (len(candidates_scored) == 1) or ((top_score - second_score) >= ScrobbleResolverService.MIN_MARGIN_OVER_RUNNER_UP)

        candidate_items = [
            ScrobbleCandidateItem(
                anime_id=a.id,
                title_romaji=a.title_romaji,
                title_english=a.title_english,
                cover_image=a.cover_image_large or a.cover_image_medium,
                format=a.format,
                episodes=a.episodes,
                season_year=a.season_year,
                score=round(sc, 3),
            )
            for a, sc in candidates_scored[:3]
        ]

        if top_score >= ScrobbleResolverService.AUTO_APPLY_CONFIDENCE and margin_ok:
            return ResolutionResult(
                anime=top_anime,
                confidence=round(top_score, 3),
                matched_by="fuzzy_title",
                candidates=candidate_items,
            )

        return ResolutionResult(
            anime=None,
            confidence=round(top_score, 3),
            matched_by="ambiguous_or_low_confidence",
            candidates=candidate_items,
        )

    @staticmethod
    async def _load_active_anime(db: AsyncSession, anime_id: int) -> Optional[Anime]:
        stmt = select(Anime).where(Anime.id == anime_id, Anime.is_deleted.is_(False))
        return (await db.execute(stmt)).scalar_one_or_none()

    @staticmethod
    async def _score_title_candidates(
        db: AsyncSession,
        raw_query: str,
        season_hint: Optional[int],
        episode_number: int,
    ) -> List[Tuple[Anime, float]]:
        norm_query = _norm_compare(raw_query)
        if not norm_query:
            return []

        tokens = [t for t in norm_query.split() if len(t) >= 2]
        query_without_season = _norm_compare(_SEASON_RE.sub(" ", raw_query))
        search_terms = [t for t in {norm_query, query_without_season} if len(t) >= 2]

        filters = []
        for term in search_terms:
            pattern = f"%{escape_like(term)}%"
            filters.append(Anime.title_romaji.ilike(pattern, escape="\\"))
            filters.append(Anime.title_english.ilike(pattern, escape="\\"))
            filters.append(Anime.synonyms_json.ilike(pattern, escape="\\"))

        if tokens:
            longest_token = max(tokens, key=len)
            if len(longest_token) >= 3:
                tok_pattern = f"%{escape_like(longest_token)}%"
                filters.append(Anime.title_romaji.ilike(tok_pattern, escape="\\"))
                filters.append(Anime.title_english.ilike(tok_pattern, escape="\\"))

        if not filters:
            return []

        stmt = (
            select(Anime)
            .where(and_(Anime.is_deleted.is_(False), or_(*filters)))
            .limit(40)
        )
        rows = (await db.execute(stmt)).scalars().all()
        if not rows:
            return []

        scored: List[Tuple[Anime, float]] = []
        query_token_set = set(norm_query.split())

        for anime in rows:
            titles = [anime.title_romaji]
            if anime.title_english:
                titles.append(anime.title_english)
            if anime.synonyms_json:
                try:
                    syns = json.loads(anime.synonyms_json)
                    if isinstance(syns, list):
                        titles.extend([str(s) for s in syns if s])
                except Exception:
                    pass

            best_sim = 0.0
            for candidate_title in titles:
                norm_cand = _norm_compare(candidate_title)
                if not norm_cand:
                    continue
                if norm_cand == norm_query:
                    best_sim = 1.0
                    break
                seq_ratio = SequenceMatcher(None, norm_query, norm_cand).ratio()
                cand_tokens = set(norm_cand.split())
                jaccard = (
                    len(query_token_set & cand_tokens) / max(1, len(query_token_set | cand_tokens))
                )
                combined = max(seq_ratio, 0.55 * seq_ratio + 0.45 * jaccard)
                if combined > best_sim:
                    best_sim = combined

            # Episode count sanity adjustment
            if anime.episodes and episode_number > anime.episodes:
                best_sim -= 0.18

            # Season hint alignment bonus/penalty
            if season_hint is not None and season_hint > 1:
                combined_titles = " ".join(titles).lower()
                if (
                    f"season {season_hint}" in combined_titles
                    or f"{season_hint}nd season" in combined_titles
                    or f"{season_hint}rd season" in combined_titles
                    or f"{season_hint}th season" in combined_titles
                    or f"part {season_hint}" in combined_titles
                    or f" {season_hint}" in combined_titles
                ):
                    best_sim = min(1.0, best_sim + 0.08)

            if best_sim >= 0.45:
                scored.append((anime, best_sim))

        scored.sort(key=lambda item: (item[1], item[0].popularity or 0), reverse=True)
        return scored
