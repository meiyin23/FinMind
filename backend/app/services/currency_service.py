import httpx


class ExchangeRateUnavailableError(Exception):
    pass


def get_rate(from_code: str, to_code: str) -> float:
    from_code = from_code.upper()
    to_code = to_code.upper()
    if from_code == to_code:
        return 1.0
    try:
        response = httpx.get(
            "https://api.frankfurter.dev/v1/latest",
            params={"from": from_code, "to": to_code},
            timeout=5.0,
        )
        response.raise_for_status()
        return response.json()["rates"][to_code]
    except Exception as e:
        raise ExchangeRateUnavailableError(
            f"Could not fetch {from_code}->{to_code} rate"
        ) from e
