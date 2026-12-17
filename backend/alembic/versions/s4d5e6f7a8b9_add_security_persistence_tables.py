"""Add persistent security quarantine jail and security incident records.

Revision ID: s4d5e6f7a8b9
Revises: r3c4d5e6f7a8
Create Date: 2026-12-16 21:50:00.000000
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


revision: str = "s4d5e6f7a8b9"
down_revision: Union[str, None] = "r3c4d5e6f7a8"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())

    if "security_ip_quarantines" not in tables:
        op.create_table(
            "security_ip_quarantines",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("ip_address", sa.String(length=64), nullable=False),
            sa.Column(
                "reason",
                sa.String(length=300),
                nullable=False,
                server_default="Automated security containment",
            ),
            sa.Column(
                "quarantined_by",
                sa.String(length=120),
                nullable=False,
                server_default="system",
            ),
            sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("ip_address"),
        )
        op.create_index(
            "ix_security_ip_quarantines_ip_address",
            "security_ip_quarantines",
            ["ip_address"],
        )
        op.create_index(
            "ix_security_ip_quarantines_is_active",
            "security_ip_quarantines",
            ["is_active"],
        )
        op.create_index(
            "ix_security_ip_quarantines_expires_at",
            "security_ip_quarantines",
            ["expires_at"],
        )

    if "security_incidents" not in tables:
        op.create_table(
            "security_incidents",
            sa.Column("id", sa.String(length=32), nullable=False),
            sa.Column("title", sa.String(length=240), nullable=False),
            sa.Column("severity", sa.String(length=20), nullable=False),
            sa.Column("threat_type", sa.String(length=64), nullable=False),
            sa.Column("source_ip", sa.String(length=64), nullable=False),
            sa.Column("location_hint", sa.String(length=240), nullable=True),
            sa.Column("target_endpoint", sa.String(length=240), nullable=False),
            sa.Column("status", sa.String(length=32), nullable=False),
            sa.Column("is_quarantined", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("threat_score", sa.Float(), nullable=False, server_default="0"),
            sa.Column("attack_flow_json", sa.Text(), nullable=False, server_default="[]"),
            sa.Column("detected_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_security_incidents_severity", "security_incidents", ["severity"])
        op.create_index("ix_security_incidents_threat_type", "security_incidents", ["threat_type"])
        op.create_index("ix_security_incidents_source_ip", "security_incidents", ["source_ip"])
        op.create_index("ix_security_incidents_status", "security_incidents", ["status"])
        op.create_index("ix_security_incidents_detected_at", "security_incidents", ["detected_at"])
        op.create_index(
            "ix_security_incidents_ip_type_detected",
            "security_incidents",
            ["source_ip", "threat_type", "detected_at"],
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())
    if "security_incidents" in tables:
        op.drop_table("security_incidents")
    if "security_ip_quarantines" in tables:
        op.drop_table("security_ip_quarantines")
