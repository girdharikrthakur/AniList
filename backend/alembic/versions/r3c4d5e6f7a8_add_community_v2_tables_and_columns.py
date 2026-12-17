"""Add Community v2 polls, comment likes/edit/pin, user blocks, tier list social loop, and watch party upgrades.

Revision ID: r3c4d5e6f7a8
Revises: q2b3c4d5e6f7
Create Date: 2026-12-15 02:45:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "r3c4d5e6f7a8"
down_revision: Union[str, None] = "q2b3c4d5e6f7"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "post_comments" in tables:
        cols = {c["name"] for c in inspector.get_columns("post_comments")}
        if "is_pinned" not in cols or "edited_at" not in cols:
            with op.batch_alter_table("post_comments", schema=None) as batch_op:
                if "is_pinned" not in cols:
                    batch_op.add_column(
                        sa.Column("is_pinned", sa.Boolean(), nullable=False, server_default=sa.false())
                    )
                if "edited_at" not in cols:
                    batch_op.add_column(
                        sa.Column("edited_at", sa.DateTime(timezone=True), nullable=True)
                    )

    if "post_comment_likes" not in tables:
        op.create_table(
            "post_comment_likes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("comment_id", sa.Integer(), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["comment_id"], ["post_comments.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("comment_id", "user_id", name="uq_comment_like_user"),
        )
        op.create_index("ix_post_comment_likes_comment_id", "post_comment_likes", ["comment_id"])
        op.create_index("ix_post_comment_likes_user_id", "post_comment_likes", ["user_id"])

    if "user_blocks" not in tables:
        op.create_table(
            "user_blocks",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("blocker_id", sa.Integer(), nullable=False),
            sa.Column("blocked_id", sa.Integer(), nullable=False),
            sa.Column("reason", sa.String(length=200), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["blocker_id"], ["users.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["blocked_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("blocker_id", "blocked_id", name="uq_user_block_pair"),
        )
        op.create_index("ix_user_blocks_blocker_id", "user_blocks", ["blocker_id"])
        op.create_index("ix_user_blocks_blocked_id", "user_blocks", ["blocked_id"])

    if "community_polls" not in tables:
        op.create_table(
            "community_polls",
            sa.Column("id", sa.String(length=64), nullable=False),
            sa.Column("post_id", sa.Integer(), nullable=True),
            sa.Column("author_id", sa.Integer(), nullable=False),
            sa.Column("question", sa.String(length=280), nullable=False),
            sa.Column("allow_multiple", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("blind_until_voted", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("closes_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("total_votes", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["post_id"], ["feed_posts.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["author_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_community_polls_post_id", "community_polls", ["post_id"])
        op.create_index("ix_community_polls_author_id", "community_polls", ["author_id"])
        op.create_index("ix_community_polls_created_at", "community_polls", ["created_at"])

    if "community_poll_options" not in tables:
        op.create_table(
            "community_poll_options",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("poll_id", sa.String(length=64), nullable=False),
            sa.Column("label", sa.String(length=120), nullable=False),
            sa.Column("sort_order", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("votes_count", sa.Integer(), nullable=False, server_default="0"),
            sa.ForeignKeyConstraint(["poll_id"], ["community_polls.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_community_poll_options_poll_id", "community_poll_options", ["poll_id"])

    if "community_poll_votes" not in tables:
        op.create_table(
            "community_poll_votes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("poll_id", sa.String(length=64), nullable=False),
            sa.Column("option_id", sa.Integer(), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["poll_id"], ["community_polls.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["option_id"], ["community_poll_options.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("poll_id", "user_id", "option_id", name="uq_poll_vote_user_option"),
        )
        op.create_index("ix_community_poll_votes_poll_id", "community_poll_votes", ["poll_id"])
        op.create_index("ix_community_poll_votes_option_id", "community_poll_votes", ["option_id"])
        op.create_index("ix_community_poll_votes_user_id", "community_poll_votes", ["user_id"])

    if "community_tier_lists" in tables:
        cols = {c["name"] for c in inspector.get_columns("community_tier_lists")}
        needed = {
            "likes_count",
            "bookmarks_count",
            "comments_count",
            "remixes_count",
            "remixed_from_id",
            "is_featured",
            "is_hidden",
        }
        if not needed.issubset(cols):
            with op.batch_alter_table("community_tier_lists", schema=None) as batch_op:
                if "likes_count" not in cols:
                    batch_op.add_column(sa.Column("likes_count", sa.Integer(), nullable=False, server_default="0"))
                if "bookmarks_count" not in cols:
                    batch_op.add_column(sa.Column("bookmarks_count", sa.Integer(), nullable=False, server_default="0"))
                if "comments_count" not in cols:
                    batch_op.add_column(sa.Column("comments_count", sa.Integer(), nullable=False, server_default="0"))
                if "remixes_count" not in cols:
                    batch_op.add_column(sa.Column("remixes_count", sa.Integer(), nullable=False, server_default="0"))
                if "remixed_from_id" not in cols:
                    batch_op.add_column(sa.Column("remixed_from_id", sa.String(length=64), nullable=True))
                if "is_featured" not in cols:
                    batch_op.add_column(sa.Column("is_featured", sa.Boolean(), nullable=False, server_default=sa.false()))
                if "is_hidden" not in cols:
                    batch_op.add_column(sa.Column("is_hidden", sa.Boolean(), nullable=False, server_default=sa.false()))

    if "community_tier_list_interactions" not in tables:
        op.create_table(
            "community_tier_list_interactions",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("tier_list_id", sa.String(length=64), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("kind", sa.String(length=20), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["tier_list_id"], ["community_tier_lists.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("tier_list_id", "user_id", "kind", name="uq_tier_list_interaction_user_kind"),
        )
        op.create_index("ix_tl_inter_tl_id", "community_tier_list_interactions", ["tier_list_id"])
        op.create_index("ix_tl_inter_user_id", "community_tier_list_interactions", ["user_id"])

    if "community_tier_list_comments" not in tables:
        op.create_table(
            "community_tier_list_comments",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("tier_list_id", sa.String(length=64), nullable=False),
            sa.Column("author_id", sa.Integer(), nullable=False),
            sa.Column("body", sa.Text(), nullable=False),
            sa.Column("is_deleted", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["tier_list_id"], ["community_tier_lists.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["author_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_tl_comm_tl_id", "community_tier_list_comments", ["tier_list_id"])
        op.create_index("ix_tl_comm_author_id", "community_tier_list_comments", ["author_id"])

    if "watch_party_rooms" in tables:
        cols = {c["name"] for c in inspector.get_columns("watch_party_rooms")}
        needed = {
            "duration_seconds",
            "companion_youtube_id",
            "co_host_handles_json",
            "banned_handles_json",
            "is_closed",
        }
        if not needed.issubset(cols):
            with op.batch_alter_table("watch_party_rooms", schema=None) as batch_op:
                if "duration_seconds" not in cols:
                    batch_op.add_column(sa.Column("duration_seconds", sa.Integer(), nullable=False, server_default="1440"))
                if "companion_youtube_id" not in cols:
                    batch_op.add_column(sa.Column("companion_youtube_id", sa.String(length=32), nullable=True))
                if "co_host_handles_json" not in cols:
                    batch_op.add_column(sa.Column("co_host_handles_json", sa.Text(), nullable=False, server_default="[]"))
                if "banned_handles_json" not in cols:
                    batch_op.add_column(sa.Column("banned_handles_json", sa.Text(), nullable=False, server_default="[]"))
                if "is_closed" not in cols:
                    batch_op.add_column(sa.Column("is_closed", sa.Boolean(), nullable=False, server_default=sa.false()))


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())
    if "watch_party_rooms" in tables:
        cols = {c["name"] for c in inspector.get_columns("watch_party_rooms")}
        with op.batch_alter_table("watch_party_rooms", schema=None) as batch_op:
            for col in ("is_closed", "banned_handles_json", "co_host_handles_json", "companion_youtube_id", "duration_seconds"):
                if col in cols:
                    batch_op.drop_column(col)
    if "community_tier_list_comments" in tables:
        op.drop_table("community_tier_list_comments")
    if "community_tier_list_interactions" in tables:
        op.drop_table("community_tier_list_interactions")
    if "community_tier_lists" in tables:
        cols = {c["name"] for c in inspector.get_columns("community_tier_lists")}
        with op.batch_alter_table("community_tier_lists", schema=None) as batch_op:
            for col in ("is_hidden", "is_featured", "remixed_from_id", "remixes_count", "comments_count", "bookmarks_count", "likes_count"):
                if col in cols:
                    batch_op.drop_column(col)
    for tbl in ("community_poll_votes", "community_poll_options", "community_polls", "user_blocks", "post_comment_likes"):
        if tbl in tables:
            op.drop_table(tbl)
    if "post_comments" in tables:
        cols = {c["name"] for c in inspector.get_columns("post_comments")}
        with op.batch_alter_table("post_comments", schema=None) as batch_op:
            if "edited_at" in cols:
                batch_op.drop_column("edited_at")
            if "is_pinned" in cols:
                batch_op.drop_column("is_pinned")
