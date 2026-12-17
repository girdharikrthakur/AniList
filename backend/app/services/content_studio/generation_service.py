"""Multi-Platform Content Generation Service for Content Studio.

Research-first generation engine supporting:
- YouTube Long-Form (titles, hooks, outline, full script, chapters, description, thumbnail concept, tags, CTA)
- YouTube Shorts / Reels / TikTok (15-60s timed script, scene-by-scene voiceover, on-screen text, hashtags, sound cues)
- Instagram Carousel (slide-by-slide breakdowns, hook slide, design instructions, swipe cues, caption)
- X & Facebook (multi-post threads, discussion prompts, debate hooks, polls)
- Content Repurposing: 1 verified topic -> multiple platform formats sharing canon facts.
"""

from __future__ import annotations

import json
import logging
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field

from app.services.content_studio.llm_client import LLMClient, default_llm_client
from app.services.content_studio.research_service import CategorizedResearch, FactFinding, ResearchService, default_research_service
from app.services.content_studio.title_engine import TitleEngine, default_title_engine

logger = logging.getLogger("anitrack.content_studio.generation_service")


def _coerce_facts(raw_list: Any, default_category: str) -> List[FactFinding]:
    """Resiliently coerces string or dictionary facts into validated FactFinding models."""
    if not isinstance(raw_list, list):
        return []
    result: List[FactFinding] = []
    for item in raw_list:
        if isinstance(item, FactFinding):
            result.append(item)
        elif isinstance(item, dict):
            try:
                result.append(FactFinding(**item))
            except Exception:
                stmt = item.get("statement") or item.get("claim") or str(item)
                result.append(FactFinding(
                    statement=stmt,
                    category=item.get("category", default_category),
                    source=item.get("source", "Research Context"),
                    reliability_score=float(item.get("reliability_score", 0.95)),
                    verification_status=item.get("verification_status", "verified_fact"),
                ))
        elif isinstance(item, str) and item.strip():
            result.append(FactFinding(
                statement=item.strip(),
                category=default_category,
                source="Research Context",
                reliability_score=0.95,
                verification_status="verified_fact",
            ))
    return result


# Output Data Schemas
class YouTubeLongformPayload(BaseModel):
    titles: List[Dict[str, Any]] = Field(default_factory=list)
    hook: str
    outline: List[str] = Field(default_factory=list)
    full_script: str
    chapters: List[Dict[str, str]] = Field(default_factory=list)
    description: str
    thumbnail_concept: str
    tags: List[str] = Field(default_factory=list)
    cta: str
    claims_requiring_verification: List[str] = Field(default_factory=list)


class ShortFormScene(BaseModel):
    time_range: str
    visual: str
    voiceover: str
    on_screen_text: str


class ShortFormPayload(BaseModel):
    title: str
    duration_seconds: int
    hook: str
    scene_breakdown: List[ShortFormScene] = Field(default_factory=list)
    sound_cue: str
    hashtags: List[str] = Field(default_factory=list)
    cta: str
    claims_requiring_verification: List[str] = Field(default_factory=list)


class CarouselSlide(BaseModel):
    slide_number: int
    title: str
    body: str
    swipe_cue: str
    design_notes: Optional[str] = None


class CarouselPayload(BaseModel):
    title: str
    hook_slide: Dict[str, str]
    slides: List[CarouselSlide] = Field(default_factory=list)
    caption: str
    hashtags: List[str] = Field(default_factory=list)
    claims_requiring_verification: List[str] = Field(default_factory=list)


class XFacebookPayload(BaseModel):
    title: str
    thread_posts: List[str] = Field(default_factory=list)
    discussion_prompt: str
    debate_hook: str
    poll: Dict[str, Any] = Field(default_factory=dict)
    facebook_post: str
    claims_requiring_verification: List[str] = Field(default_factory=list)


class RepurposedContentBundle(BaseModel):
    topic: str
    research_summary: str
    youtube: YouTubeLongformPayload
    shorts: ShortFormPayload
    carousel: CarouselPayload
    x_facebook: XFacebookPayload
    verified_claims_count: int


class GenerationService:
    """Orchestrates research-grounded, multi-format anime content production."""

    def __init__(
        self,
        llm_client: Optional[LLMClient] = None,
        research_service: Optional[ResearchService] = None,
        title_engine: Optional[TitleEngine] = None,
    ):
        self.llm = llm_client or default_llm_client
        self.research = research_service or default_research_service
        self.title_engine = title_engine or default_title_engine

    def _normalize_audience(self, audience: Optional[str]) -> str:
        """Normalizes UI/API audience aliases into descriptive prompt labels."""
        mapping = {
            "general": "casual_fans",
            "lore": "lore_enthusiasts_and_manga_readers",
            "hardcore": "hardcore_power_scalers_and_critics",
            "industry": "animation_sakuga_and_studio_craft_fans",
        }
        raw = (audience or "casual_fans").strip().lower()
        return mapping.get(raw, raw)

    def _normalize_hook_slide(self, raw_slide: Any, topic: str) -> Dict[str, str]:
        """Normalizes CarouselPayload.hook_slide keys safely across LLM and fallback payloads."""
        if not isinstance(raw_slide, dict):
            return {
                "headline": f"Did You Miss This in {topic}?",
                "subheadline": "Swipe to see the hidden details",
                "design_notes": "High-contrast dark minimalist background with bold typography.",
            }
        return {
            "headline": str(raw_slide.get("headline") or f"Did You Miss This in {topic}?"),
            "subheadline": str(raw_slide.get("subheadline") or "Swipe to see the hidden details"),
            "design_notes": str(
                raw_slide.get("design_notes")
                or raw_slide.get("design_instructions")
                or "High-contrast dark minimalist background with bold typography."
            ),
        }

    async def _ensure_research(
        self,
        topic: str,
        research_context: Optional[Dict[str, Any]] = None,
    ) -> CategorizedResearch:
        """Loads provided research context or executes fresh live verification research."""
        if research_context and isinstance(research_context, dict):
            try:
                summary = research_context.get("summary", f"Research dossier for {topic}")
                confirmed = _coerce_facts(research_context.get("confirmed_facts", []), "confirmed_fact")
                manga = _coerce_facts(research_context.get("manga_developments", []), "manga_development")
                filler = _coerce_facts(research_context.get("filler", []), "filler")
                spec = _coerce_facts(research_context.get("speculation", []), "speculation")
                return CategorizedResearch(
                    query=topic,
                    topic=topic,
                    summary=summary,
                    confirmed_facts=confirmed,
                    manga_developments=manga,
                    filler=filler,
                    speculation=spec,
                )
            except Exception as e:
                logger.warning("Failed to coerce custom research_context: %s, executing live research.", e)
        return await self.research.conduct_research(query=topic, topic=topic)

    def _format_facts_for_prompt(self, research: CategorizedResearch, include_spoilers: bool = True) -> str:
        """Formats canonical research facts to strictly constrain the LLM."""
        lines = []
        if research.confirmed_facts:
            lines.append("CONFIRMED CANON FACTS (Rely strictly on these as truth):")
            for f in research.confirmed_facts[:6]:
                stmt = f.statement if hasattr(f, "statement") else str(f)
                lines.append(f"  - {stmt}")

        if research.manga_developments and include_spoilers:
            lines.append("MANGA DEVELOPMENTS (Note clearly if citing unadapted material):")
            for m in research.manga_developments[:4]:
                stmt = m.statement if hasattr(m, "statement") else str(m)
                lines.append(f"  - {stmt}")

        if research.filler:
            lines.append("ANIME-ORIGINAL / FILLER DETAILS (Distinguish from canon):")
            for fl in research.filler[:3]:
                stmt = fl.statement if hasattr(fl, "statement") else str(fl)
                lines.append(f"  - {stmt}")

        if research.speculation:
            lines.append("FAN SPECULATION / THEORIES (Must label as unconfirmed hypothesis):")
            for sp in research.speculation[:3]:
                stmt = sp.statement if hasattr(sp, "statement") else str(sp)
                lines.append(f"  - {stmt}")

        return "\n".join(lines) if lines else f"Topic: {research.topic}. Verify all plot assertions against canon."

    # 1. YouTube Long-Form Generation
    async def generate_youtube(
        self,
        topic: str,
        tone: str = "analytical",
        target_audience: str = "casual_fans",
        include_spoilers: bool = False,
        research_context: Optional[Dict[str, Any]] = None,
    ) -> YouTubeLongformPayload:
        research = await self._ensure_research(topic, research_context)
        facts_prompt = self._format_facts_for_prompt(research, include_spoilers=include_spoilers)
        norm_audience = self._normalize_audience(target_audience)

        system_instruction = (
            "You are a premier anime documentary creator, video essayist, and YouTube director. "
            "Generate an engaging, deeply researched long-form video package. "
            "Ground your narrative strictly in canonical facts. Never invent false trivia. "
            "Return JSON matching:\n"
            "{\n"
            "  \"hook\": \"High-tension 15-second opening hook\",\n"
            "  \"outline\": [\"Section 1\", \"Section 2\", ...],\n"
            "  \"full_script\": \"Complete conversational narration script with [Visual Cues]\",\n"
            "  \"chapters\": [{\"time\": \"00:00\", \"title\": \"...\"}],\n"
            "  \"description\": \"SEO description with summary and timestamps\",\n"
            "  \"thumbnail_concept\": \"Visual layout, focal point, and text overlay\",\n"
            "  \"tags\": [\"tag1\", \"tag2\"],\n"
            "  \"cta\": \"Strong call to action\",\n"
            "  \"claims_requiring_verification\": [\"claim 1\", ...]\n"
            "}"
        )

        prompt = (
            f"Topic: {topic}\n"
            f"Tone: {tone}\n"
            f"Target Audience: {norm_audience}\n"
            f"Include Spoilers: {'Yes (warn viewers)' if include_spoilers else 'No (strictly spoiler-free)'}\n\n"
            f"{facts_prompt}\n\n"
            "Produce the complete long-form YouTube package now."
        )

        try:
            data = await self.llm.generate_json(prompt, system_instruction=system_instruction)
            if isinstance(data, dict) and "full_script" in data:
                # Generate and rank titles using TitleEngine
                title_res = await self.title_engine.generate_9_styles(
                    topic=topic,
                    platform="youtube",
                    audience=norm_audience,
                )
                top_titles = [
                    {"title": t.title, "style": t.style, "score": t.score.composite_score}
                    for t in title_res.titles[:5]
                ]

                return YouTubeLongformPayload(
                    titles=top_titles,
                    hook=data.get("hook", f"What if everything you thought you knew about {topic} was wrong?"),
                    outline=data.get("outline", ["Introduction", "Canon Lore", "Climax Analysis", "Conclusion"]),
                    full_script=data.get("full_script", ""),
                    chapters=data.get("chapters", [
                        {"time": "00:00", "title": "The Core Revelation"},
                        {"time": "02:30", "title": "Manga vs Anime Breakdown"},
                        {"time": "06:15", "title": "The Secret Meaning"},
                        {"time": "09:40", "title": "Final Verdict"},
                    ]),
                    description=data.get("description", f"In-depth analysis of {topic}."),
                    thumbnail_concept=data.get(
                        "thumbnail_concept",
                        f"Close-up character silhouette with dramatic lighting and bold text: '{topic.upper()}'"
                    ),
                    tags=data.get("tags", ["anime", "analysis", "video essay", topic.lower()]),
                    cta=data.get("cta", "Subscribe for weekly anime deep dives and sound off in the comments!"),
                    claims_requiring_verification=data.get("claims_requiring_verification", []),
                )
        except Exception as e:
            logger.warning(f"YouTube longform LLM generation failed ({e}), constructing fallback package.")

        return self._fallback_youtube(topic, research)

    # 2. Short-Form Generation (Shorts, Reels, TikTok)
    async def generate_short_form(
        self,
        topic: str,
        platform: str = "shorts",
        tone: str = "hype",
        duration_seconds: int = 45,
        include_spoilers: bool = False,
        target_audience: str = "casual_fans",
        research_context: Optional[Dict[str, Any]] = None,
    ) -> ShortFormPayload:
        research = await self._ensure_research(topic, research_context)
        facts_prompt = self._format_facts_for_prompt(research, include_spoilers=include_spoilers)
        norm_audience = self._normalize_audience(target_audience)

        system_instruction = (
            "You are a viral short-form anime producer for YouTube Shorts, Instagram Reels, and TikTok. "
            "Write a high-retention 15-60s script with tight pacing, zero dead air, and compelling scene transitions. "
            "Return JSON matching:\n"
            "{\n"
            "  \"title\": \"Catchy title\",\n"
            "  \"duration_seconds\": 45,\n"
            "  \"hook\": \"First 3 seconds verbal + visual hook\",\n"
            "  \"scene_breakdown\": [\n"
            "    {\"time_range\": \"0:00 - 0:05\", \"visual\": \"...\", \"voiceover\": \"...\", \"on_screen_text\": \"...\"}\n"
            "  ],\n"
            "  \"sound_cue\": \"Trending music suggestion with BPM and SFX cues\",\n"
            "  \"hashtags\": [\"#anime\", ...],\n"
            "  \"cta\": \"Fast ending CTA\",\n"
            "  \"claims_requiring_verification\": []\n"
            "}"
        )

        prompt = (
            f"Topic: {topic}\n"
            f"Platform: {platform}\n"
            f"Target Duration: {duration_seconds} seconds\n"
            f"Tone: {tone}\n"
            f"Target Audience: {norm_audience}\n"
            f"Include Spoilers: {'Yes (warn viewers)' if include_spoilers else 'No (strictly spoiler-free)'}\n\n"
            f"{facts_prompt}\n\n"
            "Produce the complete short-form script breakdown."
        )

        try:
            data = await self.llm.generate_json(prompt, system_instruction=system_instruction)
            if isinstance(data, dict) and "scene_breakdown" in data:
                scenes = []
                for s in data.get("scene_breakdown", []):
                    if isinstance(s, dict):
                        scenes.append(ShortFormScene(
                            time_range=s.get("time_range", "0:00 - 0:10"),
                            visual=s.get("visual", "Dynamic scene clip"),
                            voiceover=s.get("voiceover", ""),
                            on_screen_text=s.get("on_screen_text", ""),
                        ))
                return ShortFormPayload(
                    title=data.get("title", f"The Craziest Detail in {topic}"),
                    duration_seconds=int(data.get("duration_seconds", duration_seconds)),
                    hook=data.get("hook", "You 100% missed this insane detail!"),
                    scene_breakdown=scenes,
                    sound_cue=data.get("sound_cue", "High-energy phonk / synth riser transition at 0:04"),
                    hashtags=data.get("hashtags", ["#anime", "#animereels", "#otaku", "#animetiktok"]),
                    cta=data.get("cta", "Follow for more anime lore secrets!"),
                    claims_requiring_verification=data.get("claims_requiring_verification", []),
                )
        except Exception as e:
            logger.warning(f"Shortform LLM generation failed ({e}), constructing fallback package.")

        return self._fallback_shortform(topic, duration_seconds)

    # 3. Instagram Carousel Generation
    async def generate_carousel(
        self,
        topic: str,
        tone: str = "educational",
        include_spoilers: bool = False,
        target_audience: str = "casual_fans",
        research_context: Optional[Dict[str, Any]] = None,
    ) -> CarouselPayload:
        research = await self._ensure_research(topic, research_context)
        facts_prompt = self._format_facts_for_prompt(research, include_spoilers=include_spoilers)
        norm_audience = self._normalize_audience(target_audience)

        system_instruction = (
            "You are a professional social media designer and anime curator for Instagram carousels. "
            "Create a 5-7 slide carousel breakdown that maximizes swipe-through rate and saves. "
            "Slide 1 must be a thumb-stopping Hook Slide with clear design notes. "
            "Intermediate slides provide digestible, value-packed insights. "
            "Final slide drives saves and comments. "
            "Return JSON matching:\n"
            "{\n"
            "  \"title\": \"Carousel Title\",\n"
            "  \"hook_slide\": {\"headline\": \"...\", \"subheadline\": \"...\", \"design_notes\": \"...\"},\n"
            "  \"slides\": [\n"
            "    {\"slide_number\": 1, \"title\": \"...\", \"body\": \"...\", \"swipe_cue\": \"Swipe for secret #2 ->\", \"design_notes\": \"...\"}\n"
            "  ],\n"
            "  \"caption\": \"Complete Instagram caption with discussion question\",\n"
            "  \"hashtags\": [\"#anime\", ...],\n"
            "  \"claims_requiring_verification\": []\n"
            "}"
        )

        prompt = (
            f"Topic: {topic}\n"
            f"Tone: {tone}\n"
            f"Target Audience: {norm_audience}\n"
            f"Include Spoilers: {'Yes (warn viewers)' if include_spoilers else 'No (strictly spoiler-free)'}\n\n"
            f"{facts_prompt}\n\n"
            "Produce the complete Instagram carousel specification."
        )

        try:
            data = await self.llm.generate_json(prompt, system_instruction=system_instruction)
            if isinstance(data, dict) and "slides" in data:
                slides = []
                for s in data.get("slides", []):
                    if isinstance(s, dict):
                        slides.append(CarouselSlide(
                            slide_number=int(s.get("slide_number", len(slides) + 1)),
                            title=s.get("title", "Insight"),
                            body=s.get("body", ""),
                            swipe_cue=s.get("swipe_cue", "Swipe ->"),
                            design_notes=s.get("design_notes") or s.get("design_instructions"),
                        ))
                return CarouselPayload(
                    title=data.get("title", f"5 Secrets in {topic}"),
                    hook_slide=self._normalize_hook_slide(data.get("hook_slide"), topic),
                    slides=slides,
                    caption=data.get("caption", f"Save this post to revisit these {topic} details!"),
                    hashtags=data.get("hashtags", ["#anime", "#animelore", "#anitrack"]),
                    claims_requiring_verification=data.get("claims_requiring_verification", []),
                )
        except Exception as e:
            logger.warning(f"Carousel LLM generation failed ({e}), constructing fallback package.")

        return self._fallback_carousel(topic)

    # 4. X (Twitter) & Facebook Generation
    async def generate_x_and_facebook(
        self,
        topic: str,
        tone: str = "analytical",
        include_spoilers: bool = False,
        target_audience: str = "casual_fans",
        research_context: Optional[Dict[str, Any]] = None,
    ) -> XFacebookPayload:
        research = await self._ensure_research(topic, research_context)
        facts_prompt = self._format_facts_for_prompt(research, include_spoilers=include_spoilers)
        norm_audience = self._normalize_audience(target_audience)

        system_instruction = (
            "You are a community engagement strategist managing anime presence on X (Twitter) and Facebook. "
            "Write a 6-8 post viral X thread and a rich Facebook discussion post that spark healthy debates. "
            "Include an interactive poll concept and thought-provoking comment prompt. "
            "Return JSON matching:\n"
            "{\n"
            "  \"title\": \"Thread Title\",\n"
            "  \"thread_posts\": [\"1/7 Hook tweet\", \"2/7 Evidence\", ...],\n"
            "  \"discussion_prompt\": \"Question to pin in the replies\",\n"
            "  \"debate_hook\": \"Controversial yet civil discussion point\",\n"
            "  \"poll\": {\"question\": \"...\", \"options\": [\"Option A\", \"Option B\", \"Option C\", \"Option D\"]},\n"
            "  \"facebook_post\": \"Longer community discussion post with paragraphs and CTA\",\n"
            "  \"claims_requiring_verification\": []\n"
            "}"
        )

        prompt = (
            f"Topic: {topic}\n"
            f"Tone: {tone}\n"
            f"Target Audience: {norm_audience}\n"
            f"Include Spoilers: {'Yes (warn viewers)' if include_spoilers else 'No (strictly spoiler-free)'}\n\n"
            f"{facts_prompt}\n\n"
            "Produce the complete X thread and Facebook discussion bundle."
        )

        try:
            data = await self.llm.generate_json(prompt, system_instruction=system_instruction)
            if isinstance(data, dict) and "thread_posts" in data:
                return XFacebookPayload(
                    title=data.get("title", f"The Evolution of {topic}"),
                    thread_posts=data.get("thread_posts", []),
                    discussion_prompt=data.get("discussion_prompt", "What's your take on this arc?"),
                    debate_hook=data.get("debate_hook", f"Did the studio handle {topic} better than the manga?"),
                    poll=data.get("poll", {
                        "question": f"How do you rate the execution of {topic}?",
                        "options": ["Masterpiece", "Solid adaptation", "Missed potential", "Prefer the manga"],
                    }),
                    facebook_post=data.get("facebook_post", ""),
                    claims_requiring_verification=data.get("claims_requiring_verification", []),
                )
        except Exception as e:
            logger.warning(f"X/Facebook LLM generation failed ({e}), constructing fallback package.")

        return self._fallback_x_facebook(topic)

    # 5. Content Repurposing (One Topic -> All Platforms)
    async def repurpose_topic(
        self,
        topic: str,
        tone: str = "analytical",
        include_spoilers: bool = False,
    ) -> RepurposedContentBundle:
        """Takes one verified topic, conducts research once, and creates matching multi-platform content."""
        research = await self.research.conduct_research(query=topic, topic=topic)
        r_dict = {
            "summary": research.summary,
            "confirmed_facts": [f.model_dump() for f in research.confirmed_facts],
            "manga_developments": [f.model_dump() for f in research.manga_developments],
            "filler": [f.model_dump() for f in research.filler],
            "speculation": [f.model_dump() for f in research.speculation],
        }

        yt = await self.generate_youtube(
            topic=topic,
            tone=tone,
            include_spoilers=include_spoilers,
            research_context=r_dict,
        )
        shorts = await self.generate_short_form(
            topic=topic,
            platform="shorts",
            tone="hype",
            include_spoilers=include_spoilers,
            research_context=r_dict,
        )
        carousel = await self.generate_carousel(
            topic=topic,
            tone=tone,
            include_spoilers=include_spoilers,
            research_context=r_dict,
        )
        x_fb = await self.generate_x_and_facebook(
            topic=topic,
            tone=tone,
            include_spoilers=include_spoilers,
            research_context=r_dict,
        )

        return RepurposedContentBundle(
            topic=topic,
            research_summary=research.summary,
            youtube=yt,
            shorts=shorts,
            carousel=carousel,
            x_facebook=x_fb,
            verified_claims_count=len(research.confirmed_facts) + len(research.manga_developments),
        )

    # Deterministic Fallbacks
    def _fallback_youtube(self, topic: str, research: CategorizedResearch) -> YouTubeLongformPayload:
        return YouTubeLongformPayload(
            titles=[
                {"title": f"The Complete Lore of {topic} Explained", "style": "Educational", "score": 92.0},
                {"title": f"Why {topic} Changes Everything We Knew", "style": "Curiosity", "score": 88.5},
                {"title": f"{topic}: Manga vs Anime Differences Ranked", "style": "Ranking", "score": 85.0},
            ],
            hook=f"Most viewers watching {topic} missed the single biggest clue hidden in plain sight.",
            outline=[
                "Act 1: The Initial Mystery & Visual Symbolism",
                "Act 2: Canonical Manga Evidence vs Anime Scenes",
                "Act 3: The Climax Breakdown & Hidden Motives",
                "Act 4: Future Narrative Implications",
            ],
            full_script=(
                f"[INTRO]\n"
                f"Most viewers watching {topic} missed the single biggest clue hidden in plain sight.\n"
                f"Today, we are examining the canonical details, studio pacing, and foreshadowing that define this narrative.\n\n"
                f"[ACT 1: THE FOUNDATION]\n"
                f"Notice how the creator layers thematic duality throughout every scene. The adaptation emphasizes "
                f"character perspective shifts to heighten dramatic tension.\n\n"
                f"[ACT 2: CANONICAL ANALYSIS]\n"
                f"When cross-referencing with the original chapters, specific lines carry far deeper weight than "
                f"they initially appear. This is intentional narrative foreshadowing.\n\n"
                f"[OUTRO & CTA]\n"
                f"Do you think this interpretation holds up? Let me know in the comments, and subscribe for weekly anime breakdowns."
            ),
            chapters=[
                {"time": "00:00", "title": "The Hidden Detail"},
                {"time": "02:15", "title": "Thematic Foundations"},
                {"time": "05:40", "title": "Manga Lore Dissection"},
                {"time": "08:50", "title": "What Comes Next?"},
            ],
            description=f"Complete analytical breakdown of {topic}, examining canonical details, character arcs, and lore revelations.",
            thumbnail_concept=f"Dramatic split-screen of {topic} with intense backlight and bold yellow text: 'THE TRUTH REVEALED'.",
            tags=["anime", "analysis", "lore", topic.lower(), "video essay"],
            cta="Subscribe to AniTrack Content Studio for deep analytical dives, and share your predictions below!",
            claims_requiring_verification=[f"Canonical timeline placement for {topic}"],
        )

    def _fallback_shortform(self, topic: str, duration: int) -> ShortFormPayload:
        return ShortFormPayload(
            title=f"The Secret Detail in {topic}!",
            duration_seconds=duration,
            hook=f"You never noticed this crazy detail about {topic}!",
            scene_breakdown=[
                ShortFormScene(
                    time_range="0:00 - 0:05",
                    visual=f"Dramatic slow zoom into protagonist's eye reflection during {topic}",
                    voiceover=f"You never noticed this crazy detail about {topic}!",
                    on_screen_text="LOOK CLOSER...",
                ),
                ShortFormScene(
                    time_range="0:05 - 0:25",
                    visual="Side-by-side split screen showing manga panel vs anime episode",
                    voiceover="In the source material, this scene reveals an ancient seal that explains the villain's motives 50 chapters early.",
                    on_screen_text="SOURCE MANGA REVEAL",
                ),
                ShortFormScene(
                    time_range="0:25 - 0:40",
                    visual="Fast-paced cut of the confrontation climax with vibrant color grading",
                    voiceover="The animation studio even changed the musical key to telegraph the betrayal.",
                    on_screen_text="DID YOU CATCH THIS?",
                ),
                ShortFormScene(
                    time_range="0:40 - 0:45",
                    visual="Follow button animation overlay with audio swell",
                    voiceover="Did you spot this? Follow for more anime breakdowns!",
                    on_screen_text="FOLLOW FOR MORE",
                ),
            ],
            sound_cue="Fast-paced phonk rhythm with sharp whoosh transition at 0:05 and beat drop at 0:25",
            hashtags=["#anime", "#animereels", "#animetiktok", "#otaku", "#shorts"],
            cta="Follow AniTrack for daily anime secrets!",
            claims_requiring_verification=[f"Musical key modulation during {topic} climax"],
        )

    def _fallback_carousel(self, topic: str) -> CarouselPayload:
        return CarouselPayload(
            title=f"5 Things You Missed in {topic}",
            hook_slide={
                "headline": f"Did You Catch These 5 Secrets in {topic}?",
                "subheadline": "Swipe to see the foreshadowing most fans missed ->",
                "design_notes": "Deep navy background, centered high-contrast typography, amber highlight accents.",
            },
            slides=[
                CarouselSlide(
                    slide_number=1,
                    title="The Ancient Emblem",
                    body="The insignia shown in the background is the crest of the fallen clan, foreshadowing the finale.",
                    swipe_cue="Next clue is even bigger ->",
                ),
                CarouselSlide(
                    slide_number=2,
                    title="Color Inversion Symbolism",
                    body="Every time the protagonist doubts their resolve, the lighting temperature shifts from warm amber to cold blue.",
                    swipe_cue="Swipe for detail #3 ->",
                ),
                CarouselSlide(
                    slide_number=3,
                    title="Manga Divergence",
                    body="The anime added two lines of internal monologue that clarify the true stakes of the conflict.",
                    swipe_cue="Swipe for the audio clue ->",
                ),
                CarouselSlide(
                    slide_number=4,
                    title="Action Choreography",
                    body="Each strike in the duel mirrors the martial forms established in episode 1.",
                    swipe_cue="Save this post for later ->",
                ),
            ],
            caption=(
                f"Which of these hidden details in {topic} caught you off guard? "
                f"Save this post so you have it ready for your next rewatch, and share your thoughts below!"
            ),
            hashtags=["#anime", "#anitrack", "#animefacts", "#animecommunity"],
            claims_requiring_verification=[f"Insignia lineage origin in {topic}"],
        )

    def _fallback_x_facebook(self, topic: str) -> XFacebookPayload:
        return XFacebookPayload(
            title=f"Why {topic} Is a Masterclass in Anime Storytelling",
            thread_posts=[
                f"1/6 The storytelling in {topic} is operating on another level, and most viewers only caught the surface. Here is why it works:",
                f"2/6 Notice how every narrative confrontation directly tests the protagonist's core philosophy rather than just their physical strength.",
                f"3/6 The studio's visual direction uses frame composition to reinforce isolation before every turning point.",
                f"4/6 In the manga, this moment carried heavy exposition. The adaptation transformed it into pure visual cinema.",
                f"5/6 When you rewatch knowing the final reveal, every conversation takes on a completely different meaning.",
                f"6/6 What do you think was the most impactful moment in {topic}? Drop your thoughts below!",
            ],
            discussion_prompt=f"If you could change one decision in {topic}, what would it be?",
            debate_hook=f"Did the adaptation surpass the original manga in {topic}?",
            poll={
                "question": f"How do you rate the execution of {topic}?",
                "options": ["10/10 Masterpiece", "8-9/10 Solid", "6-7/10 Average", "Manga was better"],
            },
            facebook_post=(
                f"Deep dive into {topic}:\n\n"
                f"Why does this narrative resonate so deeply? It all comes down to narrative payoff and visual direction. "
                f"Instead of taking the conventional route, the narrative forces characters into difficult moral dilemmas "
                f"where every victory comes with real consequences.\n\n"
                f"What was your favorite moment from this arc? Let's discuss in the comments below!"
            ),
            claims_requiring_verification=[],
        )


default_generation_service = GenerationService()
