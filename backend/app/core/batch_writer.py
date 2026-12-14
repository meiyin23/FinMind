from google.cloud.firestore import Client

_BATCH_LIMIT = 450  # stay under Firestore's hard 500-write-per-batch cap


class BatchWriter:
    """Commits and starts a fresh WriteBatch automatically once it nears
    Firestore's 500-operation limit, so this works regardless of how much
    data the batch ends up touching. Shared between account deletion and
    group deletion, since both cascade-delete a similar shape of
    sub-collection documents."""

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
