from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

from app.core.firebase import firestore_client
from app.services.email_service import EmailDeliveryError
from app.services.password_reset_service import (
    InvalidResetCodeError,
    confirm_password_reset,
    request_password_reset_code,
)

router = APIRouter(prefix="/auth", tags=["auth"])

_GENERIC_REQUEST_MESSAGE = "If this email is registered, a verification code has been sent."


class RequestCodeBody(BaseModel):
    email: str


class ConfirmResetBody(BaseModel):
    email: str
    code: str
    newPassword: str


@router.post("/request-password-reset-code")
async def request_code(body: RequestCodeBody):
    try:
        await request_password_reset_code(firestore_client, body.email)
    except EmailDeliveryError:
        raise HTTPException(
            status_code=503,
            detail="Could not send the verification code right now. Please try again shortly.",
        )
    return {"message": _GENERIC_REQUEST_MESSAGE}


@router.post("/confirm-password-reset")
async def confirm_reset(body: ConfirmResetBody):
    try:
        confirm_password_reset(
            firestore_client, body.email, body.code, body.newPassword
        )
    except InvalidResetCodeError:
        raise HTTPException(status_code=400, detail="Invalid or expired code.")
    return {"message": "Password updated."}
