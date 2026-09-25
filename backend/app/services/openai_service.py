import json

from openai import OpenAI

from app.core.config import settings

_client = OpenAI(api_key=settings.openai_api_key)

VALID_CATEGORIES = [
    "food", "pets", "transport", "household", "apparel",
    "beauty", "education", "gift", "sports", "others",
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
        "Extract the merchant name, total amount (in MYR, numeric only), "
        "transaction date (YYYY-MM-DD, use today if not found), and category "
        f"from this receipt text. category must be exactly one of: {', '.join(VALID_CATEGORIES)}.\n\n"
        f"Receipt text:\n{ocr_text}\n\n"
        'Respond with JSON only: {"merchant_name": str, "amount": number, '
        '"transaction_date": str, "category": str}'
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        response_format={"type": "json_object"},
    )
    data = json.loads(response.choices[0].message.content)
    if data.get("category") not in VALID_CATEGORIES:
        data["category"] = suggest_category(data.get("merchant_name", ""))
    return data
