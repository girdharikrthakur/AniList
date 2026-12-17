"""Phase 7: Unify Alembic single-source-of-truth schema, aware UTC TIMESTAMPTZ,
missing composite indexes, unique constraints, and partial unique indexes.

Revision ID: t5e6f7a8b9c0
Revises: s4d5e6f7a8b9
Create Date: 2026-12-17 02:15:00.000000
"""

from typing import Dict, List, Sequence, Tuple, Union

from alembic import op
import sqlalchemy as sa


revision: str = "t5e6f7a8b9c0"
down_revision: Union[str, None] = "s4d5e6f7a8b9"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


# Every UTCDateTime column across all models (upgraded to TIMESTAMPTZ on PostgreSQL)
_UTC_DATETIME_COLUMNS: Tuple[Tuple[str, str], ...] = (
    ("admin_audit_logs", "created_at"),
    ("airing_schedule_entries", "synced_at"),
    ("anime", "fetched_at"),
    ("anime", "deleted_at"),
    ("anime", "created_at"),
    ("anime", "updated_at"),
    ("anime_audio_tracks", "updated_at"),
    ("anime_images", "created_at"),
    ("anime_images", "updated_at"),
    ("anime_integrity_audits", "last_audited_at"),
    ("anime_integrity_audits", "last_repaired_at"),
    ("anime_integrity_audits", "next_retry_at"),
    ("anime_integrity_audits", "created_at"),
    ("anime_integrity_audits", "updated_at"),
    ("anime_notification_subscriptions", "created_at"),
    ("anime_ratings", "created_at"),
    ("anime_ratings", "updated_at"),
    ("auth_security_events", "created_at"),
    ("behavior_events", "client_timestamp"),
    ("behavior_events", "created_at"),
    ("community_poll_votes", "created_at"),
    ("community_polls", "closes_at"),
    ("community_polls", "created_at"),
    ("community_tier_list_comments", "created_at"),
    ("community_tier_list_interactions", "created_at"),
    ("community_tier_lists", "created_at"),
    ("community_tier_lists", "updated_at"),
    ("community_tournament_votes", "updated_at"),
    ("community_tournaments", "created_at"),
    ("community_tournaments", "updated_at"),
    ("content_opportunities", "created_at"),
    ("content_opportunities", "updated_at"),
    ("content_performance_metrics", "recorded_at"),
    ("content_research_records", "publication_date"),
    ("content_research_records", "created_at"),
    ("content_schedule_items", "scheduled_for"),
    ("content_schedule_items", "created_at"),
    ("editorial_curations", "deleted_at"),
    ("editorial_curations", "created_at"),
    ("editorial_curations", "updated_at"),
    ("email_otps", "expires_at"),
    ("email_otps", "consumed_at"),
    ("email_otps", "created_at"),
    ("episode_notes", "created_at"),
    ("episode_notes", "updated_at"),
    ("external_source_logs", "created_at"),
    ("feed_posts", "edited_at"),
    ("feed_posts", "reviewed_at"),
    ("feed_posts", "created_at"),
    ("feed_posts", "updated_at"),
    ("generated_content_items", "created_at"),
    ("generated_content_items", "updated_at"),
    ("goblin_conspiracy_cases", "created_at"),
    ("goblin_conspiracy_cases", "updated_at"),
    ("goblin_conspiracy_scores", "updated_at"),
    ("goblin_conspiracy_stories", "created_at"),
    ("goblin_conspiracy_stories", "updated_at"),
    ("goblin_list_entries", "created_at"),
    ("goblin_list_entries", "updated_at"),
    ("goblin_list_sections", "created_at"),
    ("goblin_list_sections", "updated_at"),
    ("goblin_list_tabs", "created_at"),
    ("goblin_list_tabs", "updated_at"),
    ("goblin_story_votes", "updated_at"),
    ("oauth_accounts", "expires_at"),
    ("phone_login_otps", "expires_at"),
    ("phone_login_otps", "consumed_at"),
    ("phone_login_otps", "created_at"),
    ("post_comment_likes", "created_at"),
    ("post_comments", "edited_at"),
    ("post_comments", "created_at"),
    ("post_comments", "updated_at"),
    ("post_hashtags", "created_at"),
    ("post_interactions", "created_at"),
    ("refresh_tokens", "last_used_at"),
    ("refresh_tokens", "expires_at"),
    ("refresh_tokens", "revoked_at"),
    ("refresh_tokens", "created_at"),
    ("scrobble_events", "created_at"),
    ("scrobble_provider_mappings", "created_at"),
    ("scrobble_provider_mappings", "updated_at"),
    ("scrobble_tokens", "expires_at"),
    ("scrobble_tokens", "last_used_at"),
    ("scrobble_tokens", "created_at"),
    ("scrobble_webhook_integrations", "last_event_at"),
    ("scrobble_webhook_integrations", "created_at"),
    ("search_telemetry", "searched_at"),
    ("security_incidents", "detected_at"),
    ("security_incidents", "updated_at"),
    ("security_ip_quarantines", "expires_at"),
    ("security_ip_quarantines", "created_at"),
    ("security_ip_quarantines", "updated_at"),
    ("service_delivery_logs", "created_at"),
    ("sync_logs", "started_at"),
    ("sync_logs", "completed_at"),
    ("system_settings", "updated_at"),
    ("user_behavior_profiles", "last_event_at"),
    ("user_behavior_profiles", "updated_at"),
    ("user_blocks", "created_at"),
    ("user_device_tokens", "last_seen_at"),
    ("user_device_tokens", "created_at"),
    ("user_follows", "created_at"),
    ("user_notifications", "read_at"),
    ("user_notifications", "created_at"),
    ("user_recovery_codes", "consumed_at"),
    ("user_recovery_codes", "created_at"),
    ("user_reports", "resolved_at"),
    ("user_reports", "created_at"),
    ("user_reports", "updated_at"),
    ("user_sms_otps", "expires_at"),
    ("user_sms_otps", "consumed_at"),
    ("user_sms_otps", "created_at"),
    ("user_trusted_devices", "created_at"),
    ("user_trusted_devices", "last_used_at"),
    ("user_trusted_devices", "expires_at"),
    ("users", "preferences_updated_at"),
    ("users", "username_updated_at"),
    ("users", "created_at"),
    ("users", "updated_at"),
    ("watch_party_messages", "created_at"),
    ("watch_party_rooms", "synced_at"),
    ("watch_party_rooms", "created_at"),
    ("watchlist", "started_at"),
    ("watchlist", "completed_at"),
    ("watchlist", "last_synced_at"),
    ("watchlist", "created_at"),
    ("watchlist", "updated_at"),
    ("watchlist_history", "changed_at"),
)


_INDEX_SPECS: Tuple[Tuple[str, str, List[str], bool], ...] = (
    # Phase 7 new performance & FK covering indexes
    ("ix_oauth_accounts_user_id", "oauth_accounts", ["user_id"], False),
    ("ix_user_reports_assigned_admin_id", "user_reports", ["assigned_admin_id"], False),
    (
        "ix_refresh_tokens_user_revoked_expires",
        "refresh_tokens",
        ["user_id", "revoked", "expires_at"],
        False,
    ),
    ("ix_users_role_active_created", "users", ["role", "is_active", "created_at"], False),
    ("ix_feed_posts_author_status_created", "feed_posts", ["author_id", "status", "created_at"], False),
    (
        "ix_tier_lists_vis_hidden_created",
        "community_tier_lists",
        ["visibility", "is_hidden", "created_at"],
        False,
    ),
    (
        "ix_editorial_curations_surface_active_del",
        "editorial_curations",
        ["surface", "is_active", "is_deleted"],
        False,
    ),
    ("ix_sync_logs_job_started", "sync_logs", ["job_name", "started_at"], False),
    ("ix_goblin_entries_sec_active_prio", "goblin_list_entries", ["section_id", "is_active", "priority"], False),
    ("ix_user_notif_cat_created", "user_notifications", ["category", "created_at"], False),
    ("ix_streaming_links_anime_site", "streaming_links", ["anime_id", "site"], False),
    # Model index parity backfills
    ("ix_community_tier_list_comments_author_id", "community_tier_list_comments", ["author_id"], False),
    ("ix_community_tier_list_comments_created_at", "community_tier_list_comments", ["created_at"], False),
    ("ix_community_tier_list_comments_tier_list_id", "community_tier_list_comments", ["tier_list_id"], False),
    (
        "ix_community_tier_list_interactions_tier_list_id",
        "community_tier_list_interactions",
        ["tier_list_id"],
        False,
    ),
    ("ix_community_tier_list_interactions_user_id", "community_tier_list_interactions", ["user_id"], False),
    ("ix_community_tier_lists_is_featured", "community_tier_lists", ["is_featured"], False),
    ("ix_community_tier_lists_is_hidden", "community_tier_lists", ["is_hidden"], False),
    ("ix_community_tier_lists_remixed_from_id", "community_tier_lists", ["remixed_from_id"], False),
    ("ix_post_comments_author_id", "post_comments", ["author_id"], False),
    ("ix_post_comments_id", "post_comments", ["id"], False),
    ("ix_post_comments_linked_anime_id", "post_comments", ["linked_anime_id"], False),
    ("ix_post_interactions_id", "post_interactions", ["id"], False),
    ("ix_refresh_tokens_family_id", "refresh_tokens", ["family_id"], False),
    ("ix_refresh_tokens_user_id", "refresh_tokens", ["user_id"], False),
    ("ix_user_follows_id", "user_follows", ["id"], False),
    ("ix_watch_party_messages_linked_anime_id", "watch_party_messages", ["linked_anime_id"], False),
    ("ix_watch_party_rooms_is_closed", "watch_party_rooms", ["is_closed"], False),
    ("ix_watchlist_anilist_entry_id", "watchlist", ["anilist_entry_id"], False),
)


def _get_existing_indexes(inspector: sa.Inspector, table_name: str) -> set[str]:
    return {idx["name"] for idx in inspector.get_indexes(table_name) if idx.get("name")}


def _create_index_if_missing(
    inspector: sa.Inspector,
    table_name: str,
    index_name: str,
    columns: List[str],
    *,
    unique: bool = False,
) -> None:
    if index_name not in _get_existing_indexes(inspector, table_name):
        op.create_index(index_name, table_name, columns, unique=unique)


def _drop_index_if_exists(
    inspector: sa.Inspector,
    table_name: str,
    index_name: str,
) -> None:
    if index_name in _get_existing_indexes(inspector, table_name):
        op.drop_index(index_name, table_name=table_name)


def _add_missing_columns(inspector: sa.Inspector, tables: set[str]) -> None:
    def _cols(table_name: str) -> set[str]:
        return {c["name"] for c in inspector.get_columns(table_name)}

    if "users" in tables:
        ucols = _cols("users")
        user_additions: List[sa.Column] = [
            sa.Column("avatar_history_json", sa.Text(), nullable=True),
            sa.Column("display_name", sa.String(length=60), nullable=True),
            sa.Column("banner_url", sa.String(length=500), nullable=True),
            sa.Column("bio", sa.String(length=300), nullable=True),
            sa.Column("location", sa.String(length=80), nullable=True),
            sa.Column("website_url", sa.String(length=300), nullable=True),
            sa.Column("profile_accent", sa.String(length=16), nullable=True),
            sa.Column("pinned_post_id", sa.Integer(), nullable=True),
            sa.Column("show_likes_publicly", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("show_watchlist_publicly", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("is_pro", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("profile_completed", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("username_updated_at", sa.DateTime(timezone=True), nullable=True),
        ]
        for col in user_additions:
            if col.name not in ucols:
                op.add_column("users", col)

    if "refresh_tokens" in tables:
        rcols = _cols("refresh_tokens")
        rt_additions: List[sa.Column] = [
            sa.Column("family_id", sa.String(length=36), nullable=True),
            sa.Column("device_name", sa.String(length=120), nullable=False, server_default="Unknown Device"),
            sa.Column("device_type", sa.String(length=24), nullable=False, server_default="unknown"),
            sa.Column("user_agent", sa.String(length=300), nullable=True),
            sa.Column("ip_address", sa.String(length=45), nullable=True),
            sa.Column("last_ip_address", sa.String(length=45), nullable=True),
            sa.Column("last_used_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("revoked_reason", sa.String(length=40), nullable=True),
            sa.Column("replaced_by_id", sa.Integer(), nullable=True),
        ]
        for col in rt_additions:
            if col.name not in rcols:
                op.add_column("refresh_tokens", col)

    if "post_comments" in tables:
        pcols = _cols("post_comments")
        for col in (
            sa.Column("media_url", sa.String(length=1000), nullable=True),
            sa.Column("media_type", sa.String(length=20), nullable=True),
            sa.Column("linked_anime_id", sa.Integer(), nullable=True),
        ):
            if col.name not in pcols:
                op.add_column("post_comments", col)

    if "watch_party_messages" in tables:
        wcols = _cols("watch_party_messages")
        for col in (
            sa.Column("media_url", sa.String(length=1000), nullable=True),
            sa.Column("media_type", sa.String(length=20), nullable=True),
            sa.Column("linked_anime_id", sa.Integer(), nullable=True),
        ):
            if col.name not in wcols:
                op.add_column("watch_party_messages", col)

    if "community_poll_votes" in tables:
        cpcols = _cols("community_poll_votes")
        if "single_slot" not in cpcols:
            op.add_column("community_poll_votes", sa.Column("single_slot", sa.Integer(), nullable=True))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    # 1. Backfill missing tables that previously relied on runtime DDL
    if "airing_schedule_entries" not in tables:
        op.create_table(
            "airing_schedule_entries",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("anime_id", sa.Integer(), sa.ForeignKey("anime.id", ondelete="CASCADE"), nullable=False),
            sa.Column("anilist_id", sa.Integer(), nullable=True),
            sa.Column("anilist_schedule_id", sa.Integer(), nullable=True),
            sa.Column("episode", sa.Integer(), nullable=False),
            sa.Column("airing_at", sa.Integer(), nullable=False),
            sa.Column("is_custom_override", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("source", sa.String(length=30), nullable=False, server_default="anilist"),
            sa.Column("synced_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_airing_schedule_entries_anime_id", "airing_schedule_entries", ["anime_id"])
        op.create_index("ix_airing_schedule_entries_anilist_id", "airing_schedule_entries", ["anilist_id"])
        op.create_index(
            "ix_airing_schedule_entries_anilist_schedule_id",
            "airing_schedule_entries",
            ["anilist_schedule_id"],
            unique=True,
        )
        op.create_index("ix_airing_schedule_entries_airing_at", "airing_schedule_entries", ["airing_at"])
        op.create_index("idx_airing_schedule_airing_at", "airing_schedule_entries", ["airing_at"])
        op.create_index("idx_airing_schedule_anime_ep", "airing_schedule_entries", ["anime_id", "episode"])
        tables.add("airing_schedule_entries")

    if "anime_integrity_audits" not in tables:
        op.create_table(
            "anime_integrity_audits",
            sa.Column("anime_id", sa.Integer(), sa.ForeignKey("anime.id", ondelete="CASCADE"), nullable=False),
            sa.Column("status", sa.String(length=32), nullable=False, server_default="PENDING"),
            sa.Column("completeness_score", sa.Float(), nullable=False, server_default="0"),
            sa.Column("db_verified", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("storage_verified", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("missing_fields_json", sa.Text(), nullable=True),
            sa.Column("broken_assets_json", sa.Text(), nullable=True),
            sa.Column("uncached_assets_count", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("last_audited_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("last_repaired_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("consecutive_failures", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("next_retry_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("last_error", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("anime_id"),
        )
        op.create_index("ix_anime_integrity_audits_status", "anime_integrity_audits", ["status"])
        op.create_index(
            "ix_anime_integrity_audits_last_audited_at",
            "anime_integrity_audits",
            ["last_audited_at"],
        )
        op.create_index("ix_anime_integrity_audits_next_retry_at", "anime_integrity_audits", ["next_retry_at"])
        op.create_index("idx_integrity_status_retry", "anime_integrity_audits", ["status", "next_retry_at"])
        tables.add("anime_integrity_audits")

    if "auth_security_events" not in tables:
        op.create_table(
            "auth_security_events",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
            sa.Column("session_id", sa.Integer(), nullable=True),
            sa.Column("family_id", sa.String(length=36), nullable=True),
            sa.Column("event_type", sa.String(length=50), nullable=False),
            sa.Column("severity", sa.String(length=16), nullable=False, server_default="info"),
            sa.Column("ip_address", sa.String(length=45), nullable=True),
            sa.Column("user_agent", sa.String(length=300), nullable=True),
            sa.Column("device_name", sa.String(length=120), nullable=True),
            sa.Column("metadata_json", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_auth_security_events_user_id", "auth_security_events", ["user_id"])
        op.create_index("ix_auth_security_events_family_id", "auth_security_events", ["family_id"])
        op.create_index("ix_auth_security_events_event_type", "auth_security_events", ["event_type"])
        op.create_index("ix_auth_security_events_created_at", "auth_security_events", ["created_at"])
        tables.add("auth_security_events")

    if "phone_login_otps" not in tables:
        op.create_table(
            "phone_login_otps",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("phone_number", sa.String(length=32), nullable=False),
            sa.Column("code_hash", sa.String(length=64), nullable=False),
            sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("consumed_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_phone_login_otps_phone_number", "phone_login_otps", ["phone_number"])
        tables.add("phone_login_otps")

    if "post_hashtags" not in tables:
        op.create_table(
            "post_hashtags",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("post_id", sa.Integer(), sa.ForeignKey("feed_posts.id", ondelete="CASCADE"), nullable=False),
            sa.Column("tag", sa.String(length=64), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("post_id", "tag", name="uq_post_hashtag_post_tag"),
        )
        op.create_index("ix_post_hashtags_post_id", "post_hashtags", ["post_id"])
        op.create_index("ix_post_hashtags_tag", "post_hashtags", ["tag"])
        tables.add("post_hashtags")

    # 2. Backfill missing columns
    _add_missing_columns(inspector, tables)

    # Refresh inspector state after table/column additions
    inspector = sa.inspect(bind)

    # 3. Single-choice poll unique constraint backfill
    if "community_poll_votes" in tables:
        existing_uqs = {
            u["name"]
            for u in inspector.get_unique_constraints("community_poll_votes")
            if u.get("name")
        }
        existing_idxs = _get_existing_indexes(inspector, "community_poll_votes")
        if (
            "uq_poll_vote_single_choice" not in existing_uqs
            and "uq_poll_vote_single_choice" not in existing_idxs
        ):
            with op.batch_alter_table("community_poll_votes") as batch_op:
                batch_op.create_unique_constraint(
                    "uq_poll_vote_single_choice",
                    ["poll_id", "user_id", "single_slot"],
                )

    # 4. Safe VoiceActor unique constraint (dedupe duplicate rows before applying)
    if "voice_actors" in tables:
        va_uqs = {
            u["name"]
            for u in inspector.get_unique_constraints("voice_actors")
            if u.get("name")
        }
        if "uq_voice_actor_char_name_lang" not in va_uqs:
            bind.execute(
                sa.text(
                    "DELETE FROM voice_actors WHERE id NOT IN ("
                    "SELECT MIN(id) FROM voice_actors GROUP BY character_id, name_full, language"
                    ")"
                )
            )
            with op.batch_alter_table("voice_actors") as batch_op:
                batch_op.create_unique_constraint(
                    "uq_voice_actor_char_name_lang",
                    ["character_id", "name_full", "language"],
                )

    # 5. Partial unique index for global scrobble mappings (user_id IS NULL)
    if "scrobble_provider_mappings" in tables:
        if "uq_scrobble_mapping_global_provider_series" not in _get_existing_indexes(
            inspector, "scrobble_provider_mappings"
        ):
            bind.execute(
                sa.text(
                    "DELETE FROM scrobble_provider_mappings WHERE user_id IS NULL AND id NOT IN ("
                    "SELECT MIN(id) FROM scrobble_provider_mappings "
                    "WHERE user_id IS NULL GROUP BY provider, provider_series_id"
                    ")"
                )
            )
            op.create_index(
                "uq_scrobble_mapping_global_provider_series",
                "scrobble_provider_mappings",
                ["provider", "provider_series_id"],
                unique=True,
                postgresql_where=sa.text("user_id IS NULL"),
                sqlite_where=sa.text("user_id IS NULL"),
            )

    # 6. Create all Phase 7 covering & parity indexes
    for idx_name, tbl_name, cols, is_unique in _INDEX_SPECS:
        if tbl_name in tables:
            _create_index_if_missing(inspector, tbl_name, idx_name, cols, unique=is_unique)

    # 7. PostgreSQL only: upgrade TIMESTAMP WITHOUT TIME ZONE columns -> TIMESTAMPTZ
    if bind.dialect.name == "postgresql":
        by_table: Dict[str, List[str]] = {}
        for tname, cname in _UTC_DATETIME_COLUMNS:
            if tname in tables:
                by_table.setdefault(tname, []).append(cname)
        rows = bind.execute(
            sa.text(
                "SELECT table_name, column_name, data_type "
                "FROM information_schema.columns "
                "WHERE table_schema = current_schema()"
            )
        ).fetchall()
        pg_types = {(r[0], r[1]): r[2] for r in rows}
        for tname, cols in by_table.items():
            for cname in cols:
                dtype = pg_types.get((tname, cname), "")
                if dtype == "timestamp without time zone":
                    op.execute(
                        sa.text(
                            f'ALTER TABLE "{tname}" ALTER COLUMN "{cname}" '
                            f'TYPE TIMESTAMPTZ USING "{cname}" AT TIME ZONE \'UTC\''
                        )
                    )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    # 1. PostgreSQL: revert TIMESTAMPTZ columns back to TIMESTAMP WITHOUT TIME ZONE
    if bind.dialect.name == "postgresql":
        rows = bind.execute(
            sa.text(
                "SELECT table_name, column_name, data_type "
                "FROM information_schema.columns "
                "WHERE table_schema = current_schema()"
            )
        ).fetchall()
        pg_types = {(r[0], r[1]): r[2] for r in rows}
        for tname, cname in _UTC_DATETIME_COLUMNS:
            if tname in tables and pg_types.get((tname, cname)) == "timestamp with time zone":
                op.execute(
                    sa.text(
                        f'ALTER TABLE "{tname}" ALTER COLUMN "{cname}" '
                        f'TYPE TIMESTAMP WITHOUT TIME ZONE USING "{cname}" AT TIME ZONE \'UTC\''
                    )
                )

    # 2. Drop Phase 7 & parity indexes
    for idx_name, tbl_name, _, _ in reversed(_INDEX_SPECS):
        if tbl_name in tables:
            _drop_index_if_exists(inspector, tbl_name, idx_name)

    # 3. Drop scrobble partial unique index & voice_actor unique constraint
    if "scrobble_provider_mappings" in tables:
        _drop_index_if_exists(
            inspector,
            "scrobble_provider_mappings",
            "uq_scrobble_mapping_global_provider_series",
        )

    if "voice_actors" in tables:
        va_uqs = {
            u["name"]
            for u in inspector.get_unique_constraints("voice_actors")
            if u.get("name")
        }
        if "uq_voice_actor_char_name_lang" in va_uqs:
            with op.batch_alter_table("voice_actors") as batch_op:
                batch_op.drop_constraint("uq_voice_actor_char_name_lang", type_="unique")

    if "community_poll_votes" in tables:
        cp_uqs = {
            u["name"]
            for u in inspector.get_unique_constraints("community_poll_votes")
            if u.get("name")
        }
        cp_idxs = _get_existing_indexes(inspector, "community_poll_votes")
        if "uq_poll_vote_single_choice" in cp_uqs:
            with op.batch_alter_table("community_poll_votes") as batch_op:
                batch_op.drop_constraint("uq_poll_vote_single_choice", type_="unique")
        elif "uq_poll_vote_single_choice" in cp_idxs:
            op.drop_index("uq_poll_vote_single_choice", table_name="community_poll_votes")

    # 4. Drop backfilled columns safely
    drop_map: Tuple[Tuple[str, Tuple[str, ...]], ...] = (
        ("community_poll_votes", ("single_slot",)),
        ("watch_party_messages", ("linked_anime_id", "media_type", "media_url")),
        ("post_comments", ("linked_anime_id", "media_type", "media_url")),
        (
            "refresh_tokens",
            (
                "replaced_by_id",
                "revoked_reason",
                "revoked_at",
                "last_used_at",
                "last_ip_address",
                "ip_address",
                "user_agent",
                "device_type",
                "device_name",
                "family_id",
            ),
        ),
        (
            "users",
            (
                "username_updated_at",
                "profile_completed",
                "is_pro",
                "show_watchlist_publicly",
                "show_likes_publicly",
                "pinned_post_id",
                "profile_accent",
                "website_url",
                "location",
                "bio",
                "banner_url",
                "display_name",
                "avatar_history_json",
            ),
        ),
    )
    for tname, col_names in drop_map:
        if tname in tables:
            existing = {c["name"] for c in inspector.get_columns(tname)}
            for cname in col_names:
                if cname in existing:
                    op.drop_column(tname, cname)

    # 5. Drop backfilled tables
    for tname in (
        "post_hashtags",
        "phone_login_otps",
        "auth_security_events",
        "anime_integrity_audits",
        "airing_schedule_entries",
    ):
        if tname in tables:
            op.drop_table(tname)
