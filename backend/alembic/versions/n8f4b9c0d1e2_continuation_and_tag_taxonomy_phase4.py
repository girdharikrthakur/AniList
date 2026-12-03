"""Add manga adaptation verification columns, tag taxonomy, and episode canon_type.

Revision ID: n8f4b9c0d1e2
Revises: m7e3a8b9c0d1
Create Date: 2026-12-03 02:59:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "n8f4b9c0d1e2"
down_revision: Union[str, None] = "m7e3a8b9c0d1"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "tag_definitions" not in tables:
        op.create_table(
            "tag_definitions",
            sa.Column("name", sa.String(length=100), nullable=False),
            sa.Column("category", sa.String(length=100), nullable=True),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("is_adult", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.PrimaryKeyConstraint("name"),
        )
        op.create_index("ix_tag_definitions_category", "tag_definitions", ["category"], unique=False)

    if "anime" in tables:
        cols = {c["name"] for c in inspector.get_columns("anime")}
        if "manga_adapted_range" not in cols:
            op.add_column("anime", sa.Column("manga_adapted_range", sa.String(length=80), nullable=True))
        if "manga_skipped_notes" not in cols:
            op.add_column("anime", sa.Column("manga_skipped_notes", sa.Text(), nullable=True))
        if "manga_source_anilist_id" not in cols:
            op.add_column("anime", sa.Column("manga_source_anilist_id", sa.Integer(), nullable=True))
        if "manga_verification_source" not in cols:
            op.add_column("anime", sa.Column("manga_verification_source", sa.String(length=50), nullable=True))

    if "anime_tags" in tables:
        cols = {c["name"] for c in inspector.get_columns("anime_tags")}
        if "category" not in cols:
            op.add_column("anime_tags", sa.Column("category", sa.String(length=100), nullable=True))
        if "description" not in cols:
            op.add_column("anime_tags", sa.Column("description", sa.Text(), nullable=True))

    if "episodes" in tables:
        cols = {c["name"] for c in inspector.get_columns("episodes")}
        if "canon_type" not in cols:
            op.add_column("episodes", sa.Column("canon_type", sa.String(length=30), nullable=True))


def downgrade() -> None:
    op.drop_column("episodes", "canon_type")
    op.drop_column("anime_tags", "description")
    op.drop_column("anime_tags", "category")
    op.drop_column("anime", "manga_verification_source")
    op.drop_column("anime", "manga_source_anilist_id")
    op.drop_column("anime", "manga_skipped_notes")
    op.drop_column("anime", "manga_adapted_range")
    op.drop_index("ix_tag_definitions_category", table_name="tag_definitions")
    op.drop_table("tag_definitions")
