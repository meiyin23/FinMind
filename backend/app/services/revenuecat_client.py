import httpx

from app.core.config import settings


class RevenueCatUnavailableError(Exception):
    pass


async def fetch_subscriber(app_user_id: str) -> dict:
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(
                f"https://api.revenuecat.com/v1/subscribers/{app_user_id}",
                headers={"Authorization": f"Bearer {settings.revenuecat_secret_api_key}"},
            )
        response.raise_for_status()
        return response.json()
    except Exception as e:
        raise RevenueCatUnavailableError(
            f"Could not fetch RevenueCat subscriber for {app_user_id}"
        ) from e
