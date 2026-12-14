from datetime import datetime, timezone

from app.agents.forecast_agent import (
    SAFE_THRESHOLD_RATIO,
    _day_bounds,
    _month_bounds,
    _net_expense_total,
    _remaining_and_daily_allowance,
    _risk_level,
)


class _FakeDoc:
    """Mimics a Firestore DocumentSnapshot's .to_dict() interface, since
    _net_expense_total iterates real snapshots, not plain dicts."""

    def __init__(self, data):
        self._data = data

    def to_dict(self):
        return self._data


def test_month_bounds_mid_year():
    today = datetime(2026, 6, 15, tzinfo=timezone.utc)
    start, end = _month_bounds(today)
    assert start == datetime(2026, 6, 1, tzinfo=timezone.utc)
    assert end == datetime(2026, 7, 1, tzinfo=timezone.utc)


def test_month_bounds_december_rolls_into_next_year():
    today = datetime(2026, 12, 25, tzinfo=timezone.utc)
    start, end = _month_bounds(today)
    assert start == datetime(2026, 12, 1, tzinfo=timezone.utc)
    assert end == datetime(2027, 1, 1, tzinfo=timezone.utc)


def test_day_bounds_spans_exactly_one_local_calendar_day():
    now = datetime(2026, 6, 15, 23, 10, tzinfo=timezone.utc)
    start, end = _day_bounds(now)
    assert start == datetime(2026, 6, 15, tzinfo=timezone.utc)
    assert end == datetime(2026, 6, 16, tzinfo=timezone.utc)


def test_net_expense_total_sums_only_expenses_net_of_reimbursable():
    docs = [
        _FakeDoc({"transactionType": "Expense", "amount": 100, "reimbursableAmount": 30}),
        _FakeDoc({"transactionType": "Expense", "amount": 50}),
        _FakeDoc({"transactionType": "Income", "amount": 1000}),
    ]
    # Expense 1 nets to 70, Expense 2 nets to 50 (no reimbursable field at
    # all), Income is excluded entirely.
    assert _net_expense_total(docs) == 120


def test_net_expense_total_empty_list_is_zero():
    assert _net_expense_total([]) == 0


def test_risk_level_safe_when_well_within_budget():
    # 20% threshold: projected remaining must be >= 20% of the budget limit.
    assert _risk_level(budget_limit=1000, projected_remaining=300) == "Safe"


def test_risk_level_caution_when_close_to_the_edge():
    assert _risk_level(budget_limit=1000, projected_remaining=100) == "Caution"


def test_risk_level_over_budget_when_projection_is_negative():
    assert _risk_level(budget_limit=1000, projected_remaining=-1) == "Over Budget"


def test_risk_level_at_exact_threshold_is_safe():
    threshold = 1000 * SAFE_THRESHOLD_RATIO
    assert _risk_level(budget_limit=1000, projected_remaining=threshold) == "Safe"


def test_risk_level_with_no_budget_set_is_caution_not_a_crash():
    assert _risk_level(budget_limit=0, projected_remaining=50) == "Caution"


def test_remaining_and_daily_allowance_splits_evenly_across_remaining_days():
    pace = {"budget_limit": 1000, "spent_so_far": 400, "days_remaining": 10}
    remaining, daily = _remaining_and_daily_allowance(pace)
    assert remaining == 600
    assert daily == 60


def test_remaining_and_daily_allowance_no_days_left_returns_remaining_as_is():
    # Last day of the month: days_remaining can be 0 — must not divide by
    # zero.
    pace = {"budget_limit": 1000, "spent_so_far": 950, "days_remaining": 0}
    remaining, daily = _remaining_and_daily_allowance(pace)
    assert remaining == 50
    assert daily == 50
