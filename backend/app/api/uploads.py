import asyncio
import io
import logging
from pathlib import Path
from typing import Optional
import uuid
from PIL import Image, ImageOps
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import BACKEND_DIR, settings
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db
from app.dependencies import get_current_user
from app.models.user import User
from app.services.storage.manager import create_storage_provider, get_storage_config

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/uploads", tags=["Uploads"])

MEDIA_ROOT = BACKEND_DIR / "media"
UPLOADS_DIR = MEDIA_ROOT / "uploads"
ALLOWED_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".mp4", ".webm", ".mp3", ".wav"}
ALLOWED_IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
AVATAR_ALLOWED_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}
_EXT_TO_MIME = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".gif": "image/gif",
    ".mp4": "video/mp4",
    ".webm": "video/webm",
    ".mp3": "audio/mpeg",
    ".wav": "audio/wav",
}
MAX_UPLOAD_BYTES = 50 * 1024 * 1024  # 50 MB
MAX_IMAGE_BYTES = 10 * 1024 * 1024  # 10 MB
AVATAR_MAX_BYTES = 2 * 1024 * 1024  # 2 MB
AVATAR_MIN_DIM = 128
AVATAR_MAX_DIM = 2048
_READ_CHUNK_BYTES = 64 * 1024


def _matches_image_magic(raw: bytes, ext: str) -> bool:
    """Verify binary file signature matches the declared image extension."""
    if ext == ".png":
        return raw.startswith(b"\x89PNG\r\n\x1a\n")
    if ext in {".jpg", ".jpeg"}:
        return raw.startswith(b"\xff\xd8\xff")
    if ext == ".gif":
        return raw.startswith(b"GIF87a") or raw.startswith(b"GIF89a")
    if ext == ".webp":
        return len(raw) >= 12 and raw[:4] == b"RIFF" and raw[8:12] == b"WEBP"
    return False


def _matches_media_magic(raw: bytes, ext: str) -> bool:
    """Verify binary signature for video/audio or image files."""
    if ext in ALLOWED_IMAGE_EXTENSIONS:
        return _matches_image_magic(raw, ext)
    if ext == ".mp4":
        return len(raw) >= 12 and (raw[4:8] == b"ftyp" or raw[4:8] == b"moov")
    if ext == ".webm":
        return raw.startswith(b"\x1a\x45\xdf\xa3")
    if ext == ".mp3":
        if raw.startswith(b"ID3"):
            return True
        return len(raw) >= 2 and raw[0] == 0xFF and (raw[1] & 0xE0) == 0xE0
    if ext == ".wav":
        return len(raw) >= 12 and raw[:4] == b"RIFF" and raw[8:12] == b"WAVE"
    return False


def _sanitize_and_reencode_image(
    raw_bytes: bytes,
    ext: str,
    *,
    min_dim: int = 1,
    max_dim: int = 8000,
) -> tuple[bytes, int, int]:
    """Strip EXIF, validate min/max dimensions, and re-encode to eliminate embedded payloads."""
    try:
        with Image.open(io.BytesIO(raw_bytes)) as img:
            img.verify()

        with Image.open(io.BytesIO(raw_bytes)) as img:
            width, height = img.width, img.height
            if width < min_dim or height < min_dim:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Image resolution {width}x{height} px is too small. Minimum required is {min_dim}x{min_dim} px.",
                )
            if width > max_dim or height > max_dim:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Image resolution {width}x{height} px exceeds the {max_dim}x{max_dim} px maximum limit.",
                )

            out_buf = io.BytesIO()
            if ext == ".png":
                img.save(out_buf, format="PNG", optimize=True)
            elif ext in {".jpg", ".jpeg"}:
                rgb_img = img.convert("RGB") if img.mode in ("RGBA", "LA", "P") else img
                rgb_img.save(out_buf, format="JPEG", quality=90, optimize=True)
            elif ext == ".webp":
                img.save(out_buf, format="WEBP", quality=90)
            elif ext == ".gif":
                if getattr(img, "is_animated", False):
                    img.save(out_buf, format="GIF", save_all=True)
                else:
                    img.save(out_buf, format="GIF")
            else:
                raise ValueError("Unsupported image format")

            return out_buf.getvalue(), width, height
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Image decoding and sanitization failed: {str(e)}",
        )


async def delete_uploaded_image_asset(
    db: AsyncSession,
    *,
    url: Optional[str] = None,
    object_key: Optional[str] = None,
    filename: Optional[str] = None,
) -> None:
    """Best-effort cleanup deleting an uploaded asset from local disk and active storage."""
    resolved_name = filename
    if not resolved_name and url:
        clean_path = url.split("?")[0].rstrip("/")
        if "/media/uploads/" in clean_path:
            resolved_name = clean_path.split("/media/uploads/")[-1]
    if resolved_name and "/" not in resolved_name and "\\" not in resolved_name:
        target = (UPLOADS_DIR / resolved_name).resolve()
        if target.parent == UPLOADS_DIR.resolve():
            await asyncio.to_thread(target.unlink, missing_ok=True)

    resolved_key = object_key
    if not resolved_key and resolved_name:
        if "/media/avatars/" in (url or ""):
            resolved_key = f"avatars/{resolved_name}"
        elif "/media/uploads/" in (url or ""):
            resolved_key = f"uploads/{resolved_name}"
        else:
            resolved_key = f"avatars/{resolved_name}"
    if resolved_key:
        try:
            storage_config = await get_storage_config(db)
            if storage_config.get("enabled") and storage_config.get("provider") in ("s3", "r2"):
                provider = create_storage_provider(storage_config)
                await asyncio.to_thread(provider.delete_object, resolved_key)
        except Exception as e:
            logger.warning("Cleanup delete_object failed for %s: %s", resolved_key, e)


async def save_sanitized_image(
    db: AsyncSession,
    *,
    user_id: int,
    file: UploadFile,
    key_prefix: str = "uploads",
    allowed_extensions: Optional[set[str]] = None,
    max_bytes: int = MAX_IMAGE_BYTES,
    min_dim: int = 1,
    max_dim: int = 8000,
) -> dict:
    """Validate format/size/resolution, EXIF-strip/re-encode, and persist an uploaded image."""
    allowed = allowed_extensions or ALLOWED_IMAGE_EXTENSIONS
    ext = Path(file.filename or "").suffix.lower()
    if ext not in allowed:
        pretty_exts = ", ".join(e.lstrip(".").upper() for e in sorted(allowed))
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported image format. Allowed: {pretty_exts}.",
        )

    chunks = bytearray()
    while True:
        chunk = await file.read(_READ_CHUNK_BYTES)
        if not chunk:
            break
        chunks.extend(chunk)
        if len(chunks) > max_bytes:
            max_mb = max(1, max_bytes // (1024 * 1024))
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail=f"Image exceeds the {max_mb} MB size limit.",
            )

    raw = bytes(chunks)
    if not raw:
        raise HTTPException(status_code=400, detail="Empty upload file")

    if not _matches_image_magic(raw, ext):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file bytes do not match a valid image format.",
        )

    sanitized_bytes, width, height = await asyncio.to_thread(
        _sanitize_and_reencode_image,
        raw,
        ext,
        min_dim=min_dim,
        max_dim=max_dim,
    )

    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    safe_name = f"u{user_id}_{uuid.uuid4().hex}{ext}"
    target_path = UPLOADS_DIR / safe_name
    await asyncio.to_thread(target_path.write_bytes, sanitized_bytes)

    # Determine public URL using active storage provider if cloud storage is configured
    storage_config = await get_storage_config(db)
    provider = create_storage_provider(storage_config)
    object_key = f"{key_prefix}/{safe_name}"

    public_url = None
    content_type = _EXT_TO_MIME.get(ext, "application/octet-stream")
    if storage_config.get("enabled") and storage_config.get("provider") in ("s3", "r2"):
        try:
            public_url = await asyncio.to_thread(
                provider.upload_bytes,
                object_key,
                sanitized_bytes,
                content_type=content_type,
            )
            if public_url:
                await asyncio.to_thread(target_path.unlink, missing_ok=True)
        except Exception as e:
            logger.warning("Cloud storage upload failed, falling back to local URL: %s", e)

    if not public_url:
        rel_url = f"/media/uploads/{safe_name}"
        base = settings.resolved_media_base_url
        public_url = f"{base}{rel_url}" if base else rel_url

    return {
        "url": public_url,
        "filename": safe_name,
        "object_key": object_key,
        "width": width,
        "height": height,
        "size": len(sanitized_bytes),
        "content_type": content_type,
        "storage_provider": storage_config.get("provider", "local"),
    }


@router.post(
    "/images",
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("upload_media", limit=30, window_seconds=60))],
)
async def upload_post_image(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    file: UploadFile = File(...),
):
    """Upload an image attachment, persisting to configured storage provider (S3 / R2 / Local)."""
    return await save_sanitized_image(db, user_id=current_user.id, file=file)


@router.post(
    "/media",
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("upload_media", limit=30, window_seconds=60))],
)
async def upload_general_media(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    file: UploadFile = File(...),
):
    """Upload general media (image, video, audio) with cloud storage provider persistence."""
    ext = Path(file.filename or "").suffix.lower()
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported file type. Allowed: {', '.join(sorted(ALLOWED_EXTENSIONS))}",
        )

    chunks = bytearray()
    while True:
        chunk = await file.read(_READ_CHUNK_BYTES)
        if not chunk:
            break
        chunks.extend(chunk)
        if len(chunks) > MAX_UPLOAD_BYTES:
            raise HTTPException(status_code=413, detail="File exceeds 50 MB size limit")

    raw = bytes(chunks)
    if not raw:
        raise HTTPException(status_code=400, detail="Empty upload file")

    if not _matches_media_magic(raw, ext):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file bytes do not match the expected media format",
        )

    if ext in ALLOWED_IMAGE_EXTENSIONS:
        sanitized_bytes, _, _ = await asyncio.to_thread(_sanitize_and_reencode_image, raw, ext)
        processed_bytes = sanitized_bytes
    else:
        processed_bytes = raw

    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    safe_name = f"u{current_user.id}_{uuid.uuid4().hex}{ext}"
    target_path = UPLOADS_DIR / safe_name
    await asyncio.to_thread(target_path.write_bytes, processed_bytes)

    storage_config = await get_storage_config(db)
    provider = create_storage_provider(storage_config)
    object_key = f"uploads/{safe_name}"

    public_url = None
    content_type = _EXT_TO_MIME.get(ext, "application/octet-stream")
    if storage_config.get("enabled") and storage_config.get("provider") in ("s3", "r2"):
        try:
            public_url = await asyncio.to_thread(
                provider.upload_bytes,
                object_key,
                processed_bytes,
                content_type=content_type,
            )
            if public_url:
                await asyncio.to_thread(target_path.unlink, missing_ok=True)
        except Exception as e:
            logger.warning("Cloud storage media upload failed, using local URL: %s", e)

    if not public_url:
        rel_url = f"/media/uploads/{safe_name}"
        base = settings.resolved_media_base_url
        public_url = f"{base}{rel_url}" if base else rel_url

    return {
        "url": public_url,
        "filename": safe_name,
        "size": len(processed_bytes),
        "content_type": content_type,
        "storage_provider": storage_config.get("provider", "local"),
    }


def _scan_media_library_sync(
    user_id: int,
    is_staff: bool,
    q: Optional[str],
    media_type: Optional[str],
) -> list[dict]:
    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    user_prefix = f"u{user_id}_"
    items = []
    for file_path in sorted(UPLOADS_DIR.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
        if not file_path.is_file():
            continue
        if not is_staff and not file_path.name.startswith(user_prefix):
            continue
        ext = file_path.suffix.lower()
        if ext not in ALLOWED_EXTENSIONS:
            continue

        if media_type:
            if media_type == "image" and ext not in ALLOWED_IMAGE_EXTENSIONS:
                continue
            if media_type == "video" and ext not in {".mp4", ".webm"}:
                continue
            if media_type == "audio" and ext not in {".mp3", ".wav"}:
                continue

        if q and q.lower() not in file_path.name.lower():
            continue

        stat = file_path.stat()
        rel_url = f"/media/uploads/{file_path.name}"
        base = settings.resolved_media_base_url
        pub_url = f"{base}{rel_url}" if base else rel_url

        items.append({
            "id": file_path.name,
            "filename": file_path.name,
            "url": pub_url,
            "size": stat.st_size,
            "created_at": int(stat.st_mtime),
            "extension": ext,
            "type": "video" if ext in {".mp4", ".webm"} else ("audio" if ext in {".mp3", ".wav"} else "image"),
        })
    return items


@router.get("/media-library")
async def list_media_library(
    current_user: User = Depends(get_current_user),
    q: Optional[str] = Query(default=None),
    media_type: Optional[str] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    """Retrieve indexed media files in uploads directory (scoped to own uploads for non-staff users)."""
    staff_roles = {"super_admin", "admin", "catalog_editor", "moderator"}
    is_staff = current_user.role in staff_roles
    items = await asyncio.to_thread(
        _scan_media_library_sync,
        current_user.id,
        is_staff,
        q,
        media_type,
    )

    paginated = items[offset : offset + limit]
    return {
        "items": paginated,
        "total": len(items),
        "limit": limit,
        "offset": offset,
    }
