from firebase_admin import auth
from google.cloud.firestore import ArrayRemove, Client, FieldFilter

_BATCH_LIMIT = 450  # stay under Firestore's hard 500-write-per-batch cap


class AccountHasOwnedGroupsError(Exception):
    """Raised when the user owns a group that still has other members.
    There's no ownership-transfer feature, so silently deleting them from
    an owned group would leave it without a valid owner — deletion is
    blocked until they remove the other members or hand off the group."""

    def __init__(self, group_names: list[str]):
        self.group_names = group_names
        super().__init__(f"Owns groups with other members: {group_names}")


class _BatchWriter:
    """Commits and starts a fresh WriteBatch automatically once it nears
    Firestore's 500-operation limit, so this works regardless of how much
    transaction/group history the account has."""

    def __init__(self, db: Client):
        self._db = db
        self._batch = db.batch()
        self._count = 0

    def delete(self, ref):
        self._batch.delete(ref)
        self._count += 1
        self._flush_if_needed()

    def update(self, ref, data):
        self._batch.update(ref, data)
        self._count += 1
        self._flush_if_needed()

    def _flush_if_needed(self):
        if self._count >= _BATCH_LIMIT:
            self._batch.commit()
            self._batch = self._db.batch()
            self._count = 0

    def commit(self):
        if self._count > 0:
            self._batch.commit()


def delete_account(db: Client, uid: str) -> None:
    """Deletes everything FinMind holds for this user, then the Firebase
    Auth account itself (Apple App Store Review Guideline 5.1.1(v) requires
    an in-app account deletion path for any app that supports account
    creation). Ordered so that if anything fails partway, the Auth account
    is only ever removed last — a failed deletion never leaves the user
    locked out with orphaned data and no way to retry."""

    owned_groups = list(
        db.collection("groups").where(filter=FieldFilter("ownerUid", "==", uid)).stream()
    )
    blocking = [
        doc.to_dict().get("name", "Unnamed group")
        for doc in owned_groups
        if len(doc.to_dict().get("memberUids", [])) > 1
    ]
    if blocking:
        raise AccountHasOwnedGroupsError(blocking)

    writer = _BatchWriter(db)

    for collection in ("transactions", "budgets"):
        for doc in db.collection(collection).where(filter=FieldFilter("userID", "==", uid)).stream():
            writer.delete(doc.reference)

    # Groups the user solely owns (no other members) — delete entirely,
    # including every sub-collection document tied to that group.
    for doc in owned_groups:
        group_id = doc.id
        for collection in ("expenses", "expenseSplits", "expenseItems", "settlementTransactions"):
            for sub in db.collection(collection).where(filter=FieldFilter("groupId", "==", group_id)).stream():
                writer.delete(sub.reference)
        for member_doc in db.collection("groupMembers").where(filter=FieldFilter("groupId", "==", group_id)).stream():
            writer.delete(member_doc.reference)
        writer.delete(doc.reference)

    # Groups the user is a member of (not owner) — leave normally, same as
    # the existing "remove member" flow.
    for member_doc in db.collection("groupMembers").where(filter=FieldFilter("uid", "==", uid)).stream():
        group_id = member_doc.to_dict().get("groupId")
        writer.delete(member_doc.reference)
        if group_id:
            writer.update(
                db.collection("groups").document(group_id),
                {"memberUids": ArrayRemove([uid])},
            )

    writer.delete(db.collection("subscriptions").document(uid))
    writer.delete(db.collection("users").document(uid))
    writer.commit()

    auth.delete_user(uid)
