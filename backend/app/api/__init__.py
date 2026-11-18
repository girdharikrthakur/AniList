from app.api.auth import router as auth_router
from app.api.anime import router as anime_router
from app.api.search import router as search_router
from app.api.watchlist import router as watchlist_router
from app.api.admin import router as admin_router

__all__ = [
    "auth_router",
    "anime_router",
    "search_router",
    "watchlist_router",
    "admin_router",
]
