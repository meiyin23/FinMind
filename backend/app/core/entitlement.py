from datetime import datetime, timezone

from fastapi import Depends, HTTPException
from google.cloud import firestore
from google.cloud.firestore import FieldFilter

from app.core.firebase import firestore_client, verify_token
from app.services.subscription_service import (
    FREE_FORECAST_LIMIT,
    FREE_GROUP_LIMIT,
    FREE_GROUP_SCAN_LIMIT,
    FREE_SCAN_LIMIT,
)

COUNTER_FIELDS = (
    "scanCountThisPeriod",
    "forecastCountThisPeriod",
    "groupScanCountThisPeriod",
)
COUNTER_ENTITLEMENTS = {
    "scanCountThisPeriod": "scan_forecast",
    "forecastCountThisPeriod": "scan_forecast",
    "groupScanCountThisPeriod": "group_pool",
}


class QuotaExceededError(Exception):
    pass


def _is_subscribed(data: dict, entitlement_id: str, now: datetime) -> bool:
    entitlement = data.get("entitlements", {}).get(entitlement_id, {})
    if not entitlement.get("active"):
        return False
    expires_at = entitlement.get("expiresAt")
    return expires_at is None or expires_at > now


def _apply_reset_if_elapsed(data: dict, now: datetime) -> tuple[datetime, dict[str, int]]:
    period_start = data.get("usagePeriodStart")
    current_month_start = now.replace(
        day=1, hour=0, minute=0, second=0, microsecond=0
    )
    if period_start is None or period_start < current_month_start:
        return current_month_start, {field: 0 for field in COUNTER_FIELDS}
    return period_start, {field: data.get(field, 0) for field in COUNTER_FIELDS}


def _at_group_limit(count: int) -> bool:
    return count >= FREE_GROUP_LIMIT


@firestore.transactional
def _check_and_increment(
    transaction, doc_ref, counter_field: str, limit: int, amount: int, now: datetime
) -> None:
    snapshot = doc_ref.get(transaction=transaction)
    data = snapshot.to_dict() or {}

    entitlement_id = COUNTER_ENTITLEMENTS[counter_field]
    if _is_subscribed(data, entitlement_id, now):
        return

    period_start, counts = _apply_reset_if_elapsed(data, now)
    new_count = counts[counter_field] + amount
    if new_count > limit:
        raise QuotaExceededError(f"{counter_field} limit of {limit} exceeded")

    counts[counter_field] = new_count
    transaction.set(
        doc_ref,
        {"usagePeriodStart": period_start, **counts},
        merge=True,
    )


def enforce_quota(uid: str, counter_field: str, limit: int, amount: int = 1) -> None:
    doc_ref = firestore_client.collection("subscriptions").document(uid)
    transaction = firestore_client.transaction()
    try:
        _check_and_increment(
            transaction, doc_ref, counter_field, limit, amount, datetime.now(timezone.utc)
        )
    except QuotaExceededError as e:
        raise HTTPException(status_code=402, detail=str(e))


def enforce_group_limit(uid: str) -> None:
    doc = firestore_client.collection("subscriptions").document(uid).get()
    data = doc.to_dict() or {}
    if _is_subscribed(data, "group_pool", datetime.now(timezone.utc)):
        return

    count = (
        firestore_client.collection("groups")
        .where(filter=FieldFilter("ownerUid", "==", uid))
        .count()
        .get()[0][0]
        .value
    )
    if _at_group_limit(count):
        raise HTTPException(
            status_code=402,
            detail=f"Free tier is limited to {FREE_GROUP_LIMIT} groups. Delete one or subscribe to the Group Pool plan.",
        )


async def require_scan_quota(uid: str = Depends(verify_token)) -> str:
    enforce_quota(uid, "scanCountThisPeriod", FREE_SCAN_LIMIT)
    return uid


async def require_forecast_quota(uid: str = Depends(verify_token)) -> str:
    enforce_quota(uid, "forecastCountThisPeriod", FREE_FORECAST_LIMIT)
    return uid


async def require_group_quota(uid: str = Depends(verify_token)) -> str:
    enforce_group_limit(uid)
    return uid


async def require_group_scan_quota(uid: str = Depends(verify_token)) -> str:
    enforce_quota(uid, "groupScanCountThisPeriod", FREE_GROUP_SCAN_LIMIT)
    return uid
