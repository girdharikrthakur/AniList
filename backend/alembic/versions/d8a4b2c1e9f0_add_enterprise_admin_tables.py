"""add_enterprise_admin_tables

Revision ID: d8a4b2c1e9f0
Revises: c59d1a8e3f2b
Create Date: 2026-11-12 15:40:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = 'd8a4b2c1e9f0'
down_revision: Union[str, None] = 'c59d1a8e3f2b'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'admin_audit_logs',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('actor_id', sa.Integer(), nullable=True),
        sa.Column('actor_username', sa.String(length=80), nullable=False),
        sa.Column('action', sa.String(length=80), nullable=False),
        sa.Column('target_type', sa.String(length=50), nullable=False),
        sa.Column('target_id', sa.String(length=80), nullable=True),
        sa.Column('summary', sa.String(length=500), nullable=False),
        sa.Column('changes_json', sa.Text(), nullable=True),
        sa.Column('ip_address', sa.String(length=64), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(['actor_id'], ['users.id'], ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id'),
    )
    with op.batch_alter_table('admin_audit_logs', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_admin_audit_logs_actor_id'), ['actor_id'], unique=False)
        batch_op.create_index(batch_op.f('ix_admin_audit_logs_action'), ['action'], unique=False)
        batch_op.create_index(batch_op.f('ix_admin_audit_logs_target_type'), ['target_type'], unique=False)
        batch_op.create_index(batch_op.f('ix_admin_audit_logs_created_at'), ['created_at'], unique=False)

    op.create_table(
        'editorial_curations',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('surface', sa.String(length=30), nullable=False),
        sa.Column('slot_key', sa.String(length=60), nullable=False),
        sa.Column('anime_id', sa.Integer(), nullable=False),
        sa.Column('priority', sa.Integer(), nullable=False, server_default='1'),
        sa.Column('custom_title', sa.String(length=255), nullable=True),
        sa.Column('custom_subtitle', sa.String(length=500), nullable=True),
        sa.Column('custom_banner', sa.String(length=500), nullable=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(['anime_id'], ['anime.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
    )
    with op.batch_alter_table('editorial_curations', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_editorial_curations_surface'), ['surface'], unique=False)
        batch_op.create_index(batch_op.f('ix_editorial_curations_slot_key'), ['slot_key'], unique=False)
        batch_op.create_index(batch_op.f('ix_editorial_curations_anime_id'), ['anime_id'], unique=False)

    op.create_table(
        'system_settings',
        sa.Column('key', sa.String(length=100), nullable=False),
        sa.Column('value_json', sa.Text(), nullable=False),
        sa.Column('description', sa.String(length=300), nullable=True),
        sa.Column('updated_by', sa.String(length=80), nullable=True),
        sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.PrimaryKeyConstraint('key'),
    )

    op.create_table(
        'search_telemetry',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('query', sa.String(length=200), nullable=False),
        sa.Column('result_count', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('searched_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.PrimaryKeyConstraint('id'),
    )
    with op.batch_alter_table('search_telemetry', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_search_telemetry_query'), ['query'], unique=False)
        batch_op.create_index(batch_op.f('ix_search_telemetry_searched_at'), ['searched_at'], unique=False)


def downgrade() -> None:
    op.drop_table('search_telemetry')
    op.drop_table('system_settings')
    op.drop_table('editorial_curations')
    op.drop_table('admin_audit_logs')
