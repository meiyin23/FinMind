from google.cloud.firestore import Client, FieldFilter

from app.core.batch_writer import BatchWriter


class GroupNotFoundError(Exception):
    pass


class NotGroupOwnerError(Exception):
    pass


class GroupHasOtherMembersError(Exception):
    """Raised when deletion is attempted on a group that still has members
    besides the owner. There's no ownership-transfer feature, so deleting
    a populated group would erase other members' shared expense history
    without their consent — the same reasoning account_service applies
    when an account owns a group with other members."""


def delete_group(db: Client, group_id: str, requesting_uid: str) -> None:
    """Deletes a group the caller owns, and everything tied to it —
    expenses, expense splits, itemized items, settlement transactions, and
    group-member records — mirroring the group-cleanup step already used
    by account_service.delete_account() for an owner's solely-owned
    groups, just reachable as its own action instead of only as a side
    effect of deleting the whole account."""
    doc_ref = db.collection("groups").document(group_id)
    doc = doc_ref.get()
    if not doc.exists:
        raise GroupNotFoundError()

    data = doc.to_dict()
    if data.get("ownerUid") != requesting_uid:
        raise NotGroupOwnerError()

    if len(data.get("memberUids", [])) > 1:
        raise GroupHasOtherMembersError()

    writer = BatchWriter(db)
    for collection in (
        "expenses",
        "expenseSplits",
        "expenseItems",
        "settlementTransactions",
    ):
        for sub in db.collection(collection).where(
            filter=FieldFilter("groupId", "==", group_id)
        ).stream():
            writer.delete(sub.reference)
    for member_doc in db.collection("groupMembers").where(
        filter=FieldFilter("groupId", "==", group_id)
    ).stream():
        writer.delete(member_doc.reference)
    writer.delete(doc_ref)
    writer.commit()
