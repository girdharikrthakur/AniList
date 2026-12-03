"""add anime fetching and filtering indexes

Revision ID: d4b8e2f1a9c3
Revises: c3a9d2f1e8b4
Create Date: 2026-11-22 05:48:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'd4b8e2f1a9c3'
down_revision: Union[str, None] = 'c3a9d2f1e8b4'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    anime_cols = {c['name'] for c in inspector.get_columns('anime')}
    if 'is_deleted' not in anime_cols:
        op.add_column(
            'anime',
            sa.Column('is_deleted', sa.Boolean(), nullable=False, server_default=sa.false()),
        )
        op.create_index('ix_anime_is_deleted', 'anime', ['is_deleted'], unique=False, if_not_exists=True)

    # 1. Single column indexes
    op.create_index('ix_anime_format', 'anime', ['format'], unique=False, if_not_exists=True)
    op.create_index('ix_anime_trending', 'anime', ['trending'], unique=False, if_not_exists=True)

    # 2. Covering composite indexes for catalog filtering and sorting with is_deleted
    op.create_index('idx_anime_active_popularity', 'anime', ['is_deleted', 'popularity'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_active_score', 'anime', ['is_deleted', 'avg_score'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_active_trending', 'anime', ['is_deleted', 'trending'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_active_status_pop', 'anime', ['is_deleted', 'status', 'popularity'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_active_format_pop', 'anime', ['is_deleted', 'format', 'popularity'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_active_season_pop', 'anime', ['is_deleted', 'season_year', 'season', 'popularity'], unique=False, if_not_exists=True)

    # 3. Relational lookup indexes
    op.create_index('idx_anime_genres_lookup', 'anime_genres', ['genre', 'anime_id'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_tags_lookup', 'anime_tags', ['name', 'anime_id'], unique=False, if_not_exists=True)
    op.create_index('idx_anime_relations_reverse', 'anime_relations', ['related_anime_id', 'relation_type'], unique=False, if_not_exists=True)


def downgrade() -> None:
    op.drop_index('idx_anime_relations_reverse', table_name='anime_relations', if_exists=True)
    op.drop_index('idx_anime_tags_lookup', table_name='anime_tags', if_exists=True)
    op.drop_index('idx_anime_genres_lookup', table_name='anime_genres', if_exists=True)
    op.drop_index('idx_anime_active_season_pop', table_name='anime', if_exists=True)
    op.drop_index('idx_anime_active_format_pop', table_name='anime', if_exists=True)
    op.drop_index('idx_anime_active_status_pop', table_name='anime', if_exists=True)
    op.drop_index('idx_anime_active_trending', table_name='anime', if_exists=True)
    op.drop_index('idx_anime_active_score', table_name='anime', if_exists=True)
    op.drop_index('idx_anime_active_popularity', table_name='anime', if_exists=True)
    op.drop_index('ix_anime_trending', table_name='anime', if_exists=True)
    op.drop_index('ix_anime_format', table_name='anime', if_exists=True)
