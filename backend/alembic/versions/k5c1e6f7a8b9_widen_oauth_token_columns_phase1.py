"""Widen oauth_accounts access_token and refresh_token columns to Text for AniList JWT storage.

Revision ID: k5c1e6f7a8b9
Revises: j4b0d5e6f7a8
Create Date: 2026-12-03 02:30:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "k5c1e6f7a8b9"
down_revision: Union[str, None] = "j4b0d5e6f7a8"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name != "sqlite":
        op.alter_column(
            "oauth_accounts",
            "access_token",
            existing_type=sa.String(length=500),
            type_=sa.Text(),
            existing_nullable=True,
        )
        op.alter_column(
            "oauth_accounts",
            "refresh_token",
            existing_type=sa.String(length=500),
            type_=sa.Text(),
            existing_nullable=True,
        )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name != "sqlite":
        op.alter_column(
            "oauth_accounts",
            "access_token",
            existing_type=sa.Text(),
            type_=sa.String(length=500),
            existing_nullable=True,
        )
        op.alter_column(
            "oauth_accounts",
            "refresh_token",
            existing_type=sa.Text(),
            type_=sa.String(length=500),
            existing_nullable=True,
        )
