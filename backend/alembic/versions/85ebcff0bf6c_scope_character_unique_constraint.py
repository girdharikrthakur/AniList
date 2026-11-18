"""scope_character_unique_constraint

Revision ID: 85ebcff0bf6c
Revises: 08cbdc80571a
Create Date: 2026-11-11 00:59:49.061540

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '85ebcff0bf6c'
down_revision: Union[str, None] = '08cbdc80571a'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    with op.batch_alter_table('characters', schema=None) as batch_op:
        batch_op.drop_index(op.f('ix_characters_anilist_char_id'))
        batch_op.create_index(op.f('ix_characters_anilist_char_id'), ['anilist_char_id'], unique=False)
        batch_op.create_unique_constraint('uq_anime_character', ['anime_id', 'anilist_char_id'])


def downgrade() -> None:
    with op.batch_alter_table('characters', schema=None) as batch_op:
        batch_op.drop_constraint('uq_anime_character', type_='unique')
        batch_op.drop_index(op.f('ix_characters_anilist_char_id'))
        batch_op.create_index(op.f('ix_characters_anilist_char_id'), ['anilist_char_id'], unique=True)
