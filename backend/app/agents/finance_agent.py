from app.services import openai_service, vision_service


class ReceiptUnreadableError(Exception):
    pass


def process_receipt(image_bytes: bytes) -> dict:
    text = vision_service.extract_text(image_bytes)
    if not text or not text.strip():
        raise ReceiptUnreadableError("No text detected in the image")

    try:
        draft = openai_service.structure_receipt(text)
        draft["used_fallback"] = False
    except Exception:
        first_line = text.strip().splitlines()[0][:60]
        draft = {
            "merchant_name": first_line,
            "amount": 0.0,
            "transaction_date": None,
            "category": openai_service.suggest_category(first_line),
            "used_fallback": True,
        }
    return draft
