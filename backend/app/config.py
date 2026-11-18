from pathlib import Path
from typing import Any, List, Optional
from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent


class Settings(BaseSettings):
    APP_NAME: str = "AniTrack"
    APP_ENV: str = "development"
    DEBUG: bool = True
    API_V1_PREFIX: str = "/api/v1"
    SECRET_KEY: str = "development-secret-key-change-in-production-min-32-chars-long"

    # Database: SQLite async by default; PostgreSQL + optional Read Replica in production
    DATABASE_URL: str = "sqlite+aiosqlite:///./anitrack.db"
    DATABASE_READ_URL: Optional[str] = None
    DB_POOL_SIZE: int = 20
    DB_MAX_OVERFLOW: int = 40
    DB_POOL_RECYCLE: int = 1800

    # Redis Distributed Cache, Sync Versions & Rate Limiting
    REDIS_URL: Optional[str] = None
    RATE_LIMIT_ENABLED: bool = True
    AUTH_RATE_LIMIT_PER_MIN: int = 12
    AUTH_AVAILABILITY_RATE_LIMIT_PER_MIN: int = 30

    # Worker / Startup Behavior (set false on API workers when running separate worker/alembic)
    ENABLE_IN_PROCESS_SCHEDULER: bool = True
    RUN_SCHEMA_CHECK_ON_STARTUP: bool = True
    ANALYTICS_ASYNC_BUFFER: bool = False
    MEDIA_CDN_BASE_URL: Optional[str] = None

    @staticmethod
    def _normalize_db_url(url: str) -> str:
        if not url:
            return url
        # SQLite relative path resolution to avoid CWD issues
        if url.startswith("sqlite+aiosqlite:///./"):
            db_name = url.replace("sqlite+aiosqlite:///./", "")
            abs_path = (BACKEND_DIR / db_name).resolve().as_posix()
            return f"sqlite+aiosqlite:///{abs_path}"
        # Normalize Railway / cloud provider Postgres URLs to asyncpg dialect
        if url.startswith("postgres://"):
            return "postgresql+asyncpg://" + url[len("postgres://") :]
        if url.startswith("postgresql://"):
            return "postgresql+asyncpg://" + url[len("postgresql://") :]
        return url

    @property
    def resolved_database_url(self) -> str:
        """Resolve SQLite relative path or normalize Postgres URLs to asyncpg."""
        return self._normalize_db_url(self.DATABASE_URL)

    @property
    def resolved_read_database_url(self) -> str:
        """Return read-replica URL if configured, otherwise primary DB URL."""
        if not self.DATABASE_READ_URL:
            return self.resolved_database_url
        return self._normalize_db_url(self.DATABASE_READ_URL)

    # JWT
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 15
    REFRESH_TOKEN_EXPIRE_DAYS: int = 7
    ALGORITHM: str = "HS256"

    # CORS
    CORS_ORIGINS: List[str] = [
        "http://localhost:3000",
        "http://localhost:5173",
        "http://localhost:8000",
        "http://localhost:8080",
        "http://127.0.0.1:3000",
        "http://127.0.0.1:5173",
        "http://127.0.0.1:8000",
        "http://127.0.0.1:8080",
    ]

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def parse_cors_origins(cls, v: Any) -> List[str]:
        if isinstance(v, str):
            clean_str = v.strip()
            if clean_str.startswith("["):
                import json
                try:
                    parsed = json.loads(clean_str)
                    if isinstance(parsed, list):
                        return [str(item).strip() for item in parsed if item]
                except Exception:
                    pass
            return [origin.strip() for origin in clean_str.split(",") if origin.strip()]
        if isinstance(v, (list, tuple, set)):
            return [str(item).strip() for item in v if item]
        return v

    # OAuth
    GOOGLE_CLIENT_ID: str = ""
    GITHUB_CLIENT_ID: str = ""

    # External APIs
    ANILIST_GRAPHQL_URL: str = "https://graphql.anilist.co"
    JIKAN_REST_URL: str = "https://api.jikan.moe/v4"

    # Scheduler
    AIRING_SYNC_HOURS: int = 6
    FINISHED_SYNC_DAYS: int = 7

    # Email / SMTP & OTP Verification
    SMTP_HOST: Optional[str] = None
    SMTP_PORT: int = 587
    SMTP_USERNAME: Optional[str] = None
    SMTP_PASSWORD: Optional[str] = None
    SMTP_FROM_EMAIL: str = "noreply@anitrack.local"
    SMTP_FROM_NAME: str = "AniTrack"
    SMTP_USE_TLS: bool = True
    OTP_EXPIRE_MINUTES: int = 10
    OTP_RESEND_COOLDOWN_SECONDS: int = 60
    OTP_MAX_ATTEMPTS: int = 5

    # Server Logging & Crash Telemetry
    LOG_DIR: Path = BACKEND_DIR / "logs"
    LOG_LEVEL: str = "INFO"
    LOG_MAX_BYTES: int = 10 * 1024 * 1024  # 10 MB per file
    LOG_BACKUP_COUNT: int = 5

    @model_validator(mode="after")
    def validate_production_secrets(self) -> "Settings":
        """Reject insecure default secrets when running in production."""
        if self.APP_ENV.lower() in {"production", "prod"}:
            if (
                self.SECRET_KEY == "development-secret-key-change-in-production-min-32-chars-long"
                or len(self.SECRET_KEY) < 32
            ):
                raise ValueError("Production SECRET_KEY must be overridden with a 32+ character secret.")
        return self

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=True,
        extra="ignore",
    )


settings = Settings()
