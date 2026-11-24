from datetime import datetime, timezone

from app.services.subscription_service import parse_subscriber_payload


def _subscription(product_id, is_sandbox=False, unsubscribed=False, billing_issue=False):
    return {
        product_id: {
            "store": "app_store",
            "is_sandbox": is_sandbox,
            "unsubscribe_detected_at": "2026-05-01T00:00:00Z" if unsubscribed else None,
            "billing_issues_detected_at": "2026-06-10T00:00:00Z" if billing_issue else None,
        }
    }


def test_bundle_subscriber_is_active_on_both_entitlements():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {
        "subscriber": {
            "entitlements": {
                "scan_forecast": {
                    "expires_date": "2026-07-01T00:00:00Z",
                    "product_identifier": "com.finmind.mobile.allaccess.monthly",
                },
                "group_pool": {
                    "expires_date": "2026-07-01T00:00:00Z",
                    "product_identifier": "com.finmind.mobile.allaccess.monthly",
                },
            },
            "subscriptions": _subscription("com.finmind.mobile.allaccess.monthly"),
        }
    }
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["scan_forecast"]["active"] is True
    assert fields["entitlements"]["group_pool"]["active"] is True
    assert fields["entitlements"]["scan_forecast"]["productId"] == "com.finmind.mobile.allaccess.monthly"


def test_single_plan_subscriber_is_active_on_only_one_entitlement():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {
        "subscriber": {
            "entitlements": {
                "scan_forecast": {
                    "expires_date": "2026-07-01T00:00:00Z",
                    "product_identifier": "com.finmind.mobile.scanforecast.monthly",
                },
            },
            "subscriptions": _subscription("com.finmind.mobile.scanforecast.monthly"),
        }
    }
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["scan_forecast"]["active"] is True
    assert fields["entitlements"]["group_pool"]["active"] is False
    assert fields["entitlements"]["group_pool"]["productId"] is None


def test_expired_entitlement_is_inactive():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {
        "subscriber": {
            "entitlements": {
                "group_pool": {
                    "expires_date": "2026-05-01T00:00:00Z",
                    "product_identifier": "com.finmind.mobile.grouppool.monthly",
                },
            },
            "subscriptions": _subscription(
                "com.finmind.mobile.grouppool.monthly", unsubscribed=True
            ),
        }
    }
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["group_pool"]["active"] is False


def test_billing_issue_means_will_not_renew():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {
        "subscriber": {
            "entitlements": {
                "scan_forecast": {
                    "expires_date": "2026-07-01T00:00:00Z",
                    "product_identifier": "com.finmind.mobile.scanforecast.monthly",
                },
            },
            "subscriptions": _subscription(
                "com.finmind.mobile.scanforecast.monthly", billing_issue=True
            ),
        }
    }
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["scan_forecast"]["active"] is True
    assert fields["entitlements"]["scan_forecast"]["willRenew"] is False


def test_no_subscriber_entitlements_at_all_is_inactive_on_both():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {"subscriber": {"entitlements": {}, "subscriptions": {}}}
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["scan_forecast"]["active"] is False
    assert fields["entitlements"]["group_pool"]["active"] is False


def test_non_expiring_entitlement_stays_active():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    payload = {
        "subscriber": {
            "entitlements": {
                "group_pool": {
                    "expires_date": None,
                    "product_identifier": "com.finmind.mobile.grouppool.monthly",
                },
            },
            "subscriptions": _subscription("com.finmind.mobile.grouppool.monthly"),
        }
    }
    fields = parse_subscriber_payload(payload, now)
    assert fields["entitlements"]["group_pool"]["active"] is True
    assert fields["entitlements"]["group_pool"]["expiresAt"] is None
