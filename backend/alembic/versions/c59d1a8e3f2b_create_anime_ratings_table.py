"""create_anime_ratings_table

Revision ID: c59d1a8e3f2b
Revises: 85ebcff0bf6c
Create Date: 2026-11-12 04:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = 'c59d1a8e3f2b'
down_revision: Union[str, None] = '85ebcff0bf6c'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'anime_ratings',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('anime_id', sa.Integer(), nullable=False),
        sa.Column('rating', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(['anime_id'], ['anime.id'], ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'anime_id', name='uq_user_anime_rating'),
        sa.CheckConstraint('rating >= 1 AND rating <= 10', name='chk_anitrack_rating_range'),
    )
    with op.batch_alter_table('anime_ratings', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_anime_ratings_anime_id'), ['anime_id'], unique=False)
        batch_op.create_index(batch_op.f('ix_anime_ratings_user_id'), ['user_id'], unique=False)


def downgrade() -> None:
    op.drop_table('anime_ratings')
