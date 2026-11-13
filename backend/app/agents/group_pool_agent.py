import re

from app.services import currency_service, openai_service, vision_service


class ReceiptUnreadableError(Exception):
    pass


class NotAReceiptError(Exception):
    pass


def _amount_is_grounded(amount: float, text: str) -> bool:
    numbers_in_text = {float(m) for m in re.findall(r"\d+\.\d+|\d+", text.replace(",", ""))}
    return any(abs(amount - n) < 0.01 for n in numbers_in_text)


def process_group_receipt(image_bytes: bytes, target_currency: str = "MYR") -> dict:
    """Scans a receipt for the Group Pool Agent's itemized split (FR-06e,
    FR-06j). Per NFR-11d, there is no rule-based fallback here — a failure
    at any step (unreadable image, not a receipt, or the OpenAI call
    itself failing) simply leaves itemized split unavailable for this
    expense; the caller still has Equal/Custom split to fall back on."""
    target_currency = target_currency.upper()
    text = vision_service.extract_text(image_bytes)
    if not text or not text.strip():
        raise ReceiptUnreadableError("No text detected in the image")

    draft = openai_service.structure_receipt_items(text)

    if not draft.get("is_receipt", True):
        raise NotAReceiptError("This doesn't look like a receipt or invoice")

    total = float(draft.get("total", 0))
    if not _amount_is_grounded(total, text):
        raise ReceiptUnreadableError(
            "Could not reliably read this receipt's total. Please enter it manually."
        )

    items = [
        {"name": item.get("name", "Item"), "amount": float(item.get("amount", 0))}
        for item in draft.get("items", [])
        if float(item.get("amount", 0)) > 0
    ]
    if not items:
        raise ReceiptUnreadableError(
            "Could not find any line items on this receipt. Please enter it manually."
        )

    items_sum = sum(item["amount"] for item in items)
    adjustment = round(total - items_sum, 2)
    if abs(adjustment) > 0.01:
        items.append({
            "name": "Discount / voucher" if adjustment < 0 else "Additional charge",
            "amount": adjustment,
        })

    currency = (draft.get("currency") or "MYR").upper()
    if currency != target_currency:
        try:
            rate = currency_service.get_rate(currency, target_currency)
        except currency_service.ExchangeRateUnavailableError:
            raise ReceiptUnreadableError(
                f"Could not convert {currency} to {target_currency}. Please enter this "
                "expense manually."
            )
        items = [{"name": i["name"], "amount": round(i["amount"] * rate, 2)} for i in items]
        total = round(total * rate, 2)
        original_currency = currency
        original_total = float(draft.get("total", 0))
    else:
        original_currency = None
        original_total = None

    return {
        "merchant_name": draft.get("merchant_name") or "Receipt",
        "items": items,
        "total": total,
        "currency": target_currency,
        "original_total": original_total,
        "original_currency": original_currency,
        "transaction_date": draft.get("transaction_date") or "",
    }
