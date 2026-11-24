import httpx

from app.core.config import settings
from app.core.password_reset import CODE_EXPIRY_MINUTES

RESEND_API_URL = "https://api.resend.com/emails"


class EmailDeliveryError(Exception):
    pass


async def send_password_reset_code(email: str, code: str) -> None:
    html = (
        f"<p>Your FinMind password reset code is:</p>"
        f"<h2>{code}</h2>"
        f"<p>This code expires in {CODE_EXPIRY_MINUTES} minutes. "
        f"If you didn't request this, you can ignore this email.</p>"
    )
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.post(
                RESEND_API_URL,
                headers={"Authorization": f"Bearer {settings.resend_api_key}"},
                json={
                    "from": settings.resend_from_email,
                    "to": [email],
                    "subject": "Your FinMind password reset code",
                    "html": html,
                },
            )
        response.raise_for_status()
    except Exception as e:
        raise EmailDeliveryError(f"Could not send password reset code to {email}") from e
