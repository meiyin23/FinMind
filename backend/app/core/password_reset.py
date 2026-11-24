import hashlib
import secrets
from datetime import datetime, timedelta

CODE_LENGTH = 6
CODE_EXPIRY_MINUTES = 10
MAX_VERIFY_ATTEMPTS = 5
REQUEST_COOLDOWN_SECONDS = 60


def generate_code() -> str:
    return "".join(secrets.choice("0123456789") for _ in range(CODE_LENGTH))


def hash_code(code: str) -> str:
    return hashlib.sha256(code.encode()).hexdigest()


def is_expired(expires_at: datetime, now: datetime) -> bool:
    return now >= expires_at


def can_request_new_code(created_at: datetime | None, now: datetime) -> bool:
    if created_at is None:
        return True
    return now - created_at >= timedelta(seconds=REQUEST_COOLDOWN_SECONDS)
