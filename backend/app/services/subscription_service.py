from datetime import datetime, timezone

from google.cloud import firestore
from google.cloud.firestore import Client

from app.services.revenuecat_client import fetch_subscriber

ENTITLEMENT_IDS = ("scan_forecast", "group_pool")
FREE_SCAN_LIMIT = 5
FREE_FORECAST_LIMIT = 3
FREE_GROUP_LIMIT = 2
FREE_GROUP_SCAN_LIMIT = 5
USAGE_PERIOD_DAYS = 30


def _parse_iso(value: str | None) -> datetime | None:
    if not value:
        return None
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def _parse_entitlement(subscriber: dict, entitlement_id: str, now: datetime) -> dict:
    entitlement = subscriber.get("entitlements", {}).get(entitlement_id)

    if entitlement is None:
        return {
            "active": False,
            "expiresAt": None,
            "willRenew": False,
            "productId": None,
            "store": None,
            "environment": None,
        }

    expires_at = _parse_iso(entitlement.get("expires_date"))
    is_expired = expires_at is not None and expires_at <= now
    product_id = entitlement.get("product_identifier")
    subscription = subscriber.get("subscriptions", {}).get(product_id, {}) if product_id else {}

    return {
        "active": not is_expired,
        "expiresAt": expires_at,
        "willRenew": (
            subscription.get("unsubscribe_detected_at") is None
            and subscription.get("billing_issues_detected_at") is None
        ),
        "productId": product_id,
        "store": subscription.get("store", "app_store"),
        "environment": "SANDBOX" if subscription.get("is_sandbox") else "PRODUCTION",
    }


def parse_subscriber_payload(payload: dict, now: datetime) -> dict:
    subscriber = payload.get("subscriber", {})
    return {
        "entitlements": {
            entitlement_id: _parse_entitlement(subscriber, entitlement_id, now)
            for entitlement_id in ENTITLEMENT_IDS
        }
    }


async def refresh_subscription_state(db: Client, uid: str, last_event_type: str | None = None) -> dict:
    payload = await fetch_subscriber(uid)
    fields = parse_subscriber_payload(payload, datetime.now(timezone.utc))
    fields["updatedAt"] = firestore.SERVER_TIMESTAMP
    if last_event_type is not None:
        fields["lastEventType"] = last_event_type
    db.collection("subscriptions").document(uid).set(fields, merge=True)
    return fields
