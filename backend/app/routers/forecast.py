from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from app.agents.forecast_agent import ForecastUnavailableError, query_forecast
from app.core.firebase import firestore_client, verify_token

router = APIRouter(prefix="/forecast", tags=["forecast"])


class ForecastQuery(BaseModel):
    question: str


@router.post("/query")
async def forecast_query(
    body: ForecastQuery,
    uid: str = Depends(verify_token),
):
    try:
        return query_forecast(firestore_client, uid, body.question)
    except ForecastUnavailableError as e:
        raise HTTPException(status_code=503, detail=str(e))
