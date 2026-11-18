from app.schemas.user import UserResponse, UserUpdate, PasswordChange
from app.schemas.auth import (
    UserRegister,
    UserLogin,
    TokenResponse,
    RefreshTokenRequest,
    OAuthLoginRequest,
)
from app.schemas.anime import (
    AnimeListItem,
    AnimeDetailResponse,
    AnimePagination,
    CharacterResponse,
    VoiceActorResponse,
    EpisodeResponse,
    StreamingLinkResponse,
    StudioResponse,
)
from app.schemas.search import SearchSuggestion, SearchResponse
from app.schemas.watchlist import (
    WatchlistCreate,
    WatchlistUpdate,
    WatchlistResponse,
    WatchlistListResponse,
    WatchlistStatsResponse,
)
from app.schemas.admin import (
    AdminDashboardStats,
    CustomAnimeCreate,
    AnimeImportRequest,
    SyncLogResponse,
)

__all__ = [
    "UserResponse",
    "UserUpdate",
    "PasswordChange",
    "UserRegister",
    "UserLogin",
    "TokenResponse",
    "RefreshTokenRequest",
    "OAuthLoginRequest",
    "AnimeListItem",
    "AnimeDetailResponse",
    "AnimePagination",
    "CharacterResponse",
    "VoiceActorResponse",
    "EpisodeResponse",
    "StreamingLinkResponse",
    "StudioResponse",
    "SearchSuggestion",
    "SearchResponse",
    "WatchlistCreate",
    "WatchlistUpdate",
    "WatchlistResponse",
    "WatchlistListResponse",
    "WatchlistStatsResponse",
    "AdminDashboardStats",
    "CustomAnimeCreate",
    "AnimeImportRequest",
    "SyncLogResponse",
]
