import firebase_admin
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from firebase_admin import auth, credentials, firestore

from app.core.config import settings

_bearer_scheme = HTTPBearer(auto_error=False)

_cred = credentials.Certificate(settings.google_application_credentials)
firebase_admin.initialize_app(_cred)

firestore_client = firestore.client()


async def verify_token(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
) -> str:
    """FastAPI dependency: verifies the Firebase ID token on the request and
    returns the caller's uid. Raises 401 if the token is missing, invalid, or
    expired (NFR-07a/b). Every write endpoint must depend on this — never
    trust a client-supplied userID.
    """
    if credentials is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing Authorization bearer token",
        )
    try:
        decoded = auth.verify_id_token(credentials.credentials)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired ID token",
        ) from exc
    return decoded["uid"]
