from dataclasses import dataclass
import os
import re
from typing import Optional


_CRC_OR_BRACKET_RE = re.compile(r"\[[^\]]*\]|\([^)]*\)")
_EXT_RE = re.compile(r"\.(?:mkv|mp4|avi|webm|mov|m4v|ts)$", re.IGNORECASE)
_QUALITY_RE = re.compile(
    r"\b(?:2160p|1080p|720p|480p|4k|10bit|8bit|hi10p|hevc|x264|x265|av1|aac|flac|opus|web-dl|webrip|bluray|bdrip|dvdrip|remux|uncensored|dual[\s._-]*audio)\b",
    re.IGNORECASE,
)
_SXXEXX_RE = re.compile(
    r"^(?P<title>.+?)[.\s_-]+S(?P<season>\d{1,2})\s*E(?P<ep>\d{1,4})(?:v\d+)?\b",
    re.IGNORECASE,
)
_EPISODE_WORD_RE = re.compile(
    r"^(?P<title>.+?)(?:\s*[-–|:]\s*|\s+)(?:Episode|Ep\.?)\s*(?P<ep>\d{1,4})(?:v\d+)?\b",
    re.IGNORECASE,
)
_DASH_EP_RE = re.compile(
    r"^(?P<title>.+?)\s+-\s+(?P<ep>\d{1,4})(?:v\d+)?(?:\s|$)",
    re.IGNORECASE,
)
_TRAILING_EP_RE = re.compile(
    r"^(?P<title>.+?)\s+(?P<ep>\d{1,3})(?:v\d+)?$"
)


@dataclass(frozen=True)
class ParsedMediaInfo:
    raw_title: str
    episode_number: int
    season_number: Optional[int] = None


def parse_anime_filename(name_or_path: str) -> Optional[ParsedMediaInfo]:
    """
    Parse an anime filename or media title into clean series title, optional season, and episode.
    Resists false positives from resolutions (1080p), years, CRC32 hashes, and numbers inside titles.
    """
    base = os.path.basename(name_or_path.strip())
    if not base:
        return None

    stem = _EXT_RE.sub("", base)
    stem = _CRC_OR_BRACKET_RE.sub(" ", stem)
    stem = stem.replace("_", " ")
    stem = _QUALITY_RE.sub(" ", stem)
    stem = re.sub(r"\s+", " ", stem).strip(" -.")

    if not stem:
        return None

    for pattern in (_SXXEXX_RE, _EPISODE_WORD_RE, _DASH_EP_RE):
        m = pattern.match(stem)
        if m:
            title = m.group("title").strip(" -.")
            ep = int(m.group("ep"))
            season_str = m.groupdict().get("season")
            season = int(season_str) if season_str else None
            if title and 1 <= ep <= 5000:
                return ParsedMediaInfo(raw_title=title, episode_number=ep, season_number=season)

    # Check Season X inside title before trailing episode number
    season_hint: Optional[int] = None
    season_m = re.search(r"\b(?:Season|S)\s*(\d{1,2})\b", stem, re.IGNORECASE)
    if season_m:
        season_hint = int(season_m.group(1))

    m_tail = _TRAILING_EP_RE.match(stem)
    if m_tail:
        title = m_tail.group("title").strip(" -.")
        ep = int(m_tail.group("ep"))
        if title and 1 <= ep <= 5000:
            return ParsedMediaInfo(raw_title=title, episode_number=ep, season_number=season_hint)

    return None
