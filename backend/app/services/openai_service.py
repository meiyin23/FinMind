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
        "genuinely from a document proving a payment or expense was made — either a "
        "traditional receipt/invoice/proof-of-purchase (showing a merchant/seller and a total "
        "amount paid or due), or a payment/fund-transfer confirmation (e.g. a bank transfer, "
        "DuitNow, or e-wallet payment screen showing a receiver and an amount transferred or "
        "paid) — not a random photo, screenshot, document, or message that happens to contain "
        "some text and numbers. Set is_receipt to false for anything that isn't actually one "
        "of these.\n\n"
        "If it is valid, only use numbers, dates, and names that literally appear in the text "
        "below — never invent or calculate a value that isn't explicitly present. Extract: the "
        "merchant name (for a payment/transfer confirmation, use the receiver/recipient's name "
        "instead); the total amount actually charged or transferred, as printed (numeric only, "
        "in the document's own currency, not converted); the 3-letter ISO 4217 currency code "
        "for that amount (e.g. MYR, USD, SGD — if no currency symbol or code is shown anywhere, "
        "assume MYR, since this is a Malaysian receipt-scanning app); the transaction date "
        "(YYYY-MM-DD, use today only if genuinely no date appears in the text). Numeric "
        "slash/dash-separated dates are ambiguous between DD/MM/YYYY (used in Malaysia and "
        "most of the world) and MM/DD/YYYY (used in the US): if either number is greater than "
        "12, that one is unambiguously the day. If both are 12 or less, infer the convention "
        "from context in the OCR text — currency, merchant address/country, language, or any "
        "other clue suggesting a US origin (use MM/DD/YYYY) versus elsewhere (use DD/MM/YYYY) "
        "— and default to DD/MM/YYYY if there is truly no contextual signal either way, since "
        "this is primarily a Malaysian receipt-scanning app. A spelled-out month (e.g. 'Oct 3, "
        "2026' or '3 Oct 2026') is unambiguous and should be used directly; and a "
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


def extract_purchase_query(question: str) -> dict:
    """Classifies a natural-language question for the Spending Forecast
    Agent (FR-05a) and extracts whatever's relevant. There is no rule-based
    fallback for this step — the caller treats any failure as the API being
    unavailable (NFR-11c)."""
    prompt = (
        "A user of a personal budgeting app sent the question below. First classify "
        "its `intent` as exactly one of:\n"
        '- "purchase_check": asking whether they can afford a specific planned '
        "purchase (an item/service, with or without a stated price).\n"
        '- "stats": asking a factual question about their own past spending (e.g. '
        '"what is my average spending on X", "how much do I usually spend per week", '
        '"what\'s my biggest expense category") — NOT asking about a future purchase.\n'
        '- "headroom": too generic to be either of the above (e.g. just "how much can '
        'I still spend this month").\n\n'
        "For `purchase_check`: if an amount is explicitly stated or clearly implied by "
        "a number in the question, set `amount` to that exact number — never adjust "
        "it. If no amount is stated but the question names a specific real-world item, "
        "dish, product, or service with a typical market price, estimate a realistic "
        "price range (assume Malaysia unless implied otherwise) and set "
        "`estimated_min`/`estimated_max`, leaving `amount` null — this is only your "
        "best general-knowledge estimate, not a stated price.\n\n"
        "For `stats`: if the question references a specific kind of spending that "
        f"maps to one of these categories: {', '.join(VALID_CATEGORIES)} (e.g. "
        '"meal"/"food"/"eating out" → food, "rides"/"grab" → transport), set '
        "`category_hint` to that category name. Otherwise leave `category_hint` null "
        "(meaning overall spending, not one category).\n\n"
        "Always set `description` to a short label for what the question is about.\n\n"
        f"Question: {question}\n\n"
        'Respond with JSON only: {"intent": str, "amount": number_or_null, '
        '"description": str, "estimated_min": number_or_null, '
        '"estimated_max": number_or_null, "category_hint": str_or_null}'
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        response_format={"type": "json_object"},
        temperature=0,
    )
    return json.loads(response.choices[0].message.content)


def generate_forecast_explanation(
    *,
    question: str,
    purchase_amount: float,
    purchase_description: str,
    remaining_after_purchase: float,
    projected_remaining_at_month_end: float,
    risk_level: str,
    currency: str,
    insufficient_history: bool,
) -> str:
    """Generates a plain-language explanation of an already-computed forecast
    result (FR-05d). The figures are computed deterministically by
    forecast_agent — this call only phrases them, it never recalculates."""
    note = (
        "- Note: this projection is based on fewer than 30 days of transaction "
        "history, so treat it as a rough estimate.\n"
        if insufficient_history
        else ""
    )
    prompt = (
        "You are a budgeting assistant inside a personal finance app. A user asked: "
        f'"{question}"\n\n'
        "The app has already computed and will separately display the figures below as "
        "numbers — do not restate the numbers or recalculate anything. Just give ONE "
        "short, plain-language takeaway sentence (max ~15 words) on whether this is a "
        "wise purchase right now, in an encouraging but honest tone:\n"
        f"- Planned purchase: {purchase_description}, {currency} {purchase_amount:.2f}\n"
        f"- Remaining budget immediately after this purchase: {currency} "
        f"{remaining_after_purchase:.2f}\n"
        "- Projected remaining budget at month end, accounting for typical spending "
        f"pace: {currency} {projected_remaining_at_month_end:.2f}\n"
        f"- Risk level: {risk_level}\n"
        f"{note}\n"
        "Respond with a single plain-text sentence only — no JSON, no markdown, no "
        "numbers repeated from above."
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.3,
    )
    return (response.choices[0].message.content or "").strip()


def generate_estimated_price_explanation(
    *,
    question: str,
    purchase_description: str,
    estimated_price_low: float,
    estimated_price_high: float,
    remaining_after_purchase: float,
    projected_remaining_at_month_end: float,
    risk_level: str,
    currency: str,
    insufficient_history: bool,
) -> str:
    """Generates a plain-language explanation when no price was stated but
    a typical price range was estimated for a named item (e.g. "can I
    afford a nasi lemak?"). The figures are computed deterministically by
    forecast_agent using the higher end of the range — this call only
    phrases them, it never recalculates."""
    note = (
        "- Note: this projection is based on fewer than 30 days of transaction "
        "history, so treat it as a rough estimate.\n"
        if insufficient_history
        else ""
    )
    prompt = (
        "You are a budgeting assistant inside a personal finance app. A user asked: "
        f'"{question}"\n\n'
        "They didn't state a price, so the app estimated a typical price range for "
        f'"{purchase_description}" ({currency} {estimated_price_low:.2f}-'
        f"{estimated_price_high:.2f}) and checked affordability against the higher "
        "end of that range to be conservative. Make clear this is an estimated "
        "price, not something the user told you. The figures below will be shown "
        "separately as numbers — do not restate the numbers or recalculate "
        "anything. Just give ONE short, plain-language takeaway sentence (max ~20 "
        "words), in an encouraging but honest tone:\n"
        f"- Remaining budget if it costs the higher estimate: {currency} "
        f"{remaining_after_purchase:.2f}\n"
        "- Projected remaining budget at month end at that price: "
        f"{currency} {projected_remaining_at_month_end:.2f}\n"
        f"- Risk level: {risk_level}\n"
        f"{note}\n"
        "Respond with a single plain-text sentence only — no JSON, no markdown, no "
        "numbers repeated from above."
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.3,
    )
    return (response.choices[0].message.content or "").strip()


def generate_stats_explanation(
    *,
    question: str,
    category_label: str,
    average_amount: float,
    transaction_count: int,
    window_days: int,
    currency: str,
) -> str:
    """Generates a plain-language answer to a factual question about the
    user's own past spending (e.g. "what's my average spending per meal?").
    The average is computed deterministically by forecast_agent from the
    user's real transactions — this call only phrases it, it never
    recalculates or invents figures."""
    prompt = (
        "You are a budgeting assistant inside a personal finance app. A user asked: "
        f'"{question}"\n\n'
        "The app already computed the real answer from their own transaction "
        f"history: their average {category_label} expense is {currency} "
        f"{average_amount:.2f}, based on {transaction_count} transaction(s) over the "
        f"last {window_days} day(s). Do not recalculate or restate this exact number "
        "in a different form — just answer their question directly in ONE short, "
        "plain-language sentence (max ~20 words), stating the average clearly.\n\n"
        "Respond with a single plain-text sentence only — no JSON, no markdown."
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.3,
    )
    return (response.choices[0].message.content or "").strip()


def generate_headroom_explanation(
    *,
    question: str,
    safe_to_spend: float,
    projected_remaining_at_month_end: float,
    risk_level: str,
    currency: str,
    insufficient_history: bool,
) -> str:
    """Generates a plain-language explanation for a question that didn't
    state a specific purchase amount (e.g. "how much can I still spend?").
    The figures are computed deterministically by forecast_agent — this call
    only phrases them, it never recalculates."""
    note = (
        "- Note: this projection is based on fewer than 30 days of transaction "
        "history, so treat it as a rough estimate.\n"
        if insufficient_history
        else ""
    )
    prompt = (
        "You are a budgeting assistant inside a personal finance app. A user asked: "
        f'"{question}"\n\n'
        "They didn't mention a specific purchase amount, so the app computed how "
        "much they can still safely spend this month without going over budget, "
        "based on their current spending pace. The figures below will be shown "
        "separately as numbers — do not restate the numbers or recalculate "
        "anything. Just give ONE short, plain-language takeaway sentence (max ~15 "
        "words), in an encouraging but honest tone:\n"
        f"- Safe amount still available to spend this month: {currency} "
        f"{safe_to_spend:.2f}\n"
        "- Projected remaining budget at month end if no more is spent: "
        f"{currency} {projected_remaining_at_month_end:.2f}\n"
        f"- Risk level: {risk_level}\n"
        f"{note}\n"
        "Respond with a single plain-text sentence only — no JSON, no markdown, no "
        "numbers repeated from above."
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.3,
    )
    return (response.choices[0].message.content or "").strip()
