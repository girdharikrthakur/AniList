"""Shared database query helpers (LIKE escaping, bulk reorders)."""

from typing import Sequence, Type

from sqlalchemy import case, update
from sqlalchemy.ext.asyncio import AsyncSession


def escape_like(value: str, escape_char: str = "\\") -> str:
    """Escape SQL LIKE/ILIKE wildcard characters (%, _, escape_char) safely."""
    return (
        value.replace(escape_char, escape_char * 2)
        .replace("%", f"{escape_char}%")
        .replace("_", f"{escape_char}_")
    )


async def bulk_reorder_column(
    db: AsyncSession,
    model: Type,
    column_name: str,
    ordered_ids: Sequence[int],
    *,
    start: int = 1,
) -> None:
    """Update sort/priority order across ordered_ids using one SQL CASE statement."""
    unique_ids: list[int] = list(dict.fromkeys(int(x) for x in ordered_ids))
    if not unique_ids:
        return
    col_attr = getattr(model, column_name)
    order_expr = case(
        {item_id: idx for idx, item_id in enumerate(unique_ids, start=start)},
        value=model.id,
        else_=col_attr,
    )
    await db.execute(
        update(model).where(model.id.in_(unique_ids)).values({column_name: order_expr})
    )
