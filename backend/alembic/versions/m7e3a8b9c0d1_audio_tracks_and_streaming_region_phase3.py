"""Add anime_audio_tracks table and regional/audio metadata columns on streaming_links.

Revision ID: m7e3a8b9c0d1
Revises: l6d2f7a8b9c0
Create Date: 2026-12-03 02:46:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "m7e3a8b9c0d1"
down_revision: Union[str, None] = "l6d2f7a8b9c0"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "anime_audio_tracks" not in tables:
        op.create_table(
            "anime_audio_tracks",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("language", sa.String(length=40), nullable=False),
            sa.Column("dub_status", sa.String(length=24), nullable=False, server_default="CONFIRMED"),
            sa.Column("platform", sa.String(length=100), nullable=False, server_default=""),
            sa.Column("verified_source", sa.String(length=50), nullable=False, server_default="anilist_va"),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("anime_id", "language", "platform", name="uq_anime_audio_lang_platform"),
        )
        op.create_index("ix_anime_audio_tracks_anime_id", "anime_audio_tracks", ["anime_id"], unique=False)
        op.create_index("ix_anime_audio_tracks_language", "anime_audio_tracks", ["language"], unique=False)

    if "streaming_links" in tables:
        cols = {c["name"] for c in inspector.get_columns("streaming_links")}
        if "region_codes" not in cols:
            op.add_column("streaming_links", sa.Column("region_codes", sa.String(length=120), nullable=True))
        if "is_free_with_ads" not in cols:
            op.add_column(
                "streaming_links",
                sa.Column("is_free_with_ads", sa.Boolean(), nullable=False, server_default=sa.false()),
            )
        if "audio_languages_csv" not in cols:
            op.add_column("streaming_links", sa.Column("audio_languages_csv", sa.String(length=200), nullable=True))


def downgrade() -> None:
    op.drop_column("streaming_links", "audio_languages_csv")
    op.drop_column("streaming_links", "is_free_with_ads")
    op.drop_column("streaming_links", "region_codes")
    op.drop_index("ix_anime_audio_tracks_language", table_name="anime_audio_tracks")
    op.drop_index("ix_anime_audio_tracks_anime_id", table_name="anime_audio_tracks")
    op.drop_table("anime_audio_tracks")
