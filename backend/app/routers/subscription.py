from fastapi import APIRouter, Depends, Header, HTTPException, Request

from app.core.config import settings
from app.core.firebase import firestore_client, verify_token
from app.services.subscription_service import refresh_subscription_state

router = APIRouter(prefix="/subscription", tags=["subscription"])


@router.post("/revenuecat-webhook")
async def revenuecat_webhook(request: Request, authorization: str | None = Header(None)):
    if authorization != settings.revenuecat_webhook_secret:
        raise HTTPException(status_code=401, detail="Invalid webhook authorization")

    body = await request.json()
    event = body.get("event", {})
    app_user_id = event.get("app_user_id")
    if not app_user_id:
        raise HTTPException(status_code=400, detail="Missing event.app_user_id")

    await refresh_subscription_state(
        firestore_client, app_user_id, last_event_type=event.get("type")
    )
    return {"status": "ok"}


@router.post("/sync")
async def sync_subscription(uid: str = Depends(verify_token)):
    fields = await refresh_subscription_state(firestore_client, uid)
    return {"subscription": fields}
