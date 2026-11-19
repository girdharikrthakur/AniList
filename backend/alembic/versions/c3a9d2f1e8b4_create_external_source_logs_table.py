"""create external source logs table

Revision ID: c3a9d2f1e8b4
Revises: b2f8a1c9d3e5
Create Date: 2026-11-19 21:25:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c3a9d2f1e8b4'
down_revision: Union[str, None] = 'b2f8a1c9d3e5'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'external_source_logs',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('source', sa.String(length=50), nullable=False),
        sa.Column('action', sa.String(length=100), nullable=False),
        sa.Column('item_identifier', sa.String(length=100), nullable=True),
        sa.Column('status', sa.String(length=30), nullable=False),
        sa.Column('http_status', sa.Integer(), nullable=True),
        sa.Column('error_message', sa.Text(), nullable=True),
        sa.Column('latency_ms', sa.Float(), nullable=True),
        sa.Column('request_meta', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_external_source_logs_source', 'external_source_logs', ['source'], unique=False)
    op.create_index('ix_external_source_logs_action', 'external_source_logs', ['action'], unique=False)
    op.create_index('ix_external_source_logs_status', 'external_source_logs', ['status'], unique=False)
    op.create_index('ix_external_source_logs_item_identifier', 'external_source_logs', ['item_identifier'], unique=False)
    op.create_index('ix_external_source_logs_created_at', 'external_source_logs', ['created_at'], unique=False)
    op.create_index('ix_source_logs_source_status_created', 'external_source_logs', ['source', 'status', 'created_at'], unique=False)


def downgrade() -> None:
    op.drop_index('ix_source_logs_source_status_created', table_name='external_source_logs')
    op.drop_index('ix_external_source_logs_created_at', table_name='external_source_logs')
    op.drop_index('ix_external_source_logs_item_identifier', table_name='external_source_logs')
    op.drop_index('ix_external_source_logs_status', table_name='external_source_logs')
    op.drop_index('ix_external_source_logs_action', table_name='external_source_logs')
    op.drop_index('ix_external_source_logs_source', table_name='external_source_logs')
    op.drop_table('external_source_logs')
