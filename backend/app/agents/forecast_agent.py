from datetime import datetime, timedelta, timezone

from google.cloud.firestore import Client, FieldFilter

from app.services import openai_service

MIN_HISTORY_DAYS = 30
SAFE_THRESHOLD_RATIO = 0.2


class ForecastUnavailableError(Exception):
    """OpenAI is unavailable. The Forecast Agent has no rule-based fallback
    for query parsing or explanation (NFR-11c) — the request is blocked
    rather than degraded."""


def _month_bounds(today: datetime) -> tuple[datetime, datetime]:
    start = datetime(today.year, today.month, 1, tzinfo=today.tzinfo)
    if today.month == 12:
        next_month = datetime(today.year + 1, 1, 1, tzinfo=today.tzinfo)
    else:
        next_month = datetime(today.year, today.month + 1, 1, tzinfo=today.tzinfo)
    return start, next_month


def _net_expense_total(docs) -> float:
    total = 0.0
    for doc in docs:
        d = doc.to_dict()
        if d.get("transactionType") == "Expense":
            total += float(d.get("amount", 0)) - float(d.get("reimbursableAmount", 0) or 0)
    return total


def _handle_stats_query(db: Client, uid: str, now: datetime, question: str, extracted: dict) -> dict:
    category_hint = extracted.get("category_hint")
    if category_hint not in openai_service.VALID_CATEGORIES:
        category_hint = None

    window_days = MIN_HISTORY_DAYS
    window_start = now - timedelta(days=window_days)
    docs = list(
        db.collection("transactions")
        .where(filter=FieldFilter("userID", "==", uid))
        .where(filter=FieldFilter("transactionDate", ">=", window_start))
        .stream()
    )

    currency = "MYR"
    amounts = []
    for doc in docs:
        d = doc.to_dict()
        if d.get("transactionType") != "Expense":
            continue
        if category_hint and d.get("categoryID") != category_hint:
            continue
        amounts.append(float(d.get("amount", 0)) - float(d.get("reimbursableAmount", 0) or 0))
        currency = d.get("currency", currency)

    transaction_count = len(amounts)
    category_label = category_hint or "overall"

    if transaction_count == 0:
        explanation = (
            f"No {category_label} transactions found in the last {window_days} days "
            "to calculate an average from."
        )
        average_amount = 0.0
    else:
        average_amount = sum(amounts) / transaction_count
        try:
            explanation = openai_service.generate_stats_explanation(
                question=question,
                category_label=category_label,
                average_amount=average_amount,
                transaction_count=transaction_count,
                window_days=window_days,
                currency=currency,
            )
        except Exception as e:
            raise ForecastUnavailableError("OpenAI is currently unavailable.") from e

    return {
        "intent": "stats",
        "category_label": category_label,
        "average_amount": round(average_amount, 2),
        "transaction_count": transaction_count,
        "window_days": window_days,
        "currency": currency,
        "purchase_amount": None,
        "purchase_description": None,
        "budget_limit": None,
        "remaining_after_purchase": None,
        "projected_remaining_at_month_end": None,
        "safe_to_spend": None,
        "estimated_price_low": None,
        "estimated_price_high": None,
        "risk_level": None,
        "explanation": explanation,
        "insufficient_history": None,
        "days_of_history_available": None,
    }


def query_forecast(db: Client, uid: str, question: str) -> dict:
    now = datetime.now(timezone.utc)

    try:
        extracted = openai_service.extract_purchase_query(question)
    except Exception as e:
        raise ForecastUnavailableError("OpenAI is currently unavailable.") from e

    if extracted.get("intent") == "stats":
        return _handle_stats_query(db, uid, now, question, extracted)

    amount = extracted.get("amount")
    purchase_amount = float(amount) if amount is not None else None
    purchase_description = extracted.get("description") or None
    estimated_min = extracted.get("estimated_min")
    estimated_max = extracted.get("estimated_max")
    estimated_price_low = float(estimated_min) if estimated_min is not None else None
    estimated_price_high = float(estimated_max) if estimated_max is not None else None

    month_start, month_end = _month_bounds(now)
    budget_docs = list(
        db.collection("budgets")
        .where(filter=FieldFilter("userID", "==", uid))
        .where(filter=FieldFilter("budgetMonth", "==", now.month))
        .where(filter=FieldFilter("budgetYear", "==", now.year))
        .limit(1)
        .stream()
    )
    budget_data = budget_docs[0].to_dict() if budget_docs else {}
    budget_limit = float(budget_data.get("budgetLimit", 0))
    currency = budget_data.get("currency", "MYR")

    month_tx = list(
        db.collection("transactions")
        .where(filter=FieldFilter("userID", "==", uid))
        .where(filter=FieldFilter("transactionDate", ">=", month_start))
        .where(filter=FieldFilter("transactionDate", "<", month_end))
        .stream()
    )
    spent_so_far = _net_expense_total(month_tx)

    window_start = now - timedelta(days=MIN_HISTORY_DAYS)
    history_tx = list(
        db.collection("transactions")
        .where(filter=FieldFilter("userID", "==", uid))
        .where(filter=FieldFilter("transactionDate", ">=", window_start))
        .stream()
    )
    earliest_tx = list(
        db.collection("transactions")
        .where(filter=FieldFilter("userID", "==", uid))
        .order_by("transactionDate")
        .limit(1)
        .stream()
    )
    if earliest_tx:
        earliest_date = earliest_tx[0].to_dict()["transactionDate"]
        days_of_history = min(MIN_HISTORY_DAYS, max(1, (now - earliest_date).days))
    else:
        days_of_history = 0

    history_spend = _net_expense_total(history_tx)
    insufficient_history = days_of_history < MIN_HISTORY_DAYS

    days_elapsed_this_month = max(1, now.day)
    if days_elapsed_this_month >= 3:
        avg_daily_spend = spent_so_far / days_elapsed_this_month
    elif days_of_history > 0:
        avg_daily_spend = history_spend / days_of_history
    else:
        avg_daily_spend = spent_so_far / days_elapsed_this_month

    days_in_month = (month_end - month_start).days
    days_remaining = max(0, days_in_month - now.day)

    if purchase_amount is not None:
        effective_purchase = purchase_amount
    elif estimated_price_high is not None:
        effective_purchase = estimated_price_high
    else:
        effective_purchase = 0.0

    remaining_after_purchase = (budget_limit - spent_so_far) - effective_purchase
    projected_month_end_spend = (
        spent_so_far + avg_daily_spend * days_remaining + effective_purchase
    )
    projected_remaining_at_month_end = budget_limit - projected_month_end_spend

    if budget_limit <= 0:
        risk_level = "Caution"
    elif projected_remaining_at_month_end < 0:
        risk_level = "Over Budget"
    elif projected_remaining_at_month_end >= SAFE_THRESHOLD_RATIO * budget_limit:
        risk_level = "Safe"
    else:
        risk_level = "Caution"

    is_pure_headroom_query = purchase_amount is None and estimated_price_high is None
    safe_to_spend = max(0.0, projected_remaining_at_month_end) if is_pure_headroom_query else None

    try:
        if purchase_amount is not None:
            explanation = openai_service.generate_forecast_explanation(
                question=question,
                purchase_amount=purchase_amount,
                purchase_description=purchase_description or "this purchase",
                remaining_after_purchase=remaining_after_purchase,
                projected_remaining_at_month_end=projected_remaining_at_month_end,
                risk_level=risk_level,
                currency=currency,
                insufficient_history=insufficient_history,
            )
        elif estimated_price_high is not None:
            explanation = openai_service.generate_estimated_price_explanation(
                question=question,
                purchase_description=purchase_description or "this item",
                estimated_price_low=estimated_price_low or estimated_price_high,
                estimated_price_high=estimated_price_high,
                remaining_after_purchase=remaining_after_purchase,
                projected_remaining_at_month_end=projected_remaining_at_month_end,
                risk_level=risk_level,
                currency=currency,
                insufficient_history=insufficient_history,
            )
        else:
            explanation = openai_service.generate_headroom_explanation(
                question=question,
                safe_to_spend=safe_to_spend,
                projected_remaining_at_month_end=projected_remaining_at_month_end,
                risk_level=risk_level,
                currency=currency,
                insufficient_history=insufficient_history,
            )
    except Exception as e:
        raise ForecastUnavailableError("OpenAI is currently unavailable.") from e

    return {
        "intent": "forecast",
        "purchase_amount": purchase_amount,
        "purchase_description": purchase_description,
        "currency": currency,
        "budget_limit": round(budget_limit, 2),
        "remaining_after_purchase": (
            round(remaining_after_purchase, 2)
            if not is_pure_headroom_query
            else None
        ),
        "projected_remaining_at_month_end": round(projected_remaining_at_month_end, 2),
        "safe_to_spend": round(safe_to_spend, 2) if safe_to_spend is not None else None,
        "estimated_price_low": (
            round(estimated_price_low, 2) if estimated_price_low is not None else None
        ),
        "estimated_price_high": (
            round(estimated_price_high, 2) if estimated_price_high is not None else None
        ),
        "risk_level": risk_level,
        "explanation": explanation,
        "insufficient_history": insufficient_history,
        "days_of_history_available": days_of_history,
    }
