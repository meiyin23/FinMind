from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile

from app.agents.group_pool_agent import (
    NotAReceiptError,
    ReceiptUnreadableError,
    process_group_receipt,
)
from app.core.firebase import verify_token

router = APIRouter(prefix="/groups", tags=["group_pool"])


@router.post("/scan-receipt")
async def scan_group_receipt(
    file: UploadFile = File(...),
    target_currency: str = Form("MYR"),
    uid: str = Depends(verify_token),
):
    image_bytes = await file.read()
    try:
        return process_group_receipt(image_bytes, target_currency=target_currency)
    except NotAReceiptError as e:
        raise HTTPException(status_code=422, detail=str(e))
    except ReceiptUnreadableError as e:
        raise HTTPException(status_code=422, detail=str(e))
