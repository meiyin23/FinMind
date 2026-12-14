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


def suggest_category_ai(merchant_name: str) -> tuple[str, bool]:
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
            return category, False
    except Exception:
        pass
    return suggest_category(merchant_name), True


def structure_receipt(ocr_text: str) -> dict:
    prompt = (
        "You will be given OCR text extracted from a photo. First decide whether this text is "
        "genuinely from a document proving a payment or expense was made — a traditional "
        "receipt/invoice/proof-of-purchase (showing a merchant/seller and a total amount paid "
        "or due); a payment/fund-transfer confirmation (e.g. a bank transfer, DuitNow, or "
        "e-wallet payment screen showing a receiver and an amount transferred or paid); or an "
        "e-commerce order summary/order details screen (e.g. Shopee, Lazada, or a similar "
        "app's order tracking page) showing a seller/merchant name and an order total, even if "
        "delivery is still pending or the order could still be canceled — not a random photo, "
        "screenshot, document, or message that happens to contain some text and numbers. Set "
        "is_receipt to false for anything that isn't actually one of these.\n\n"
        "If it is valid, only use numbers, dates, and names that literally appear in the text "
        "below — never invent or calculate a value that isn't explicitly present. Extract: the "
        "merchant name (for a payment/transfer confirmation, use the receiver/recipient's name "
        "instead); the total amount actually charged or transferred, as printed (numeric only, "
        "in the document's own currency, not converted); the 3-letter ISO 4217 currency code "
        "for that amount (e.g. MYR, USD, SGD — if no currency symbol or code is shown anywhere, "
        "assume MYR, since this is a Malaysian receipt-scanning app); the transaction date "
        "(YYYY-MM-DD; return an empty string if no date genuinely appears anywhere in the "
        "text — never guess or substitute today's date). Numeric "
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


def structure_receipt_items(ocr_text: str) -> dict:
    """Like structure_receipt(), but for the Group Pool Agent's itemized
    split (FR-06j/k): extracts individual line items instead of a single
    category, so each item can be assigned to a different group member."""
    prompt = (
        "You will be given OCR text extracted from a photo of a receipt, invoice, or "
        "e-commerce order screen, for a group expense that will be split item-by-item among "
        "several people. First decide whether this text is genuinely from one of these: a "
        "receipt or invoice (showing a merchant/seller, individual line items, and a total "
        "amount), or an e-commerce order summary/order details screen (e.g. Shopee, Lazada, "
        "or a similar app's order tracking page) showing a seller/merchant name, line items, "
        "and an order total, even if delivery is still pending or the order could still be "
        "canceled — not a random photo, screenshot, document, or message. Set is_receipt to "
        "false for anything that isn't actually one of these with itemized line items.\n\n"
        "If it is valid, only use numbers and names that literally appear in the text below — "
        "never invent or calculate a value that isn't explicitly present, with one exception: "
        "if a line shows a quantity greater than 1 for a single item (e.g. \"x2\", \"2x\", a "
        "qty column showing 2, or the same item name printed on consecutive lines), output "
        "that many SEPARATE entries in \"items\" for it — one per unit — instead of a single "
        "merged entry, since each unit may need to be assigned to a different person. Each of "
        "those separate entries' amount is the line's printed total divided evenly by the "
        "quantity (this division is the one allowed calculation); if a per-unit price is "
        "printed instead of a line total, use that printed per-unit price directly for each "
        "entry.\n\n"
        "A line only counts as a priced, billable item if it has its OWN price printed "
        "directly on that line. Many receipts (e.g. build-your-own bowls, burgers, or combos) "
        "list a priced parent line (e.g. \"1 CHICKEN BOWL   17.42\") followed by several "
        "indented sub-lines with no price of their own — these are the ingredients, "
        "customizations, or modifiers that make up that one priced item (e.g. \"1 Cucumbers\", "
        "\"1 Iceberg Lettuce\", \"No, thanks\"), not separate items. Do NOT extract those "
        "unpriced sub-lines as their own entries, and never assign the parent's price to each "
        "of them — that would multiply the item's cost by however many ingredients it has. "
        "Only the single priced parent line becomes one entry in \"items\"; everything under "
        "it with no price of its own is ignored.\n\n"
        "Extract: the merchant name; a list of individual line items as described above, "
        "each with its name and its price (numeric only, in the receipt's own currency, not "
        "converted) — do NOT include subtotal or total as separate line items. For tax or "
        "service charge, check whether it is ADDED on top of the item prices to reach the "
        "total (e.g. \"Subtotal 20.00, Service Charge 2.00, Total 22.00\") or already "
        "INCLUDED in them (e.g. a \"Tax Summary\"/\"Inclusive Tax\" breakdown printed after "
        "a total that already equals the sum of the item prices, just showing how much of "
        "that total was tax). Only add tax/service charge as its own named item (e.g. "
        "\"Service Charge\", \"Tax\") when it is genuinely added on top — adding it when it "
        "was already included would double-count it and make the items sum to more than the "
        "printed total; the total amount actually charged, as printed; the 3-letter ISO "
        "4217 currency code for that amount (e.g. MYR, USD, SGD — if no currency symbol or "
        "code is shown anywhere, assume MYR, since this is a Malaysian app); and the "
        "transaction date (YYYY-MM-DD; return an empty string if no date genuinely appears "
        "anywhere in the text — never guess or substitute today's date). Numeric "
        "slash/dash-separated dates are ambiguous between DD/MM/YYYY (used in Malaysia and "
        "most of the world) and MM/DD/YYYY (used in the US): if either number is greater than "
        "12, that one is unambiguously the day. If both are 12 or less, infer the convention "
        "from context in the OCR text — currency, merchant address/country, language, or any "
        "other clue suggesting a US origin (use MM/DD/YYYY) versus elsewhere (use DD/MM/YYYY) "
        "— and default to DD/MM/YYYY if there is truly no contextual signal either way, since "
        "this is primarily a Malaysian receipt-scanning app. A spelled-out month (e.g. 'Oct 3, "
        "2026' or '3 Oct 2026') is unambiguous and should be used directly.\n\n"
        f"OCR text:\n{ocr_text}\n\n"
        'Respond with JSON only: {"is_receipt": bool, "merchant_name": str, '
        '"items": [{"name": str, "amount": number}], "total": number, "currency": str, '
        '"transaction_date": str}'
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        response_format={"type": "json_object"},
        temperature=0,
    )
    data = json.loads(response.choices[0].message.content)
    if not data.get("currency"):
        data["currency"] = "MYR"
    if not isinstance(data.get("items"), list):
        data["items"] = []
    return data


_FORECAST_SYSTEM_PROMPT = (
    "You are FinMind's Spending Forecast Agent, a budgeting assistant built into the "
    "FinMind personal finance app. Speak naturally and conversationally, like a real "
    "chat assistant having an ongoing conversation — read what the user actually said "
    "(including earlier turns) and respond to it directly, rather than a generic, "
    "templated-sounding reply. You only discuss the user's own spending, budget, and "
    "this app's budgeting features. Ground every figure you mention in the real data "
    "the app gives you with each message — never invent, estimate, or recalculate a "
    "number yourself. If the user asks about anything unrelated to their personal "
    "finances/budgeting in this app (general knowledge, other topics, coding help, "
    "medical/legal/relationship advice, etc.), politely decline in one short sentence "
    "and steer the conversation back to their budget."
)


def _chat_messages(
    history: list[dict] | None, final_user_content: str, system_prompt: str = _FORECAST_SYSTEM_PROMPT
) -> list[dict]:
    """Builds a real multi-turn messages array (system + prior turns + the
    current turn) instead of flattening history into a single prompt string,
    so the model has genuine conversational memory across follow-ups."""
    messages = [{"role": "system", "content": system_prompt}]
    for turn in history or []:
        content = turn.get("content", "")
        if content:
            role = "user" if turn.get("role") == "user" else "assistant"
            messages.append({"role": role, "content": content})
    messages.append({"role": "user", "content": final_user_content})
    return messages


def generate_off_topic_decline(language: str) -> str:
    """A question that _history_section's classifier marked off_topic. No
    financial data is involved, so this is a tiny, low-risk call."""
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[
            {"role": "system", "content": _FORECAST_SYSTEM_PROMPT},
            {
                "role": "user",
                "content": (
                    "The user just asked something unrelated to their personal "
                    "finances/budgeting. Politely decline in one short, friendly "
                    f"sentence and invite them to ask about their budget instead. "
                    f"Respond in {language}. Plain text only — no JSON, no markdown."
                ),
            },
        ],
        temperature=0.5,
    )
    return (response.choices[0].message.content or "").strip()


def _history_section(history: list[dict] | None) -> str:
    """Renders recent chat turns (FR-05g) as a prompt prefix so a
    follow-up question ("what about for 2?", "and for transport?") can be
    resolved against what was just discussed. Empty when there's no history
    yet (first question in a session)."""
    if not history:
        return ""
    lines = "\n".join(
        f"{'User' if turn.get('role') == 'user' else 'Assistant'}: {turn.get('content', '')}"
        for turn in history
    )
    return (
        "Recent conversation in this session (for resolving references like "
        '"that", "it", or "what about X instead" — the question below is a '
        "new, possibly follow-up message, not necessarily related):\n"
        f"{lines}\n\n"
    )


def extract_purchase_query(question: str, history: list[dict] | None = None) -> dict:
    """Classifies a natural-language question for the Spending Forecast
    Agent (FR-05a) and extracts whatever's relevant. There is no rule-based
    fallback for this step — the caller treats any failure as the API being
    unavailable (NFR-11c). [history] is the last few turns of this chat
    session (FR-05g), used only to resolve follow-up references."""
    prompt = (
        f"{_history_section(history)}"
        "A user of a personal budgeting app sent the question below. First classify "
        "its `intent` as exactly one of:\n"
        '- "purchase_check": asking whether they can afford a specific planned '
        "purchase (an item/service, with or without a stated price).\n"
        '- "stats": asking a factual question about their own past spending (e.g. '
        '"what is my average spending on X", "how much do I usually spend per week", '
        '"what\'s my biggest expense category") — NOT asking about a future purchase.\n'
        '- "advice": asking for a suggestion or recommendation rather than a specific '
        'affordability check or a factual stats question (e.g. "what can I eat on my '
        'current budget", "any tips to save money this month", "should I cut back on '
        'something").\n'
        '- "headroom": too generic to be any of the above (e.g. just "how much can I '
        'still spend this month").\n'
        '- "off_topic": not actually about the user\'s own personal spending, budget, '
        "or this app's budgeting features at all (e.g. general knowledge questions, "
        "requests for coding/homework help, medical/legal/relationship advice, or "
        "just chit-chat unrelated to their finances). If the question is a follow-up "
        "that still relates to budgeting in context (using the conversation history "
        "above), do NOT mark it off_topic just because it doesn't repeat financial "
        "words itself.\n\n"
        "For `purchase_check`: if an amount is explicitly stated or clearly implied by "
        "a number in the question, set `amount` to that exact number — never adjust "
        "it. If no amount is stated but the question names a specific real-world item, "
        "dish, product, or service with a typical market price, estimate a realistic "
        "price range for a SINGLE typical unit of it (assume affordable, everyday "
        "local pricing — e.g. a hawker-stall or kopitiam dish in Malaysia, not an "
        "upscale restaurant — unless the question implies otherwise), then if the "
        "question asks for a quantity (e.g. \"for 2\", \"3 of them\"), multiply both "
        "ends of that single-unit range by the quantity to get `estimated_min`/"
        "`estimated_max`. If the question is a follow-up asking for a quantity of an "
        "item already named earlier in the conversation history, use THAT item's "
        "typical single-unit price as the base, not a new, differently-priced "
        "interpretation of the request (e.g. a \"platter for 2\" is NOT the same "
        "thing as 2 individual plates). Leave `amount` null in all of this — these "
        "are estimates, not stated prices.\n\n"
        "For `stats`: if the question references a specific kind of spending that "
        f"maps to one of these categories: {', '.join(VALID_CATEGORIES)} (e.g. "
        '"meal"/"food"/"eating out" → food, "rides"/"grab" → transport), set '
        "`category_hint` to that category name. Otherwise leave `category_hint` null "
        "(meaning overall spending, not one category).\n\n"
        "Always set `description` to a short label for what the question is about.\n\n"
        "Also set `language` to the name of the language the question itself is "
        'written in (e.g. "English", "Chinese", "Malay", "Spanish") — this is the '
        "language any reply to the user should be written in. Judge this from the "
        "question's own words, not from the currency mentioned or any other "
        "contextual clue.\n\n"
        f"Question: {question}\n\n"
        'Respond with JSON only: {"intent": str, "amount": number_or_null, '
        '"description": str, "estimated_min": number_or_null, '
        '"estimated_max": number_or_null, "category_hint": str_or_null, '
        '"language": str}'
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        response_format={"type": "json_object"},
        temperature=0,
    )
    return json.loads(response.choices[0].message.content)


def _attribution_note(
    *, currency: str, baseline_projected_remaining: float, purchase_is_deciding_factor: bool, risk_level: str
) -> str:
    if risk_level == "Over Budget" and not purchase_is_deciding_factor:
        return (
            "- Important: even WITHOUT this specific purchase, the projection would "
            f"already be {currency} {baseline_projected_remaining:.2f} at month end "
            "— so this purchase is not the cause of the over-budget risk. Do NOT "
            "tell the user to skip or hold off on this specific item for that "
            "reason; instead note that their overall spending pace this month is "
            "what's driving the risk.\n"
        )
    if purchase_is_deciding_factor:
        return (
            "- This purchase itself is what tips the projection into risk "
            "territory (it would be fine without it) — it's reasonable to "
            "suggest reconsidering it specifically.\n"
        )
    return ""


def generate_forecast_explanation(
    *,
    question: str,
    purchase_amount: float,
    purchase_description: str,
    remaining_after_purchase: float,
    projected_remaining_at_month_end: float,
    baseline_projected_remaining: float,
    purchase_is_deciding_factor: bool,
    risk_level: str,
    currency: str,
    insufficient_history: bool,
    language: str,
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
    attribution = _attribution_note(
        currency=currency,
        baseline_projected_remaining=baseline_projected_remaining,
        purchase_is_deciding_factor=purchase_is_deciding_factor,
        risk_level=risk_level,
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
        f"{attribution}"
        f"{note}\n"
        f"Respond in {language}, the language the question above was written in. Respond "
        "with a single plain-text sentence only — no JSON, no markdown, no numbers "
        "repeated from above."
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
    baseline_projected_remaining: float,
    purchase_is_deciding_factor: bool,
    risk_level: str,
    currency: str,
    insufficient_history: bool,
    language: str,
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
    attribution = _attribution_note(
        currency=currency,
        baseline_projected_remaining=baseline_projected_remaining,
        purchase_is_deciding_factor=purchase_is_deciding_factor,
        risk_level=risk_level,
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
        f"{attribution}"
        f"{note}\n"
        f"Respond in {language}, the language the question above was written in. Respond "
        "with a single plain-text sentence only — no JSON, no markdown, no numbers "
        "repeated from above."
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
    language: str,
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
        f"history: their average {category_label} expense PER TRANSACTION is "
        f"{currency} {average_amount:.2f} (total spent divided by "
        f"{transaction_count} transaction(s) over the last {window_days} day(s) — "
        "NOT a daily average). Do not recalculate or restate this exact number in a "
        "different form — just answer their question directly in ONE short, "
        "plain-language sentence (max ~20 words), making clear this is a per-"
        "transaction average.\n\n"
        f"Respond in {language}, the language the question above was written in. Respond "
        "with a single plain-text sentence only — no JSON, no markdown."
    )
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.3,
    )
    return (response.choices[0].message.content or "").strip()


def generate_advice_response(
    *,
    question: str,
    remaining_budget: float,
    daily_allowance: float,
    spent_today: float,
    remaining_today: float,
    days_remaining: int,
    risk_level: str,
    currency: str,
    language: str,
    history: list[dict] | None = None,
) -> str:
    """Generates a conversational suggestion/recommendation (e.g. "what can
    I eat on my budget?", "any tips to save money?"). Grounded in the user's
    real, deterministically-computed budget figures, but free-form and
    genuinely conversational — a real multi-turn chat, not a single
    templated sentence rebuilt from scratch each turn."""
    data_block = (
        "Current budget data — computed by the app, use these exact figures, "
        "never invent or recalculate your own:\n"
        f"- Remaining budget this month: {currency} {remaining_budget:.2f}\n"
        f"- Days left in the month: {days_remaining}\n"
        f"- Safe daily spending allowance for the rest of the month: {currency} "
        f"{daily_allowance:.2f}/day\n"
        f"- Already spent today: {currency} {spent_today:.2f}\n"
        f"- Remaining allowance for today specifically: {currency} "
        f"{remaining_today:.2f}\n"
        f"- Risk level: {risk_level}\n\n"
        "If they're over budget, lean toward low-cost or no-cost suggestions. Do "
        "not invent specific prices or claim to know what food/items they have.\n\n"
        f"Respond in {language}, the language this question is written in. Plain "
        "text only — no JSON, no markdown."
    )
    messages = _chat_messages(history, f"{question}\n\n{data_block}")
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=messages,
        temperature=0.6,
    )
    return (response.choices[0].message.content or "").strip()


def generate_headroom_explanation(
    *,
    question: str,
    remaining_budget: float,
    daily_allowance: float,
    spent_today: float,
    remaining_today: float,
    days_remaining: int,
    risk_level: str,
    currency: str,
    language: str,
    history: list[dict] | None = None,
) -> str:
    """Generates a plain-language explanation for a question that didn't
    state a specific purchase amount (e.g. "how much can I still spend?").
    The figures are computed deterministically by forecast_agent — this call
    only phrases them, it never recalculates. Free-form and conversational,
    carried over real multi-turn chat messages rather than a flattened,
    single-sentence template."""
    data_block = (
        "They didn't mention a specific purchase amount. Current budget data — "
        "computed by the app, use these exact figures, never invent or "
        "recalculate your own:\n"
        f"- Remaining budget this month: {currency} {remaining_budget:.2f}\n"
        f"- Days left in the month: {days_remaining}\n"
        f"- Safe daily spending allowance: {currency} {daily_allowance:.2f}/day\n"
        f"- Already spent today: {currency} {spent_today:.2f}\n"
        f"- Remaining allowance for today specifically: {currency} "
        f"{remaining_today:.2f}\n"
        f"- Risk level: {risk_level}\n\n"
        "If they're specifically asking how much they can still spend right now/"
        "tonight, or pointing out that they already spent something earlier "
        "today, answer using the 'Remaining allowance for today' figure above, "
        "which already accounts for that — do not just restate the flat daily "
        "allowance as if nothing has been spent yet.\n\n"
        f"Respond in {language}, the language this question is written in. Plain "
        "text only — no JSON, no markdown."
    )
    messages = _chat_messages(history, f"{question}\n\n{data_block}")
    response = _client.chat.completions.create(
        model=settings.openai_model,
        messages=messages,
        temperature=0.4,
    )
    return (response.choices[0].message.content or "").strip()
