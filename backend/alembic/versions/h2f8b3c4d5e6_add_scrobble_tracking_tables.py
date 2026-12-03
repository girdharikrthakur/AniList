"""add scrobble tracking tables

Revision ID: h2f8b3c4d5e6
Revises: d4b8e2f1a9c3
Create Date: 2026-11-28 21:25:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "h2f8b3c4d5e6"
down_revision: Union[str, None] = "d4b8e2f1a9c3"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "scrobble_tokens",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(length=100), nullable=False),
        sa.Column("token_prefix", sa.String(length=20), nullable=False),
        sa.Column("token_hash", sa.String(length=128), nullable=False),
        sa.Column("scopes", sa.String(length=120), nullable=False, server_default="scrobble:write"),
        sa.Column("is_revoked", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("expires_at", sa.DateTime(), nullable=True),
        sa.Column("last_used_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("token_hash"),
    )
    op.create_index("ix_scrobble_tokens_user_id", "scrobble_tokens", ["user_id"], unique=False)
    op.create_index("ix_scrobble_tokens_token_hash", "scrobble_tokens", ["token_hash"], unique=True)
    op.create_index("ix_scrobble_tokens_is_revoked", "scrobble_tokens", ["is_revoked"], unique=False)
    op.create_index("idx_scrobble_tokens_user_active", "scrobble_tokens", ["user_id", "is_revoked"], unique=False)

    op.create_table(
        "scrobble_provider_mappings",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=True),
        sa.Column("provider", sa.String(length=50), nullable=False),
        sa.Column("provider_series_id", sa.String(length=255), nullable=False),
        sa.Column("normalized_title", sa.String(length=500), nullable=True),
        sa.Column("anime_id", sa.Integer(), nullable=False),
        sa.Column("season_number", sa.Integer(), nullable=True),
        sa.Column("episode_offset", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("confidence", sa.Float(), nullable=False, server_default="1.0"),
        sa.Column("verified_by_user", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "user_id",
            "provider",
            "provider_series_id",
            name="uq_scrobble_mapping_user_provider_series",
        ),
    )
    op.create_index("ix_scrobble_provider_mappings_user_id", "scrobble_provider_mappings", ["user_id"], unique=False)
    op.create_index("ix_scrobble_provider_mappings_provider", "scrobble_provider_mappings", ["provider"], unique=False)
    op.create_index("ix_scrobble_provider_mappings_provider_series_id", "scrobble_provider_mappings", ["provider_series_id"], unique=False)
    op.create_index("ix_scrobble_provider_mappings_anime_id", "scrobble_provider_mappings", ["anime_id"], unique=False)
    op.create_index("idx_scrobble_mapping_provider_series", "scrobble_provider_mappings", ["provider", "provider_series_id"], unique=False)

    op.create_table(
        "scrobble_events",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("anime_id", sa.Integer(), nullable=True),
        sa.Column("provider", sa.String(length=50), nullable=False),
        sa.Column("provider_series_id", sa.String(length=255), nullable=True),
        sa.Column("provider_url", sa.String(length=1000), nullable=True),
        sa.Column("raw_title", sa.String(length=500), nullable=False),
        sa.Column("season_number", sa.Integer(), nullable=True),
        sa.Column("parsed_episode", sa.Integer(), nullable=False),
        sa.Column("applied_episode", sa.Integer(), nullable=True),
        sa.Column("progress_percent", sa.Float(), nullable=False),
        sa.Column("watched_seconds", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("duration_seconds", sa.Integer(), nullable=True),
        sa.Column("idempotency_key", sa.String(length=128), nullable=False),
        sa.Column("status", sa.String(length=40), nullable=False),
        sa.Column("confidence", sa.Float(), nullable=True),
        sa.Column("candidate_anime_ids_json", sa.Text(), nullable=True),
        sa.Column("previous_watchlist_status", sa.String(length=50), nullable=True),
        sa.Column("previous_progress", sa.Integer(), nullable=True),
        sa.Column("previous_was_created", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("reason", sa.String(length=255), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "idempotency_key", name="uq_scrobble_event_user_idempotency"),
    )
    op.create_index("ix_scrobble_events_user_id", "scrobble_events", ["user_id"], unique=False)
    op.create_index("ix_scrobble_events_anime_id", "scrobble_events", ["anime_id"], unique=False)
    op.create_index("ix_scrobble_events_provider", "scrobble_events", ["provider"], unique=False)
    op.create_index("ix_scrobble_events_status", "scrobble_events", ["status"], unique=False)
    op.create_index("ix_scrobble_events_created_at", "scrobble_events", ["created_at"], unique=False)
    op.create_index("idx_scrobble_events_user_status_created", "scrobble_events", ["user_id", "status", "created_at"], unique=False)

    op.create_table(
        "scrobble_webhook_integrations",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("provider", sa.String(length=50), nullable=False),
        sa.Column("label", sa.String(length=100), nullable=False),
        sa.Column("webhook_id", sa.String(length=64), nullable=False),
        sa.Column("secret_encrypted", sa.String(length=500), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("last_event_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("webhook_id"),
    )
    op.create_index("ix_scrobble_webhook_integrations_user_id", "scrobble_webhook_integrations", ["user_id"], unique=False)
    op.create_index("ix_scrobble_webhook_integrations_webhook_id", "scrobble_webhook_integrations", ["webhook_id"], unique=True)


def downgrade() -> None:
    op.drop_table("scrobble_webhook_integrations")
    op.drop_table("scrobble_events")
    op.drop_table("scrobble_provider_mappings")
    op.drop_table("scrobble_tokens")
