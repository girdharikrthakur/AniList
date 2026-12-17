"""Add dynamic Goblin List tabs, per-tab hero configuration, and sections.

Revision ID: q2b3c4d5e6f7
Revises: p1a2b3c4d5e6
Create Date: 2026-12-15 00:45:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "q2b3c4d5e6f7"
down_revision: Union[str, None] = "p1a2b3c4d5e6"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "goblin_list_tabs" not in tables:
        op.create_table(
            "goblin_list_tabs",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("slug", sa.String(length=60), nullable=False),
            sa.Column("title", sa.String(length=80), nullable=False),
            sa.Column("icon_key", sa.String(length=32), nullable=False, server_default="crest"),
            sa.Column("sort_order", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("hero_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("hero_badge", sa.String(length=48), nullable=True),
            sa.Column("hero_title", sa.String(length=160), nullable=True),
            sa.Column("hero_subtitle", sa.String(length=400), nullable=True),
            sa.Column("hero_anime_id", sa.Integer(), nullable=True),
            sa.Column("hero_banner_url", sa.String(length=500), nullable=True),
            sa.Column("hero_cta_label", sa.String(length=40), nullable=True),
            sa.Column("created_by_id", sa.Integer(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["hero_anime_id"], ["anime.id"], ondelete="SET NULL"),
            sa.ForeignKeyConstraint(["created_by_id"], ["users.id"], ondelete="SET NULL"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_goblin_list_tabs_slug", "goblin_list_tabs", ["slug"], unique=True)
        op.create_index("ix_goblin_list_tabs_is_active", "goblin_list_tabs", ["is_active"])

    if "goblin_list_sections" not in tables:
        op.create_table(
            "goblin_list_sections",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("tab_id", sa.Integer(), nullable=False),
            sa.Column("title", sa.String(length=100), nullable=False),
            sa.Column("subtitle", sa.String(length=240), nullable=True),
            sa.Column("layout_style", sa.String(length=24), nullable=False, server_default="grid"),
            sa.Column("sort_order", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["tab_id"], ["goblin_list_tabs.id"], ondelete="CASCADE"),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_goblin_list_sections_tab_id", "goblin_list_sections", ["tab_id"])
        op.create_index("ix_goblin_list_sections_is_active", "goblin_list_sections", ["is_active"])

    if "goblin_list_entries" in tables:
        cols = {c["name"] for c in inspector.get_columns("goblin_list_entries")}
        fks = inspector.get_foreign_keys("goblin_list_entries")
        has_section_fk = any(
            fk.get("name") == "fk_goblin_list_entries_section_id"
            or (
                fk.get("referred_table") == "goblin_list_sections"
                and fk.get("constrained_columns") == ["section_id"]
            )
            for fk in fks
        )
        idxs = {
            idx["name"]
            for idx in inspector.get_indexes("goblin_list_entries")
            if idx.get("name")
        }
        has_section_idx = "ix_goblin_list_entries_section_id" in idxs

        if "section_id" not in cols or not has_section_fk or not has_section_idx:
            with op.batch_alter_table("goblin_list_entries", schema=None) as batch_op:
                if "section_id" not in cols:
                    batch_op.add_column(sa.Column("section_id", sa.Integer(), nullable=True))
                if not has_section_fk:
                    batch_op.create_foreign_key(
                        "fk_goblin_list_entries_section_id",
                        "goblin_list_sections",
                        ["section_id"],
                        ["id"],
                        ondelete="SET NULL",
                    )
                if not has_section_idx:
                    batch_op.create_index(
                        "ix_goblin_list_entries_section_id",
                        ["section_id"],
                        unique=False,
                    )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())
    if "goblin_list_entries" in tables:
        cols = {c["name"] for c in inspector.get_columns("goblin_list_entries")}
        idxs = {
            idx["name"]
            for idx in inspector.get_indexes("goblin_list_entries")
            if idx.get("name")
        }
        fks = {
            fk["name"]
            for fk in inspector.get_foreign_keys("goblin_list_entries")
            if fk.get("name")
        }
        with op.batch_alter_table("goblin_list_entries", schema=None) as batch_op:
            if "fk_goblin_list_entries_section_id" in fks:
                batch_op.drop_constraint(
                    "fk_goblin_list_entries_section_id", type_="foreignkey"
                )
            if "ix_goblin_list_entries_section_id" in idxs:
                batch_op.drop_index("ix_goblin_list_entries_section_id")
            if "section_id" in cols:
                batch_op.drop_column("section_id")
    if "goblin_list_sections" in tables:
        op.drop_table("goblin_list_sections")
    if "goblin_list_tabs" in tables:
        op.drop_table("goblin_list_tabs")
