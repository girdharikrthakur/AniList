"""upgrade behavior analytics unified schema

Revision ID: b2f8a1c9d3e5
Revises: e4a7b9c2d1f8
Create Date: 2026-11-19 17:30:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'b2f8a1c9d3e5'
down_revision: Union[str, None] = 'e4a7b9c2d1f8'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    with op.batch_alter_table('behavior_events', schema=None) as batch_op:
        batch_op.add_column(sa.Column('event_version', sa.String(length=16), server_default='1.0', nullable=False))
        batch_op.add_column(sa.Column('anonymous_id', sa.String(length=64), nullable=True))
        batch_op.add_column(sa.Column('referrer_route', sa.String(length=120), nullable=True))
        batch_op.add_column(sa.Column('entity_type', sa.String(length=32), nullable=True))
        batch_op.add_column(sa.Column('entity_id', sa.String(length=64), nullable=True))
        batch_op.add_column(sa.Column('os', sa.String(length=32), nullable=True))
        batch_op.add_column(sa.Column('app_version', sa.String(length=32), nullable=True))

        batch_op.create_index('ix_behavior_events_anonymous_id', ['anonymous_id'], unique=False)
        batch_op.create_index('ix_behavior_events_entity_type', ['entity_type'], unique=False)
        batch_op.create_index('ix_behavior_events_entity_id', ['entity_id'], unique=False)
        batch_op.create_index('ix_behavior_events_entity', ['entity_type', 'entity_id', 'created_at'], unique=False)
        batch_op.create_index('ix_behavior_events_session_created', ['session_id', 'created_at'], unique=False)
        batch_op.create_index('ix_behavior_events_anon_created', ['anonymous_id', 'created_at'], unique=False)


def downgrade() -> None:
    with op.batch_alter_table('behavior_events', schema=None) as batch_op:
        batch_op.drop_index('ix_behavior_events_anon_created')
        batch_op.drop_index('ix_behavior_events_session_created')
        batch_op.drop_index('ix_behavior_events_entity')
        batch_op.drop_index('ix_behavior_events_entity_id')
        batch_op.drop_index('ix_behavior_events_entity_type')
        batch_op.drop_index('ix_behavior_events_anonymous_id')

        batch_op.drop_column('app_version')
        batch_op.drop_column('os')
        batch_op.drop_column('entity_id')
        batch_op.drop_column('entity_type')
        batch_op.drop_column('referrer_route')
        batch_op.drop_column('anonymous_id')
        batch_op.drop_column('event_version')
