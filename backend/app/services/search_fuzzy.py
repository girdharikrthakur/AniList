"""Shared normalization, stemming, and typo/missing-word relevance scoring helpers."""

from __future__ import annotations

from dataclasses import dataclass
import math
import re
import unicodedata
from typing import Iterable, List, Optional, Sequence, Tuple

STOPWORDS: frozenset[str] = frozenset(
    {
        "the",
        "of",
        "a",
        "an",
        "and",
        "or",
        "in",
        "on",
        "to",
        "for",
        "at",
        "by",
        "with",
        "no",
        "na",
        "ni",
        "wa",
        "ga",
        "wo",
        "de",
        "kara",
    }
)


def normalize_search_text(raw: Optional[str]) -> str:
    """Fold accents, strip apostrophes, replace punctuation with spaces, and lowercase."""
    if not raw:
        return ""
    decomposed = unicodedata.normalize("NFKD", raw)
    stripped = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    lowered = stripped.lower().replace("'", "").replace("\u2019", "").replace("`", "")
    cleaned = re.sub(r"[^\w\s]", " ", lowered, flags=re.UNICODE)
    cleaned = re.sub(r"[_\s]+", " ", cleaned).strip()
    return cleaned


def tokenize_search_text(raw: Optional[str]) -> List[str]:
    """Tokenize normalized search text into discrete alphanumeric words."""
    norm = normalize_search_text(raw)
    if not norm:
        return []
    return [tok for tok in norm.split(" ") if tok]


def extract_core_query(raw: Optional[str]) -> str:
    """Return content tokens without common filler words for relaxed upstream/FTS fallback."""
    tokens = tokenize_search_text(raw)
    if not tokens:
        return ""
    content = [t for t in tokens if t not in STOPWORDS]
    if not content:
        return " ".join(tokens)
    # Keep duplicate non-filler words collapsed once only when trailing noise isn't needed
    deduped: List[str] = []
    for t in content:
        if not deduped or deduped[-1] != t:
            deduped.append(t)
    core = " ".join(deduped)
    return core if len(core) >= 2 else " ".join(tokens)


def _singular_stem(tok: str) -> str:
    if len(tok) <= 3:
        return tok
    if tok.endswith("ies") and len(tok) >= 5:
        return tok[:-3] + "y"
    if tok.endswith("es") and len(tok) >= 5 and tok[-3] in ("o", "s", "x", "z", "h"):
        return tok[:-2]
    if tok.endswith("s") and not tok.endswith("ss") and len(tok) >= 4:
        return tok[:-1]
    return tok


def bounded_damerau_levenshtein(a: str, b: str, max_dist: int = 2) -> int:
    """Compute bounded OSA/Damerau-Levenshtein edit distance (transposition costs 1 edit)."""
    if a == b:
        return 0
    la, lb = len(a), len(b)
    if abs(la - lb) > max_dist:
        return max_dist + 1
    if la == 0:
        return lb
    if lb == 0:
        return la

    prev2 = list(range(lb + 1))
    prev1 = list(range(lb + 1))
    curr = [0] * (lb + 1)

    for i in range(1, la + 1):
        curr[0] = i
        row_min = i
        ca = a[i - 1]
        for j in range(1, lb + 1):
            cb = b[j - 1]
            cost = 0 if ca == cb else 1
            val = min(
                curr[j - 1] + 1,
                prev1[j] + 1,
                prev1[j - 1] + cost,
            )
            if i > 1 and j > 1 and ca == b[j - 2] and a[i - 2] == cb:
                trans = prev2[j - 2] + 1
                if trans < val:
                    val = trans
            curr[j] = val
            if val < row_min:
                row_min = val
        if row_min > max_dist:
            return max_dist + 1
        prev2, prev1, curr = prev1, curr, prev2

    return prev1[lb]


def _allowed_edit_distance(len_a: int, len_b: int) -> int:
    m = max(len_a, len_b)
    if m <= 3:
        return 0
    if m <= 6:
        return 1
    if m <= 10:
        return 2
    return 3


def _ascii_char_mask(text: str) -> int:
    """Build a 26-bit lowercase ASCII character presence mask for O(1) edit-distance lower bounds."""
    mask = 0
    for ch in text:
        code = ord(ch) - 97
        if 0 <= code < 26:
            mask |= 1 << code
    return mask


def _within_mask_budget(mask_a: int, mask_b: int, max_dist: int) -> bool:
    """Return True if distinct ASCII characters missing in either direction can fit within max_dist."""
    return (
        (mask_a & ~mask_b).bit_count() <= max_dist
        and (mask_b & ~mask_a).bit_count() <= max_dist
    )


@dataclass(frozen=True)
class PreparedTitle:
    """Pre-normalized title metadata enabling <15ms full-catalog fuzzy scans."""

    norm: str
    tokens: Tuple[str, ...]
    token_stems: Tuple[str, ...]
    token_masks: Tuple[int, ...]
    token_set: frozenset[str]
    content_unique_count: int
    compact: str
    compact_mask: int
    pairs: Tuple[str, ...]
    pair_masks: Tuple[int, ...]


@dataclass(frozen=True)
class PreparedQuery:
    """Pre-normalized query tokens, stems, bitmasks, and unique evaluation terms."""

    norm: str
    tokens: Tuple[str, ...]
    compact: str
    compact_mask: int
    unique_eval: Tuple[Tuple[str, str, int], ...]
    stopword_tokens: Tuple[str, ...]


def prepare_search_query(query: str) -> Optional[PreparedQuery]:
    """Parse and precompute bitmasks/stems for a user query once per search."""
    q_norm = normalize_search_text(query)
    if not q_norm:
        return None
    q_tokens = tuple(tok for tok in q_norm.split(" ") if tok)
    if not q_tokens:
        return None

    content_q = [tok for tok in q_tokens if tok not in STOPWORDS]
    eval_tokens = content_q if content_q else list(q_tokens)

    unique_eval: List[Tuple[str, str, int]] = []
    seen_eval: set[str] = set()
    for tok in eval_tokens:
        if tok not in seen_eval:
            seen_eval.add(tok)
            unique_eval.append((tok, _singular_stem(tok), _ascii_char_mask(tok)))

    stopword_tokens = tuple(tok for tok in q_tokens if tok in STOPWORDS) if content_q else ()
    q_compact = "".join(q_tokens)
    return PreparedQuery(
        norm=q_norm,
        tokens=q_tokens,
        compact=q_compact,
        compact_mask=_ascii_char_mask(q_compact),
        unique_eval=tuple(unique_eval),
        stopword_tokens=stopword_tokens,
    )


def prepare_title_entry(raw_title: Optional[str]) -> Optional[PreparedTitle]:
    """Normalize and pre-index one anime title or synonym for fast repeated scoring."""
    title_norm = normalize_search_text(raw_title)
    if not title_norm:
        return None
    t_tokens = tuple(tok for tok in title_norm.split(" ") if tok)
    if not t_tokens:
        return None
    t_stems = tuple(_singular_stem(tok) for tok in t_tokens)
    t_masks = tuple(_ascii_char_mask(tok) for tok in t_tokens)
    pairs = tuple(t_tokens[i] + t_tokens[i + 1] for i in range(len(t_tokens) - 1))
    pair_masks = tuple(_ascii_char_mask(p) for p in pairs)
    t_content = [tok for tok in t_tokens if tok not in STOPWORDS] or list(t_tokens)
    t_compact = "".join(t_tokens)
    return PreparedTitle(
        norm=title_norm,
        tokens=t_tokens,
        token_stems=t_stems,
        token_masks=t_masks,
        token_set=frozenset(t_tokens),
        content_unique_count=max(len(set(t_content)), 1),
        compact=t_compact,
        compact_mask=_ascii_char_mask(t_compact),
        pairs=pairs,
        pair_masks=pair_masks,
    )


def prepare_titles(titles: Iterable[Optional[str]]) -> Tuple[PreparedTitle, ...]:
    """Build deduplicated PreparedTitle entries across romaji/english/native/synonyms."""
    out: List[PreparedTitle] = []
    seen_norms: set[str] = set()
    for raw in titles:
        if not raw:
            continue
        prepared = prepare_title_entry(raw)
        if prepared is None or prepared.norm in seen_norms:
            continue
        seen_norms.add(prepared.norm)
        out.append(prepared)
    return tuple(out)


def _score_single_token(
    q_tok: str,
    q_stem: str,
    q_mask: int,
    pt: PreparedTitle,
) -> float:
    best = 0.0
    q_len = len(q_tok)

    for idx, t_tok in enumerate(pt.tokens):
        if q_tok == t_tok:
            return 1.0
        t_stem = pt.token_stems[idx]
        if q_stem == t_stem:
            best = max(best, 0.96)
            continue

        t_len = len(t_tok)
        if q_len >= 2 and t_tok.startswith(q_tok):
            coverage = q_len / max(t_len, 1)
            best = max(best, 0.84 + 0.12 * coverage)
            continue

        if q_len >= 4 and t_len >= 4 and (q_tok in t_tok):
            best = max(best, 0.78)
            continue

        max_d = _allowed_edit_distance(q_len, t_len)
        if max_d == 0 and len(q_stem) >= 4 and len(t_stem) >= 4:
            max_d = 1
        if max_d > 0 and q_len >= 4 and t_len >= 3 and abs(q_len - t_len) <= max_d:
            t_mask = pt.token_masks[idx]
            if not _within_mask_budget(q_mask, t_mask, max_d):
                continue
            dist = bounded_damerau_levenshtein(q_tok, t_tok, max_dist=max_d)
            if dist > max_d and (q_stem != q_tok or t_stem != t_tok):
                dist = bounded_damerau_levenshtein(q_stem, t_stem, max_dist=max_d)
            if dist <= max_d:
                denom = max(q_len, t_len, 1)
                sim = 0.94 - (dist / denom) * 0.55
                best = max(best, max(0.68, sim))

    # Also allow merged-space query tokens like "thelegend" -> "the" + "legend"
    if best < 0.85 and q_len >= 5:
        for idx, pair in enumerate(pt.pairs):
            if q_tok == pair:
                return 0.93
            if pair.startswith(q_tok):
                best = max(best, 0.84)
                continue
            p_len = len(pair)
            max_d = _allowed_edit_distance(q_len, p_len)
            if max_d > 0 and abs(q_len - p_len) <= max_d:
                if not _within_mask_budget(q_mask, pt.pair_masks[idx], max_d):
                    continue
                dist = bounded_damerau_levenshtein(q_tok, pair, max_dist=max_d)
                if dist <= max_d:
                    best = max(best, max(0.70, 0.90 - (dist / max(p_len, 1)) * 0.50))

    return best


def _score_prepared_title(pq: PreparedQuery, pt: PreparedTitle) -> float:
    title_norm = pt.norm
    query_norm = pq.norm
    if title_norm == query_norm:
        return 100.0
    if len(query_norm) >= 2 and query_norm in title_norm:
        pos_bonus = 3.0 if title_norm.startswith(query_norm) else 0.0
        len_ratio = len(query_norm) / max(len(title_norm), 1)
        return 88.0 + pos_bonus + 7.0 * len_ratio

    if len(query_norm) == 1:
        for tok in pt.tokens:
            if tok.startswith(query_norm):
                return 86.0
        return 0.0

    q_compact = pq.compact
    t_compact = pt.compact
    if len(q_compact) >= 5 and q_compact in t_compact:
        pos_bonus = 2.0 if t_compact.startswith(q_compact) else 0.0
        len_ratio = len(q_compact) / max(len(t_compact), 1)
        return 84.0 + pos_bonus + 6.0 * len_ratio

    matched_scores: List[float] = []
    n = len(pq.unique_eval)
    for idx, (q_tok, q_stem, q_mask) in enumerate(pq.unique_eval):
        # Early exit: if remaining tokens cannot possibly reach min_required, abort fast
        if n >= 3:
            min_required = max(2, math.ceil(n * 0.66))
            if len(matched_scores) + (n - idx) < min_required:
                return 0.0
        s = _score_single_token(q_tok, q_stem, q_mask, pt)
        if s >= 0.68:
            matched_scores.append(s)

    if n == 0 or not matched_scores:
        # Whole-string compact typo check for merged titles ("legendofthelegendaryhero")
        if len(q_compact) >= 6 and abs(len(q_compact) - len(t_compact)) <= 4:
            max_d = min(3, max(1, len(t_compact) // 6))
            if _within_mask_budget(pq.compact_mask, pt.compact_mask, max_d):
                dist = bounded_damerau_levenshtein(q_compact, t_compact, max_dist=max_d)
                if dist <= max_d:
                    return 76.0 - dist * 4.0
        return 0.0

    matched_cnt = len(matched_scores)
    if n == 1:
        if matched_cnt < 1:
            return 0.0
        required_avg = 0.72
    elif n == 2:
        if matched_cnt < 2:
            return 0.0
        required_avg = 0.72
    else:
        min_required = max(2, math.ceil(n * 0.66))
        if matched_cnt < min_required:
            return 0.0
        required_avg = 0.74

    avg_token_score = sum(matched_scores) / matched_cnt
    if avg_token_score < required_avg:
        return 0.0

    query_coverage = matched_cnt / n
    title_coverage = min(1.0, matched_cnt / pt.content_unique_count)

    filler_bonus = 0.0
    if pq.stopword_tokens:
        stop_hits = sum(1 for tok in pq.stopword_tokens if tok in pt.token_set)
        filler_bonus = min(3.0, stop_hits * 1.0)

    raw_score = (
        50.0 * query_coverage * avg_token_score
        + 26.0 * avg_token_score
        + 14.0 * title_coverage
        + filler_bonus
    )
    return min(97.5, raw_score)


def score_prepared_titles(
    pq: Optional[PreparedQuery],
    prepared_titles: Sequence[PreparedTitle],
) -> float:
    """Return best relevance score in [0.0, 100.0] against pre-normalized title entries."""
    if pq is None:
        return 0.0
    best = 0.0
    for pt in prepared_titles:
        score = _score_prepared_title(pq, pt)
        if score > best:
            best = score
            if best >= 99.5:
                return best
    return best


def score_anime_titles(query: str, titles: Iterable[Optional[str]]) -> float:
    """Return best relevance score in [0.0, 100.0] across romaji/english/native/synonym titles."""
    pq = prepare_search_query(query)
    if pq is None:
        return 0.0

    best = 0.0
    for title in titles:
        if not title:
            continue
        pt = prepare_title_entry(title)
        if pt is None:
            continue
        score = _score_prepared_title(pq, pt)
        if score > best:
            best = score
            if best >= 99.5:
                return best
    return best
