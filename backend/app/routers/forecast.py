from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from app.agents.forecast_agent import ForecastUnavailableError, query_forecast
from app.core.entitlement import require_forecast_quota
from app.core.firebase import firestore_client

router = APIRouter(prefix="/forecast", tags=["forecast"])

MAX_HISTORY_MESSAGES = 8


class ChatTurn(BaseModel):
    role: str
    content: str


class ForecastQuery(BaseModel):
    question: str
    history: list[ChatTurn] | None = None


@router.post("/query")
async def forecast_query(
    body: ForecastQuery,
    uid: str = Depends(require_forecast_quota),
):
    history = (
        [turn.model_dump() for turn in body.history[-MAX_HISTORY_MESSAGES:]]
        if body.history
        else None
    )
    try:
        return query_forecast(firestore_client, uid, body.question, history)
    except ForecastUnavailableError as e:
        raise HTTPException(status_code=503, detail=str(e))
