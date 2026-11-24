from datetime import datetime, timedelta, timezone

from firebase_admin import auth
from google.cloud.firestore import Client

from app.core.password_reset import (
    CODE_EXPIRY_MINUTES,
    MAX_VERIFY_ATTEMPTS,
    can_request_new_code,
    generate_code,
    hash_code,
    is_expired,
)
from app.services.email_service import send_password_reset_code


class InvalidResetCodeError(Exception):
    pass


async def request_password_reset_code(db: Client, email: str) -> None:
    email = email.strip().lower()
    try:
        auth.get_user_by_email(email)
    except auth.UserNotFoundError:
        return

    doc_ref = db.collection("passwordResetCodes").document(email)
    existing = doc_ref.get().to_dict() or {}
    now = datetime.now(timezone.utc)
    if not can_request_new_code(existing.get("createdAt"), now):
        return

    code = generate_code()
    doc_ref.set(
        {
            "codeHash": hash_code(code),
            "expiresAt": now + timedelta(minutes=CODE_EXPIRY_MINUTES),
            "attempts": 0,
            "createdAt": now,
        }
    )
    await send_password_reset_code(email, code)


def confirm_password_reset(db: Client, email: str, code: str, new_password: str) -> None:
    email = email.strip().lower()
    doc_ref = db.collection("passwordResetCodes").document(email)
    data = doc_ref.get().to_dict()
    now = datetime.now(timezone.utc)

    if data is None:
        raise InvalidResetCodeError()
    if is_expired(data["expiresAt"], now):
        raise InvalidResetCodeError()
    if data.get("attempts", 0) >= MAX_VERIFY_ATTEMPTS:
        raise InvalidResetCodeError()
    if hash_code(code) != data.get("codeHash"):
        doc_ref.update({"attempts": data.get("attempts", 0) + 1})
        raise InvalidResetCodeError()

    try:
        user = auth.get_user_by_email(email)
    except auth.UserNotFoundError as e:
        raise InvalidResetCodeError() from e

    auth.update_user(user.uid, password=new_password)
    doc_ref.delete()
