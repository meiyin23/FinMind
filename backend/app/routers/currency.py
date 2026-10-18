from fastapi import APIRouter, Depends, HTTPException

from app.core.firebase import verify_token
from app.services.currency_service import ExchangeRateUnavailableError, get_rate

router = APIRouter(prefix="/currency", tags=["currency"])


@router.get("/rate")
async def currency_rate(
    from_code: str,
    to_code: str,
    uid: str = Depends(verify_token),
):
    try:
        rate = get_rate(from_code, to_code)
    except ExchangeRateUnavailableError:
        raise HTTPException(
            status_code=503,
            detail="Could not fetch a live exchange rate right now. Please try again shortly.",
        )
    return {"from": from_code.upper(), "to": to_code.upper(), "rate": rate}
