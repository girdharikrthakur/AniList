"""add anime start and end dates and backfill

Revision ID: e4a7b9c2d1f8
Revises: 600c51254e39
Create Date: 2026-11-19 00:05:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'e4a7b9c2d1f8'
down_revision: Union[str, None] = '600c51254e39'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # 1. Add columns to anime table
    with op.batch_alter_table('anime', schema=None) as batch_op:
        batch_op.add_column(sa.Column('start_date', sa.Date(), nullable=True))
        batch_op.add_column(sa.Column('end_date', sa.Date(), nullable=True))
        batch_op.create_index(batch_op.f('ix_anime_start_date'), ['start_date'], unique=False)
        batch_op.create_index(batch_op.f('ix_anime_end_date'), ['end_date'], unique=False)

    # 2. Backfill start_date and end_date from episodes
    conn = op.get_bind()
    conn.execute(sa.text("""
        UPDATE anime
        SET start_date = (
            SELECT MIN(air_date)
            FROM episodes
            WHERE episodes.anime_id = anime.id AND episodes.air_date IS NOT NULL
        )
        WHERE start_date IS NULL
    """))

    conn.execute(sa.text("""
        UPDATE anime
        SET end_date = (
            SELECT MAX(air_date)
            FROM episodes
            WHERE episodes.anime_id = anime.id AND episodes.air_date IS NOT NULL
        )
        WHERE end_date IS NULL AND status = 'FINISHED'
    """))

    # 3. Fallback for anime without episode air dates using season & season_year
    if conn.dialect.name == "sqlite":
        conn.execute(sa.text("""
            UPDATE anime
            SET start_date = CASE
                WHEN season = 'WINTER' THEN printf('%04d-01-01', season_year)
                WHEN season = 'SPRING' THEN printf('%04d-04-01', season_year)
                WHEN season = 'SUMMER' THEN printf('%04d-07-01', season_year)
                WHEN season = 'FALL' THEN printf('%04d-10-01', season_year)
                ELSE printf('%04d-01-01', season_year)
            END
            WHERE start_date IS NULL AND season_year IS NOT NULL
        """))

        conn.execute(sa.text("""
            UPDATE anime
            SET end_date = CASE
                WHEN season = 'WINTER' THEN printf('%04d-03-31', season_year)
                WHEN season = 'SPRING' THEN printf('%04d-06-30', season_year)
                WHEN season = 'SUMMER' THEN printf('%04d-09-30', season_year)
                WHEN season = 'FALL' THEN printf('%04d-12-31', season_year)
                ELSE printf('%04d-12-31', season_year)
            END
            WHERE end_date IS NULL AND status = 'FINISHED' AND season_year IS NOT NULL
        """))
    else:
        conn.execute(sa.text("""
            UPDATE anime
            SET start_date = CASE
                WHEN season = 'WINTER' THEN MAKE_DATE(season_year, 1, 1)
                WHEN season = 'SPRING' THEN MAKE_DATE(season_year, 4, 1)
                WHEN season = 'SUMMER' THEN MAKE_DATE(season_year, 7, 1)
                WHEN season = 'FALL' THEN MAKE_DATE(season_year, 10, 1)
                ELSE MAKE_DATE(season_year, 1, 1)
            END
            WHERE start_date IS NULL AND season_year IS NOT NULL AND season_year BETWEEN 1900 AND 2200
        """))

        conn.execute(sa.text("""
            UPDATE anime
            SET end_date = CASE
                WHEN season = 'WINTER' THEN MAKE_DATE(season_year, 3, 31)
                WHEN season = 'SPRING' THEN MAKE_DATE(season_year, 6, 30)
                WHEN season = 'SUMMER' THEN MAKE_DATE(season_year, 9, 30)
                WHEN season = 'FALL' THEN MAKE_DATE(season_year, 12, 31)
                ELSE MAKE_DATE(season_year, 12, 31)
            END
            WHERE end_date IS NULL AND status = 'FINISHED' AND season_year IS NOT NULL AND season_year BETWEEN 1900 AND 2200
        """))


def downgrade() -> None:
    with op.batch_alter_table('anime', schema=None) as batch_op:
        batch_op.drop_index(batch_op.f('ix_anime_end_date'))
        batch_op.drop_index(batch_op.f('ix_anime_start_date'))
        batch_op.drop_column('end_date')
        batch_op.drop_column('start_date')
