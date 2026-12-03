"""AI Content Creation & Intelligence Studio Services."""

from app.services.content_studio.opportunity_service import (
    discover_opportunities,
    get_opportunity_by_id,
    update_opportunity_status,
    list_opportunities,
    create_opportunity,
    update_opportunity,
    delete_opportunity,
)

__all__ = [
    "discover_opportunities",
    "get_opportunity_by_id",
    "update_opportunity_status",
    "list_opportunities",
    "create_opportunity",
    "update_opportunity",
    "delete_opportunity",
]
