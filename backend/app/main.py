from fastapi import Depends, FastAPI

from app.core.firebase import verify_token
from app.routers import account, auth, currency, finance, forecast, group_pool, subscription

app = FastAPI(title="FinMind API")
app.include_router(account.router)
app.include_router(auth.router)
app.include_router(currency.router)
app.include_router(finance.router)
app.include_router(forecast.router)
app.include_router(group_pool.router)
app.include_router(subscription.router)


@app.get("/health")
async def health():
    return {"status": "ok"}


@app.get("/whoami")
async def whoami(uid: str = Depends(verify_token)):
    """Week 1 acceptance test: proves the full round trip — Flutter client
    signs in via Firebase Auth, sends the ID token as a bearer token, and this
    endpoint verifies it via the Firebase Admin SDK and returns the uid.
    """
    return {"uid": uid}
