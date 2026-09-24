from fastapi import APIRouter, Depends, File, HTTPException, UploadFile

from app.agents.finance_agent import ReceiptUnreadableError, process_receipt
from app.core.firebase import verify_token

router = APIRouter(prefix="/transactions", tags=["finance"])


@router.post("/scan")
async def scan_receipt(
    file: UploadFile = File(...),
    uid: str = Depends(verify_token),
):
    image_bytes = await file.read()
    try:
        return process_receipt(image_bytes)
    except ReceiptUnreadableError:
        raise HTTPException(
            status_code=422,
            detail="Could not read the receipt. Please enter it manually.",
        )
