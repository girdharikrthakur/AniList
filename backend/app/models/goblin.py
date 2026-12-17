from datetime import datetime
from typing import Optional
from sqlalchemy import Boolean, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime


class GoblinListTab(Base, TimestampMixin):
    """Admin-managed tab inside Goblin List with independent Hero configuration."""

    __tablename__ = "goblin_list_tabs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    slug: Mapped[str] = mapped_column(String(60), unique=True, index=True, nullable=False)
    title: Mapped[str] = mapped_column(String(80), nullable=False)
    icon_key: Mapped[str] = mapped_column(String(32), default="crest", nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True, nullable=False)

    # Independent Hero Section per Tab
    hero_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    hero_badge: Mapped[Optional[str]] = mapped_column(String(48), nullable=True)
    hero_title: Mapped[Optional[str]] = mapped_column(String(160), nullable=True)
    hero_subtitle: Mapped[Optional[str]] = mapped_column(String(400), nullable=True)
    hero_anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), nullable=True
    )
    hero_banner_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    hero_cta_label: Mapped[Optional[str]] = mapped_column(String(40), nullable=True)

    created_by_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )


class GoblinListSection(Base, TimestampMixin):
    """Admin-managed curated section shelf nested under a Goblin List tab."""

    __tablename__ = "goblin_list_sections"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    tab_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("goblin_list_tabs.id", ondelete="CASCADE"), index=True, nullable=False
    )
    title: Mapped[str] = mapped_column(String(100), nullable=False)
    subtitle: Mapped[Optional[str]] = mapped_column(String(240), nullable=True)
    layout_style: Mapped[str] = mapped_column(String(24), default="grid", nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True, nullable=False)


class GoblinListEntry(Base, TimestampMixin):
    """Admin-curated anime recommendation entry for the Goblin List tab."""

    __tablename__ = "goblin_list_entries"
    __table_args__ = (
        Index("ix_goblin_entries_sec_active_prio", "section_id", "is_active", "priority"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    section_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("goblin_list_sections.id", ondelete="SET NULL"), index=True, nullable=True
    )
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    week_label: Mapped[str] = mapped_column(String(48), index=True, nullable=False)
    category: Mapped[str] = mapped_column(
        String(40), index=True, default="weekly_pick", nullable=False
    )
    is_hero: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    priority: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    goblin_verdict: Mapped[str] = mapped_column(String(400), nullable=False)
    chaos_score: Mapped[int] = mapped_column(Integer, default=85, nullable=False)
    binge_minutes_estimate: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    custom_badge: Mapped[Optional[str]] = mapped_column(String(40), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True, nullable=False)
    created_by_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )


class GoblinConspiracyCase(Base, TimestampMixin):
    """Admin-managed Red-Yarn Deduction conspiracy puzzle case."""

    __tablename__ = "goblin_conspiracy_cases"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    slug: Mapped[str] = mapped_column(String(80), unique=True, index=True, nullable=False)
    case_number: Mapped[str] = mapped_column(String(24), nullable=False)
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    codename: Mapped[str] = mapped_column(String(80), nullable=False)
    category: Mapped[str] = mapped_column(String(40), default="budget_heist", nullable=False)
    briefing: Mapped[str] = mapped_column(Text, nullable=False)
    confession_epilogue: Mapped[str] = mapped_column(Text, nullable=False)
    difficulty: Mapped[str] = mapped_column(String(20), default="recruit", nullable=False)
    time_limit_seconds: Mapped[int] = mapped_column(Integer, default=90, nullable=False)
    nodes_json: Mapped[str] = mapped_column(Text, nullable=False)
    links_json: Mapped[str] = mapped_column(Text, nullable=False)
    distractor_hints_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    is_daily: Mapped[bool] = mapped_column(Boolean, default=False, index=True, nullable=False)
    priority: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True, nullable=False)
    created_by_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )


class GoblinConspiracyStory(Base, TimestampMixin):
    """Admin-authored comic conspiracy memo or lore dossier."""

    __tablename__ = "goblin_conspiracy_stories"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    issue_number: Mapped[str] = mapped_column(String(24), nullable=False)
    title: Mapped[str] = mapped_column(String(180), nullable=False)
    department: Mapped[str] = mapped_column(String(80), nullable=False)
    clearance_level: Mapped[str] = mapped_column(
        String(30), default="CLASSIFIED", nullable=False
    )
    summary: Mapped[str] = mapped_column(String(320), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    redacted_secret: Mapped[Optional[str]] = mapped_column(String(320), nullable=True)
    credible_votes: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    tinfoil_votes: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    priority: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True, nullable=False)
    created_by_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )


class GoblinConspiracyScore(Base):
    """Per-user best solve stats for a conspiracy puzzle case."""

    __tablename__ = "goblin_conspiracy_scores"
    __table_args__ = (
        UniqueConstraint("case_id", "user_id", name="uq_goblin_case_user_score"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    case_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("goblin_conspiracy_cases.id", ondelete="CASCADE"), index=True, nullable=False
    )
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    best_score: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    best_time_seconds: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    max_combo: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    solves_count: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )


class GoblinStoryVote(Base):
    """Tracks one credibility reaction vote per user on a conspiracy memo."""

    __tablename__ = "goblin_story_votes"
    __table_args__ = (
        UniqueConstraint("story_id", "user_id", name="uq_goblin_story_vote_user"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    story_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("goblin_conspiracy_stories.id", ondelete="CASCADE"), index=True, nullable=False
    )
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    vote_type: Mapped[str] = mapped_column(String(20), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )
