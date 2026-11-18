import asyncio
import bcrypt


def _truncate_bcrypt_bytes(password: str) -> bytes:
    """Truncate a UTF-8 password to bcrypt's 72-byte limit at a valid character boundary."""
    encoded = password.encode("utf-8")
    if len(encoded) <= 72:
        return encoded
    truncated = encoded[:72]
    while truncated:
        try:
            truncated.decode("utf-8")
            return truncated
        except UnicodeDecodeError:
            truncated = truncated[:-1]
    return b""


def hash_password(password: str) -> str:
    """Hash a plaintext password with bcrypt using standard salt."""
    pw_bytes = _truncate_bcrypt_bytes(password)
    salt = bcrypt.gensalt()
    hashed = bcrypt.hashpw(pw_bytes, salt)
    return hashed.decode("utf-8")


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify that a plaintext password matches the bcrypt hash."""
    try:
        pw_bytes = _truncate_bcrypt_bytes(plain_password)
        hash_bytes = hashed_password.encode("utf-8")
        return bcrypt.checkpw(pw_bytes, hash_bytes)
    except (ValueError, TypeError):
        return False


async def hash_password_async(password: str) -> str:
    """Offload CPU-bound bcrypt hashing off the asyncio event loop."""
    return await asyncio.to_thread(hash_password, password)


async def verify_password_async(plain_password: str, hashed_password: str) -> bool:
    """Offload CPU-bound bcrypt verification off the asyncio event loop."""
    return await asyncio.to_thread(verify_password, plain_password, hashed_password)
