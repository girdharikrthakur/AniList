"""Add Goblin List, Goblin Conspiracy puzzle cases, stories, scores, and votes tables.

Revision ID: p1a2b3c4d5e6
Revises: n8f4b9c0d1e2
Create Date: 2026-12-14 04:55:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "p1a2b3c4d5e6"
down_revision: Union[str, None] = "n8f4b9c0d1e2"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "goblin_list_entries" not in tables:
        op.create_table(
            "goblin_list_entries",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("week_label", sa.String(length=48), nullable=False),
            sa.Column("category", sa.String(length=40), nullable=False, server_default="weekly_pick"),
            sa.Column("is_hero", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("priority", sa.Integer(), nullable=False, server_default="10"),
            sa.Column("goblin_verdict", sa.String(length=400), nullable=False),
            sa.Column("chaos_score", sa.Integer(), nullable=False, server_default="85"),
            sa.Column("binge_minutes_estimate", sa.Integer(), nullable=True),
            sa.Column("custom_badge", sa.String(length=40), nullable=True),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("created_by_id", sa.Integer(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["created_by_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_goblin_list_entries_anime_id", "goblin_list_entries", ["anime_id"])
        op.create_index("ix_goblin_list_entries_week_label", "goblin_list_entries", ["week_label"])
        op.create_index("ix_goblin_list_entries_category", "goblin_list_entries", ["category"])
        op.create_index("ix_goblin_list_entries_is_active", "goblin_list_entries", ["is_active"])

    if "goblin_conspiracy_cases" not in tables:
        op.create_table(
            "goblin_conspiracy_cases",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("slug", sa.String(length=80), nullable=False),
            sa.Column("case_number", sa.String(length=24), nullable=False),
            sa.Column("title", sa.String(length=160), nullable=False),
            sa.Column("codename", sa.String(length=80), nullable=False),
            sa.Column("category", sa.String(length=40), nullable=False, server_default="budget_heist"),
            sa.Column("briefing", sa.Text(), nullable=False),
            sa.Column("confession_epilogue", sa.Text(), nullable=False),
            sa.Column("difficulty", sa.String(length=20), nullable=False, server_default="recruit"),
            sa.Column("time_limit_seconds", sa.Integer(), nullable=False, server_default="90"),
            sa.Column("nodes_json", sa.Text(), nullable=False),
            sa.Column("links_json", sa.Text(), nullable=False),
            sa.Column("distractor_hints_json", sa.Text(), nullable=True),
            sa.Column("is_daily", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("priority", sa.Integer(), nullable=False, server_default="10"),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("created_by_id", sa.Integer(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["created_by_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_goblin_conspiracy_cases_slug", "goblin_conspiracy_cases", ["slug"], unique=True)
        op.create_index("ix_goblin_conspiracy_cases_is_daily", "goblin_conspiracy_cases", ["is_daily"])
        op.create_index("ix_goblin_conspiracy_cases_is_active", "goblin_conspiracy_cases", ["is_active"])

    if "goblin_conspiracy_stories" not in tables:
        op.create_table(
            "goblin_conspiracy_stories",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("issue_number", sa.String(length=24), nullable=False),
            sa.Column("title", sa.String(length=180), nullable=False),
            sa.Column("department", sa.String(length=80), nullable=False),
            sa.Column("clearance_level", sa.String(length=30), nullable=False, server_default="CLASSIFIED"),
            sa.Column("summary", sa.String(length=320), nullable=False),
            sa.Column("body", sa.Text(), nullable=False),
            sa.Column("redacted_secret", sa.String(length=320), nullable=True),
            sa.Column("credible_votes", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("tinfoil_votes", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("priority", sa.Integer(), nullable=False, server_default="10"),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("created_by_id", sa.Integer(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["created_by_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_goblin_conspiracy_stories_is_active", "goblin_conspiracy_stories", ["is_active"])

    if "goblin_conspiracy_scores" not in tables:
        op.create_table(
            "goblin_conspiracy_scores",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("case_id", sa.Integer(), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("best_score", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("best_time_seconds", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("max_combo", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("solves_count", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["case_id"], ["goblin_conspiracy_cases.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("case_id", "user_id", name="uq_goblin_case_user_score"),
        )
        op.create_index("ix_goblin_conspiracy_scores_case_id", "goblin_conspiracy_scores", ["case_id"])
        op.create_index("ix_goblin_conspiracy_scores_user_id", "goblin_conspiracy_scores", ["user_id"])

    if "goblin_story_votes" not in tables:
        op.create_table(
            "goblin_story_votes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("story_id", sa.Integer(), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("vote_type", sa.String(length=20), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["story_id"], ["goblin_conspiracy_stories.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("story_id", "user_id", name="uq_goblin_story_vote_user"),
        )
        op.create_index("ix_goblin_story_votes_story_id", "goblin_story_votes", ["story_id"])
        op.create_index("ix_goblin_story_votes_user_id", "goblin_story_votes", ["user_id"])


def downgrade() -> None:
    op.drop_table("goblin_story_votes")
    op.drop_table("goblin_conspiracy_scores")
    op.drop_table("goblin_conspiracy_stories")
    op.drop_table("goblin_conspiracy_cases")
    op.drop_table("goblin_list_entries")
