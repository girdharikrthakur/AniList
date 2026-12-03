"""Add AniList two-way sync metadata columns to watchlist table.

Revision ID: l6d2f7a8b9c0
Revises: k5c1e6f7a8b9
Create Date: 2026-12-03 02:38:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "l6d2f7a8b9c0"
down_revision: Union[str, None] = "k5c1e6f7a8b9"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if "watchlist" in inspector.get_table_names():
        cols = {c["name"] for c in inspector.get_columns("watchlist")}
        if "anilist_entry_id" not in cols:
            op.add_column("watchlist", sa.Column("anilist_entry_id", sa.Integer(), nullable=True))
        if "anilist_updated_at" not in cols:
            op.add_column("watchlist", sa.Column("anilist_updated_at", sa.Integer(), nullable=True))
        if "sync_status" not in cols:
            op.add_column(
                "watchlist",
                sa.Column("sync_status", sa.String(length=24), nullable=False, server_default="LOCAL_ONLY"),
            )
        if "last_synced_at" not in cols:
            op.add_column("watchlist", sa.Column("last_synced_at", sa.DateTime(), nullable=True))
        op.create_index("idx_watchlist_anilist_entry", "watchlist", ["anilist_entry_id"], unique=False)


def downgrade() -> None:
    op.drop_index("idx_watchlist_anilist_entry", table_name="watchlist")
    op.drop_column("watchlist", "last_synced_at")
    op.drop_column("watchlist", "sync_status")
    op.drop_column("watchlist", "anilist_updated_at")
    op.drop_column("watchlist", "anilist_entry_id")
