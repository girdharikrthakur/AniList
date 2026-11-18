"""Add composite scaling indexes and PostgreSQL trigram search indexes

Revision ID: g1e7a2b9c4d1
Revises: d8a4b2c1e9f0
Create Date: 2026-11-12 21:30:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "g1e7a2b9c4d1"
down_revision: Union[str, Sequence[str], None] = ("a7d2e4c9b103", "d8a4b2c1e9f0")
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_index(
        "idx_anime_status_popularity",
        "anime",
        ["status", "popularity"],
        unique=False,
        if_not_exists=True,
    )
    op.create_index(
        "idx_anime_season_year_pop",
        "anime",
        ["season_year", "season", "popularity"],
        unique=False,
        if_not_exists=True,
    )
    op.create_index(
        "idx_watchlist_user_status_updated",
        "watchlist",
        ["user_id", "status", "updated_at"],
        unique=False,
        if_not_exists=True,
    )
    op.create_index(
        "idx_feed_type_status_pinned_created",
        "feed_posts",
        ["post_type", "status", "is_pinned", "created_at"],
        unique=False,
        if_not_exists=True,
    )
    op.create_index(
        "idx_comment_post_parent_created",
        "post_comments",
        ["post_id", "parent_id", "created_at"],
        unique=False,
        if_not_exists=True,
    )

    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute("CREATE EXTENSION IF NOT EXISTS pg_trgm")
        op.execute(
            "CREATE INDEX IF NOT EXISTS idx_anime_title_romaji_trgm "
            "ON anime USING gin (title_romaji gin_trgm_ops)"
        )
        op.execute(
            "CREATE INDEX IF NOT EXISTS idx_anime_title_english_trgm "
            "ON anime USING gin (title_english gin_trgm_ops)"
        )
        op.execute(
            "CREATE INDEX IF NOT EXISTS idx_feed_posts_title_trgm "
            "ON feed_posts USING gin (title gin_trgm_ops)"
        )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute("DROP INDEX IF EXISTS idx_feed_posts_title_trgm")
        op.execute("DROP INDEX IF EXISTS idx_anime_title_english_trgm")
        op.execute("DROP INDEX IF EXISTS idx_anime_title_romaji_trgm")

    op.drop_index("idx_comment_post_parent_created", table_name="post_comments", if_exists=True)
    op.drop_index("idx_feed_type_status_pinned_created", table_name="feed_posts", if_exists=True)
    op.drop_index("idx_watchlist_user_status_updated", table_name="watchlist", if_exists=True)
    op.drop_index("idx_anime_season_year_pop", table_name="anime", if_exists=True)
    op.drop_index("idx_anime_status_popularity", table_name="anime", if_exists=True)
