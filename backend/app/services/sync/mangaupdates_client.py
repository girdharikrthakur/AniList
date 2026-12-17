import asyncio
import difflib
import logging
import re
import time
from typing import Any, Dict, Iterable, List, Optional, Tuple

import httpx

from app.core.cache import cache_service
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger("anitrack.mangaupdates")

_BASE_URL = "https://api.mangaupdates.com/v1"

_SEASON_SUFFIX_RE = re.compile(
    r"(?:\s*[:\-–—]?\s*(?:"
    r"(?:\d+(?:st|nd|rd|th)\s+season)|"
    r"(?:season\s+\d+)|"
    r"(?:the\s+final\s+season(?:\s+part\s+\d+)?)|"
    r"(?:final\s+season)|"
    r"(?:part\s+\d+)|"
    r"(?:cour\s+\d+)|"
    r"(?:kanketsu-?hen(?:\s+(?:zenpen|kouhen))?)|"
    r"(?:zenpen|kouhen)"
    r"))\s*$",
    re.IGNORECASE,
)

_ORDINAL_SEASON_RE = re.compile(
    r"\b(?:season\s*(\d+)|(\d+)(?:st|nd|rd|th)\s*season)\b",
    re.IGNORECASE,
)
_PART_RE = re.compile(r"\b(?:part|cour)\s*(\d+)\b", re.IGNORECASE)
_SEG_SPLIT_RE = re.compile(r"\s*[/;\n]+\s*")
_SEG_TAG_RE = re.compile(r"\(([^)]+)\)")
_SEASON_TAG_RE = re.compile(r"\bS(\d+)(?:\s*P(?:art)?\s*(\d+))?\b", re.IGNORECASE)
_CHAPTER_RE = re.compile(r"\bCh(?:ap(?:ter)?)?\.?\s*(\d+(?:\.\d+)?)\b", re.IGNORECASE)
_VOLUME_RE = re.compile(r"\bVol(?:ume)?\.?\s*(\d+)\b", re.IGNORECASE)
_PAGE_RE = re.compile(r"\bPage\s*(\d+)\b", re.IGNORECASE)


def _normalize_title(raw: Optional[str]) -> str:
    if not raw:
        return ""
    cleaned = re.sub(r"[^a-z0-9\s]", " ", raw.lower())
    return re.sub(r"\s+", " ", cleaned).strip()


def _strip_season_suffixes(raw: Optional[str]) -> str:
    if not raw:
        return ""
    current = raw.strip()
    for _ in range(3):
        stripped = _SEASON_SUFFIX_RE.sub("", current).strip(" :-–—")
        if stripped == current or len(stripped) < 2:
            break
        current = stripped
    return current


def infer_season_and_part(
    *,
    title_romaji: Optional[str],
    title_english: Optional[str],
    anime_format: Optional[str] = None,
    relations: Optional[Iterable[Any]] = None,
) -> Tuple[Optional[int], Optional[int]]:
    """Infer target season number and optional part/cour number for MangaUpdates segment matching."""
    fmt = (anime_format or "").strip().upper()
    if fmt in {"MOVIE", "OVA", "SPECIAL", "MUSIC"}:
        # Only match explicit season markers on specials/OVAs; otherwise avoid applying TV season 1 chapters.
        for title in (title_english, title_romaji):
            if not title:
                continue
            m = _ORDINAL_SEASON_RE.search(title)
            if m:
                s_num = int(m.group(1) or m.group(2))
                p_m = _PART_RE.search(title)
                return s_num, int(p_m.group(1)) if p_m else None
        return None, None

    season_num: Optional[int] = None
    part_num: Optional[int] = None

    for title in (title_english, title_romaji):
        if not title:
            continue
        if season_num is None:
            m = _ORDINAL_SEASON_RE.search(title)
            if m:
                season_num = int(m.group(1) or m.group(2))
        if part_num is None:
            pm = _PART_RE.search(title)
            if pm:
                part_num = int(pm.group(1))
            elif re.search(r"\bzenpen\b", title, re.IGNORECASE):
                part_num = 1
            elif re.search(r"\bkouhen\b", title, re.IGNORECASE):
                part_num = 2

    if season_num is None and relations:
        for rel in relations:
            rel_kind = (
                rel.get("relation") if isinstance(rel, dict) else getattr(rel, "relation", "")
            ) or ""
            media_type = (
                rel.get("media_type") if isinstance(rel, dict) else getattr(rel, "media_type", None)
            )
            rel_fmt = (
                (rel.get("type") if isinstance(rel, dict) else getattr(rel, "type", "")) or ""
            ).upper()
            rel_title = (
                rel.get("title") if isinstance(rel, dict) else getattr(rel, "title", "")
            ) or ""
            if "PREQUEL" in rel_kind.upper() and (media_type in (None, "ANIME")) and rel_fmt in {"", "TV", "ONA"}:
                pm = _ORDINAL_SEASON_RE.search(rel_title)
                if pm:
                    season_num = int(pm.group(1) or pm.group(2)) + 1
                    break
                combined = f"{title_english or ''} {title_romaji or ''}".lower()
                if (
                    "final season" not in combined
                    and not re.search(r"\bmovie\b|\bova\b|\bfinal\b", rel_title, re.IGNORECASE)
                ):
                    season_num = max(season_num or 1, 2)

    if season_num is None:
        combined = f"{title_english or ''} {title_romaji or ''}".lower()
        if "final season" not in combined:
            season_num = 1

    return season_num, part_num


def _parse_segment(raw_seg: str) -> Dict[str, Any]:
    tag_match = _SEG_TAG_RE.search(raw_seg)
    tag_text = tag_match.group(1) if tag_match else ""
    season_tag = _SEASON_TAG_RE.search(tag_text)
    season = int(season_tag.group(1)) if season_tag else None
    part = int(season_tag.group(2)) if (season_tag and season_tag.group(2)) else None
    is_special = bool(
        tag_text
        and season is None
        and re.search(r"\b(ova|oad|ona|movie|special|film)\b", tag_text, re.IGNORECASE)
    )
    chap_m = _CHAPTER_RE.search(raw_seg)
    vol_m = _VOLUME_RE.search(raw_seg)
    page_m = _PAGE_RE.search(raw_seg)
    return {
        "raw": raw_seg.strip(),
        "season": season,
        "part": part,
        "is_special": is_special,
        "chapter": chap_m.group(1) if chap_m else None,
        "volume": vol_m.group(1) if vol_m else None,
        "page": page_m.group(1) if page_m else None,
    }


def _select_segments(
    segments: List[Dict[str, Any]],
    *,
    target_season: Optional[int],
    target_part: Optional[int],
) -> List[Dict[str, Any]]:
    if not segments:
        return []
    tagged = [s for s in segments if s["season"] is not None]
    if tagged:
        if target_season is None:
            return []
        season_hits = [s for s in tagged if s["season"] == target_season]
        if not season_hits:
            return []
        if target_part is not None:
            part_hits = [s for s in season_hits if s["part"] == target_part]
            if part_hits:
                return part_hits
            if target_part == 1 and len(season_hits) == 1 and season_hits[0]["part"] is None:
                return season_hits
            return []
        return season_hits

    if target_season == 1:
        non_special = [s for s in segments if not s["is_special"]]
        return non_special[:1]
    return []


def _format_endpoint(seg: Dict[str, Any], *, include_vol: bool = True) -> Optional[str]:
    ch = seg.get("chapter")
    vol = seg.get("volume")
    if not ch and not vol:
        return None
    parts: List[str] = []
    if include_vol and vol:
        parts.append(f"Vol. {vol}")
    if ch:
        parts.append(f"Ch. {ch}")
    return ", ".join(parts)


def parse_mangaupdates_continuation(
    *,
    anime_field: Optional[Dict[str, Any]],
    target_season: Optional[int],
    target_part: Optional[int],
    completed: bool = False,
    latest_chapter: Optional[Any] = None,
    series_type: Optional[str] = None,
    series_url: Optional[str] = None,
) -> Optional[Dict[str, Optional[str]]]:
    """Parse MangaUpdates series.anime start/end fields into verified continuation fields."""
    if not isinstance(anime_field, dict):
        return None
    start_raw = (anime_field.get("start") or "").strip()
    end_raw = (anime_field.get("end") or "").strip()
    if not start_raw and not end_raw:
        return None

    start_segs = [_parse_segment(s) for s in _SEG_SPLIT_RE.split(start_raw) if s.strip()]
    end_segs = [_parse_segment(s) for s in _SEG_SPLIT_RE.split(end_raw) if s.strip()]

    matched_starts = _select_segments(
        start_segs, target_season=target_season, target_part=target_part
    )
    matched_ends = _select_segments(
        end_segs, target_season=target_season, target_part=target_part
    )
    if not matched_starts and not matched_ends:
        return None

    first_start = matched_starts[0] if matched_starts else None
    last_end = matched_ends[-1] if matched_ends else None

    start_label = _format_endpoint(first_start) if first_start else None
    end_label = _format_endpoint(last_end) if last_end else None
    adapted_range: Optional[str] = None
    if start_label and end_label:
        adapted_range = f"{start_label} - {end_label}"
    elif end_label:
        adapted_range = f"Up to {end_label}"
    elif start_label:
        adapted_range = f"From {start_label}"

    next_start_seg: Optional[Dict[str, Any]] = None
    if target_season is not None:
        if target_part is not None:
            next_part_hits = _select_segments(
                start_segs, target_season=target_season, target_part=target_part + 1
            )
            if next_part_hits:
                next_start_seg = next_part_hits[0]
        if next_start_seg is None:
            next_season_hits = _select_segments(
                start_segs, target_season=target_season + 1, target_part=1
            ) or _select_segments(
                start_segs, target_season=target_season + 1, target_part=None
            )
            if next_season_hits:
                next_start_seg = next_season_hits[0]

    cont_chapter: Optional[str] = None
    cont_volume: Optional[str] = None
    notes: Optional[str] = None

    if next_start_seg and next_start_seg.get("chapter"):
        cont_chapter = next_start_seg["chapter"]
        cont_volume = next_start_seg.get("volume")
    elif last_end and last_end.get("chapter"):
        end_ch_str = last_end["chapter"]
        if last_end.get("page"):
            cont_chapter = end_ch_str
            cont_volume = last_end.get("volume")
            notes = f"Anime ends partway through Chapter {end_ch_str} (Page {last_end['page']})."
        else:
            try:
                end_num = float(end_ch_str)
                latest_num = float(latest_chapter) if latest_chapter not in (None, "") else None
                if completed and latest_num is not None and end_num >= latest_num:
                    notes = f"Full source adaptation completed at Chapter {end_ch_str}."
                else:
                    cont_chapter = str(int(end_num) + 1)
                    cont_volume = last_end.get("volume")
            except (TypeError, ValueError):
                pass

    if not cont_chapter and not adapted_range:
        return None

    normalized_type: Optional[str] = None
    if series_type and isinstance(series_type, str):
        st_lower = series_type.strip().lower()
        if st_lower == "novel":
            normalized_type = "Light Novel"
        elif st_lower in {"manga", "manhwa", "manhua", "one-shot", "one_shot"}:
            normalized_type = series_type.strip().title()

    return {
        "manga_source_type": normalized_type,
        "manga_start_chapter": cont_chapter,
        "manga_start_volume": cont_volume,
        "manga_adapted_range": adapted_range,
        "manga_adaptation_notes": notes,
        "manga_read_url": series_url,
        "manga_verification_source": "mangaupdates",
    }


class MangaUpdatesClient:
    """Async client for MangaUpdates API v1 to resolve verified anime-to-manga chapter bridges."""

    def __init__(self, base_url: str = _BASE_URL) -> None:
        self.base_url = base_url.rstrip("/")

    async def _request(
        self,
        method: str,
        path: str,
        *,
        json_body: Optional[Dict[str, Any]] = None,
        action: str = "mu_request",
        item_identifier: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> httpx.Response:
        client = http_pool.get_client(
            "mangaupdates",
            timeout=6.0,
            headers={
                "User-Agent": "AniTrack/2.0 (compatible; anime catalog)",
                "Accept": "application/json",
                "Content-Type": "application/json",
            },
        )
        url = f"{self.base_url}{path}"

        async def _dispatch() -> httpx.Response:
            if method == "POST":
                r = await client.post(url, json=json_body or {})
            else:
                r = await client.get(url)
            if r.status_code == 429:
                r.raise_for_status()
            return r

        return await upstream_request_manager.execute(
            "mangaupdates",
            _dispatch,
            priority=priority,
            dedupe_key=item_identifier,
            action_name=action,
        )

    @staticmethod
    def _best_title_similarity(candidates: List[str], targets: List[str]) -> float:
        best = 0.0
        norm_targets = [_normalize_title(t) for t in targets if _normalize_title(t)]
        if not norm_targets:
            return 0.0
        for cand in candidates:
            norm_c = _normalize_title(cand)
            if not norm_c:
                continue
            for norm_t in norm_targets:
                if norm_c == norm_t:
                    return 1.0
                ratio = difflib.SequenceMatcher(None, norm_c, norm_t).ratio()
                if ratio > best:
                    best = ratio
        return best

    async def fetch_continuation_for_anime(
        self,
        *,
        anime_id: int,
        title_romaji: Optional[str],
        title_english: Optional[str] = None,
        source_manga_title: Optional[str] = None,
        original_source: Optional[str] = None,
        anime_format: Optional[str] = None,
        relations: Optional[Iterable[Any]] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Optional[Dict[str, Optional[str]]]:
        """Query MangaUpdates for verified anime adaptation start/end chapters."""
        orig_upper = (original_source or "").strip().upper()
        if orig_upper in {"ORIGINAL", "VIDEO_GAME", "VISUAL_NOVEL", "MUSIC"}:
            return None

        target_season, target_part = infer_season_and_part(
            title_romaji=title_romaji,
            title_english=title_english,
            anime_format=anime_format,
            relations=relations,
        )
        if target_season is None:
            return None

        miss_key = f"mu_miss:v1:{anime_id}:{target_season}:{target_part or 0}"
        try:
            if await cache_service.get_raw(miss_key) == "1":
                return None
        except Exception:
            pass

        breaker = http_pool.breaker("mangaupdates")
        if breaker.is_open or upstream_request_manager.is_source_congested("mangaupdates"):
            return None

        search_candidates: List[str] = []
        for raw_t in (
            source_manga_title,
            _strip_season_suffixes(title_english),
            _strip_season_suffixes(title_romaji),
            title_english,
            title_romaji,
        ):
            clean = (raw_t or "").strip()
            if clean and len(clean) >= 2 and clean.lower() not in {s.lower() for s in search_candidates}:
                search_candidates.append(clean)

        if not search_candidates:
            return None

        target_titles = search_candidates[:3]
        prefer_novel = orig_upper in {"LIGHT_NOVEL", "NOVEL", "WEB_NOVEL"}

        selected_series_id: Optional[int] = None
        for query in search_candidates[:2]:
            t0 = time.monotonic()
            try:
                res = await self._request(
                    "POST",
                    "/series/search",
                    json_body={"search": query, "perpage": 8},
                    action="search_series",
                    item_identifier=f"mu_search:{query[:60]}",
                    priority=priority,
                )
                latency_ms = (time.monotonic() - t0) * 1000
                if res.status_code == 429:
                    breaker.record_failure(429)
                    return None
                if res.status_code != 200:
                    breaker.record_failure(res.status_code)
                    return None
                breaker.record_success()
                results = (res.json() or {}).get("results") or []
                SourceLogger.fire_and_forget(
                    "mangaupdates",
                    "search_series",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_ms,
                    item_identifier=query[:80],
                    request_meta={"count": len(results)},
                )
            except Exception as exc:
                logger.debug("MangaUpdates search failed for '%s': %s", query, exc)
                return None

            scored: List[Tuple[float, int]] = []
            for entry in results:
                rec = entry.get("record") or {}
                sid = rec.get("series_id")
                if not isinstance(sid, int):
                    continue
                rec_type = (rec.get("type") or "").strip().lower()
                if rec_type == "doujinshi" and orig_upper != "DOUJINSHI":
                    continue
                cand_titles = [
                    t for t in (rec.get("title"), entry.get("hit_title")) if isinstance(t, str) and t
                ]
                sim = self._best_title_similarity(cand_titles, target_titles)
                if sim < 0.82:
                    continue
                type_bonus = 0.0
                if prefer_novel and rec_type == "novel":
                    type_bonus = 0.08
                elif not prefer_novel and rec_type in {"manga", "manhwa", "manhua"}:
                    type_bonus = 0.05
                scored.append((sim + type_bonus, sid))

            if scored:
                scored.sort(key=lambda pair: pair[0], reverse=True)
                selected_series_id = scored[0][1]
                break

        if not selected_series_id:
            try:
                await cache_service.set_raw(miss_key, "1", ttl_seconds=86400)
            except Exception:
                pass
            return None

        t1 = time.monotonic()
        try:
            detail_res = await self._request(
                "GET",
                f"/series/{selected_series_id}",
                action="get_series",
                item_identifier=f"mu_series:{selected_series_id}",
                priority=priority,
            )
            latency_ms = (time.monotonic() - t1) * 1000
            if detail_res.status_code == 429:
                breaker.record_failure(429)
                return None
            if detail_res.status_code != 200:
                breaker.record_failure(detail_res.status_code)
                return None
            breaker.record_success()
            series = detail_res.json() or {}
            SourceLogger.fire_and_forget(
                "mangaupdates",
                "get_series",
                "SUCCESS",
                http_status=200,
                latency_ms=latency_ms,
                item_identifier=f"mu:{selected_series_id}",
            )
        except Exception as exc:
            logger.debug("MangaUpdates series fetch failed for %s: %s", selected_series_id, exc)
            return None

        all_series_titles = [series.get("title") or ""]
        for assoc in series.get("associated") or []:
            if isinstance(assoc, dict) and isinstance(assoc.get("title"), str):
                all_series_titles.append(assoc["title"])

        if self._best_title_similarity(all_series_titles, target_titles) < 0.85:
            try:
                await cache_service.set_raw(miss_key, "1", ttl_seconds=86400)
            except Exception:
                pass
            return None

        parsed = parse_mangaupdates_continuation(
            anime_field=series.get("anime"),
            target_season=target_season,
            target_part=target_part,
            completed=bool(series.get("completed")),
            latest_chapter=series.get("latest_chapter"),
            series_type=series.get("type"),
            series_url=series.get("url"),
        )
        if parsed is None:
            try:
                await cache_service.set_raw(miss_key, "1", ttl_seconds=86400)
            except Exception:
                pass
            return None
        return parsed


mangaupdates_client = MangaUpdatesClient()
