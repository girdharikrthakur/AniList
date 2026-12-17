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
    RAILWAY_PUBLIC_DOMAIN: Optional[str] = None

    @property
    def resolved_media_base_url(self) -> str:
        """Return configured CDN base URL, Railway public HTTPS origin, or empty string."""
        if self.MEDIA_CDN_BASE_URL and self.MEDIA_CDN_BASE_URL.strip():
            return self.MEDIA_CDN_BASE_URL.strip().rstrip("/")
        if self.RAILWAY_PUBLIC_DOMAIN and self.RAILWAY_PUBLIC_DOMAIN.strip():
            dom = self.RAILWAY_PUBLIC_DOMAIN.strip()
            if dom.startswith(("http://", "https://")):
                return dom.rstrip("/")
            return f"https://{dom.rstrip('/')}"
        return ""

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
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60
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
                        return [str(item).strip().rstrip("/") for item in parsed if str(item).strip()]
                except Exception:
                    pass
            return [origin.strip().rstrip("/") for origin in clean_str.split(",") if origin.strip()]
        if isinstance(v, (list, tuple, set)):
            return [str(item).strip().rstrip("/") for item in v if str(item).strip()]
        return v

    # Reverse Proxy & Trusted Proxy IPs
    TRUSTED_PROXIES: List[str] = ["127.0.0.1", "::1"]
    ENFORCE_TRUSTED_PROXIES: bool = True
    TRUST_PRIVATE_PROXIES: bool = False
    TRUST_CDN_HEADERS: bool = False
    METRICS_TOKEN: Optional[str] = None

    @field_validator("TRUSTED_PROXIES", mode="before")
    @classmethod
    def parse_trusted_proxies(cls, v: Any) -> List[str]:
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
            return [ip.strip() for ip in clean_str.split(",") if ip.strip()]
        if isinstance(v, (list, tuple, set)):
            return [str(item).strip() for item in v if item]
        return v

    # OAuth
    GOOGLE_CLIENT_ID: str = ""
    GITHUB_CLIENT_ID: str = ""
    ANILIST_CLIENT_ID: str = ""
    ANILIST_CLIENT_SECRET: str = ""
    ANILIST_REDIRECT_URI: str = "anitrack://oauth/anilist/callback"
    ANILIST_OAUTH_AUTHORIZE_URL: str = "https://anilist.co/api/v2/oauth/authorize"
    ANILIST_OAUTH_TOKEN_URL: str = "https://anilist.co/api/v2/oauth/token"

    # External APIs / Self-Hosted Proxies
    ANILIST_GRAPHQL_URL: str = "https://graphql.anilist.co"
    JIKAN_ENABLED: bool = False
    JIKAN_REST_URL: str = "http://localhost:8080/v4"
    JIKAN_TIMEOUT_SECONDS: float = 4.0

    # GIF Search Proxy (Admin DB encrypted keys take precedence over env)
    KLIPY_API_KEY: Optional[str] = None
    KLIPY_BASE_URL: str = "https://api.klipy.com/api/v1"
    GIPHY_API_KEY: Optional[str] = None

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

    # Financial Budget Guardrails & Cost-Abuse Caps
    MAX_DAILY_LLM_TOKENS: int = 500_000
    MAX_DAILY_SMS_DISPATCHES: int = 100
    MAX_DAILY_EMAIL_DISPATCHES: int = 1_000

    # Server Logging, Observability & Backups
    LOG_DIR: Path = BACKEND_DIR / "logs"
    LOG_LEVEL: str = "INFO"
    LOG_FORMAT: str = "json"
    LOG_TO_FILE: bool = True
    LOG_MAX_BYTES: int = 10 * 1024 * 1024  # 10 MB per file
    LOG_BACKUP_COUNT: int = 5
    PROMETHEUS_MULTIPROC_DIR: Optional[str] = None
    SENTRY_DSN: Optional[str] = None
    SENTRY_TRACES_SAMPLE_RATE: float = 0.05
    OTEL_ENABLED: bool = False
    OTEL_SERVICE_NAME: str = "anitrack-api"
    OTEL_EXPORTER_OTLP_ENDPOINT: Optional[str] = None
    REQUIRE_REDIS_FOR_READY: bool = True
    REQUIRE_ALEMBIC_READY: bool = True
    BACKUP_RETENTION_COUNT: int = 7
    BACKUP_VERIFY_RESTORE: bool = True

    @model_validator(mode="after")
    def validate_production_secrets(self) -> "Settings":
        """Reject insecure default secrets in staging/production environments."""
        if self.APP_ENV.lower() not in {"development", "dev", "test", "local"}:
            insecure_defaults = {
                "development-secret-key-change-in-production-min-32-chars-long",
                "anitrack-change-me-in-production-32chars-min",
                "change-this-to-a-super-secret-random-key-min-32-chars-in-prod",
            }
            if (
                self.SECRET_KEY in insecure_defaults
                or "change-me" in self.SECRET_KEY.lower()
                or "change-this" in self.SECRET_KEY.lower()
                or len(self.SECRET_KEY) < 32
            ):
                raise ValueError("Non-development SECRET_KEY must be overridden with a 32+ character secret.")
        return self

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=True,
        extra="ignore",
    )


settings = Settings()
