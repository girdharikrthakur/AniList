"""Add dedicated SQL tables for community tournaments, tier lists, and watch parties.

Revision ID: j4b0d5e6f7a8
Revises: i3a9c4d5e6f7
Create Date: 2026-12-02 18:10:00.000000

"""
from datetime import datetime, timezone
import json
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "j4b0d5e6f7a8"
down_revision: Union[str, None] = "i3a9c4d5e6f7"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _parse_dt(raw: object) -> datetime:
    if isinstance(raw, datetime):
        return raw if raw.tzinfo else raw.replace(tzinfo=timezone.utc)
    if raw:
        try:
            dt = datetime.fromisoformat(str(raw))
            return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        except Exception:
            pass
    return datetime.now(timezone.utc)


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    if "community_tournaments" not in existing_tables:
        op.create_table(
            "community_tournaments",
            sa.Column("id", sa.String(length=64), nullable=False),
            sa.Column("title", sa.String(length=200), nullable=False),
            sa.Column("season", sa.String(length=30), nullable=False),
            sa.Column("year", sa.Integer(), nullable=False),
            sa.Column("status", sa.String(length=20), nullable=False, server_default="active"),
            sa.Column("host_handle", sa.String(length=80), nullable=True),
            sa.Column("created_by_admin", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("competitors_json", sa.Text(), nullable=False, server_default="[]"),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_community_tournaments_status", "community_tournaments", ["status"], unique=False, if_not_exists=True)
        op.create_index("ix_community_tournaments_created_at", "community_tournaments", ["created_at"], unique=False, if_not_exists=True)

    if "community_tournament_votes" not in existing_tables:
        op.create_table(
            "community_tournament_votes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("tournament_id", sa.String(length=64), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=False),
            sa.Column("matchup_id", sa.String(length=32), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["tournament_id"], ["community_tournaments.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("tournament_id", "user_id", "matchup_id", name="uq_tournament_vote_user_matchup"),
        )
        op.create_index("ix_community_tournament_votes_tournament_id", "community_tournament_votes", ["tournament_id"], unique=False, if_not_exists=True)
        op.create_index("ix_community_tournament_votes_user_id", "community_tournament_votes", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("idx_tournament_vote_matchup_anime", "community_tournament_votes", ["tournament_id", "matchup_id", "anime_id"], unique=False, if_not_exists=True)

    if "community_tier_lists" not in existing_tables:
        op.create_table(
            "community_tier_lists",
            sa.Column("id", sa.String(length=64), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=True),
            sa.Column("user_handle", sa.String(length=80), nullable=False),
            sa.Column("title", sa.String(length=200), nullable=False),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("visibility", sa.String(length=20), nullable=False, server_default="public"),
            sa.Column("rows_json", sa.Text(), nullable=False, server_default="[]"),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_community_tier_lists_user_id", "community_tier_lists", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_community_tier_lists_user_handle", "community_tier_lists", ["user_handle"], unique=False, if_not_exists=True)
        op.create_index("ix_community_tier_lists_visibility", "community_tier_lists", ["visibility"], unique=False, if_not_exists=True)
        op.create_index("ix_community_tier_lists_created_at", "community_tier_lists", ["created_at"], unique=False, if_not_exists=True)

    if "watch_party_rooms" not in existing_tables:
        op.create_table(
            "watch_party_rooms",
            sa.Column("id", sa.String(length=64), nullable=False),
            sa.Column("anime_id", sa.Integer(), nullable=False),
            sa.Column("anime_title", sa.String(length=300), nullable=False),
            sa.Column("anime_cover", sa.String(length=1000), nullable=True),
            sa.Column("episode_number", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("room_title", sa.String(length=200), nullable=False),
            sa.Column("host_user_id", sa.Integer(), nullable=True),
            sa.Column("host_handle", sa.String(length=80), nullable=False),
            sa.Column("is_playing", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("current_timestamp_seconds", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("synced_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("active_viewers_json", sa.Text(), nullable=False, server_default="{}"),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["anime_id"], ["anime.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["host_user_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_watch_party_rooms_anime_id", "watch_party_rooms", ["anime_id"], unique=False, if_not_exists=True)
        op.create_index("ix_watch_party_rooms_host_user_id", "watch_party_rooms", ["host_user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_watch_party_rooms_host_handle", "watch_party_rooms", ["host_handle"], unique=False, if_not_exists=True)
        op.create_index("ix_watch_party_rooms_created_at", "watch_party_rooms", ["created_at"], unique=False, if_not_exists=True)

    if "watch_party_messages" not in existing_tables:
        op.create_table(
            "watch_party_messages",
            sa.Column("id", sa.String(length=64), nullable=False),
            sa.Column("room_id", sa.String(length=64), nullable=False),
            sa.Column("user_id", sa.Integer(), nullable=True),
            sa.Column("user_handle", sa.String(length=80), nullable=False),
            sa.Column("user_avatar", sa.String(length=1000), nullable=True),
            sa.Column("timestamp_seconds", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("message", sa.Text(), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.ForeignKeyConstraint(["room_id"], ["watch_party_rooms.id"], ondelete="CASCADE"),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_watch_party_messages_room_id", "watch_party_messages", ["room_id"], unique=False, if_not_exists=True)
        op.create_index("ix_watch_party_messages_user_id", "watch_party_messages", ["user_id"], unique=False, if_not_exists=True)
        op.create_index("ix_watch_party_messages_created_at", "watch_party_messages", ["created_at"], unique=False, if_not_exists=True)

    # Ensure unique constraint on oauth_accounts (provider, provider_user_id)
    if "oauth_accounts" in existing_tables:
        uniques = {uc["name"] for uc in inspector.get_unique_constraints("oauth_accounts") if uc.get("name")}
        if "uq_oauth_provider_user" not in uniques:
            with op.batch_alter_table("oauth_accounts", schema=None) as batch_op:
                batch_op.create_unique_constraint(
                    "uq_oauth_provider_user", ["provider", "provider_user_id"]
                )

    # Migrate legacy SystemSetting JSON blobs into SQL tables idempotently
    if "system_settings" in existing_tables:
        settings_rows = bind.execute(
            sa.text(
                "SELECT key, value_json FROM system_settings WHERE key IN "
                "('community_tournaments_registry_v1', 'community_tier_lists_v1', 'community_watch_party_rooms_v1')"
            )
        ).fetchall()
        for key, raw_json in settings_rows:
            if not raw_json:
                continue
            try:
                data = json.loads(raw_json)
            except Exception:
                continue

            if key == "community_tournaments_registry_v1" and isinstance(data, list):
                for t in data:
                    if not isinstance(t, dict) or not t.get("id"):
                        continue
                    tid = str(t["id"])[:64]
                    exists = bind.execute(
                        sa.text("SELECT 1 FROM community_tournaments WHERE id = :id"),
                        {"id": tid},
                    ).scalar()
                    if not exists:
                        dt = _parse_dt(t.get("created_at"))
                        bind.execute(
                            sa.text(
                                "INSERT INTO community_tournaments "
                                "(id, title, season, year, status, host_handle, created_by_admin, competitors_json, created_at, updated_at) "
                                "VALUES (:id, :title, :season, :year, :status, :host_handle, :created_by_admin, :competitors_json, :created_at, :updated_at)"
                            ),
                            {
                                "id": tid,
                                "title": str(t.get("title") or "Seasonal Championship")[:200],
                                "season": str(t.get("season") or "FALL")[:30],
                                "year": int(t.get("year") or datetime.now(timezone.utc).year),
                                "status": str(t.get("status") or "active")[:20],
                                "host_handle": t.get("host_handle"),
                                "created_by_admin": bool(t.get("created_by_admin", True)),
                                "competitors_json": json.dumps(t.get("competitors") or []),
                                "created_at": dt,
                                "updated_at": dt,
                            },
                        )

            elif key == "community_tier_lists_v1" and isinstance(data, list):
                for tl in data:
                    if not isinstance(tl, dict) or not tl.get("id"):
                        continue
                    tl_id = str(tl["id"])[:64]
                    exists = bind.execute(
                        sa.text("SELECT 1 FROM community_tier_lists WHERE id = :id"),
                        {"id": tl_id},
                    ).scalar()
                    if not exists:
                        c_dt = _parse_dt(tl.get("created_at"))
                        u_dt = _parse_dt(tl.get("updated_at") or tl.get("created_at"))
                        rows_clean = [
                            {"tier": r.get("tier", "S"), "anime_ids": list(r.get("anime_ids") or [])}
                            for r in (tl.get("rows") or [])
                            if isinstance(r, dict)
                        ]
                        bind.execute(
                            sa.text(
                                "INSERT INTO community_tier_lists "
                                "(id, user_id, user_handle, title, description, visibility, rows_json, created_at, updated_at) "
                                "VALUES (:id, NULL, :user_handle, :title, :description, :visibility, :rows_json, :created_at, :updated_at)"
                            ),
                            {
                                "id": tl_id,
                                "user_handle": str(tl.get("user_handle") or "community")[:80],
                                "title": str(tl.get("title") or "Tier List")[:200],
                                "description": tl.get("description"),
                                "visibility": str(tl.get("visibility") or "public")[:20],
                                "rows_json": json.dumps(rows_clean),
                                "created_at": c_dt,
                                "updated_at": u_dt,
                            },
                        )

            elif key == "community_watch_party_rooms_v1" and isinstance(data, dict):
                for rid, room in data.items():
                    if not isinstance(room, dict) or not room.get("anime_id"):
                        continue
                    rid_s = str(rid)[:64]
                    exists = bind.execute(
                        sa.text("SELECT 1 FROM watch_party_rooms WHERE id = :id"),
                        {"id": rid_s},
                    ).scalar()
                    if not exists:
                        anime_exists = bind.execute(
                            sa.text("SELECT 1 FROM anime WHERE id = :aid"),
                            {"aid": int(room["anime_id"])},
                        ).scalar()
                        if not anime_exists:
                            continue
                        c_dt = _parse_dt(room.get("created_at"))
                        s_dt = _parse_dt(room.get("synced_at") or room.get("created_at"))
                        bind.execute(
                            sa.text(
                                "INSERT INTO watch_party_rooms "
                                "(id, anime_id, anime_title, anime_cover, episode_number, room_title, host_user_id, host_handle, "
                                "is_playing, current_timestamp_seconds, synced_at, active_viewers_json, created_at) "
                                "VALUES (:id, :anime_id, :anime_title, :anime_cover, :ep, :room_title, NULL, :host_handle, "
                                ":is_playing, :ts, :synced_at, :viewers, :created_at)"
                            ),
                            {
                                "id": rid_s,
                                "anime_id": int(room["anime_id"]),
                                "anime_title": str(room.get("anime_title") or "Anime")[:300],
                                "anime_cover": room.get("anime_cover"),
                                "ep": int(room.get("episode_number") or 1),
                                "room_title": str(room.get("room_title") or "Watch Party")[:200],
                                "host_handle": str(room.get("host_handle") or "host")[:80],
                                "is_playing": bool(room.get("is_playing", False)),
                                "ts": int(room.get("current_timestamp_seconds") or 0),
                                "synced_at": s_dt,
                                "viewers": json.dumps(room.get("active_viewers") or {}),
                                "created_at": c_dt,
                            },
                        )
                        for m in (room.get("messages") or []):
                            if not isinstance(m, dict) or not m.get("id"):
                                continue
                            bind.execute(
                                sa.text(
                                    "INSERT INTO watch_party_messages "
                                    "(id, room_id, user_id, user_handle, user_avatar, timestamp_seconds, message, created_at) "
                                    "VALUES (:id, :room_id, NULL, :user_handle, :user_avatar, :ts, :message, :created_at)"
                                ),
                                {
                                    "id": str(m["id"])[:64],
                                    "room_id": rid_s,
                                    "user_handle": str(m.get("user_handle") or "user")[:80],
                                    "user_avatar": m.get("user_avatar"),
                                    "ts": int(m.get("timestamp_seconds") or 0),
                                    "message": str(m.get("message") or ""),
                                    "created_at": _parse_dt(m.get("created_at")),
                                },
                            )


def downgrade() -> None:
    for table_name in (
        "watch_party_messages",
        "watch_party_rooms",
        "community_tier_lists",
        "community_tournament_votes",
        "community_tournaments",
    ):
        op.drop_table(table_name)
