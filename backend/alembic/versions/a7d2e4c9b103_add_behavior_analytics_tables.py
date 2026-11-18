"""add behavior analytics tables

Revision ID: a7d2e4c9b103
Revises: f3c9a1b2d4e5
Create Date: 2026-11-12 21:08:00.000000
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "a7d2e4c9b103"
down_revision: Union[str, Sequence[str], None] = "f3c9a1b2d4e5"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "behavior_events",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=True),
        sa.Column("session_id", sa.String(length=64), nullable=False),
        sa.Column("device_id", sa.String(length=64), nullable=True),
        sa.Column("event_name", sa.String(length=64), nullable=False),
        sa.Column("category", sa.String(length=32), nullable=False),
        sa.Column("screen", sa.String(length=120), nullable=True),
        sa.Column("anime_id", sa.Integer(), nullable=True),
        sa.Column("post_id", sa.Integer(), nullable=True),
        sa.Column("duration_ms", sa.Integer(), nullable=True),
        sa.Column("value", sa.Float(), nullable=True),
        sa.Column("device_class", sa.String(length=24), nullable=True),
        sa.Column("platform", sa.String(length=24), nullable=True),
        sa.Column("properties_json", sa.Text(), nullable=True),
        sa.Column("client_timestamp", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["post_id"], ["feed_posts.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_behavior_events_user_id", "behavior_events", ["user_id"])
    op.create_index("ix_behavior_events_session_id", "behavior_events", ["session_id"])
    op.create_index("ix_behavior_events_device_id", "behavior_events", ["device_id"])
    op.create_index("ix_behavior_events_event_name", "behavior_events", ["event_name"])
    op.create_index("ix_behavior_events_category", "behavior_events", ["category"])
    op.create_index("ix_behavior_events_anime_id", "behavior_events", ["anime_id"])
    op.create_index("ix_behavior_events_post_id", "behavior_events", ["post_id"])
    op.create_index("ix_behavior_events_device_class", "behavior_events", ["device_class"])
    op.create_index("ix_behavior_events_created_at", "behavior_events", ["created_at"])
    op.create_index(
        "ix_behavior_events_user_created",
        "behavior_events",
        ["user_id", "created_at"],
    )
    op.create_index(
        "ix_behavior_events_name_created",
        "behavior_events",
        ["event_name", "created_at"],
    )
    op.create_index(
        "ix_behavior_events_anime_created",
        "behavior_events",
        ["anime_id", "created_at"],
    )

    op.create_table(
        "user_behavior_profiles",
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("genre_scores_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("format_scores_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("era_scores_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("axis_scores_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("active_hours_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("device_counts_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("feature_counts_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column("total_events", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("total_dwell_seconds", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("last_event_at", sa.DateTime(), nullable=True),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("user_id"),
    )


def downgrade() -> None:
    op.drop_table("user_behavior_profiles")
    op.drop_index("ix_behavior_events_anime_created", table_name="behavior_events")
    op.drop_index("ix_behavior_events_name_created", table_name="behavior_events")
    op.drop_index("ix_behavior_events_user_created", table_name="behavior_events")
    op.drop_index("ix_behavior_events_created_at", table_name="behavior_events")
    op.drop_index("ix_behavior_events_device_class", table_name="behavior_events")
    op.drop_index("ix_behavior_events_post_id", table_name="behavior_events")
    op.drop_index("ix_behavior_events_anime_id", table_name="behavior_events")
    op.drop_index("ix_behavior_events_category", table_name="behavior_events")
    op.drop_index("ix_behavior_events_event_name", table_name="behavior_events")
    op.drop_index("ix_behavior_events_device_id", table_name="behavior_events")
    op.drop_index("ix_behavior_events_session_id", table_name="behavior_events")
    op.drop_index("ix_behavior_events_user_id", table_name="behavior_events")
    op.drop_table("behavior_events")
