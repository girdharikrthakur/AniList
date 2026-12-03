import base64
import hashlib
import hmac
import os
import secrets
from typing import List, Optional, Tuple
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from app.config import settings


def _get_derived_key() -> bytes:
    """Derive a 256-bit (32-byte) key deterministically from settings.SECRET_KEY using SHA-256."""
    return hashlib.sha256(settings.SECRET_KEY.encode("utf-8")).digest()


def encrypt_secret(plaintext: str) -> str:
    """
    Encrypt a secret string (e.g. TOTP base32 key) using AES-256-GCM with a 12-byte CSPRNG nonce.
    Returns base64 encoded string containing nonce + ciphertext + auth tag.
    """
    key = _get_derived_key()
    aesgcm = AESGCM(key)
    nonce = os.urandom(12)
    ciphertext = aesgcm.encrypt(nonce, plaintext.encode("utf-8"), None)
    return base64.b64encode(nonce + ciphertext).decode("utf-8")


def decrypt_secret(encrypted_b64: str) -> str:
    """
    Decrypt a base64 encoded AES-256-GCM ciphertext back to plaintext secret.
    """
    key = _get_derived_key()
    aesgcm = AESGCM(key)
    raw = base64.b64decode(encrypted_b64.encode("utf-8"))
    if len(raw) < 12:
        raise ValueError("Invalid ciphertext length: must include 12-byte nonce.")
    nonce = raw[:12]
    ciphertext = raw[12:]
    decrypted = aesgcm.decrypt(nonce, ciphertext, None)
    return decrypted.decode("utf-8")


_ENC_PREFIX = "enc:"


def encrypt_setting_secret(value: Optional[str]) -> str:
    """Encrypt non-empty secret with AES-256-GCM using an 'enc:' prefix."""
    clean = (value or "").strip()
    if not clean:
        return ""
    if clean.startswith(_ENC_PREFIX):
        return clean
    return f"{_ENC_PREFIX}{encrypt_secret(clean)}"


def decrypt_setting_secret(value: Optional[str]) -> str:
    """Decrypt 'enc:'-prefixed secret, passing through legacy plaintext unchanged."""
    raw = (value or "").strip()
    if not raw:
        return ""
    if not raw.startswith(_ENC_PREFIX):
        return raw
    try:
        return decrypt_secret(raw[len(_ENC_PREFIX) :])
    except Exception:
        return ""


def sign_media_path(rel_path: str, expires_in: int = 86400) -> str:
    """Append short-lived HMAC signature params to a protected media path."""
    import time as _time

    clean_path = "/" + rel_path.lstrip("/")
    exp = int(_time.time()) + max(60, expires_in)
    sig = hmac.new(
        settings.SECRET_KEY.encode("utf-8"),
        f"{clean_path}:{exp}".encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()[:32]
    return f"{clean_path}?exp={exp}&sig={sig}"


def verify_media_signature(rel_path: str, exp: Optional[int], sig: Optional[str]) -> bool:
    """Verify HMAC signature and expiry for protected report screenshot downloads."""
    import time as _time

    if not exp or not sig or exp < int(_time.time()):
        return False
    clean_path = "/" + rel_path.lstrip("/")
    expected = hmac.new(
        settings.SECRET_KEY.encode("utf-8"),
        f"{clean_path}:{exp}".encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()[:32]
    return hmac.compare_digest(sig, expected)


def normalize_recovery_code(code: str) -> str:
    """Strip whitespace, hyphens, and convert to uppercase for robust matching."""
    return code.strip().replace("-", "").replace(" ", "").upper()


def hash_recovery_code(code: str) -> str:
    """Produce HMAC-SHA256 hash of normalized recovery code using server secret key as pepper."""
    normalized = normalize_recovery_code(code)
    return hmac.new(
        settings.SECRET_KEY.encode("utf-8"),
        normalized.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()


def verify_recovery_code(candidate: str, code_hash: str) -> bool:
    """Verify candidate recovery code against stored hash using constant-time comparison, supporting peppered HMAC and legacy SHA-256."""
    candidate_peppered = hash_recovery_code(candidate)
    if hmac.compare_digest(candidate_peppered, code_hash):
        return True
    # Fallback to legacy unsalted SHA-256 for backward compatibility with existing credentials
    legacy_hash = hashlib.sha256(normalize_recovery_code(candidate).encode("utf-8")).hexdigest()
    return hmac.compare_digest(legacy_hash, code_hash)


def generate_recovery_codes(count: int = 10) -> Tuple[List[str], List[str]]:
    """
    Generate a set of single-use recovery codes formatted as XXXX-XXXX-XXXX-XXXX (16 hex chars = 64 bits entropy).
    Returns tuple of (plaintext_codes_for_user, hashed_codes_for_database).
    """
    plain_codes: List[str] = []
    hashed_codes: List[str] = []
    for _ in range(count):
        raw = secrets.token_hex(8).upper()
        formatted = f"{raw[0:4]}-{raw[4:8]}-{raw[8:12]}-{raw[12:16]}"
        plain_codes.append(formatted)
        hashed_codes.append(hash_recovery_code(formatted))
    return plain_codes, hashed_codes


def hash_device_token(token: str) -> str:
    """Produce SHA-256 hash of a trusted device token for secure persistence."""
    return hashlib.sha256(token.strip().encode("utf-8")).hexdigest()


def hash_fingerprint(fingerprint: Optional[str]) -> Optional[str]:
    """Produce SHA-256 hash of client device environment fingerprint."""
    if not fingerprint or not fingerprint.strip():
        return None
    return hashlib.sha256(fingerprint.strip().encode("utf-8")).hexdigest()


def generate_device_token() -> str:
    """Generate a high-entropy 256-bit CSPRNG URL-safe token for device trust."""
    return secrets.token_urlsafe(32)

