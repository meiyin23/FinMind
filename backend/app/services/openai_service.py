import json

from openai import OpenAI

from app.core.config import settings

_client = OpenAI(api_key=settings.openai_api_key)

VALID_CATEGORIES = [
    "food", "pets", "transport", "household", "apparel",
    "beauty", "education", "gift", "sports", "entertainment", "others",
]

_KEYWORD_CATEGORY_MAP = {
    "grab": "transport", "gojek": "transport", "petrol": "transport",
    "shell": "transport", "petronas": "transport",
    "watsons": "beauty", "guardian": "beauty", "sephora": "beauty",
    "petsmart": "pets", "pet": "pets",
    "uniqlo": "apparel", "zara": "apparel", "h&m": "apparel",
    "mcdonald": "food", "kfc": "food", "starbucks": "food",
    "restaurant": "food", "cafe": "food", "mamak": "food",
    "ikea": "household", "courts": "household",
    "school": "education", "course": "education", "coursera": "education",
    "gift": "gift",
    "gym": "sports", "decathlon": "sports",
    "cinema": "entertainment", "gsc": "entertainment", "tgv": "entertainment",
    "karting": "entertainment", "go-kart": "entertainment", "gokart": "entertainment",
    "bowling": "entertainment", "arcade": "entertainment", "theme park": "entertainment",
    "zoo": "entertainment", "karaoke": "entertainment", "movie": "entertainment",
}


def suggest_category(merchant_name: str) -> str:
    lowered = merchant_name.lower()
    for keyword, category in _KEYWORD_CATEGORY_MAP.items():
        if keyword in lowered:
            return category
    return "others"


def suggest_category_ai(merchant_name: str) -> str:
    try:
        response = _client.chat.completions.create(
            model=settings.openai_model,
            messages=[{
                "role": "user",
                "content": (
                    "Classify this expense description into exactly one category from this "
                    f"list: {', '.join(VALID_CATEGORIES)}.\n\n"
                    f"Description: {merchant_name}\n\n"
                    "Respond with just the category name, nothing else."
                ),
            }],
        )
        category = (response.choices[0].message.content or "").strip().lower()
        if category in VALID_CATEGORIES:
            return category
    except Exception:
        pass
    return suggest_category(merchant_name)


def structure_receipt(ocr_text: str) -> dict:
    prompt = (
        "You will be given OCR text extracted from a photo. First decide whether this text is "
        "genuinely from a receipt, invoice, or proof-of-purchase document (something showing a "
        "merchant/seller and a total amount paid or due) — not a random photo, screenshot, "
        "document, or message that happens to contain some text and numbers. Set is_receipt to "
        "false for anything that isn't actually a receipt or invoice.\n\n"
        "If it is a receipt/invoice, only use numbers, dates, and names that literally appear "
        "in the text below — never invent or calculate a value that isn't explicitly present. "
        "Extract: the merchant name; the total amount actually charged, as printed (numeric "
        "only, in the receipt's own currency, not converted); the 3-letter ISO 4217 currency "
        "code for that amount (e.g. MYR, USD, SGD — if no currency symbol or code is shown "
        "anywhere, assume MYR, since this is a Malaysian receipt-scanning app); the transaction "
        "date (YYYY-MM-DD, use today only if genuinely no date appears in the text); and a "
        f"category, which must be exactly one of: {', '.join(VALID_CATEGORIES)}. If is_receipt "
        "is false, these fields can be empty/zero.\n\n"
        f"OCR text:\n{ocr_text}\n\n"
        'Respond with JSON only: {"is_receipt": bool, "merchant_name": str, "amount": number, '
        '"currency": str, "transaction_date": str, "category": str}'
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        response_format={"type": "json_object"},
        temperature=0,
    )
    data = json.loads(response.choices[0].message.content)
    if data.get("category") not in VALID_CATEGORIES:
        data["category"] = suggest_category(data.get("merchant_name", ""))
    if not data.get("currency"):
        data["currency"] = "MYR"
    return data
