import asyncio
from pathlib import Path
import uuid
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from app.config import BACKEND_DIR, settings
from app.dependencies import get_current_user
from app.models.user import User

router = APIRouter(prefix="/uploads", tags=["Uploads"])

MEDIA_ROOT = BACKEND_DIR / "media"
UPLOADS_DIR = MEDIA_ROOT / "uploads"
ALLOWED_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
MAX_UPLOAD_BYTES = 8 * 1024 * 1024  # 8 MB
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


@router.post("/images", status_code=status.HTTP_201_CREATED)
async def upload_post_image(
    current_user: User = Depends(get_current_user),
    file: UploadFile = File(...),
):
    """Upload an image attachment for rich community/news posts."""
    ext = Path(file.filename or "").suffix.lower()
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported file type. Allowed: {', '.join(sorted(ALLOWED_EXTENSIONS))}",
        )

    if file.content_type and not (
        file.content_type.startswith("image/")
        or file.content_type == "application/octet-stream"
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid upload Content-Type for image",
        )

    chunks = bytearray()
    while True:
        chunk = await file.read(_READ_CHUNK_BYTES)
        if not chunk:
            break
        chunks.extend(chunk)
        if len(chunks) > MAX_UPLOAD_BYTES:
            raise HTTPException(status_code=413, detail="Image exceeds 8 MB size limit")

    raw = bytes(chunks)
    if not raw:
        raise HTTPException(status_code=400, detail="Empty upload file")

    if not _matches_image_magic(raw, ext):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file bytes do not match a valid image format",
        )

    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    safe_name = f"u{current_user.id}_{uuid.uuid4().hex}{ext}"
    target_path = UPLOADS_DIR / safe_name
    await asyncio.to_thread(target_path.write_bytes, raw)

    rel_url = f"/media/uploads/{safe_name}"
    public_url = (
        f"{settings.MEDIA_CDN_BASE_URL.rstrip('/')}{rel_url}"
        if settings.MEDIA_CDN_BASE_URL
        else rel_url
    )

    return {
        "url": public_url,
        "filename": safe_name,
        "size": len(raw),
    }
