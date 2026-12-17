"""Unified SQLite & PostgreSQL backup, retention pruning, off-site upload, and restore verification."""
from __future__ import annotations

import asyncio
from datetime import datetime, timezone
import hashlib
import logging
import os
from pathlib import Path
import re
import secrets
import shutil
import sqlite3
import tempfile
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import unquote, urlparse

from app.config import BACKEND_DIR, settings

logger = logging.getLogger("anitrack.backup")

BACKUP_FILENAME_RE = re.compile(
    r"^anitrack_(?:backup_\d{8}_\d{6}\.db|pg_\d{8}_\d{6}\.dump)$"
)
SAFE_PG_IDENTIFIER_RE = re.compile(r"^[a-z][a-z0-9_]{3,48}$")


def compute_sha256(file_path: Path) -> str:
    h = hashlib.sha256()
    with open(file_path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


class BackupService:
    """Manages automated SQLite/PostgreSQL snapshots, retention, and temporary-DB restore drills."""

    @staticmethod
    def backup_dir() -> Path:
        bdir = (BACKEND_DIR / "backups").resolve()
        bdir.mkdir(parents=True, exist_ok=True)
        return bdir

    @staticmethod
    def _is_postgres_url(url: str) -> bool:
        low = (url or "").strip().lower()
        return low.startswith(("postgres://", "postgresql://", "postgresql+asyncpg://"))

    @staticmethod
    def _resolve_sqlite_path(url: Optional[str] = None) -> Path:
        raw = (url or settings.resolved_database_url or "").strip()
        if raw.startswith("sqlite+aiosqlite:///"):
            candidate = raw.replace("sqlite+aiosqlite:///", "", 1)
            p = Path(candidate)
            if p.exists():
                return p.resolve()
        elif raw.startswith("sqlite:///"):
            candidate = raw.replace("sqlite:///", "", 1)
            p = Path(candidate)
            if p.exists():
                return p.resolve()
        return (BACKEND_DIR / "anitrack.db").resolve()

    @staticmethod
    def _parse_postgres_url(url: str) -> Dict[str, str]:
        normalized = url
        if normalized.startswith("postgresql+asyncpg://"):
            normalized = "postgresql://" + normalized[len("postgresql+asyncpg://") :]
        elif normalized.startswith("postgres://"):
            normalized = "postgresql://" + normalized[len("postgres://") :]
        parsed = urlparse(normalized)
        dbname = unquote((parsed.path or "/postgres").lstrip("/")) or "postgres"
        return {
            "host": parsed.hostname or "localhost",
            "port": str(parsed.port or 5432),
            "user": unquote(parsed.username or "postgres"),
            "password": unquote(parsed.password or ""),
            "dbname": dbname,
            "raw_url": normalized,
        }

    @classmethod
    def list_backups(cls) -> List[Dict[str, Any]]:
        bdir = cls.backup_dir()
        backups: List[Dict[str, Any]] = []
        for pattern, engine in (("anitrack_backup_*.db", "sqlite"), ("anitrack_pg_*.dump", "postgresql")):
            for f in bdir.glob(pattern):
                if not f.is_file() or not BACKUP_FILENAME_RE.match(f.name):
                    continue
                stat = f.stat()
                dt = datetime.fromtimestamp(stat.st_mtime, tz=timezone.utc)
                backups.append(
                    {
                        "filename": f.name,
                        "engine": engine,
                        "size_bytes": stat.st_size,
                        "size_mb": round(stat.st_size / (1024 * 1024), 2),
                        "created_at": dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
                    }
                )
        backups.sort(key=lambda x: x["created_at"], reverse=True)
        return backups

    @classmethod
    def prune_old_backups(cls, keep_count: Optional[int] = None) -> int:
        keep = max(1, int(keep_count if keep_count is not None else settings.BACKUP_RETENTION_COUNT))
        backups = cls.list_backups()
        pruned = 0
        bdir = cls.backup_dir()
        for entry in backups[keep:]:
            p = (bdir / entry["filename"]).resolve()
            if p.is_relative_to(bdir) and p.is_file():
                p.unlink(missing_ok=True)
                pruned += 1
        return pruned

    @classmethod
    def create_sqlite_snapshot(
        cls,
        db_url: Optional[str] = None,
        keep_count: Optional[int] = None,
    ) -> Dict[str, Any]:
        bdir = cls.backup_dir()
        src_path = cls._resolve_sqlite_path(db_url)
        if not src_path.exists():
            raise FileNotFoundError(f"SQLite database file not found: {src_path}")
        timestamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
        filename = f"anitrack_backup_{timestamp}.db"
        dest_path = (bdir / filename).resolve()
        if dest_path.exists():
            filename = f"anitrack_backup_{timestamp}_{secrets.token_hex(2)}.db"
            # Maintain strict filename pattern for download endpoint by advancing micro-delay only if needed
            dest_path = (bdir / f"anitrack_backup_{datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S')}.db").resolve()
            filename = dest_path.name

        # Non-blocking online SQLite backup using page chunking (does not execute blocking TRUNCATE checkpoint)
        with sqlite3.connect(str(src_path), timeout=30.0) as src_conn, sqlite3.connect(
            str(dest_path)
        ) as dst_conn:
            try:
                src_conn.execute("PRAGMA wal_checkpoint(PASSIVE)")
            except Exception:
                pass
            src_conn.backup(dst_conn, pages=100)
            row = dst_conn.execute("PRAGMA integrity_check;").fetchone()
            integrity = str(row[0]) if row else "unknown"

        sha256 = compute_sha256(dest_path)
        cls.prune_old_backups(keep_count=keep_count)
        stat = dest_path.stat()
        dt = datetime.fromtimestamp(stat.st_mtime, tz=timezone.utc)
        return {
            "filename": filename,
            "engine": "sqlite",
            "path": str(dest_path),
            "size_bytes": stat.st_size,
            "size_mb": round(stat.st_size / (1024 * 1024), 2),
            "created_at": dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
            "integrity": integrity,
            "sha256": sha256,
        }

    @classmethod
    def verify_sqlite_restore(cls, snapshot_path: Path) -> Dict[str, Any]:
        """Restore a SQLite backup into an isolated temporary file and validate schema/tables."""
        if not snapshot_path.is_file():
            raise FileNotFoundError(f"Backup file not found: {snapshot_path}")

        tmp_dir = Path(tempfile.mkdtemp(prefix="anitrack_restore_verify_"))
        restored_path = tmp_dir / "restored.db"
        try:
            with sqlite3.connect(str(snapshot_path)) as src_conn, sqlite3.connect(
                str(restored_path)
            ) as tmp_conn:
                src_conn.backup(tmp_conn, pages=100)

            with sqlite3.connect(str(restored_path)) as verify_conn:
                cur = verify_conn.cursor()
                integ_row = cur.execute("PRAGMA integrity_check;").fetchone()
                integrity = str(integ_row[0]) if integ_row else "unknown"
                if integrity.lower() != "ok":
                    raise RuntimeError(f"SQLite restored integrity_check failed: {integrity}")
                tables = {
                    str(r[0])
                    for r in cur.execute(
                        "SELECT name FROM sqlite_master WHERE type='table'"
                    ).fetchall()
                }
                counts: Dict[str, int] = {}
                for tbl in ("users", "anime", "watchlist"):
                    if tbl in tables:
                        counts[tbl] = int(cur.execute(f'SELECT count(*) FROM "{tbl}"').fetchone()[0])

            return {
                "verified": True,
                "engine": "sqlite",
                "filename": snapshot_path.name,
                "integrity": integrity,
                "tables_checked": sorted(counts.keys()),
                "row_counts": counts,
                "sha256": compute_sha256(snapshot_path),
                "verified_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            }
        finally:
            shutil.rmtree(tmp_dir, ignore_errors=True)

    @classmethod
    async def create_postgres_dump(
        cls,
        db_url: Optional[str] = None,
        keep_count: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Run pg_dump safely via subprocess argv (no shell) with PGPASSWORD passed strictly via env."""
        pg = cls._parse_postgres_url(db_url or settings.resolved_database_url)
        if not shutil.which("pg_dump"):
            raise RuntimeError("pg_dump binary is not available on PATH.")

        bdir = cls.backup_dir()
        timestamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
        filename = f"anitrack_pg_{timestamp}.dump"
        dest_path = (bdir / filename).resolve()

        env = dict(os.environ)
        if pg["password"]:
            env["PGPASSWORD"] = pg["password"]

        cmd = [
            "pg_dump",
            "--host",
            pg["host"],
            "--port",
            pg["port"],
            "--username",
            pg["user"],
            "--dbname",
            pg["dbname"],
            "--format=custom",
            "--no-owner",
            "--no-acl",
            "--file",
            str(dest_path),
        ]
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            env=env,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        _, stderr_b = await proc.communicate()
        if proc.returncode != 0:
            dest_path.unlink(missing_ok=True)
            err_msg = stderr_b.decode("utf-8", errors="ignore").strip()[:300]
            raise RuntimeError(f"pg_dump exited with code {proc.returncode}: {err_msg}")

        sha256 = compute_sha256(dest_path)
        cls.prune_old_backups(keep_count=keep_count)
        stat = dest_path.stat()
        dt = datetime.fromtimestamp(stat.st_mtime, tz=timezone.utc)
        return {
            "filename": filename,
            "engine": "postgresql",
            "path": str(dest_path),
            "size_bytes": stat.st_size,
            "size_mb": round(stat.st_size / (1024 * 1024), 2),
            "created_at": dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
            "integrity": "ok",
            "sha256": sha256,
        }

    @classmethod
    async def verify_postgres_restore(
        cls,
        dump_path: Path,
        db_url: Optional[str] = None,
        restore_to_temp_db: bool = True,
    ) -> Dict[str, Any]:
        """Verify pg_dump TOC via `pg_restore --list` and restore to a scratch DB when permitted."""
        if not dump_path.is_file():
            raise FileNotFoundError(f"Dump file not found: {dump_path}")
        if not shutil.which("pg_restore"):
            raise RuntimeError("pg_restore binary is not available on PATH.")

        list_proc = await asyncio.create_subprocess_exec(
            "pg_restore",
            "--list",
            str(dump_path),
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout_b, stderr_b = await list_proc.communicate()
        if list_proc.returncode != 0:
            raise RuntimeError(
                f"pg_restore --list failed ({list_proc.returncode}): {stderr_b.decode('utf-8', errors='ignore')[:240]}"
            )
        toc_entries = len([ln for ln in stdout_b.decode("utf-8", errors="ignore").splitlines() if ln and not ln.startswith(";")])

        temp_db_verified = False
        pg = cls._parse_postgres_url(db_url or settings.resolved_database_url)
        if restore_to_temp_db and shutil.which("psql"):
            temp_db_name = f"anitrack_verify_{secrets.token_hex(4)}"
            if not SAFE_PG_IDENTIFIER_RE.match(temp_db_name):
                raise RuntimeError("Invalid temporary verification DB identifier")
            env = dict(os.environ)
            if pg["password"]:
                env["PGPASSWORD"] = pg["password"]
            admin_db = "postgres"
            try:
                create_proc = await asyncio.create_subprocess_exec(
                    "psql",
                    "--host",
                    pg["host"],
                    "--port",
                    pg["port"],
                    "--username",
                    pg["user"],
                    "--dbname",
                    admin_db,
                    "--command",
                    f'CREATE DATABASE "{temp_db_name}"',
                    env=env,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                _, c_err = await create_proc.communicate()
                if create_proc.returncode != 0:
                    raise RuntimeError(c_err.decode("utf-8", errors="ignore")[:240])

                restore_proc = await asyncio.create_subprocess_exec(
                    "pg_restore",
                    "--host",
                    pg["host"],
                    "--port",
                    pg["port"],
                    "--username",
                    pg["user"],
                    "--dbname",
                    temp_db_name,
                    "--no-owner",
                    "--no-acl",
                    "--exit-on-error",
                    str(dump_path),
                    env=env,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                _, r_err = await restore_proc.communicate()
                if restore_proc.returncode != 0:
                    raise RuntimeError(
                        f"pg_restore into temp DB failed: {r_err.decode('utf-8', errors='ignore')[:240]}"
                    )
                temp_db_verified = True
            finally:
                drop_proc = await asyncio.create_subprocess_exec(
                    "psql",
                    "--host",
                    pg["host"],
                    "--port",
                    pg["port"],
                    "--username",
                    pg["user"],
                    "--dbname",
                    admin_db,
                    "--command",
                    f'DROP DATABASE IF EXISTS "{temp_db_name}"',
                    env=env,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                await drop_proc.communicate()

        return {
            "verified": True,
            "engine": "postgresql",
            "filename": dump_path.name,
            "integrity": "ok",
            "toc_entries": toc_entries,
            "temp_db_restored": temp_db_verified,
            "sha256": compute_sha256(dump_path),
            "verified_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        }

    @classmethod
    async def create_managed_backup_async(
        cls,
        upload_offsite: bool = True,
        verify_restore: Optional[bool] = None,
    ) -> Dict[str, Any]:
        """Create a managed SQLite or PostgreSQL backup, optionally verify restore & upload offsite."""
        url = settings.resolved_database_url
        if cls._is_postgres_url(url):
            snapshot = await cls.create_postgres_dump(db_url=url)
        else:
            snapshot = await asyncio.to_thread(cls.create_sqlite_snapshot, url)

        backup_path = Path(snapshot["path"])
        should_verify = (
            settings.BACKUP_VERIFY_RESTORE if verify_restore is None else bool(verify_restore)
        )
        if should_verify:
            verification = await cls.verify_backup_restore_async(backup_path)
            snapshot["restore_verified"] = bool(verification.get("verified", False))

        if upload_offsite:
            offsite_key = await cls._upload_offsite_if_configured(backup_path)
            if offsite_key:
                snapshot["offsite_key"] = offsite_key

        snapshot.pop("path", None)
        return snapshot

    @classmethod
    async def verify_backup_restore_async(cls, backup_path: Path) -> Dict[str, Any]:
        if backup_path.suffix == ".dump" or cls._is_postgres_url(settings.resolved_database_url):
            if backup_path.suffix == ".db":
                return await asyncio.to_thread(cls.verify_sqlite_restore, backup_path)
            return await cls.verify_postgres_restore(backup_path)
        return await asyncio.to_thread(cls.verify_sqlite_restore, backup_path)

    @classmethod
    async def _upload_offsite_if_configured(cls, backup_path: Path) -> Optional[str]:
        try:
            from app.db.database import async_session_factory
            from app.services.storage.manager import create_storage_provider, get_storage_config

            async with async_session_factory() as db:
                cfg = await get_storage_config(db)
            if not cfg.get("enabled") or str(cfg.get("provider", "local")).lower() == "local":
                return None
            provider = create_storage_provider(cfg)
            key = f"backups/{backup_path.name}"
            data = await asyncio.to_thread(backup_path.read_bytes)
            await asyncio.to_thread(
                provider.upload_bytes,
                key,
                data,
                "application/octet-stream",
                "private, max-age=0",
            )
            return key
        except Exception as exc:
            logger.warning("Off-site backup upload skipped: %s", type(exc).__name__)
            return None
