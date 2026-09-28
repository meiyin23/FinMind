from fastapi import APIRouter, Depends, File, HTTPException, UploadFile

from app.agents.finance_agent import NotAReceiptError, ReceiptUnreadableError, process_receipt
from app.core.firebase import verify_token
from app.services.openai_service import suggest_category_ai

router = APIRouter(prefix="/transactions", tags=["finance"])


@router.post("/scan")
async def scan_receipt(
    file: UploadFile = File(...),
    uid: str = Depends(verify_token),
):
    image_bytes = await file.read()
    try:
        return process_receipt(image_bytes)
    except NotAReceiptError:
        raise HTTPException(
            status_code=422,
            detail="This doesn't look like a receipt. Please upload a photo of a receipt or invoice.",
        )
    except ReceiptUnreadableError:
        raise HTTPException(
            status_code=422,
            detail="Could not read the receipt. Please enter it manually.",
        )


@router.post("/scan-batch")
async def scan_receipts_batch(
    files: list[UploadFile] = File(...),
    uid: str = Depends(verify_token),
):
    results = []
    for file in files:
        image_bytes = await file.read()
        try:
            draft = process_receipt(image_bytes)
            draft["filename"] = file.filename
            draft["error"] = None
        except NotAReceiptError:
            draft = {
                "filename": file.filename,
                "error": "This doesn't look like a receipt.",
                "merchant_name": None,
                "amount": None,
                "category": None,
                "transaction_date": None,
            }
        except ReceiptUnreadableError:
            draft = {
                "filename": file.filename,
                "error": "Could not read this receipt.",
                "merchant_name": None,
                "amount": None,
                "category": None,
                "transaction_date": None,
            }
        results.append(draft)
    return {"results": results}


@router.get("/suggest-category")
async def suggest_category_endpoint(
    merchant_name: str,
    uid: str = Depends(verify_token),
):
    return {"category": suggest_category_ai(merchant_name)}
