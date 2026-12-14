import secrets

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from google.cloud import firestore
from pydantic import BaseModel

from app.agents.group_pool_agent import (
    NotAReceiptError,
    ReceiptUnreadableError,
    process_group_receipt,
)
from app.core.entitlement import require_group_quota, require_group_scan_quota
from app.core.firebase import firestore_client, verify_token
from app.services.group_service import (
    GroupHasOtherMembersError,
    GroupNotFoundError,
    NotGroupOwnerError,
    delete_group,
)

router = APIRouter(prefix="/groups", tags=["group_pool"])

_INVITE_CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _generate_invite_code() -> str:
    return "".join(secrets.choice(_INVITE_CODE_CHARS) for _ in range(6))


class CreateGroupRequest(BaseModel):
    name: str
    currency: str = "MYR"
    displayName: str


@router.post("/create")
async def create_group(
    body: CreateGroupRequest,
    uid: str = Depends(require_group_quota),
):
    group_ref = firestore_client.collection("groups").document()
    invite_code = _generate_invite_code()
    group_ref.set(
        {
            "name": body.name,
            "ownerUid": uid,
            "inviteCode": invite_code,
            "memberUids": [uid],
            "currency": body.currency,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    firestore_client.collection("groupMembers").add(
        {
            "groupId": group_ref.id,
            "uid": uid,
            "displayName": body.displayName,
            "role": "owner",
            "joinedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    return {"groupId": group_ref.id, "inviteCode": invite_code}


@router.post("/scan-receipt")
async def scan_group_receipt(
    file: UploadFile = File(...),
    target_currency: str = Form("MYR"),
    uid: str = Depends(require_group_scan_quota),
):
    image_bytes = await file.read()
    try:
        return process_group_receipt(image_bytes, target_currency=target_currency)
    except NotAReceiptError as e:
        raise HTTPException(status_code=422, detail=str(e))
    except ReceiptUnreadableError as e:
        raise HTTPException(status_code=422, detail=str(e))


@router.delete("/{group_id}")
async def delete_group_endpoint(
    group_id: str,
    uid: str = Depends(verify_token),
):
    try:
        delete_group(firestore_client, group_id, uid)
    except GroupNotFoundError:
        raise HTTPException(status_code=404, detail="Group not found.")
    except NotGroupOwnerError:
        raise HTTPException(
            status_code=403,
            detail="Only the group owner can delete this group.",
        )
    except GroupHasOtherMembersError:
        raise HTTPException(
            status_code=409,
            detail=(
                "This group still has other members. Remove them first "
                "before deleting the group."
            ),
        )
    return {"status": "deleted"}
