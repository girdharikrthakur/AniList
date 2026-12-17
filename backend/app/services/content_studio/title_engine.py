"""9-Style Title Engine & Multi-Dimensional Scoring Algorithm for Content Studio.

Generates titles across 9 distinct content styles and scores them on Readability,
Clarity, Search Intent, and Curiosity, applying algorithmic Clickbait Penalties.
"""

from __future__ import annotations

import logging
import re
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field

from app.services.content_studio.llm_client import LLMClient, default_llm_client

logger = logging.getLogger("anitrack.content_studio.title_engine")

TITLE_STYLES = [
    "Curiosity",
    "Educational",
    "Search-intent",
    "Comparison",
    "Ranking",
    "Question",
    "Storytelling",
    "News",
    "Emotional",
]

# Power words for search intent
SEARCH_KEYWORDS = {
    "explained", "explanation", "vs", "versus", "ending", "season", "episode",
    "full story", "review", "guide", "lore", "theory", "theories", "origin",
    "powers", "abilities", "breakdown", "analysis", "ranked", "ranking", "tier list",
    "release date", "canon", "manga", "anime", "adaptation", "recap", "order",
}

# Curiosity triggers
CURIOSITY_KEYWORDS = {
    "secret", "secrets", "hidden", "why", "truth", "actually", "nobody", "revealed",
    "what if", "forbidden", "dark", "genius", "lost", "untold", "insane", "bizarre",
    "mystery", "unsolved", "shocking", "changed", "forgotten", "real reason",
}

# Misleading clickbait patterns to penalize
CLICKBAIT_PATTERNS = [
    re.compile(r"\b(you won'?t believe|gone wrong|what happens next|shocking truth|omg|must watch)\b", re.IGNORECASE),
    re.compile(r"\b(ruined forever|crying right now|100% proof|secretly evil|cancelled)\b", re.IGNORECASE),
    re.compile(r"\b(i can'?t believe|exposed|blows your mind)\b", re.IGNORECASE),
]


class TitleScoreBreakdown(BaseModel):
    readability: float = Field(..., description="Readability score (0-25)")
    clarity: float = Field(..., description="Clarity & subject prominence score (0-25)")
    search_intent: float = Field(..., description="Search volume & discovery intent score (0-25)")
    curiosity: float = Field(..., description="Curiosity & open loop score (0-25)")
    clickbait_penalty: float = Field(..., description="Deductions for misleading/spammy patterns (0-25)")
    composite_score: float = Field(..., description="Total score out of 100")
    verdict: str = Field(..., description="Quality tier: Excellent | Strong | Good | Fair | Needs Revision")
    feedback: List[str] = Field(default_factory=list, description="Actionable optimization suggestions")


class ScoredTitle(BaseModel):
    title: str
    style: str
    score: TitleScoreBreakdown


class TitleGenerationResponse(BaseModel):
    topic: str
    titles: List[ScoredTitle]


class TitleEngine:
    """Engine for generating and evaluating multi-platform anime content titles."""

    def __init__(self, llm_client: Optional[LLMClient] = None):
        self.llm = llm_client or default_llm_client

    def score_title(self, title: str, topic: Optional[str] = None) -> TitleScoreBreakdown:
        """Scores a title using deterministic linguistic & CTR performance metrics."""
        clean_title = title.strip()
        if not clean_title:
            return TitleScoreBreakdown(
                readability=0.0,
                clarity=0.0,
                search_intent=0.0,
                curiosity=0.0,
                clickbait_penalty=0.0,
                composite_score=0.0,
                verdict="Needs Revision",
                feedback=["Title cannot be empty. Please provide a title to score."],
            )

        words = re.findall(r"[a-zA-Z0-9'\-]+", clean_title)
        word_count = len(words)
        if word_count == 0:
            return TitleScoreBreakdown(
                readability=0.0,
                clarity=0.0,
                search_intent=0.0,
                curiosity=0.0,
                clickbait_penalty=0.0,
                composite_score=0.0,
                verdict="Needs Revision",
                feedback=["Title contains no valid alphanumeric words."],
            )

        char_count = len(clean_title)
        lower_words = [w.lower() for w in words]
        lower_title = clean_title.lower()

        feedback: List[str] = []

        # 1. Readability (0 - 25)
        # Ideal title length for YouTube/TikTok/Instagram is 45-75 chars, 7-12 words.
        readability = 25.0
        if char_count < 25:
            readability -= 10.0
            feedback.append("Title is too brief; elaborate with context or stakes.")
        elif char_count > 95:
            readability -= 8.0
            feedback.append("Title exceeds 95 characters and may get truncated on mobile screens.")
        elif 45 <= char_count <= 75:
            readability += 0.0  # optimal
        else:
            readability -= 3.0

        if word_count < 5:
            readability -= 5.0
        elif word_count > 16:
            readability -= 6.0
            feedback.append("Word count is high (>16 words); trim non-essential filler.")
        readability = max(5.0, min(25.0, readability))

        # 2. Clarity (0 - 25)
        # Checks if key subject/topic or anime entity is recognizable
        clarity = 15.0
        if topic and topic.lower() in lower_title:
            clarity += 8.0
        elif any(len(w) > 3 and w.istitle() for w in words):
            clarity += 5.0

        # Penalize vague abstract phrases without anchor nouns
        if word_count > 0 and not any(len(w) > 4 for w in words):
            clarity -= 5.0
            feedback.append("Title lacks strong anchor nouns or recognizable anime subjects.")
        clarity = max(5.0, min(25.0, clarity))

        # 3. Search Intent (0 - 25)
        # High value keywords that real anime fans search for
        matched_search_terms = [kw for kw in SEARCH_KEYWORDS if kw in lower_title]
        search_score = 8.0 + (len(matched_search_terms) * 5.0)
        # Numbers/lists (e.g. "Top 10", "5 Secrets") boost search and click rates
        if re.search(r"\b\d+\b", clean_title):
            search_score += 4.0
        search_intent = max(5.0, min(25.0, search_score))
        if not matched_search_terms and not re.search(r"\b\d+\b", clean_title):
            feedback.append("Consider adding high-intent terms (e.g., 'Explained', 'vs', 'Ranking', 'Review').")

        # 4. Curiosity & Tension (0 - 25)
        # Power words that introduce narrative friction or mystery
        matched_curiosity = [kw for kw in CURIOSITY_KEYWORDS if kw in lower_title]
        curiosity_score = 8.0 + (len(matched_curiosity) * 5.0)
        # Colons or hyphens indicate structured packaging (e.g., "Attack on Titan: The Final Truth")
        if ":" in clean_title or "—" in clean_title or "-" in clean_title:
            curiosity_score += 3.0
        curiosity = max(5.0, min(25.0, curiosity_score))

        # 5. Clickbait Penalty (0 - 25)
        penalty = 0.0
        # ALL-CAPS words check (excluding common anime acronyms & studio brands)
        allowed_acronyms = {
            "OVA", "AMV", "OST", "CGI", "RPG", "JJK", "MHA", "AOT", "DBZ", "SAO",
            "OPM", "FMAB", "WIT", "UFO", "III", "IV", "VII", "VIII", "XII", "MAPPA", "TOHO"
        }
        caps_words = [w for w in words if w.isupper() and len(w) > 2 and w not in allowed_acronyms]
        if len(caps_words) >= 2:
            penalty += 8.0
            feedback.append("Avoid excessive ALL-CAPS words; modern audiences perceive them as spam.")

        # Excessive punctuation check (e.g. "???", "!!!", "?!")
        if re.search(r"[!?]{2,}", clean_title):
            penalty += 7.0
            feedback.append("Repeated punctuation marks ('??', '!!') harm professional perception.")

        # Misleading regex patterns
        for pattern in CLICKBAIT_PATTERNS:
            if pattern.search(clean_title):
                penalty += 10.0
                feedback.append("Deceptive clickbait phrase detected; replace with verified narrative stakes.")
                break

        clickbait_penalty = min(25.0, penalty)

        # Composite Score Calculation
        composite = readability + clarity + search_intent + curiosity - clickbait_penalty
        composite_score = round(max(0.0, min(100.0, composite)), 1)

        # Verdict
        if composite_score >= 88.0:
            verdict = "Excellent"
        elif composite_score >= 76.0:
            verdict = "Strong"
        elif composite_score >= 65.0:
            verdict = "Good"
        elif composite_score >= 50.0:
            verdict = "Fair"
        else:
            verdict = "Needs Revision"

        if not feedback:
            feedback.append("Well-balanced title with solid searchability and audience intrigue.")

        return TitleScoreBreakdown(
            readability=round(readability, 1),
            clarity=round(clarity, 1),
            search_intent=round(search_intent, 1),
            curiosity=round(curiosity, 1),
            clickbait_penalty=round(clickbait_penalty, 1),
            composite_score=composite_score,
            verdict=verdict,
            feedback=feedback,
        )

    async def generate_9_styles(
        self,
        topic: str,
        context: Optional[str] = None,
        anime_title: Optional[str] = None,
        platform: Optional[str] = None,
        audience: Optional[str] = None,
    ) -> TitleGenerationResponse:
        """Generates 9 distinctive title styles for an anime topic and ranks them."""
        style_canonical = {re.sub(r"[\s_]+", "-", s).lower(): s for s in TITLE_STYLES}
        platform_hint = f"Target Platform: {platform}\n" if platform else ""
        audience_hint = f"Target Audience: {audience}\n" if audience else ""

        system_instruction = (
            "You are an expert anime content strategist and YouTube CTR optimization director. "
            "Generate exactly 9 distinct high-performing titles for an anime video/post based on the given topic. "
            "Strictly avoid spammy deceptive clickbait (no all-caps screaming, no fake 'died/cops called' tropes). "
            "The 9 styles are:\n"
            "1. Curiosity: Intrigues with an open loop or unexplored angle\n"
            "2. Educational: In-depth lore, production history, or tactical explanation\n"
            "3. Search-intent: High SEO search volume (release dates, powers, canon guide, season recaps)\n"
            "4. Comparison: Compares two characters, arcs, studios, or power systems\n"
            "5. Ranking: Ranked list or definitive countdown\n"
            "6. Question: Thought-provoking debate or provocative canonical inquiry\n"
            "7. Storytelling: Narrative arc, tragedy, rise and fall of a character or studio\n"
            "8. News: Timely industry announcements, trailer breakdowns, or official author updates\n"
            "9. Emotional: Focuses on heartbreak, nostalgia, triumphant payoff, or thematic resonance\n\n"
            "Return JSON matching: {\"titles\": [{\"style\": \"<Style>\", \"title\": \"<Title Text>\"}]}"
        )

        prompt = (
            f"Topic: {topic}\n"
            f"Anime Title: {anime_title or 'Relevant Anime'}\n"
            f"{platform_hint}"
            f"{audience_hint}"
            f"Additional Context / Facts: {context or 'Focus on canonical revelations and community discussion.'}\n\n"
            "Generate exactly 9 titles, one for each style: Curiosity, Educational, Search-intent, "
            "Comparison, Ranking, Question, Storytelling, News, Emotional."
        )

        by_style: Dict[str, Dict[str, str]] = {}

        try:
            res = await self.llm.generate_json(prompt, system_instruction=system_instruction)
            raw_titles = res.get("titles", []) if isinstance(res, dict) else []
            for item in raw_titles:
                if isinstance(item, dict) and "title" in item and "style" in item:
                    norm_key = re.sub(r"[\s_]+", "-", str(item["style"]).strip()).lower()
                    canonical_style = style_canonical.get(norm_key, str(item["style"]).strip())
                    if canonical_style not in by_style:
                        by_style[canonical_style] = {
                            "style": canonical_style,
                            "title": str(item["title"]).strip().strip('"'),
                        }
        except Exception as e:
            logger.warning(f"LLM 9-style title generation failed ({e}), using rule-based generator.")

        # Ensure all 9 styles are populated even if LLM returned partial results
        fallback_templates = self._get_fallback_titles(topic, anime_title)
        for style, title in fallback_templates.items():
            if style not in by_style:
                by_style[style] = {"style": style, "title": title}

        # Score and rank all titles
        scored_list: List[ScoredTitle] = []
        for item in by_style.values():
            score = self.score_title(item["title"], topic=anime_title or topic)
            scored_list.append(ScoredTitle(
                title=item["title"],
                style=item["style"],
                score=score,
            ))

        # Sort descending by composite score
        scored_list.sort(key=lambda x: x.score.composite_score, reverse=True)

        return TitleGenerationResponse(
            topic=topic,
            titles=scored_list,
        )

    def _get_fallback_titles(self, topic: str, anime_title: Optional[str] = None) -> Dict[str, str]:
        subject = anime_title or topic
        return {
            "Curiosity": f"The Dark Truth About {subject} That Changes Everything",
            "Educational": f"How {subject} Works: The Complete Canonical Lore Explained",
            "Search-intent": f"{subject} Season Breakdown, Powers & Everything Confirmed",
            "Comparison": f"{subject} vs The Top Tier: Who Actually Wins in a Real Fight?",
            "Ranking": f"Top 10 Most Powerful Moments in {subject} Ranked",
            "Question": f"Can Any Character in the Series Actually Defeat {subject}?",
            "Storytelling": f"The Tragic Fall and Unstoppable Awakening of {subject}",
            "News": f"Confirmed: Major {subject} Announcement Drops Ahead of Schedule",
            "Emotional": f"The One Heartbreaking Detail About {subject} Fans Never Forgot",
        }


default_title_engine = TitleEngine()
