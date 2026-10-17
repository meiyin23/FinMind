from fastapi import APIRouter, Depends, HTTPException

from app.core.firebase import firestore_client, verify_token
from app.services.account_service import AccountHasOwnedGroupsError, delete_account

router = APIRouter(prefix="/account", tags=["account"])


@router.delete("")
async def delete_my_account(uid: str = Depends(verify_token)):
    try:
        delete_account(firestore_client, uid)
    except AccountHasOwnedGroupsError as e:
        raise HTTPException(
            status_code=409,
            detail=(
                "You own a group with other members: "
                f"{', '.join(e.group_names)}. Remove the other members or "
                "leave the group before deleting your account."
            ),
        )
    return {"status": "deleted"}
