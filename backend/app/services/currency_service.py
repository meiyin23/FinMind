import httpx


class ExchangeRateUnavailableError(Exception):
    pass


def get_myr_rate(currency_code: str) -> float:
    code = currency_code.upper()
    if code == "MYR":
        return 1.0
    try:
        response = httpx.get(
            "https://api.frankfurter.dev/v1/latest",
            params={"from": code, "to": "MYR"},
            timeout=5.0,
        )
        response.raise_for_status()
        return response.json()["rates"]["MYR"]
    except Exception as e:
        raise ExchangeRateUnavailableError(f"Could not fetch {code}->MYR rate") from e
