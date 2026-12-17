import json
import logging
from typing import Any, Dict, List, Optional, Tuple
from fastapi import HTTPException, status
from sqlalchemy import asc, desc, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.cache import cache_service
from app.core.time_utils import utc_now
from app.db.query_utils import bulk_reorder_column
from app.services.sync_version_service import SyncVersionService
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeGenre
from app.models.goblin import (
    GoblinConspiracyCase,
    GoblinConspiracyScore,
    GoblinConspiracyStory,
    GoblinListEntry,
    GoblinListSection,
    GoblinListTab,
    GoblinStoryVote,
)
from app.models.user import User
from app.schemas.goblin import (
    GoblinAdminOverviewResponse,
    GoblinAutoCurateRequest,
    GoblinConspiracyCaseCreate,
    GoblinConspiracyCaseItem,
    GoblinConspiracyCaseUpdate,
    GoblinConspiracyPublicResponse,
    GoblinConspiracyScoreResult,
    GoblinConspiracyScoreSubmit,
    GoblinConspiracyStoryCreate,
    GoblinConspiracyStoryItem,
    GoblinConspiracyStoryUpdate,
    GoblinListEntryCreate,
    GoblinListEntryItem,
    GoblinListEntryUpdate,
    GoblinListPublicResponse,
    GoblinListSectionCreate,
    GoblinListSectionItem,
    GoblinListSectionUpdate,
    GoblinListTabCreate,
    GoblinListTabItem,
    GoblinListTabUpdate,
    GoblinPersonalStats,
    GoblinPuzzleLink,
    GoblinPuzzleNode,
    GoblinReorderRequest,
    GoblinStoryVoteRequest,
    GoblinStoryVoteResult,
)

logger = logging.getLogger("anitrack.goblin")

_SEED_META_KEY = "sync_meta:goblin_conspiracy_seeded"
_V2_STARTER_REFRESH_KEY = "sync_meta:goblin_clues_v2"

GOBLIN_FLAG_KEYS: Tuple[str, ...] = (
    "page_goblin_list_enabled",
    "goblin_list_hero_enabled",
    "goblin_list_weekly_picks_enabled",
    "goblin_list_hidden_gems_enabled",
    "goblin_list_archives_enabled",
    "page_goblin_conspiracy_enabled",
    "goblin_conspiracy_game_enabled",
    "goblin_conspiracy_daily_challenge_enabled",
    "goblin_conspiracy_stories_enabled",
    "goblin_conspiracy_reactions_enabled",
)

_HIDDEN_GEM_CATEGORIES = frozenset({"hidden_gem", "chaos_pick"})
_WEEKLY_PICK_CATEGORIES = frozenset({"weekly_pick", "binge_trap", "zero_filler"})

_STARTER_CASES: List[Dict[str, Any]] = [
    {
        "slug": "season-2-budget-heist",
        "legacy_title": "The Vanishing Season 2 Budget",
        "case_number": "MYSTERY-01",
        "title": "Where Did the Snack Money Go?",
        "codename": "SNACK_CAPER",
        "category": "budget_heist",
        "briefing": (
            "Two sneaky goblins spent all the anime prize coins before the final battle! "
            "Connect each Goblin to their silly Trick, then link the Trick to where it happened."
        ),
        "confession_epilogue": (
            "Caught munching behind the snack cart! Snib bought 100 bowls of spicy noodles for the "
            "Opening Song crew, while Grik copied the same dust cloud 10 times so he could nap!"
        ),
        "difficulty": "recruit",
        "time_limit_seconds": 90,
        "is_daily": True,
        "priority": 1,
        "nodes": [
            {"id": "op_snib", "column": 0, "label": "Snib the Snack Goblin", "sublabel": "Hands always smell like soy sauce", "tag": "WHO"},
            {"id": "op_grik", "column": 0, "label": "Grik the Sleepy Artist", "sublabel": "Always hiding a tiny pillow", "tag": "WHO"},
            {"id": "ev_ramen", "column": 1, "label": "100-Bowl Noodle Bill", "sublabel": "Giant spicy noodle delivery at midnight", "tag": "TRICK"},
            {"id": "ev_zoom", "column": 1, "label": "Copied Dust Cloud USB", "sublabel": "Used the same drawing over and over", "tag": "TRICK"},
            {"id": "tg_op", "column": 2, "label": "Fancy Opening Song", "sublabel": "Super sparkly lights and happy crew", "tag": "SPOT"},
            {"id": "tg_finale", "column": 2, "label": "Episode 12 Big Fight", "sublabel": "Turned into stick-figure slow motion!", "tag": "SPOT"},
        ],
        "links": [
            {"from_id": "op_snib", "to_id": "ev_ramen"},
            {"from_id": "ev_ramen", "to_id": "tg_op"},
            {"from_id": "op_grik", "to_id": "ev_zoom"},
            {"from_id": "ev_zoom", "to_id": "tg_finale"},
        ],
        "distractor_hints": [
            "Snib only cares about food — he never touches USB drives!",
            "All those noodles fed the Opening Song crew so they drew super fast!",
            "Grik's copied dust cloud went straight into the Episode 12 fight.",
        ],
    },
    {
        "slug": "cliffhanger-syndicate",
        "legacy_title": "Operation Episode 11 Cliffhanger",
        "case_number": "MYSTERY-02",
        "title": "Why Episodes End Too Soon!",
        "codename": "PAUSE_PRANK",
        "category": "cliffhanger_syndicate",
        "briefing": (
            "Oh no! Every time the hero is about to win, the screen freezes! "
            "Match each Prank Goblin to the gadget they used and what broke on screen."
        ),
        "confession_epilogue": (
            "Mystery solved! Vex snipped the film with toy scissors, Mook slammed one loud piano key, "
            "and Tarn hid next week's episode under a 7-day calendar lock!"
        ),
        "difficulty": "agent",
        "time_limit_seconds": 90,
        "is_daily": False,
        "priority": 2,
        "nodes": [
            {"id": "op_vex", "column": 0, "label": "Vex the Snip Goblin", "sublabel": "Runs around giggling with scissors", "tag": "WHO"},
            {"id": "op_mook", "column": 0, "label": "Mook the Piano Goblin", "sublabel": "Only knows one super dramatic note", "tag": "WHO"},
            {"id": "op_tarn", "column": 0, "label": "Tarn the Clock Goblin", "sublabel": "Hides calendars inside treasure chests", "tag": "WHO"},
            {"id": "ev_cut", "column": 1, "label": "Giant Red Toy Scissors", "sublabel": "Snipped the show right at minute 22", "tag": "TRICK"},
            {"id": "ev_piano", "column": 1, "label": "Booming Piano Pedal", "sublabel": "Plays DUN-DUN-DUUUN at the door", "tag": "TRICK"},
            {"id": "ev_calendar", "column": 1, "label": "7-Day Wait Sticker", "sublabel": "Slapped 'See You Next Week' on top", "tag": "TRICK"},
            {"id": "tg_door", "column": 2, "label": "Frozen Hero Screen", "sublabel": "Pauses mid-jump before the secret reveal", "tag": "SPOT"},
            {"id": "tg_ed", "column": 2, "label": "Surprise Ending Song", "sublabel": "Credits start rolling 30 seconds early", "tag": "SPOT"},
            {"id": "tg_feed", "column": 2, "label": "Fans Guessing All Week", "sublabel": "Hundreds of wild fan theories posted", "tag": "SPOT"},
        ],
        "links": [
            {"from_id": "op_vex", "to_id": "ev_cut"},
            {"from_id": "ev_cut", "to_id": "tg_door"},
            {"from_id": "op_mook", "to_id": "ev_piano"},
            {"from_id": "ev_piano", "to_id": "tg_ed"},
            {"from_id": "op_tarn", "to_id": "ev_calendar"},
            {"from_id": "ev_calendar", "to_id": "tg_feed"},
        ],
        "distractor_hints": [
            "Vex loves his Red Scissors — and scissors freeze the Hero Screen!",
            "Mook's loud Piano Pedal triggers the early Ending Song.",
            "Tarn's 7-Day Wait Sticker makes fans guess all week long!",
        ],
    },
    {
        "slug": "op-spoiler-cabal",
        "legacy_title": "The Opening Credits Spoiler Cabal",
        "case_number": "MYSTERY-03",
        "title": "Who Put Spoilers in the Intro?",
        "codename": "INTRO_LEAK",
        "category": "spoiler_ring",
        "briefing": (
            "Oops! The intro song accidentally gave away the secret villain AND the hero's cool power-up "
            "before Episode 1 even started! Trace who leaked each clue."
        ),
        "confession_epilogue": (
            "Blip thought a dark purple shadow would fool everyone, Zog saved a picture of the snow fight, "
            "and Kreb literally wrote the spoiler inside the song lyrics!"
        ),
        "difficulty": "agent",
        "time_limit_seconds": 85,
        "is_daily": False,
        "priority": 3,
        "nodes": [
            {"id": "op_blip", "column": 0, "label": "Blip the Shadow Artist", "sublabel": "Thinks purple shadows hide everything", "tag": "WHO"},
            {"id": "op_zog", "column": 0, "label": "Zog the Clumsy Helper", "sublabel": "Saves files named FINAL_v99_REAL", "tag": "WHO"},
            {"id": "op_kreb", "column": 0, "label": "Kreb the Rhyme Goblin", "sublabel": "Puts story secrets into catchy songs", "tag": "WHO"},
            {"id": "ev_shadow", "column": 1, "label": "Glowing Eyes Drawing", "sublabel": "Exact same spiky hair as the teacher", "tag": "TRICK"},
            {"id": "ev_frame", "column": 1, "label": "Sneaky Snow Picture", "sublabel": "Shows the secret golden sword early", "tag": "TRICK"},
            {"id": "ev_sub", "column": 1, "label": "Too-Honest Lyrics Sheet", "sublabel": "Sings 'Watch out for Uncle Bob!'", "tag": "TRICK"},
            {"id": "tg_twist", "column": 2, "label": "Episode 1 Secret Villain", "sublabel": "Kids guessed the twist in 40 seconds", "tag": "SPOT"},
            {"id": "tg_theory", "column": 2, "label": "Pause-Button Detective", "sublabel": "Fans froze the frame to spot the sword", "tag": "SPOT"},
            {"id": "tg_skip", "column": 2, "label": "Mash Skip Intro Button", "sublabel": "Viewers skip ahead to stay surprised!", "tag": "SPOT"},
        ],
        "links": [
            {"from_id": "op_blip", "to_id": "ev_shadow"},
            {"from_id": "ev_shadow", "to_id": "tg_twist"},
            {"from_id": "op_zog", "to_id": "ev_frame"},
            {"from_id": "ev_frame", "to_id": "tg_theory"},
            {"from_id": "op_kreb", "to_id": "ev_sub"},
            {"from_id": "ev_sub", "to_id": "tg_skip"},
        ],
        "distractor_hints": [
            "Blip's Glowing Eyes drawing gave away the Episode 1 Secret Villain!",
            "Zog's Sneaky Snow Picture got spotted by Pause-Button Detectives.",
            "Kreb's Too-Honest Lyrics made everyone mash the Skip Intro button!",
        ],
    },
    {
        "slug": "endless-filler-protocol",
        "legacy_title": "Protocol: Infinite Filler Arc",
        "case_number": "MYSTERY-04",
        "title": "The Surprise Curry Episode Trick!",
        "codename": "CURRY_DETOUR",
        "category": "filler_op",
        "briefing": (
            "Instead of showing the big castle adventure, three silly bonus episodes popped up out of nowhere! "
            "Follow the prank trail from each Goblin to the funny detour."
        ),
        "confession_epilogue": (
            "Caught red-handed with wooden spoons! Nark wrote a giant curry cook-off, Sput lost a talking "
            "parrot in the woods, and Dreg replayed old clouds to stall the castle battle!"
        ),
        "difficulty": "mastermind",
        "time_limit_seconds": 100,
        "is_daily": False,
        "priority": 4,
        "nodes": [
            {"id": "op_nark", "column": 0, "label": "Nark the Hungry Writer", "sublabel": "Carries 19 beach picnic scripts", "tag": "WHO"},
            {"id": "op_sput", "column": 0, "label": "Sput the Stall Goblin", "sublabel": "Needs extra weeks before drawing dragons", "tag": "WHO"},
            {"id": "op_dreg", "column": 0, "label": "Dreg the Rewind Goblin", "sublabel": "Loves pressing repeat on old episodes", "tag": "WHO"},
            {"id": "ev_curry", "column": 1, "label": "Giant Spicy Curry Pot", "sublabel": "22 minutes of cooking instead of fighting", "tag": "TRICK"},
            {"id": "ev_parrot", "column": 1, "label": "Lost Talking Parrot", "sublabel": "Whole episode spent chasing one bird", "tag": "TRICK"},
            {"id": "ev_clip", "column": 1, "label": "Flashback Cloud Tape", "sublabel": "14 minutes of staring at sunny skies", "tag": "TRICK"},
            {"id": "tg_lore", "column": 2, "label": "Silly Golden Spoon", "sublabel": "Silly power-up forgotten next week!", "tag": "SPOT"},
            {"id": "tg_siege", "column": 2, "label": "Delayed Castle Quest", "sublabel": "Big battle pushed back two whole months", "tag": "SPOT"},
            {"id": "tg_guide", "column": 2, "label": "Skip Episode Guide", "sublabel": "Viewers mark bonus episodes on the map", "tag": "SPOT"},
        ],
        "links": [
            {"from_id": "op_nark", "to_id": "ev_curry"},
            {"from_id": "ev_curry", "to_id": "tg_lore"},
            {"from_id": "op_sput", "to_id": "ev_parrot"},
            {"from_id": "ev_parrot", "to_id": "tg_siege"},
            {"from_id": "op_dreg", "to_id": "ev_clip"},
            {"from_id": "ev_clip", "to_id": "tg_guide"},
        ],
        "distractor_hints": [
            "Nark's Giant Spicy Curry Pot invented the Silly Golden Spoon!",
            "Sput used the Lost Talking Parrot to delay the Castle Quest.",
            "Dreg's Flashback Cloud Tape sent viewers to the Skip Episode Guide!",
        ],
    },
]

_STARTER_STORIES: List[Dict[str, Any]] = [
    {
        "issue_number": "GOSSIP-01",
        "legacy_issue_number": "MEMO-01",
        "title": "Why Heroes Always Pause Mid-Jump!",
        "department": "Goblin Trickster Club",
        "clearance_level": "TOP SECRET",
        "summary": "A leaked goblin notebook says heroes must freeze in mid-air right before landing!",
        "body": (
            "Late last night, junior goblins tested letting an episode finish cleanly right after "
            "the hero won. Everyone smiled, went straight to bed on time, and nobody argued!\n\n"
            "The Goblin Boss hated how peaceful that was, so now every big moment flashes white "
            "with one dramatic piano note saying 'Watch Next Week!'"
        ),
        "redacted_secret": "Secret doodle found inside: Episode 12 actually had three pages of flashbacks and a sleepy goblin!",
        "priority": 1,
    },
    {
        "issue_number": "GOSSIP-02",
        "legacy_issue_number": "MEMO-02",
        "title": "The Surprise Beach & Curry Episode Trick",
        "department": "Goblin Snack & Nap Brigade",
        "clearance_level": "CLASSIFIED",
        "summary": "Whenever artists need a weekend nap, the heroes suddenly go on a seaside picnic.",
        "body": (
            "When the cartoon catches up to the comic book, Operation Picnic turns on automatically!\n\n"
            "First, someone drops a lucky charm at the beach. Second, the grumpy rival turns out to "
            "be the best carrot-chopper in town. Third, everyone forgets it happened by Tuesday!"
        ),
        "redacted_secret": "Kids secretly voted the grumpy rival's giant curry bowl their favorite meal of the season.",
        "priority": 2,
    },
    {
        "issue_number": "GOSSIP-03",
        "legacy_issue_number": "MEMO-03",
        "title": "Who Keeps Hiding Clues in Intro Songs?",
        "department": "Goblin Music & Doodle Squad",
        "clearance_level": "LEAKED",
        "summary": "The lead artist genuinely believes dark purple shadows fool everybody.",
        "body": (
            "Note from Lead Artist: 'Don't worry! I painted the secret villain in purple shadow. "
            "Nobody will recognize that exact spiky hair and neon scarf!'\n\n"
            "Reply from Helper Goblin: 'Boss, a 9-year-old paused the intro song and circled the whole plot!'"
        ),
        "redacted_secret": "The intro song spent half its coins just to draw the cape spinning on a windy rooftop.",
        "priority": 3,
    },
    {
        "issue_number": "GOSSIP-04",
        "legacy_issue_number": "MEMO-04",
        "title": "Where Season 2 Scrolls Go to Hide",
        "department": "Goblin Treehouse Vault",
        "clearance_level": "TOP SECRET",
        "summary": "Rumor says Season 2 posters are locked inside Toy Box B4 until fans ask nicely!",
        "body": (
            "Every time a super popular 12-episode show ends with 'See you at the big castle!', "
            "Goblin Keepers hide the Season 2 scroll inside Treehouse Box B4.\n\n"
            "Rumors say Box B4 magically pops open the moment fans start reading the comic book instead!"
        ),
        "redacted_secret": "Fun clue: Cheering for Season 2 every Friday raises the luck meter by +12%!",
        "priority": 4,
    },
]


def _default_week_label() -> str:
    now = utc_now()
    iso_year, iso_week, _ = now.isocalendar()
    return f"{iso_year}-W{iso_week:02d}"


def _parse_json_list(raw: Optional[str]) -> List[Any]:
    if not raw:
        return []
    try:
        parsed = json.loads(raw)
        return parsed if isinstance(parsed, list) else []
    except Exception:
        return []


def _to_case_item(
    case: GoblinConspiracyCase,
    score_row: Optional[GoblinConspiracyScore] = None,
) -> GoblinConspiracyCaseItem:
    raw_nodes = _parse_json_list(case.nodes_json)
    raw_links = _parse_json_list(case.links_json)
    raw_hints = _parse_json_list(case.distractor_hints_json)

    nodes = [GoblinPuzzleNode(**n) for n in raw_nodes if isinstance(n, dict)]
    links = [GoblinPuzzleLink(**l) for l in raw_links if isinstance(l, dict)]
    hints = [str(h) for h in raw_hints if isinstance(h, str) and h.strip()]

    return GoblinConspiracyCaseItem(
        id=case.id,
        slug=case.slug,
        case_number=case.case_number,
        title=case.title,
        codename=case.codename,
        category=case.category,
        briefing=case.briefing,
        confession_epilogue=case.confession_epilogue,
        difficulty=case.difficulty,
        time_limit_seconds=case.time_limit_seconds,
        nodes=nodes,
        links=links,
        distractor_hints=hints,
        is_daily=bool(case.is_daily),
        priority=case.priority,
        is_active=bool(case.is_active),
        viewer_best_score=score_row.best_score if score_row else None,
        viewer_best_time_seconds=score_row.best_time_seconds if score_row else None,
        viewer_max_combo=score_row.max_combo if score_row else None,
        viewer_solves_count=score_row.solves_count if score_row else 0,
        updated_at=case.updated_at,
    )


def _to_story_item(
    story: GoblinConspiracyStory,
    viewer_vote: Optional[str] = None,
) -> GoblinConspiracyStoryItem:
    return GoblinConspiracyStoryItem(
        id=story.id,
        issue_number=story.issue_number,
        title=story.title,
        department=story.department,
        clearance_level=story.clearance_level,
        summary=story.summary,
        body=story.body,
        redacted_secret=story.redacted_secret,
        credible_votes=story.credible_votes,
        tinfoil_votes=story.tinfoil_votes,
        viewer_vote=viewer_vote,
        priority=story.priority,
        is_active=bool(story.is_active),
        updated_at=story.updated_at,
    )


def _to_list_item(
    entry: GoblinListEntry,
    anime: Anime,
    genres: List[str],
) -> GoblinListEntryItem:
    return GoblinListEntryItem(
        id=entry.id,
        section_id=entry.section_id,
        anime_id=entry.anime_id,
        anime_title=anime.title_romaji,
        anime_title_english=anime.title_english,
        anime_cover=anime.cover_image_large or anime.cover_image_medium,
        anime_banner=anime.banner_image,
        anime_format=anime.format,
        anime_episodes=anime.episodes,
        anime_score=anime.avg_score,
        anime_genres=genres,
        week_label=entry.week_label,
        category=entry.category,
        is_hero=bool(entry.is_hero),
        priority=entry.priority,
        goblin_verdict=entry.goblin_verdict,
        chaos_score=entry.chaos_score,
        binge_minutes_estimate=entry.binge_minutes_estimate,
        custom_badge=entry.custom_badge,
        is_active=bool(entry.is_active),
        updated_at=entry.updated_at,
    )


class GoblinService:
    """Domain service managing Goblin List curations, Conspiracy cases/stories, and flags."""

    @staticmethod
    async def get_goblin_flags(db: AsyncSession) -> Dict[str, bool]:
        rows = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key.in_(GOBLIN_FLAG_KEYS))
            )
        ).scalars().all()
        result: Dict[str, bool] = {k: True for k in GOBLIN_FLAG_KEYS}
        for row in rows:
            try:
                parsed = json.loads(row.value_json)
                if isinstance(parsed, bool):
                    result[row.key] = parsed
            except Exception:
                continue
        return result

    @staticmethod
    async def _invalidate_goblin_cache(db: Optional[AsyncSession] = None) -> None:
        try:
            await cache_service.delete_prefix("goblin:")
        except Exception:
            pass
        if db is not None:
            try:
                await SyncVersionService.bump_domains(db, ["catalog"], commit=True)
            except Exception as exc:
                logger.warning("Failed to bump Goblin catalog sync timestamp: %s", exc)

    @staticmethod
    async def ensure_default_seed(db: AsyncSession, *, force: bool = False) -> Tuple[int, int]:
        """Idempotently seed starter Mysteries and Gossip Cards (and refresh untouched v1 defaults)."""
        v2_done = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key == _V2_STARTER_REFRESH_KEY)
            )
        ).scalar_one_or_none()
        if not force:
            seeded = (
                await db.execute(
                    select(SystemSetting).where(SystemSetting.key == _SEED_META_KEY)
                )
            ).scalar_one_or_none()
            if seeded is not None and v2_done is not None:
                return (0, 0)

        created_cases = 0
        existing_cases = {
            c.slug: c
            for c in (await db.execute(select(GoblinConspiracyCase))).scalars().all()
        }
        for item in _STARTER_CASES:
            existing = existing_cases.get(item["slug"])
            if existing is not None:
                # Only upgrade untouched legacy v1 starter cases so admin customizations stay safe
                if v2_done is None and existing.title == item.get("legacy_title"):
                    existing.case_number = item["case_number"]
                    existing.title = item["title"]
                    existing.codename = item["codename"]
                    existing.briefing = item["briefing"]
                    existing.confession_epilogue = item["confession_epilogue"]
                    existing.nodes_json = json.dumps(item["nodes"])
                    existing.links_json = json.dumps(item["links"])
                    existing.distractor_hints_json = json.dumps(item.get("distractor_hints", []))
                continue
            db.add(
                GoblinConspiracyCase(
                    slug=item["slug"],
                    case_number=item["case_number"],
                    title=item["title"],
                    codename=item["codename"],
                    category=item["category"],
                    briefing=item["briefing"],
                    confession_epilogue=item["confession_epilogue"],
                    difficulty=item["difficulty"],
                    time_limit_seconds=item["time_limit_seconds"],
                    nodes_json=json.dumps(item["nodes"]),
                    links_json=json.dumps(item["links"]),
                    distractor_hints_json=json.dumps(item.get("distractor_hints", [])),
                    is_daily=item["is_daily"],
                    priority=item["priority"],
                    is_active=True,
                )
            )
            created_cases += 1

        created_stories = 0
        existing_stories = {
            s.issue_number: s
            for s in (await db.execute(select(GoblinConspiracyStory))).scalars().all()
        }
        for story in _STARTER_STORIES:
            match = existing_stories.get(story["issue_number"]) or existing_stories.get(
                story.get("legacy_issue_number", "")
            )
            if match is not None:
                if v2_done is None and match.issue_number == story.get("legacy_issue_number"):
                    match.issue_number = story["issue_number"]
                    match.title = story["title"]
                    match.department = story["department"]
                    match.summary = story["summary"]
                    match.body = story["body"]
                    match.redacted_secret = story["redacted_secret"]
                continue
            db.add(
                GoblinConspiracyStory(
                    issue_number=story["issue_number"],
                    title=story["title"],
                    department=story["department"],
                    clearance_level=story["clearance_level"],
                    summary=story["summary"],
                    body=story["body"],
                    redacted_secret=story["redacted_secret"],
                    priority=story["priority"],
                    is_active=True,
                )
            )
            created_stories += 1

        seeded_row = (
            await db.execute(
                select(SystemSetting).where(SystemSetting.key == _SEED_META_KEY)
            )
        ).scalar_one_or_none()
        if seeded_row is None:
            db.add(
                SystemSetting(
                    key=_SEED_META_KEY,
                    value_json="true",
                    description="Internal marker recording starter Goblin Conspiracy pack seed.",
                    updated_by="system",
                    updated_at=utc_now(),
                )
            )
        if v2_done is None:
            db.add(
                SystemSetting(
                    key=_V2_STARTER_REFRESH_KEY,
                    value_json="true",
                    description="Internal marker recording kid-friendly Goblin Clues starter pack v2.",
                    updated_by="system",
                    updated_at=utc_now(),
                )
            )
        await db.commit()
        if created_cases > 0 or created_stories > 0 or v2_done is None:
            await GoblinService._invalidate_goblin_cache(db)
        return (created_cases, created_stories)

    @staticmethod
    async def _load_list_items(
        db: AsyncSession,
        entries: List[GoblinListEntry],
    ) -> List[GoblinListEntryItem]:
        if not entries:
            return []
        anime_ids = list({e.anime_id for e in entries})
        anime_rows = (
            await db.execute(select(Anime).where(Anime.id.in_(anime_ids)))
        ).scalars().all()
        anime_map = {a.id: a for a in anime_rows}

        genre_rows = (
            await db.execute(
                select(AnimeGenre.anime_id, AnimeGenre.genre).where(
                    AnimeGenre.anime_id.in_(anime_ids)
                )
            )
        ).all()
        genre_map: Dict[int, List[str]] = {}
        for aid, gname in genre_rows:
            genre_map.setdefault(aid, []).append(gname)

        items: List[GoblinListEntryItem] = []
        for entry in entries:
            anime = anime_map.get(entry.anime_id)
            if anime is None:
                continue
            items.append(_to_list_item(entry, anime, sorted(genre_map.get(anime.id, []))[:4]))
        return items

    @staticmethod
    async def _ensure_default_tab_and_section(db: AsyncSession) -> Tuple[GoblinListTab, GoblinListSection]:
        """Ensure at least one Goblin List tab and section exist for entries lacking explicit section_id."""
        first_tab = (
            await db.execute(
                select(GoblinListTab).order_by(asc(GoblinListTab.sort_order), asc(GoblinListTab.id))
            )
        ).scalars().first()
        if first_tab is None:
            first_tab = GoblinListTab(
                slug="weekly-drops",
                title="Weekly Drops",
                icon_key="crest",
                sort_order=1,
                is_active=True,
                hero_enabled=True,
                hero_badge="COUNCIL DROP",
                hero_title="Goblin Council Weekly Recommendations",
                hero_subtitle="Hand-curated picks, binge traps, and chaos sleeper hits selected by admins.",
                hero_cta_label="Explore Pick",
            )
            db.add(first_tab)
            await db.flush()

        first_sec = (
            await db.execute(
                select(GoblinListSection)
                .where(GoblinListSection.tab_id == first_tab.id)
                .order_by(asc(GoblinListSection.sort_order), asc(GoblinListSection.id))
            )
        ).scalars().first()
        if first_sec is None:
            first_sec = GoblinListSection(
                tab_id=first_tab.id,
                title="Featured Picks",
                subtitle="Curated recommendations for this edition",
                layout_style="grid",
                sort_order=1,
                is_active=True,
            )
            db.add(first_sec)
            await db.flush()

        return first_tab, first_sec

    @staticmethod
    async def _hydrate_tabs_tree(
        db: AsyncSession,
        *,
        active_only: bool,
        hydrated_entries: List[GoblinListEntryItem],
        hero_allowed_globally: bool = True,
        tab_id: Optional[int] = None,
    ) -> List[GoblinListTabItem]:
        tab_stmt = select(GoblinListTab).order_by(
            asc(GoblinListTab.sort_order), asc(GoblinListTab.id)
        )
        if active_only:
            tab_stmt = tab_stmt.where(GoblinListTab.is_active.is_(True))
        if tab_id is not None:
            tab_stmt = tab_stmt.where(GoblinListTab.id == tab_id)
        tabs = (await db.execute(tab_stmt)).scalars().all()
        if not tabs:
            return []

        sec_stmt = select(GoblinListSection).where(
            GoblinListSection.tab_id.in_([t.id for t in tabs])
        ).order_by(asc(GoblinListSection.sort_order), asc(GoblinListSection.id))
        if active_only:
            sec_stmt = sec_stmt.where(GoblinListSection.is_active.is_(True))
        sections = (await db.execute(sec_stmt)).scalars().all()

        hero_anime_ids = list({t.hero_anime_id for t in tabs if t.hero_anime_id is not None})
        hero_anime_map: Dict[int, Anime] = {}
        if hero_anime_ids:
            h_rows = (
                await db.execute(select(Anime).where(Anime.id.in_(hero_anime_ids)))
            ).scalars().all()
            hero_anime_map = {a.id: a for a in h_rows}

        entries_by_section: Dict[int, List[GoblinListEntryItem]] = {}
        unassigned_entries: List[GoblinListEntryItem] = []
        for item in hydrated_entries:
            if item.section_id is None:
                unassigned_entries.append(item)
            else:
                entries_by_section.setdefault(item.section_id, []).append(item)

        sections_by_tab: Dict[int, List[GoblinListSectionItem]] = {}
        for sec in sections:
            sec_items = list(entries_by_section.get(sec.id, []))
            sections_by_tab.setdefault(sec.tab_id, []).append(
                GoblinListSectionItem(
                    id=sec.id,
                    tab_id=sec.tab_id,
                    title=sec.title,
                    subtitle=sec.subtitle,
                    layout_style=sec.layout_style,
                    sort_order=sec.sort_order,
                    is_active=bool(sec.is_active),
                    items=sec_items,
                    updated_at=sec.updated_at,
                )
            )

        if unassigned_entries and tabs:
            first_tab_sections = sections_by_tab.get(tabs[0].id, [])
            if first_tab_sections:
                first_tab_sections[0].items.extend(unassigned_entries)

        out: List[GoblinListTabItem] = []
        for tab in tabs:
            h_anime = hero_anime_map.get(tab.hero_anime_id) if tab.hero_anime_id else None
            out.append(
                GoblinListTabItem(
                    id=tab.id,
                    slug=tab.slug,
                    title=tab.title,
                    icon_key=tab.icon_key,
                    sort_order=tab.sort_order,
                    is_active=bool(tab.is_active),
                    hero_enabled=bool(tab.hero_enabled) and hero_allowed_globally,
                    hero_badge=tab.hero_badge,
                    hero_title=tab.hero_title,
                    hero_subtitle=tab.hero_subtitle,
                    hero_anime_id=tab.hero_anime_id,
                    hero_anime_title=(
                        (h_anime.title_english or h_anime.title_romaji) if h_anime else None
                    ),
                    hero_anime_cover=(
                        (h_anime.cover_image_large or h_anime.cover_image_medium)
                        if h_anime
                        else None
                    ),
                    hero_anime_banner=h_anime.banner_image if h_anime else None,
                    hero_anime_score=h_anime.avg_score if h_anime else None,
                    hero_anime_episodes=h_anime.episodes if h_anime else None,
                    hero_banner_url=tab.hero_banner_url,
                    hero_cta_label=tab.hero_cta_label,
                    sections=sections_by_tab.get(tab.id, []),
                    updated_at=tab.updated_at,
                )
            )
        return out

    @staticmethod
    async def get_public_list(
        db: AsyncSession,
        *,
        tab: Optional[str] = None,
        week: Optional[str] = None,
        category: Optional[str] = None,
    ) -> GoblinListPublicResponse:
        flags = await GoblinService.get_goblin_flags(db)
        if not flags.get("page_goblin_list_enabled", True):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Goblin List module is currently disabled by administrator.",
            )

        rows = (
            await db.execute(
                select(GoblinListEntry)
                .where(GoblinListEntry.is_active.is_(True))
                .order_by(
                    desc(GoblinListEntry.week_label),
                    asc(GoblinListEntry.priority),
                    asc(GoblinListEntry.id),
                )
            )
        ).scalars().all()

        all_weeks = sorted({r.week_label for r in rows}, reverse=True)
        archives_enabled = flags.get("goblin_list_archives_enabled", True)
        hero_enabled = flags.get("goblin_list_hero_enabled", True)
        weekly_enabled = flags.get("goblin_list_weekly_picks_enabled", True)
        gems_enabled = flags.get("goblin_list_hidden_gems_enabled", True)

        visible_weeks = (
            (all_weeks if archives_enabled else [all_weeks[0]]) if all_weeks else []
        )
        selected_week = (
            week if (week and week in visible_weeks) else (visible_weeks[0] if visible_weeks else None)
        )

        # When filtering by explicit week/archive keep scoped to that week, else keep all active entries visible cleanly
        scoped_rows = (
            [r for r in rows if r.week_label == selected_week]
            if (week and selected_week) or (not archives_enabled and selected_week)
            else list(rows)
        )
        hydrated = await GoblinService._load_list_items(db, scoped_rows)

        filtered: List[GoblinListEntryItem] = []
        for item in hydrated:
            if item.category in _HIDDEN_GEM_CATEGORIES and not gems_enabled:
                continue
            if item.category in _WEEKLY_PICK_CATEGORIES and not weekly_enabled:
                continue
            if category and item.category != category:
                continue
            filtered.append(item)

        tabs = await GoblinService._hydrate_tabs_tree(
            db,
            active_only=True,
            hydrated_entries=filtered,
            hero_allowed_globally=hero_enabled,
        )
        active_tab_slug: Optional[str] = None
        if tabs:
            matched_tab = next((t for t in tabs if t.slug == tab), None)
            active_tab_slug = (matched_tab or tabs[0]).slug

        hero_pick: Optional[GoblinListEntryItem] = None
        if hero_enabled:
            active_tab_obj = next((t for t in tabs if t.slug == active_tab_slug), None)
            active_items = (
                [it for sec in active_tab_obj.sections for it in sec.items]
                if active_tab_obj
                else filtered
            )
            hero_pick = next((item for item in active_items if item.is_hero), None)
            if hero_pick is None and active_items:
                hero_pick = active_items[0]

        return GoblinListPublicResponse(
            sections_enabled={
                "hero": hero_enabled,
                "weekly_picks": weekly_enabled,
                "hidden_gems": gems_enabled,
                "archives": archives_enabled,
            },
            selected_week=selected_week,
            weeks=visible_weeks,
            active_tab_slug=active_tab_slug,
            tabs=tabs,
            hero_pick=hero_pick,
            items=filtered,
        )

    @staticmethod
    async def get_public_conspiracy(
        db: AsyncSession,
        *,
        user_id: Optional[int] = None,
    ) -> GoblinConspiracyPublicResponse:
        flags = await GoblinService.get_goblin_flags(db)
        if not flags.get("page_goblin_conspiracy_enabled", True):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Goblin Conspiracy module is currently disabled by administrator.",
            )

        await GoblinService.ensure_default_seed(db)

        game_enabled = flags.get("goblin_conspiracy_game_enabled", True)
        daily_enabled = flags.get("goblin_conspiracy_daily_challenge_enabled", True) and game_enabled
        stories_enabled = flags.get("goblin_conspiracy_stories_enabled", True)
        reactions_enabled = flags.get("goblin_conspiracy_reactions_enabled", True) and stories_enabled

        cases_out: List[GoblinConspiracyCaseItem] = []
        daily_case: Optional[GoblinConspiracyCaseItem] = None
        stats = GoblinPersonalStats()

        if game_enabled:
            cases = (
                await db.execute(
                    select(GoblinConspiracyCase)
                    .where(GoblinConspiracyCase.is_active.is_(True))
                    .order_by(asc(GoblinConspiracyCase.priority), asc(GoblinConspiracyCase.id))
                )
            ).scalars().all()

            score_map: Dict[int, GoblinConspiracyScore] = {}
            if user_id is not None and cases:
                score_rows = (
                    await db.execute(
                        select(GoblinConspiracyScore).where(
                            GoblinConspiracyScore.user_id == user_id,
                            GoblinConspiracyScore.case_id.in_([c.id for c in cases]),
                        )
                    )
                ).scalars().all()
                score_map = {sr.case_id: sr for sr in score_rows}
                stats = GoblinPersonalStats(
                    cases_solved=len(score_rows),
                    total_best_score=sum(sr.best_score for sr in score_rows),
                    highest_combo=max((sr.max_combo for sr in score_rows), default=0),
                    daily_solved=any(
                        c.is_daily and c.id in score_map for c in cases
                    ),
                )

            for case in cases:
                item = _to_case_item(case, score_map.get(case.id))
                if case.is_daily and not daily_enabled:
                    continue
                if case.is_daily and daily_case is None:
                    daily_case = item
                cases_out.append(item)

        stories_out: List[GoblinConspiracyStoryItem] = []
        if stories_enabled:
            stories = (
                await db.execute(
                    select(GoblinConspiracyStory)
                    .where(GoblinConspiracyStory.is_active.is_(True))
                    .order_by(asc(GoblinConspiracyStory.priority), asc(GoblinConspiracyStory.id))
                )
            ).scalars().all()

            vote_map: Dict[int, str] = {}
            if user_id is not None and stories and reactions_enabled:
                votes = (
                    await db.execute(
                        select(GoblinStoryVote).where(
                            GoblinStoryVote.user_id == user_id,
                            GoblinStoryVote.story_id.in_([s.id for s in stories]),
                        )
                    )
                ).scalars().all()
                vote_map = {v.story_id: v.vote_type for v in votes}

            stories_out = [
                _to_story_item(s, vote_map.get(s.id) if reactions_enabled else None)
                for s in stories
            ]

        return GoblinConspiracyPublicResponse(
            sections_enabled={
                "game": game_enabled,
                "daily_challenge": daily_enabled,
                "stories": stories_enabled,
                "reactions": reactions_enabled,
            },
            daily_case=daily_case,
            cases=cases_out,
            stories=stories_out,
            personal_stats=stats,
        )

    @staticmethod
    async def submit_case_score(
        db: AsyncSession,
        case_id: int,
        data: GoblinConspiracyScoreSubmit,
        *,
        user_id: Optional[int] = None,
    ) -> GoblinConspiracyScoreResult:
        flags = await GoblinService.get_goblin_flags(db)
        if not flags.get("page_goblin_conspiracy_enabled", True) or not flags.get(
            "goblin_conspiracy_game_enabled", True
        ):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Conspiracy puzzle game is currently disabled.",
            )

        case = (
            await db.execute(
                select(GoblinConspiracyCase).where(
                    GoblinConspiracyCase.id == case_id,
                    GoblinConspiracyCase.is_active.is_(True),
                )
            )
        ).scalar_one_or_none()
        if case is None:
            raise HTTPException(status_code=404, detail="Conspiracy case not found.")
        if case.is_daily and not flags.get("goblin_conspiracy_daily_challenge_enabled", True):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Daily conspiracy challenge is currently disabled.",
            )

        try:
            parsed_links = json.loads(case.links_json or "[]")
        except Exception:
            parsed_links = []
        links_count = max(1, len(parsed_links) if isinstance(parsed_links, list) else 1)
        if data.max_combo > links_count:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Invalid combo ({data.max_combo}); exceeds case link count ({links_count}).",
            )
        link_points_max = sum(120 * min(3, i + 1) for i in range(links_count))
        time_limit = max(0, int(case.time_limit_seconds or 0))
        speed_bonus_cap = max(100, max(0, time_limit - data.elapsed_seconds) * 6)
        max_valid_score = link_points_max + speed_bonus_cap + 200
        if data.score > max_valid_score:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Submitted score exceeds theoretical maximum for this conspiracy case.",
            )

        if user_id is None:
            return GoblinConspiracyScoreResult(
                case_id=case_id,
                best_score=data.score,
                best_time_seconds=data.elapsed_seconds,
                max_combo=data.max_combo,
                solves_count=1,
                is_new_best=True,
            )

        existing = (
            await db.execute(
                select(GoblinConspiracyScore).where(
                    GoblinConspiracyScore.case_id == case_id,
                    GoblinConspiracyScore.user_id == user_id,
                )
            )
        ).scalar_one_or_none()

        is_new_best = False
        try:
            if existing is None:
                is_new_best = True
                existing = GoblinConspiracyScore(
                    case_id=case_id,
                    user_id=user_id,
                    best_score=data.score,
                    best_time_seconds=data.elapsed_seconds,
                    max_combo=data.max_combo,
                    solves_count=1,
                    updated_at=utc_now(),
                )
                db.add(existing)
            else:
                existing.solves_count += 1
                if data.score > existing.best_score:
                    existing.best_score = data.score
                    existing.best_time_seconds = data.elapsed_seconds
                    is_new_best = True
                elif data.score == existing.best_score and data.elapsed_seconds < existing.best_time_seconds:
                    existing.best_time_seconds = data.elapsed_seconds
                if data.max_combo > existing.max_combo:
                    existing.max_combo = data.max_combo
                existing.updated_at = utc_now()

            await db.commit()
        except Exception:
            await db.rollback()
            existing = (
                await db.execute(
                    select(GoblinConspiracyScore).where(
                        GoblinConspiracyScore.case_id == case_id,
                        GoblinConspiracyScore.user_id == user_id,
                    )
                )
            ).scalar_one_or_none()
            if existing is None:
                raise
            existing.solves_count += 1
            if data.score > existing.best_score:
                existing.best_score = data.score
                existing.best_time_seconds = data.elapsed_seconds
                is_new_best = True
            elif data.score == existing.best_score and data.elapsed_seconds < existing.best_time_seconds:
                existing.best_time_seconds = data.elapsed_seconds
            if data.max_combo > existing.max_combo:
                existing.max_combo = data.max_combo
            existing.updated_at = utc_now()
            await db.commit()
        await db.refresh(existing)
        return GoblinConspiracyScoreResult(
            case_id=case_id,
            best_score=existing.best_score,
            best_time_seconds=existing.best_time_seconds,
            max_combo=existing.max_combo,
            solves_count=existing.solves_count,
            is_new_best=is_new_best,
        )

    @staticmethod
    async def toggle_story_vote(
        db: AsyncSession,
        story_id: int,
        data: GoblinStoryVoteRequest,
        *,
        user_id: int,
    ) -> GoblinStoryVoteResult:
        flags = await GoblinService.get_goblin_flags(db)
        if (
            not flags.get("page_goblin_conspiracy_enabled", True)
            or not flags.get("goblin_conspiracy_stories_enabled", True)
            or not flags.get("goblin_conspiracy_reactions_enabled", True)
        ):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Story reactions are currently disabled.",
            )

        story = (
            await db.execute(
                select(GoblinConspiracyStory).where(
                    GoblinConspiracyStory.id == story_id,
                    GoblinConspiracyStory.is_active.is_(True),
                )
            )
        ).scalar_one_or_none()
        if story is None:
            raise HTTPException(status_code=404, detail="Conspiracy memo not found.")

        existing = (
            await db.execute(
                select(GoblinStoryVote).where(
                    GoblinStoryVote.story_id == story_id,
                    GoblinStoryVote.user_id == user_id,
                )
            )
        ).scalar_one_or_none()

        viewer_vote: Optional[str] = data.vote_type
        if existing is None:
            db.add(
                GoblinStoryVote(
                    story_id=story_id,
                    user_id=user_id,
                    vote_type=data.vote_type,
                    updated_at=utc_now(),
                )
            )
            if data.vote_type == "credible":
                story.credible_votes += 1
            else:
                story.tinfoil_votes += 1
        elif existing.vote_type == data.vote_type:
            if existing.vote_type == "credible":
                story.credible_votes = max(0, story.credible_votes - 1)
            else:
                story.tinfoil_votes = max(0, story.tinfoil_votes - 1)
            await db.delete(existing)
            viewer_vote = None
        else:
            if existing.vote_type == "credible":
                story.credible_votes = max(0, story.credible_votes - 1)
                story.tinfoil_votes += 1
            else:
                story.tinfoil_votes = max(0, story.tinfoil_votes - 1)
                story.credible_votes += 1
            existing.vote_type = data.vote_type
            existing.updated_at = utc_now()

        await db.commit()
        await db.refresh(story)
        return GoblinStoryVoteResult(
            story_id=story.id,
            credible_votes=story.credible_votes,
            tinfoil_votes=story.tinfoil_votes,
            viewer_vote=viewer_vote,
        )

    # ─── Admin Overview & CRUD ────────────────────────────────────────────────

    @staticmethod
    async def get_admin_overview(db: AsyncSession) -> GoblinAdminOverviewResponse:
        await GoblinService.ensure_default_seed(db)
        flags = await GoblinService.get_goblin_flags(db)

        list_rows = (
            await db.execute(
                select(GoblinListEntry).order_by(
                    asc(GoblinListEntry.priority),
                    asc(GoblinListEntry.id),
                )
            )
        ).scalars().all()
        list_entries = await GoblinService._load_list_items(db, list_rows)
        tabs = await GoblinService._hydrate_tabs_tree(
            db,
            active_only=False,
            hydrated_entries=list_entries,
            hero_allowed_globally=True,
        )

        cases = (
            await db.execute(
                select(GoblinConspiracyCase).order_by(
                    asc(GoblinConspiracyCase.priority), asc(GoblinConspiracyCase.id)
                )
            )
        ).scalars().all()

        stories = (
            await db.execute(
                select(GoblinConspiracyStory).order_by(
                    asc(GoblinConspiracyStory.priority), asc(GoblinConspiracyStory.id)
                )
            )
        ).scalars().all()

        return GoblinAdminOverviewResponse(
            flags=flags,
            tabs=tabs,
            list_entries=list_entries,
            cases=[_to_case_item(c) for c in cases],
            stories=[_to_story_item(s) for s in stories],
        )

    @staticmethod
    async def create_tab(
        db: AsyncSession,
        data: GoblinListTabCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListTabItem:
        from app.services.admin_service import AdminService

        dup = (
            await db.execute(select(GoblinListTab).where(GoblinListTab.slug == data.slug))
        ).scalar_one_or_none()
        if dup is not None:
            raise HTTPException(status_code=409, detail=f"Tab slug '{data.slug}' already exists.")

        if data.hero_anime_id is not None:
            anime = (
                await db.execute(select(Anime.id).where(Anime.id == data.hero_anime_id))
            ).scalar_one_or_none()
            if anime is None:
                raise HTTPException(status_code=404, detail="Hero anime not found in catalog.")

        tab = GoblinListTab(
            slug=data.slug,
            title=data.title.strip(),
            icon_key=data.icon_key,
            sort_order=data.sort_order,
            is_active=data.is_active,
            hero_enabled=data.hero_enabled,
            hero_badge=data.hero_badge.strip() if data.hero_badge else None,
            hero_title=data.hero_title.strip() if data.hero_title else None,
            hero_subtitle=data.hero_subtitle.strip() if data.hero_subtitle else None,
            hero_anime_id=data.hero_anime_id,
            hero_banner_url=data.hero_banner_url,
            hero_cta_label=data.hero_cta_label.strip() if data.hero_cta_label else None,
            created_by_id=actor.id,
        )
        db.add(tab)
        await db.commit()
        await db.refresh(tab)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.tab.create",
            target_type="goblin_list_tab",
            target_id=str(tab.id),
            summary=f"Created Goblin List tab '{tab.title}'",
            changes={"slug": tab.slug, "hero_enabled": tab.hero_enabled},
            ip_address=ip_address,
        )
        tree = await GoblinService._hydrate_tabs_tree(
            db, active_only=False, hydrated_entries=[], hero_allowed_globally=True
        )
        return next(t for t in tree if t.id == tab.id)

    @staticmethod
    async def update_tab(
        db: AsyncSession,
        tab_id: int,
        data: GoblinListTabUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListTabItem:
        from app.services.admin_service import AdminService

        tab = (
            await db.execute(select(GoblinListTab).where(GoblinListTab.id == tab_id))
        ).scalar_one_or_none()
        if tab is None:
            raise HTTPException(status_code=404, detail="Goblin List tab not found.")

        payload = data.model_dump(exclude_unset=True)
        if payload.get("hero_anime_id") is not None:
            anime = (
                await db.execute(select(Anime.id).where(Anime.id == payload["hero_anime_id"]))
            ).scalar_one_or_none()
            if anime is None:
                raise HTTPException(status_code=404, detail="Hero anime not found in catalog.")

        nullable_str_fields = {
            "hero_badge",
            "hero_title",
            "hero_subtitle",
            "hero_banner_url",
            "hero_cta_label",
        }
        for field, value in payload.items():
            if isinstance(value, str):
                cleaned = value.strip()
                value = (cleaned or None) if field in nullable_str_fields else cleaned
            setattr(tab, field, value)

        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.tab.update",
            target_type="goblin_list_tab",
            target_id=str(tab.id),
            summary=f"Updated Goblin List tab '{tab.title}'",
            changes=payload,
            ip_address=ip_address,
        )
        scoped_rows = (
            await db.execute(
                select(GoblinListEntry)
                .join(GoblinListSection, GoblinListSection.id == GoblinListEntry.section_id)
                .where(GoblinListSection.tab_id == tab.id)
            )
        ).scalars().all()
        entries = await GoblinService._load_list_items(db, scoped_rows)
        tree = await GoblinService._hydrate_tabs_tree(
            db,
            active_only=False,
            hydrated_entries=entries,
            hero_allowed_globally=True,
            tab_id=tab.id,
        )
        return tree[0]

    @staticmethod
    async def delete_tab(
        db: AsyncSession,
        tab_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        tab = (
            await db.execute(select(GoblinListTab).where(GoblinListTab.id == tab_id))
        ).scalar_one_or_none()
        if tab is None:
            raise HTTPException(status_code=404, detail="Goblin List tab not found.")
        title = tab.title
        await db.delete(tab)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.tab.delete",
            target_type="goblin_list_tab",
            target_id=str(tab_id),
            summary=f"Deleted Goblin List tab '{title}'",
            changes={},
            ip_address=ip_address,
        )

    @staticmethod
    async def reorder_tabs(
        db: AsyncSession,
        data: GoblinReorderRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        await bulk_reorder_column(db, GoblinListTab, "sort_order", data.ids, start=1)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.tab.reorder",
            target_type="goblin_list_tab",
            target_id=",".join(str(x) for x in data.ids[:10]),
            summary=f"Reordered {len(data.ids)} Goblin List tabs",
            changes={"ids": data.ids},
            ip_address=ip_address,
        )

    @staticmethod
    async def create_section(
        db: AsyncSession,
        data: GoblinListSectionCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListSectionItem:
        from app.services.admin_service import AdminService

        tab = (
            await db.execute(select(GoblinListTab).where(GoblinListTab.id == data.tab_id))
        ).scalar_one_or_none()
        if tab is None:
            raise HTTPException(status_code=404, detail="Parent Goblin List tab not found.")

        sec = GoblinListSection(
            tab_id=data.tab_id,
            title=data.title.strip(),
            subtitle=data.subtitle.strip() if data.subtitle else None,
            layout_style=data.layout_style,
            sort_order=data.sort_order,
            is_active=data.is_active,
        )
        db.add(sec)
        await db.commit()
        await db.refresh(sec)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.section.create",
            target_type="goblin_list_section",
            target_id=str(sec.id),
            summary=f"Added section '{sec.title}' to tab '{tab.title}'",
            changes={"layout_style": sec.layout_style},
            ip_address=ip_address,
        )
        return GoblinListSectionItem(
            id=sec.id,
            tab_id=sec.tab_id,
            title=sec.title,
            subtitle=sec.subtitle,
            layout_style=sec.layout_style,
            sort_order=sec.sort_order,
            is_active=bool(sec.is_active),
            items=[],
            updated_at=sec.updated_at,
        )

    @staticmethod
    async def update_section(
        db: AsyncSession,
        section_id: int,
        data: GoblinListSectionUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListSectionItem:
        from app.services.admin_service import AdminService

        sec = (
            await db.execute(select(GoblinListSection).where(GoblinListSection.id == section_id))
        ).scalar_one_or_none()
        if sec is None:
            raise HTTPException(status_code=404, detail="Goblin List section not found.")

        payload = data.model_dump(exclude_unset=True)
        for field, value in payload.items():
            if isinstance(value, str):
                cleaned = value.strip()
                value = (cleaned or None) if field == "subtitle" else cleaned
            setattr(sec, field, value)

        await db.commit()
        await db.refresh(sec)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.section.update",
            target_type="goblin_list_section",
            target_id=str(sec.id),
            summary=f"Updated Goblin List section '{sec.title}'",
            changes=payload,
            ip_address=ip_address,
        )
        rows = (
            await db.execute(
                select(GoblinListEntry)
                .where(GoblinListEntry.section_id == sec.id)
                .order_by(asc(GoblinListEntry.priority), asc(GoblinListEntry.id))
            )
        ).scalars().all()
        items = await GoblinService._load_list_items(db, rows)
        return GoblinListSectionItem(
            id=sec.id,
            tab_id=sec.tab_id,
            title=sec.title,
            subtitle=sec.subtitle,
            layout_style=sec.layout_style,
            sort_order=sec.sort_order,
            is_active=bool(sec.is_active),
            items=items,
            updated_at=sec.updated_at,
        )

    @staticmethod
    async def delete_section(
        db: AsyncSession,
        section_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        sec = (
            await db.execute(select(GoblinListSection).where(GoblinListSection.id == section_id))
        ).scalar_one_or_none()
        if sec is None:
            raise HTTPException(status_code=404, detail="Goblin List section not found.")
        title = sec.title
        await db.delete(sec)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.section.delete",
            target_type="goblin_list_section",
            target_id=str(section_id),
            summary=f"Deleted Goblin List section '{title}'",
            changes={},
            ip_address=ip_address,
        )

    @staticmethod
    async def reorder_sections(
        db: AsyncSession,
        data: GoblinReorderRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        await bulk_reorder_column(db, GoblinListSection, "sort_order", data.ids, start=1)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.section.reorder",
            target_type="goblin_list_section",
            target_id=",".join(str(x) for x in data.ids[:10]),
            summary=f"Reordered {len(data.ids)} Goblin List sections",
            changes={"ids": data.ids},
            ip_address=ip_address,
        )

    @staticmethod
    async def reorder_entries(
        db: AsyncSession,
        data: GoblinReorderRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        await bulk_reorder_column(db, GoblinListEntry, "priority", data.ids, start=1)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)
        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.list.reorder",
            target_type="goblin_list_entry",
            target_id=",".join(str(x) for x in data.ids[:10]),
            summary=f"Reordered {len(data.ids)} Goblin List entries",
            changes={"ids": data.ids},
            ip_address=ip_address,
        )

    @staticmethod
    async def create_list_entry(
        db: AsyncSession,
        data: GoblinListEntryCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListEntryItem:
        from app.services.admin_service import AdminService

        anime = (
            await db.execute(
                select(Anime).where(Anime.id == data.anime_id, Anime.is_deleted.is_(False))
            )
        ).scalar_one_or_none()
        if anime is None:
            raise HTTPException(status_code=404, detail="Anime not found in catalog.")

        resolved_section_id = data.section_id
        if resolved_section_id is None:
            _, default_sec = await GoblinService._ensure_default_tab_and_section(db)
            resolved_section_id = default_sec.id
        else:
            sec_exists = (
                await db.execute(
                    select(GoblinListSection.id).where(GoblinListSection.id == resolved_section_id)
                )
            ).scalar_one_or_none()
            if sec_exists is None:
                raise HTTPException(status_code=404, detail="Target Goblin List section not found.")

        if data.is_hero:
            await db.execute(
                update(GoblinListEntry)
                .where(GoblinListEntry.week_label == data.week_label.strip())
                .values(is_hero=False)
            )

        entry = GoblinListEntry(
            section_id=resolved_section_id,
            anime_id=data.anime_id,
            week_label=data.week_label.strip(),
            category=data.category,
            is_hero=data.is_hero,
            priority=data.priority,
            goblin_verdict=data.goblin_verdict.strip(),
            chaos_score=data.chaos_score,
            binge_minutes_estimate=data.binge_minutes_estimate,
            custom_badge=data.custom_badge.strip() if data.custom_badge else None,
            is_active=data.is_active,
            created_by_id=actor.id,
        )
        db.add(entry)
        await db.commit()
        await db.refresh(entry)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.list.create",
            target_type="goblin_list_entry",
            target_id=str(entry.id),
            summary=f"Added '{anime.title_romaji}' to Goblin List ({entry.week_label})",
            changes={"anime_id": entry.anime_id, "category": entry.category, "is_hero": entry.is_hero},
            ip_address=ip_address,
        )
        return (await GoblinService._load_list_items(db, [entry]))[0]

    @staticmethod
    async def update_list_entry(
        db: AsyncSession,
        entry_id: int,
        data: GoblinListEntryUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinListEntryItem:
        from app.services.admin_service import AdminService

        entry = (
            await db.execute(select(GoblinListEntry).where(GoblinListEntry.id == entry_id))
        ).scalar_one_or_none()
        if entry is None:
            raise HTTPException(status_code=404, detail="Goblin List entry not found.")

        payload = data.model_dump(exclude_unset=True)
        target_week = payload.get("week_label", entry.week_label).strip()
        if payload.get("is_hero") is True:
            await db.execute(
                update(GoblinListEntry)
                .where(GoblinListEntry.week_label == target_week, GoblinListEntry.id != entry_id)
                .values(is_hero=False)
            )
        for field, value in payload.items():
            if isinstance(value, str):
                value = value.strip() or None if field == "custom_badge" else value.strip()
            setattr(entry, field, value)

        await db.commit()
        await db.refresh(entry)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.list.update",
            target_type="goblin_list_entry",
            target_id=str(entry.id),
            summary=f"Updated Goblin List entry #{entry.id} ({entry.week_label})",
            changes=payload,
            ip_address=ip_address,
        )
        return (await GoblinService._load_list_items(db, [entry]))[0]

    @staticmethod
    async def delete_list_entry(
        db: AsyncSession,
        entry_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        entry = (
            await db.execute(select(GoblinListEntry).where(GoblinListEntry.id == entry_id))
        ).scalar_one_or_none()
        if entry is None:
            raise HTTPException(status_code=404, detail="Goblin List entry not found.")
        week_label = entry.week_label
        await db.delete(entry)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.list.delete",
            target_type="goblin_list_entry",
            target_id=str(entry_id),
            summary=f"Deleted Goblin List entry #{entry_id} ({week_label})",
            changes={},
            ip_address=ip_address,
        )

    @staticmethod
    async def auto_curate_list_from_catalog(
        db: AsyncSession,
        data: GoblinAutoCurateRequest,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> List[GoblinListEntryItem]:
        from app.services.admin_service import AdminService

        week_label = (data.week_label or _default_week_label()).strip()
        target_section_id = data.section_id
        if target_section_id is None:
            _, default_sec = await GoblinService._ensure_default_tab_and_section(db)
            target_section_id = default_sec.id

        existing_ids = set(
            (
                await db.execute(
                    select(GoblinListEntry.anime_id).where(
                        GoblinListEntry.section_id == target_section_id
                    )
                )
            ).scalars().all()
        )
        has_hero = (
            await db.execute(
                select(func.count(GoblinListEntry.id)).where(
                    GoblinListEntry.week_label == week_label,
                    GoblinListEntry.is_hero.is_(True),
                )
            )
        ).scalar_one() > 0

        stmt = select(Anime).where(Anime.is_deleted.is_(False)).order_by(
            desc(Anime.trending),
            desc(Anime.avg_score),
            desc(Anime.popularity),
        ).limit(data.limit + len(existing_ids) + 10)
        candidates = [
            a for a in (await db.execute(stmt)).scalars().all() if a.id not in existing_ids
        ][: data.limit]

        if not candidates:
            return []

        categories = ["weekly_pick", "hidden_gem", "binge_trap", "chaos_pick", "zero_filler"]
        verdicts = [
            "Council unanimous verdict: clear your evening before starting Episode 1.",
            "Buried beneath seasonal hype, yet sharply animated and impossible to pause.",
            "Certified sleep-schedule hazard. Do not press Next Episode after midnight.",
            "Maximum tonal chaos per minute with zero filler detour padding.",
            "Lean pacing from start to finish with zero wasted flashback frames.",
        ]
        created: List[GoblinListEntry] = []
        for idx, anime in enumerate(candidates):
            ep_count = anime.episodes or 12
            dur = anime.duration or 24
            cat = categories[idx % len(categories)]
            entry = GoblinListEntry(
                section_id=target_section_id,
                anime_id=anime.id,
                week_label=week_label,
                category=cat,
                is_hero=(not has_hero and idx == 0),
                priority=idx + 1,
                goblin_verdict=verdicts[idx % len(verdicts)],
                chaos_score=max(65, min(99, int((anime.avg_score or 8.2) * 10) + (idx % 5))),
                binge_minutes_estimate=ep_count * dur,
                custom_badge="CHIEF PICK" if (not has_hero and idx == 0) else None,
                is_active=True,
                created_by_id=actor.id,
            )
            db.add(entry)
            created.append(entry)

        await db.commit()
        for entry in created:
            await db.refresh(entry)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.list.auto_curate",
            target_type="goblin_list_entry",
            target_id=week_label,
            summary=f"Auto-curated {len(created)} Goblin List picks for {week_label}",
            changes={"count": len(created), "week_label": week_label},
            ip_address=ip_address,
        )
        return await GoblinService._load_list_items(db, created)

    @staticmethod
    async def create_case(
        db: AsyncSession,
        data: GoblinConspiracyCaseCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinConspiracyCaseItem:
        from app.services.admin_service import AdminService

        dup = (
            await db.execute(
                select(GoblinConspiracyCase).where(GoblinConspiracyCase.slug == data.slug)
            )
        ).scalar_one_or_none()
        if dup is not None:
            raise HTTPException(status_code=409, detail=f"Case slug '{data.slug}' already exists.")

        if data.is_daily:
            await db.execute(update(GoblinConspiracyCase).values(is_daily=False))

        case = GoblinConspiracyCase(
            slug=data.slug,
            case_number=data.case_number.strip(),
            title=data.title.strip(),
            codename=data.codename.strip(),
            category=data.category.strip(),
            briefing=data.briefing.strip(),
            confession_epilogue=data.confession_epilogue.strip(),
            difficulty=data.difficulty,
            time_limit_seconds=data.time_limit_seconds,
            nodes_json=json.dumps([n.model_dump() for n in data.nodes]),
            links_json=json.dumps([l.model_dump() for l in data.links]),
            distractor_hints_json=json.dumps(data.distractor_hints),
            is_daily=data.is_daily,
            priority=data.priority,
            is_active=data.is_active,
            created_by_id=actor.id,
        )
        db.add(case)
        await db.commit()
        await db.refresh(case)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.case.create",
            target_type="goblin_conspiracy_case",
            target_id=str(case.id),
            summary=f"Created conspiracy case {case.case_number}: {case.title}",
            changes={"slug": case.slug, "is_daily": case.is_daily},
            ip_address=ip_address,
        )
        return _to_case_item(case)

    @staticmethod
    async def update_case(
        db: AsyncSession,
        case_id: int,
        data: GoblinConspiracyCaseUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinConspiracyCaseItem:
        from app.services.admin_service import AdminService

        case = (
            await db.execute(select(GoblinConspiracyCase).where(GoblinConspiracyCase.id == case_id))
        ).scalar_one_or_none()
        if case is None:
            raise HTTPException(status_code=404, detail="Conspiracy case not found.")

        payload = data.model_dump(exclude_unset=True)
        if payload.get("is_daily") is True:
            await db.execute(
                update(GoblinConspiracyCase)
                .where(GoblinConspiracyCase.id != case_id)
                .values(is_daily=False)
            )

        if "nodes" in payload:
            case.nodes_json = json.dumps(payload.pop("nodes"))
        if "links" in payload:
            case.links_json = json.dumps(payload.pop("links"))
        if "distractor_hints" in payload:
            case.distractor_hints_json = json.dumps(payload.pop("distractor_hints") or [])

        for field, value in payload.items():
            setattr(case, field, value.strip() if isinstance(value, str) else value)

        await db.commit()
        await db.refresh(case)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.case.update",
            target_type="goblin_conspiracy_case",
            target_id=str(case.id),
            summary=f"Updated conspiracy case {case.case_number}",
            changes=list(data.model_dump(exclude_unset=True).keys()),
            ip_address=ip_address,
        )
        return _to_case_item(case)

    @staticmethod
    async def delete_case(
        db: AsyncSession,
        case_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        case = (
            await db.execute(select(GoblinConspiracyCase).where(GoblinConspiracyCase.id == case_id))
        ).scalar_one_or_none()
        if case is None:
            raise HTTPException(status_code=404, detail="Conspiracy case not found.")
        label = case.case_number
        await db.delete(case)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.case.delete",
            target_type="goblin_conspiracy_case",
            target_id=str(case_id),
            summary=f"Deleted conspiracy case {label}",
            changes={},
            ip_address=ip_address,
        )

    @staticmethod
    async def create_story(
        db: AsyncSession,
        data: GoblinConspiracyStoryCreate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinConspiracyStoryItem:
        from app.services.admin_service import AdminService

        story = GoblinConspiracyStory(
            issue_number=data.issue_number.strip(),
            title=data.title.strip(),
            department=data.department.strip(),
            clearance_level=data.clearance_level,
            summary=data.summary.strip(),
            body=data.body.strip(),
            redacted_secret=data.redacted_secret.strip() if data.redacted_secret else None,
            priority=data.priority,
            is_active=data.is_active,
            created_by_id=actor.id,
        )
        db.add(story)
        await db.commit()
        await db.refresh(story)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.story.create",
            target_type="goblin_conspiracy_story",
            target_id=str(story.id),
            summary=f"Created conspiracy memo {story.issue_number}: {story.title}",
            changes={"clearance_level": story.clearance_level},
            ip_address=ip_address,
        )
        return _to_story_item(story)

    @staticmethod
    async def update_story(
        db: AsyncSession,
        story_id: int,
        data: GoblinConspiracyStoryUpdate,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> GoblinConspiracyStoryItem:
        from app.services.admin_service import AdminService

        story = (
            await db.execute(select(GoblinConspiracyStory).where(GoblinConspiracyStory.id == story_id))
        ).scalar_one_or_none()
        if story is None:
            raise HTTPException(status_code=404, detail="Conspiracy memo not found.")

        payload = data.model_dump(exclude_unset=True)
        for field, value in payload.items():
            if isinstance(value, str):
                value = value.strip() or None if field == "redacted_secret" else value.strip()
            setattr(story, field, value)

        await db.commit()
        await db.refresh(story)
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.story.update",
            target_type="goblin_conspiracy_story",
            target_id=str(story.id),
            summary=f"Updated conspiracy memo {story.issue_number}",
            changes=payload,
            ip_address=ip_address,
        )
        return _to_story_item(story)

    @staticmethod
    async def delete_story(
        db: AsyncSession,
        story_id: int,
        actor: User,
        ip_address: Optional[str] = None,
    ) -> None:
        from app.services.admin_service import AdminService

        story = (
            await db.execute(select(GoblinConspiracyStory).where(GoblinConspiracyStory.id == story_id))
        ).scalar_one_or_none()
        if story is None:
            raise HTTPException(status_code=404, detail="Conspiracy memo not found.")
        issue = story.issue_number
        await db.delete(story)
        await db.commit()
        await GoblinService._invalidate_goblin_cache(db)

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="goblin.story.delete",
            target_type="goblin_conspiracy_story",
            target_id=str(story_id),
            summary=f"Deleted conspiracy memo {issue}",
            changes={},
            ip_address=ip_address,
        )
