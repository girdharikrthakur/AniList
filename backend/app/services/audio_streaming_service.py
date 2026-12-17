from datetime import datetime
import logging
from typing import Any, Dict, List, Optional, Sequence
from sqlalchemy import delete, inspect as sa_inspect, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.time_utils import utc_now
from app.models.anime import Anime
from app.models.audio_track import AnimeAudioTrack
from app.models.character import Character, VoiceActor
from app.models.streaming import StreamingLink

logger = logging.getLogger("anitrack.audio_streaming")

_LANGUAGE_PRIORITY: Dict[str, int] = {
    "Japanese": 0,
    "English": 1,
    "Hindi": 2,
    "Tamil": 3,
    "Telugu": 4,
    "Korean": 5,
    "Spanish": 6,
    "French": 7,
}

# Well-known regional legal platform defaults when AniList externalLinks provides the URL/site
_FREE_AD_SUPPORTED_SITES = {
    "muse asia",
    "muse india",
    "ani-one asia",
    "ani-one india",
    "youtube",
}

_INDIA_PRIORITY_PLATFORMS = {
    "crunchyroll",
    "muse asia",
    "muse india",
    "ani-one asia",
    "ani-one india",
    "netflix",
    "amazon prime video",
    "prime video",
    "jiocinema",
    "hotstar",
}


def normalize_language_name(raw: Optional[str]) -> Optional[str]:
    if not raw:
        return None
    cleaned = raw.strip()
    if not cleaned:
        return None
    lower = cleaned.lower()
    mapping = {
        "hi": "Hindi",
        "hindi": "Hindi",
        "ta": "Tamil",
        "tamil": "Tamil",
        "te": "Telugu",
        "telugu": "Telugu",
        "en": "English",
        "english": "English",
        "ja": "Japanese",
        "jp": "Japanese",
        "japanese": "Japanese",
        "ko": "Korean",
        "korean": "Korean",
    }
    return mapping.get(lower, cleaned.title() if cleaned.islower() else cleaned)


def sort_languages(langs: Sequence[str]) -> List[str]:
    unique = []
    seen = set()
    for l in langs:
        norm = normalize_language_name(l)
        if norm and norm not in seen:
            seen.add(norm)
            unique.append(norm)
    return sorted(unique, key=lambda l: (_LANGUAGE_PRIORITY.get(l, 99), l))


def infer_streaming_region_metadata(site: Optional[str], url: Optional[str]) -> Dict[str, Any]:
    """Derive deterministic platform metadata for known legal regional hosts (zero fake URLs)."""
    norm_site = (site or "").strip().lower()
    norm_url = (url or "").strip().lower()
    is_free_avod = (
        norm_site in _FREE_AD_SUPPORTED_SITES
        or "youtube.com/@museasia" in norm_url
        or "youtube.com/@anione" in norm_url
        or "youtube.com/@museindia" in norm_url
    )
    region_codes: Optional[str] = None
    if any(k in norm_site for k in ("muse", "ani-one")):
        region_codes = "IN,ASIA"
    elif norm_site in ("crunchyroll", "netflix"):
        region_codes = "GLOBAL,IN"
    return {
        "region_codes": region_codes,
        "is_free_with_ads": is_free_avod,
    }


class AudioStreamingService:
    """Manages verified audio availability (Hindi/Tamil/Telugu/English/Japanese) & legal streaming metadata."""

    @staticmethod
    async def sync_audio_tracks_from_metadata(
        db: AsyncSession,
        anime: Anime,
    ) -> List[AnimeAudioTrack]:
        """
        Persist AnimeAudioTrack records strictly from verified upstream metadata:
        - Anime country_of_origin == 'JP' -> Japanese (ORIGINAL)
        - AniList/DB VoiceActor.language values -> corresponding language track
        Does NOT fabricate Tamil/Telugu/Hindi claims when no evidence exists.
        """
        discovered: Dict[tuple[str, str], Dict[str, str]] = {}

        if (getattr(anime, "country_of_origin", None) or "").upper() == "JP":
            discovered[("Japanese", "")] = {
                "dub_status": "ORIGINAL",
                "verified_source": "anilist_origin",
            }

        # Ensure pending Character/VoiceActor additions in autoflush=False sessions are visible
        await db.flush()

        # Read real VoiceActor rows directly via SQL to avoid lazy-load misses
        va_stmt = (
            select(VoiceActor.language)
            .join(Character, Character.id == VoiceActor.character_id)
            .where(Character.anime_id == anime.id)
            .distinct()
        )
        va_langs = (await db.execute(va_stmt)).scalars().all()
        for raw_lang in va_langs:
            norm = normalize_language_name(raw_lang)
            if norm:
                discovered.setdefault(
                    (norm, ""),
                    {
                        "dub_status": "ORIGINAL" if norm == "Japanese" else "CONFIRMED",
                        "verified_source": "anilist_va",
                    },
                )

        existing = (
            await db.execute(
                select(AnimeAudioTrack).where(AnimeAudioTrack.anime_id == anime.id)
            )
        ).scalars().all()
        existing_map = {(t.language, t.platform or ""): t for t in existing}

        for (lang, plat), meta in discovered.items():
            if (lang, plat) not in existing_map:
                track = AnimeAudioTrack(
                    anime_id=anime.id,
                    language=lang,
                    dub_status=meta["dub_status"],
                    platform=plat,
                    verified_source=meta["verified_source"],
                    updated_at=utc_now(),
                )
                db.add(track)
                existing_map[(lang, plat)] = track

        await db.flush()
        return list(existing_map.values())

    @staticmethod
    def resolve_available_languages(anime: Anime) -> List[str]:
        """Collect all verified languages from audio_tracks, loaded characters/VAs, and streaming links."""
        collected: List[str] = []
        state = sa_inspect(anime)

        if "audio_tracks" not in state.unloaded:
            for tr in getattr(anime, "audio_tracks", []) or []:
                if getattr(tr, "language", None):
                    collected.append(tr.language)

        if "characters" not in state.unloaded:
            for ch in getattr(anime, "characters", []) or []:
                ch_state = sa_inspect(ch)
                if "voice_actors" not in ch_state.unloaded:
                    for va in getattr(ch, "voice_actors", []) or []:
                        if getattr(va, "language", None):
                            collected.append(va.language)

        if "streaming_links" not in state.unloaded:
            for link in getattr(anime, "streaming_links", []) or []:
                csv = getattr(link, "audio_languages_csv", None)
                if csv:
                    for item in csv.split(","):
                        if item.strip():
                            collected.append(item.strip())

        return sort_languages(collected)

    @staticmethod
    async def get_va_languages_by_anime_ids(
        db: AsyncSession,
        anime_ids: Sequence[int],
    ) -> Dict[int, List[str]]:
        """Query distinct VoiceActor languages grouped by anime_id in a single query."""
        valid_ids = [
            int(aid) for aid in anime_ids if isinstance(aid, int) and aid > 0
        ]
        if not valid_ids:
            return {}

        stmt = (
            select(Character.anime_id, VoiceActor.language)
            .join(VoiceActor, VoiceActor.character_id == Character.id)
            .where(
                Character.anime_id.in_(valid_ids),
                VoiceActor.language.is_not(None),
            )
            .distinct()
        )
        rows = (await db.execute(stmt)).all()
        va_by_anime: Dict[int, List[str]] = {}
        for aid, lang in rows:
            if aid and lang:
                va_by_anime.setdefault(int(aid), []).append(str(lang))
        return va_by_anime

    @staticmethod
    async def enrich_available_languages_bulk(
        db: AsyncSession,
        items: Sequence[Any],
    ) -> None:
        """Hydrate missing or VoiceActor-backed languages across a batch of list items in one query."""
        if not items:
            return
        va_by_anime = await AudioStreamingService.get_va_languages_by_anime_ids(
            db,
            [getattr(it, "id", None) for it in items],
        )
        if not va_by_anime:
            return

        for item in items:
            aid = getattr(item, "id", None)
            if not aid or aid not in va_by_anime:
                continue
            existing = list(getattr(item, "available_languages", None) or [])
            item.available_languages = sort_languages([*existing, *va_by_anime[aid]])

    @staticmethod
    def resolve_watch_platforms(anime: Anime) -> List[str]:
        """Extract unique legal watch platform names prioritized for regional availability."""
        from app.services.anime_service import AnimeService

        state = sa_inspect(anime)
        if "streaming_links" in state.unloaded:
            return []

        sites: List[str] = []
        seen = set()
        for link in getattr(anime, "streaming_links", []) or []:
            if not AnimeService.is_watch_streaming_link(
                link.site, link.url, getattr(link, "type", None)
            ):
                continue
            s = (link.site or "").strip()
            if s and s.lower() not in seen:
                seen.add(s.lower())
                sites.append(s)

        sites.sort(
            key=lambda s: (0 if s.lower() in _INDIA_PRIORITY_PLATFORMS else 1, s.lower())
        )
        return sites

    @staticmethod
    async def replace_curated_audio_tracks(
        db: AsyncSession,
        anime_id: int,
        tracks: List[Dict[str, Any]],
    ) -> List[AnimeAudioTrack]:
        """Replace or upsert curator-verified regional audio tracks for an anime."""
        existing = (
            await db.execute(
                select(AnimeAudioTrack).where(AnimeAudioTrack.anime_id == anime_id)
            )
        ).scalars().all()
        by_key = {(t.language, t.platform or ""): t for t in existing}

        # Preserve automatic upstream tracks unless overridden; replace admin_verified entries
        for row in existing:
            if row.verified_source == "admin_verified":
                await db.delete(row)
                by_key.pop((row.language, row.platform or ""), None)

        await db.flush()

        for item in tracks:
            lang = normalize_language_name(item.get("language"))
            if not lang:
                continue
            plat = (item.get("platform") or "").strip()
            dub_status = (item.get("dub_status") or "CONFIRMED").strip().upper()
            src = (item.get("verified_source") or "admin_verified").strip()
            key = (lang, plat)
            if key in by_key:
                row = by_key[key]
                row.dub_status = dub_status
                row.verified_source = src
                row.updated_at = utc_now()
            else:
                row = AnimeAudioTrack(
                    anime_id=anime_id,
                    language=lang,
                    dub_status=dub_status,
                    platform=plat,
                    verified_source=src,
                    updated_at=utc_now(),
                )
                db.add(row)
                by_key[key] = row

        await db.commit()
        res = (
            await db.execute(
                select(AnimeAudioTrack).where(AnimeAudioTrack.anime_id == anime_id)
            )
        ).scalars().all()
        return list(res)

    @staticmethod
    async def upsert_curated_streaming_links(
        db: AsyncSession,
        anime_id: int,
        links: List[Dict[str, Any]],
    ) -> List[StreamingLink]:
        """Upsert verified regional legal streaming links (Muse Asia, Ani-One, Crunchyroll, Netflix)."""
        existing = (
            await db.execute(select(StreamingLink).where(StreamingLink.anime_id == anime_id))
        ).scalars().all()
        by_site = {l.site.lower(): l for l in existing}

        for item in links:
            site = (item.get("site") or "").strip()
            url = (item.get("url") or "").strip()
            if not site or not url:
                continue
            defaults = infer_streaming_region_metadata(site, url)
            langs = [
                x for x in (normalize_language_name(v) for v in (item.get("audio_languages") or []))
                if x
            ]
            csv = ",".join(langs) if langs else None
            region_codes = (item.get("region_codes") or defaults["region_codes"])
            is_free = bool(
                item["is_free_with_ads"]
                if item.get("is_free_with_ads") is not None
                else defaults["is_free_with_ads"]
            )
            key = site.lower()
            if key in by_site:
                row = by_site[key]
                row.url = url
                row.region_codes = region_codes
                row.is_free_with_ads = is_free
                if csv is not None:
                    row.audio_languages_csv = csv
                if item.get("icon_url") is not None:
                    row.icon_url = item["icon_url"]
                if item.get("color") is not None:
                    row.color = item["color"]
            else:
                row = StreamingLink(
                    anime_id=anime_id,
                    site=site,
                    url=url,
                    icon_url=item.get("icon_url"),
                    color=item.get("color"),
                    type=item.get("type") or "STREAMING",
                    region_codes=region_codes,
                    is_free_with_ads=is_free,
                    audio_languages_csv=csv,
                )
                db.add(row)
                by_site[key] = row

        await db.commit()
        res = (
            await db.execute(select(StreamingLink).where(StreamingLink.anime_id == anime_id))
        ).scalars().all()
        return list(res)
