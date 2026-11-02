import logging
import re

from app.services import currency_service, openai_service, vision_service

logger = logging.getLogger(__name__)


class ReceiptUnreadableError(Exception):
    pass


class NotAReceiptError(Exception):
    pass


def _amount_is_grounded(amount: float, text: str) -> bool:
    numbers_in_text = {float(m) for m in re.findall(r"\d+\.\d+|\d+", text.replace(",", ""))}
    return any(abs(amount - n) < 0.01 for n in numbers_in_text)


def _fallback_draft(text: str, target_currency: str) -> dict:
    first_line = text.strip().splitlines()[0][:60]
    return {
        "merchant_name": first_line,
        "amount": 0.0,
        "currency": target_currency,
        "transaction_date": None,
        "category": openai_service.suggest_category(first_line),
        "used_fallback": True,
    }


def process_receipt(image_bytes: bytes, target_currency: str = "MYR") -> dict:
    target_currency = target_currency.upper()
    text = vision_service.extract_text(image_bytes)
    if not text or not text.strip():
        raise ReceiptUnreadableError("No text detected in the image")

    try:
        draft = openai_service.structure_receipt(text)
    except Exception:
        logger.exception("structure_receipt failed, falling back")
        return _fallback_draft(text, target_currency)

    if not draft.get("is_receipt", True):
        raise NotAReceiptError("This doesn't look like a receipt or invoice")

    if not _amount_is_grounded(draft.get("amount", 0), text):
        logger.warning(
            "Amount %s not grounded in OCR text, falling back. OCR text: %r",
            draft.get("amount"),
            text[:500],
        )
        return _fallback_draft(text, target_currency)

    draft["used_fallback"] = False

    currency = draft.get("currency", "MYR").upper()
    if currency != target_currency:
        try:
            rate = currency_service.get_rate(currency, target_currency)
        except currency_service.ExchangeRateUnavailableError:
            raise ReceiptUnreadableError(
                f"Could not convert {currency} to {target_currency}. Please enter this transaction manually."
            )
        draft["original_amount"] = draft["amount"]
        draft["original_currency"] = currency
        draft["exchange_rate"] = rate
        draft["amount"] = round(draft["amount"] * rate, 2)
        draft["currency"] = target_currency

    return draft
