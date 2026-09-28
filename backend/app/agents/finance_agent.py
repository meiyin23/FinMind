import re

from app.services import currency_service, openai_service, vision_service


class ReceiptUnreadableError(Exception):
    pass


class NotAReceiptError(Exception):
    pass


def _amount_is_grounded(amount: float, text: str) -> bool:
    numbers_in_text = {float(m) for m in re.findall(r"\d+\.\d+|\d+", text.replace(",", ""))}
    return any(abs(amount - n) < 0.01 for n in numbers_in_text)


def _fallback_draft(text: str) -> dict:
    first_line = text.strip().splitlines()[0][:60]
    return {
        "merchant_name": first_line,
        "amount": 0.0,
        "currency": "MYR",
        "transaction_date": None,
        "category": openai_service.suggest_category(first_line),
        "used_fallback": True,
    }


def process_receipt(image_bytes: bytes) -> dict:
    text = vision_service.extract_text(image_bytes)
    if not text or not text.strip():
        raise ReceiptUnreadableError("No text detected in the image")

    try:
        draft = openai_service.structure_receipt(text)
    except Exception:
        return _fallback_draft(text)

    if not draft.get("is_receipt", True):
        raise NotAReceiptError("This doesn't look like a receipt or invoice")

    if not _amount_is_grounded(draft.get("amount", 0), text):
        return _fallback_draft(text)

    draft["used_fallback"] = False

    currency = draft.get("currency", "MYR")
    if currency != "MYR":
        try:
            rate = currency_service.get_myr_rate(currency)
        except currency_service.ExchangeRateUnavailableError:
            raise ReceiptUnreadableError(
                f"Could not convert {currency} to MYR. Please enter this transaction manually."
            )
        draft["original_amount"] = draft["amount"]
        draft["original_currency"] = currency
        draft["exchange_rate"] = rate
        draft["amount"] = round(draft["amount"] * rate, 2)
        draft["currency"] = "MYR"

    return draft
