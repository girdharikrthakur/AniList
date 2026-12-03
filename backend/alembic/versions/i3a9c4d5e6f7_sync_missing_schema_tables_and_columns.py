"""sync missing schema tables and columns

Revision ID: i3a9c4d5e6f7
Revises: h2f8b3c4d5e6
Create Date: 2026-12-01 02:35:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "i3a9c4d5e6f7"
down_revision: Union[str, None] = "h2f8b3c4d5e6"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _add_missing_columns(table_name: str, existing_cols: set[str], columns: list[sa.Column]) -> None:
    missing = [col for col in columns if col.name not in existing_cols]
    if not missing:
        return
    with op.batch_alter_table(table_name, schema=None) as batch_op:
        for col in missing:
            batch_op.add_column(col)


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    # ── 1. Missing columns on existing tables ──────────────────────────────
    if "users" in existing_tables:
        user_cols = {c["name"] for c in inspector.get_columns("users")}
        _add_missing_columns(
            "users",
            user_cols,
            [
                sa.Column("custom_permissions_json", sa.Text(), nullable=True),
                sa.Column("preferences_json", sa.Text(), nullable=True),
                sa.Column("preferences_updated_at", sa.DateTime(), nullable=True),
                sa.Column("is_two_factor_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
                sa.Column("two_factor_method", sa.String(length=20), nullable=False, server_default="totp"),
                sa.Column("totp_secret_encrypted", sa.String(length=500), nullable=True),
                sa.Column("phone_number", sa.String(length=32), nullable=True),
                sa.Column("phone_verified", sa.Boolean(), nullable=False, server_default=sa.false()),
                sa.Column("country_code", sa.String(length=10), nullable=True),
                sa.Column("require_2fa_setup_on_login", sa.Boolean(), nullable=False, server_default=sa.false()),
            ],
        )
        op.create_index("ix_users_country_code", "users", ["country_code"], unique=False, if_not_exists=True)

    if "anime" in existing_tables:
        anime_cols = {c["name"] for c in inspector.get_columns("anime")}
        _add_missing_columns(
            "anime",
            anime_cols,
            [
                sa.Column("imdb_id", sa.String(length=50), nullable=True),
                sa.Column("imdb_rating", sa.Float(), nullable=True),
                sa.Column("imdb_votes", sa.String(length=50), nullable=True),
                sa.Column("trailer_url", sa.String(length=500), nullable=True),
                sa.Column("trailer_site", sa.String(length=50), nullable=True),
                sa.Column("trailer_thumbnail", sa.String(length=500), nullable=True),
                sa.Column("age_rating", sa.String(length=50), nullable=True),
                sa.Column("age_rating_guide", sa.String(length=255), nullable=True),
                sa.Column("country_of_origin", sa.String(length=10), nullable=True),
                sa.Column("original_source", sa.String(length=50), nullable=True),
                sa.Column("synonyms_json", sa.Text(), nullable=True),
                sa.Column("staff_json", sa.Text(), nullable=True),
                sa.Column("broadcast_day", sa.String(length=20), nullable=True),
                sa.Column("broadcast_time", sa.String(length=20), nullable=True),
                sa.Column("next_airing_episode_json", sa.Text(), nullable=True),
                sa.Column("relations_json", sa.Text(), nullable=True),
                sa.Column("themes_json", sa.Text(), nullable=True),
                sa.Column("manga_source_type", sa.String(length=50), nullable=True),
                sa.Column("manga_start_chapter", sa.String(length=50), nullable=True),
                sa.Column("manga_start_volume", sa.String(length=50), nullable=True),
                sa.Column("manga_adaptation_notes", sa.Text(), nullable=True),
                sa.Column("manga_read_url", sa.String(length=500), nullable=True),
                sa.Column("is_deleted", sa.Boolean(), nullable=False, server_default=sa.false()),
                sa.Column("deleted_at", sa.DateTime(), nullable=True),
                sa.Column(
                    "deleted_by_id",
                    sa.Integer(),
                    sa.ForeignKey("users.id", name="fk_anime_deleted_by_id", ondelete="SET NULL"),
                    nullable=True,
                ),
            ],
        )
        op.create_index("ix_anime_is_deleted", "anime", ["is_deleted"], unique=False, if_not_exists=True)
        op.create_index("idx_anime_score_popularity", "anime", ["avg_score", "popularity"], unique=False, if_not_exists=True)
        op.create_index("idx_anime_year_score", "anime", ["season_year", "avg_score"], unique=False, if_not_exists=True)

    if "editorial_curations" in existing_tables:
        curation_cols = {c["name"] for c in inspector.get_columns("editorial_curations")}
        _add_missing_columns(
            "editorial_curations",
            curation_cols,
            [
                sa.Column("is_deleted", sa.Boolean(), nullable=False, server_default=sa.false()),
                sa.Column("deleted_at", sa.DateTime(), nullable=True),
                sa.Column(
                    "deleted_by_id",
                    sa.Integer(),
                    sa.ForeignKey("users.id", name="fk_editorial_curations_deleted_by_id", ondelete="SET NULL"),
                    nullable=True,
                ),
            ],
        )
        op.create_index("ix_editorial_curations_is_deleted", "editorial_curations", ["is_deleted"], unique=False, if_not_exists=True)

    if "feed_posts" in existing_tables:
        feed_cols = {c["name"] for c in inspector.get_columns("feed_posts")}
        _add_missing_columns(
            "feed_posts",
            feed_cols,
            [
                sa.Column(
                    "reviewer_id",
                    sa.Integer(),
                    sa.ForeignKey("users.id", name="fk_feed_posts_reviewer_id", ondelete="SET NULL"),
                    nullable=True,
                ),
                sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
                sa.Column("review_notes", sa.Text(), nullable=True),
            ],
        )
        op.create_index("ix_feed_posts_reviewer_id", "feed_posts", ["reviewer_id"], unique=False, if_not_exists=True)

    if "external_source_logs" in existing_tables:
        log_cols = {c["name"] for c in inspector.get_columns("external_source_logs")}
        _add_missing_columns(
            "external_source_logs",
            log_cols,
            [
                sa.Column("is_cached", sa.Boolean(), nullable=False, server_default=sa.false()),
            ],
        )

    # ── 2. Missing tables ──────────────────────────────────────────────────
    if "email_otps" not in existing_tables:
        op.create_table(
            "email_otps",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("email", sa.String(length=255), nullable=False),
            sa.Column("purpose", sa.String(length=32), nullable=False, server_default="email_verification"),
            sa.Column("code_hash", sa.String(length=255), nullable=False),
            sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("expires_at", sa.DateTime(), nullable=False),
            sa.Column("consumed_at", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_email_otps_user_id", "email_otps", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_email_otps_email", "email_otps", ["email"], unique=False, if_not_exists=True)

    if "user_recovery_codes" not in existing_tables:
        op.create_table(
            "user_recovery_codes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("code_hash", sa.String(length=64), nullable=False),
            sa.Column("consumed_at", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_user_recovery_codes_user_id", "user_recovery_codes", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_recovery_codes_code_hash", "user_recovery_codes", ["code_hash"], unique=False, if_not_exists=True)

    if "user_sms_otps" not in existing_tables:
        op.create_table(
            "user_sms_otps",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("phone_number", sa.String(length=32), nullable=False),
            sa.Column("code_hash", sa.String(length=64), nullable=False),
            sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("expires_at", sa.DateTime(), nullable=False),
            sa.Column("consumed_at", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_user_sms_otps_user_id", "user_sms_otps", ["user_id"], unique=False, if_not_exists=True)

    if "user_trusted_devices" not in existing_tables:
        op.create_table(
            "user_trusted_devices",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("device_name", sa.String(length=120), nullable=False, server_default="Unknown Device"),
            sa.Column("token_hash", sa.String(length=64), nullable=False),
            sa.Column("fingerprint_hash", sa.String(length=64), nullable=True),
            sa.Column("ip_address", sa.String(length=45), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("last_used_at", sa.DateTime(), nullable=False),
            sa.Column("expires_at", sa.DateTime(), nullable=False),
            sa.Column("is_revoked", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("token_hash"),
        )
        op.create_index("ix_user_trusted_devices_user_id", "user_trusted_devices", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_trusted_devices_token_hash", "user_trusted_devices", ["token_hash"], unique=True, if_not_exists=True)

    if "episode_notes" not in existing_tables:
        op.create_table(
            "episode_notes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("episode_number", sa.Integer(), nullable=False),
            sa.Column("note_text", sa.Text(), nullable=False),
            sa.Column("rating", sa.Float(), nullable=True),
            sa.Column("is_spoiler", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("user_id", "anime_id", "episode_number", name="uq_user_anime_episode_note"),
        )
        op.create_index("ix_episode_notes_user_id", "episode_notes", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_episode_notes_anime_id", "episode_notes", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("ix_episode_notes_episode_number", "episode_notes", ["episode_number"], unique=False, if_not_exists=True)

    if "anime_images" not in existing_tables:
        op.create_table(
            "anime_images",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("image_url", sa.String(length=1024), nullable=False),
            sa.Column("image_type", sa.String(length=50), nullable=False, server_default="screenshot"),
            sa.Column("source", sa.String(length=50), nullable=False, server_default="admin"),
            sa.Column("caption", sa.String(length=255), nullable=True),
            sa.Column("is_custom", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_anime_images_anime_id", "anime_images", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("idx_anime_images_anime_type", "anime_images", ["anime_id", "image_type"], unique=False, if_not_exists=True)
        op.create_index("idx_anime_images_url", "anime_images", ["anime_id", "image_url"], unique=False, if_not_exists=True)

    if "content_opportunities" not in existing_tables:
        op.create_table(
            "content_opportunities",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("topic", sa.String(length=500), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=True),
            sa.Column("character_id", sa.Integer(), nullable=True),
            sa.Column("score", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("internal_interest", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("momentum", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("external_signals", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("search_interest", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("content_gap", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("freshness", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("rationale_json", sa.Text(), nullable=True),
            sa.Column("target_platforms_json", sa.Text(), nullable=True),
            sa.Column("recommended_formats_json", sa.Text(), nullable=True),
            sa.Column("status", sa.String(length=50), nullable=False, server_default="discovered"),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="SET NULL"),
            sa.ForeignKeyConstraint(["character_id"], ["characters.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_content_opportunities_topic", "content_opportunities", ["topic"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opportunities_anime_id", "content_opportunities", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opportunities_character_id", "content_opportunities", ["character_id"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opportunities_score", "content_opportunities", ["score"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opportunities_status", "content_opportunities", ["status"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opp_score_status", "content_opportunities", ["score", "status"], unique=False, if_not_exists=True)
        op.create_index("ix_content_opp_anime_created", "content_opportunities", ["anime_id", "created_at"], unique=False, if_not_exists=True)

    if "content_research_records" not in existing_tables:
        op.create_table(
            "content_research_records",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("opportunity_id", sa.Integer(), nullable=True),
            sa.Column("query", sa.String(length=500), nullable=False),
            sa.Column("source_name", sa.String(length=100), nullable=False),
            sa.Column("url", sa.String(length=1000), nullable=True),
            sa.Column("findings_json", sa.Text(), nullable=True),
            sa.Column("reliability_score", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("verification_status", sa.String(length=50), nullable=False, server_default="verified_fact"),
            sa.Column("publication_date", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["opportunity_id"], ["content_opportunities.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_content_research_records_opportunity_id", "content_research_records", ["opportunity_id"], unique=False, if_not_exists=True)
        op.create_index("ix_content_research_records_verification_status", "content_research_records", ["verification_status"], unique=False, if_not_exists=True)
        op.create_index("ix_research_opp_status", "content_research_records", ["opportunity_id", "verification_status"], unique=False, if_not_exists=True)

    if "generated_content_items" not in existing_tables:
        op.create_table(
            "generated_content_items",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("opportunity_id", sa.Integer(), nullable=True),
            sa.Column("title", sa.String(length=500), nullable=False),
            sa.Column("platform", sa.String(length=50), nullable=False),
            sa.Column("format", sa.String(length=50), nullable=False),
            sa.Column("topic", sa.String(length=500), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=True),
            sa.Column("character_id", sa.Integer(), nullable=True),
            sa.Column("script_body", sa.Text(), nullable=True),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("hook", sa.Text(), nullable=True),
            sa.Column("hashtags_json", sa.Text(), nullable=True),
            sa.Column("visual_concept", sa.Text(), nullable=True),
            sa.Column("research_context_json", sa.Text(), nullable=True),
            sa.Column("claims_requiring_verification_json", sa.Text(), nullable=True),
            sa.Column("status", sa.String(length=50), nullable=False, server_default="idea"),
            sa.Column("version", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("parent_id", sa.Integer(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="SET NULL"),
            sa.ForeignKeyConstraint(["character_id"], ["characters.id"], ondelete="SET NULL"),
            sa.ForeignKeyConstraint(["opportunity_id"], ["content_opportunities.id"], ondelete="SET NULL"),
            sa.ForeignKeyConstraint(["parent_id"], ["generated_content_items.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_generated_content_items_opportunity_id", "generated_content_items", ["opportunity_id"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_title", "generated_content_items", ["title"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_platform", "generated_content_items", ["platform"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_anime_id", "generated_content_items", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_character_id", "generated_content_items", ["character_id"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_status", "generated_content_items", ["status"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_content_items_parent_id", "generated_content_items", ["parent_id"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_platform_status", "generated_content_items", ["platform", "status"], unique=False, if_not_exists=True)
        op.create_index("ix_generated_anime_created", "generated_content_items", ["anime_id", "created_at"], unique=False, if_not_exists=True)

    if "content_schedule_items" not in existing_tables:
        op.create_table(
            "content_schedule_items",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("content_id", sa.Integer(), nullable=False),
            sa.Column("scheduled_for", sa.DateTime(), nullable=False),
            sa.Column("platform", sa.String(length=50), nullable=False),
            sa.Column("status", sa.String(length=50), nullable=False, server_default="scheduled"),
            sa.Column("notes", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["content_id"], ["generated_content_items.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_content_schedule_items_content_id", "content_schedule_items", ["content_id"], unique=False, if_not_exists=True)
        op.create_index("ix_content_schedule_items_scheduled_for", "content_schedule_items", ["scheduled_for"], unique=False, if_not_exists=True)
        op.create_index("ix_content_schedule_items_status", "content_schedule_items", ["status"], unique=False, if_not_exists=True)
        op.create_index("ix_content_schedule_time_status", "content_schedule_items", ["scheduled_for", "status"], unique=False, if_not_exists=True)

    if "content_performance_metrics" not in existing_tables:
        op.create_table(
            "content_performance_metrics",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("content_id", sa.Integer(), nullable=False),
            sa.Column("platform", sa.String(length=50), nullable=False),
            sa.Column("views", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("watch_time_sec", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("avg_view_duration_sec", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("retention_rate", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("likes", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("comments", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("shares", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("saves", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("subscribers_gained", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("impressions", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("ctr", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("engagement_rate", sa.Float(), nullable=False, server_default="0.0"),
            sa.Column("recorded_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["content_id"], ["generated_content_items.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_content_performance_metrics_content_id", "content_performance_metrics", ["content_id"], unique=False, if_not_exists=True)
        op.create_index("ix_content_performance_metrics_recorded_at", "content_performance_metrics", ["recorded_at"], unique=False, if_not_exists=True)
        op.create_index("ix_content_perf_content_time", "content_performance_metrics", ["content_id", "recorded_at"], unique=False, if_not_exists=True)

    if "user_notifications" not in existing_tables:
        op.create_table(
            "user_notifications",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("category", sa.String(length=32), nullable=False),
            sa.Column("title", sa.String(length=220), nullable=False),
            sa.Column("body", sa.Text(), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=True),
            sa.Column("post_id", sa.Integer(), nullable=True),
            sa.Column("route", sa.String(length=255), nullable=True),
            sa.Column("image_url", sa.String(length=500), nullable=True),
            sa.Column("dedupe_key", sa.String(length=160), nullable=False),
            sa.Column("is_read", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("read_at", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["post_id"], ["feed_posts.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("user_id", "dedupe_key", name="uq_user_notification_dedupe"),
        )
        op.create_index("ix_user_notifications_user_id", "user_notifications", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_category", "user_notifications", ["category"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_anime_id", "user_notifications", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_post_id", "user_notifications", ["post_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_is_read", "user_notifications", ["is_read"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_created_at", "user_notifications", ["created_at"], unique=False, if_not_exists=True)
        op.create_index("ix_user_notifications_user_unread", "user_notifications", ["user_id", "is_read", "created_at"], unique=False, if_not_exists=True)

    if "anime_notification_subscriptions" not in existing_tables:
        op.create_table(
            "anime_notification_subscriptions",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("notify_episodes", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("notify_premiere", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("lead_minutes", sa.Integer(), nullable=False, server_default="15"),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("user_id", "anime_id", name="uq_user_anime_notif_sub"),
        )
        op.create_index("ix_anime_notification_subscriptions_user_id", "anime_notification_subscriptions", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_anime_notification_subscriptions_anime_id", "anime_notification_subscriptions", ["anime_id"], unique=False, if_not_exists=True)

    if "user_device_tokens" not in existing_tables:
        op.create_table(
            "user_device_tokens",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("platform", sa.String(length=24), nullable=False),
            sa.Column("push_token", sa.String(length=512), nullable=False),
            sa.Column("device_name", sa.String(length=120), nullable=True),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("last_seen_at", sa.DateTime(), nullable=False),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("user_id", "platform", "push_token", name="uq_user_device_push_token"),
        )
        op.create_index("ix_user_device_tokens_user_id", "user_device_tokens", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_user_device_tokens_platform", "user_device_tokens", ["platform"], unique=False, if_not_exists=True)

    if "service_delivery_logs" not in existing_tables:
        op.create_table(
            "service_delivery_logs",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("service_type", sa.String(length=40), nullable=False),
            sa.Column("operation", sa.String(length=60), nullable=False),
            sa.Column("provider", sa.String(length=40), nullable=False),
            sa.Column("status", sa.String(length=24), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=True),
            sa.Column("target_masked", sa.String(length=160), nullable=True),
            sa.Column("latency_ms", sa.Integer(), nullable=True),
            sa.Column("error_code", sa.String(length=64), nullable=True),
            sa.Column("error_detail", sa.String(length=500), nullable=True),
            sa.Column("metadata_json", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_service_delivery_logs_service_type", "service_delivery_logs", ["service_type"], unique=False, if_not_exists=True)
        op.create_index("ix_service_delivery_logs_operation", "service_delivery_logs", ["operation"], unique=False, if_not_exists=True)
        op.create_index("ix_service_delivery_logs_status", "service_delivery_logs", ["status"], unique=False, if_not_exists=True)
        op.create_index("ix_service_delivery_logs_user_id", "service_delivery_logs", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_service_delivery_logs_created_at", "service_delivery_logs", ["created_at"], unique=False, if_not_exists=True)
        op.create_index("idx_service_logs_type_status_created", "service_delivery_logs", ["service_type", "status", "created_at"], unique=False, if_not_exists=True)


def downgrade() -> None:
    for table_name in (
        "service_delivery_logs",
        "user_device_tokens",
        "anime_notification_subscriptions",
        "user_notifications",
        "content_performance_metrics",
        "content_schedule_items",
        "generated_content_items",
        "content_research_records",
        "content_opportunities",
        "anime_images",
        "episode_notes",
        "user_trusted_devices",
        "user_sms_otps",
        "user_recovery_codes",
        "email_otps",
    ):
        op.drop_table(table_name)
