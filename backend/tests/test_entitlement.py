from datetime import datetime, timedelta, timezone

from app.core.entitlement import (
    QuotaExceededError,
    _apply_reset_if_elapsed,
    _at_group_limit,
    _is_subscribed,
)


def _entitlements(**kwargs):
    return {"entitlements": kwargs}


def test_is_subscribed_false_for_free_tier():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    assert _is_subscribed(_entitlements(), "scan_forecast", now) is False


def test_is_subscribed_true_for_non_expiring_active_entitlement():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    data = _entitlements(scan_forecast={"active": True, "expiresAt": None})
    assert _is_subscribed(data, "scan_forecast", now) is True


def test_is_subscribed_true_when_not_yet_expired():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    expires_at = now + timedelta(days=5)
    data = _entitlements(scan_forecast={"active": True, "expiresAt": expires_at})
    assert _is_subscribed(data, "scan_forecast", now) is True


def test_is_subscribed_false_when_expired():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    expires_at = now - timedelta(days=1)
    data = _entitlements(scan_forecast={"active": True, "expiresAt": expires_at})
    assert _is_subscribed(data, "scan_forecast", now) is False


def test_is_subscribed_false_for_missing_doc():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    assert _is_subscribed({}, "scan_forecast", now) is False


def test_is_subscribed_checks_only_the_requested_entitlement():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    data = _entitlements(
        scan_forecast={"active": True, "expiresAt": None},
        group_pool={"active": False, "expiresAt": None},
    )
    assert _is_subscribed(data, "scan_forecast", now) is True
    assert _is_subscribed(data, "group_pool", now) is False


def test_reset_if_elapsed_resets_when_no_period_start_yet():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    period_start, counts = _apply_reset_if_elapsed({}, now)
    assert period_start == datetime(2026, 6, 1, tzinfo=timezone.utc)
    assert counts["scanCountThisPeriod"] == 0
    assert counts["forecastCountThisPeriod"] == 0
    assert counts["groupScanCountThisPeriod"] == 0


def test_reset_if_elapsed_resets_on_new_calendar_month():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    data = {
        "usagePeriodStart": datetime(2026, 5, 20, tzinfo=timezone.utc),
        "scanCountThisPeriod": 5,
        "forecastCountThisPeriod": 3,
        "groupScanCountThisPeriod": 5,
    }
    period_start, counts = _apply_reset_if_elapsed(data, now)
    assert period_start == datetime(2026, 6, 1, tzinfo=timezone.utc)
    assert counts["scanCountThisPeriod"] == 0
    assert counts["forecastCountThisPeriod"] == 0
    assert counts["groupScanCountThisPeriod"] == 0


def test_reset_if_elapsed_keeps_counts_within_same_month():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    original_start = datetime(2026, 6, 1, tzinfo=timezone.utc)
    data = {
        "usagePeriodStart": original_start,
        "scanCountThisPeriod": 2,
        "forecastCountThisPeriod": 1,
        "groupScanCountThisPeriod": 4,
    }
    period_start, counts = _apply_reset_if_elapsed(data, now)
    assert period_start == original_start
    assert counts["scanCountThisPeriod"] == 2
    assert counts["forecastCountThisPeriod"] == 1
    assert counts["groupScanCountThisPeriod"] == 4


def test_reset_if_elapsed_resets_at_exact_month_start_boundary():
    now = datetime(2026, 6, 1, 0, 0, 0, tzinfo=timezone.utc)
    data = {
        "usagePeriodStart": datetime(2026, 5, 1, tzinfo=timezone.utc),
        "scanCountThisPeriod": 5,
        "forecastCountThisPeriod": 3,
        "groupScanCountThisPeriod": 5,
    }
    period_start, counts = _apply_reset_if_elapsed(data, now)
    assert period_start == now
    assert counts["scanCountThisPeriod"] == 0


def test_reset_if_elapsed_resets_across_year_boundary():
    now = datetime(2027, 1, 1, tzinfo=timezone.utc)
    data = {
        "usagePeriodStart": datetime(2026, 12, 1, tzinfo=timezone.utc),
        "scanCountThisPeriod": 5,
        "forecastCountThisPeriod": 3,
        "groupScanCountThisPeriod": 5,
    }
    period_start, counts = _apply_reset_if_elapsed(data, now)
    assert period_start == datetime(2027, 1, 1, tzinfo=timezone.utc)
    assert counts["scanCountThisPeriod"] == 0


def test_at_group_limit_false_below_limit():
    assert _at_group_limit(0) is False
    assert _at_group_limit(1) is False


def test_at_group_limit_true_at_limit():
    assert _at_group_limit(2) is True


def test_at_group_limit_true_above_limit():
    assert _at_group_limit(3) is True


def test_quota_exceeded_error_is_a_plain_exception():
    assert isinstance(QuotaExceededError("limit hit"), Exception)
