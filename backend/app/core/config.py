from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")

    openai_api_key: str = ""
    openai_model: str = "gpt-4o"
    google_application_credentials: str = "secrets/gcp-service-account.json"
    firebase_project_id: str = ""
    revenuecat_webhook_secret: str = ""
    revenuecat_secret_api_key: str = ""
    revenuecat_entitlement_id: str = "premium"
    resend_api_key: str = ""
    resend_from_email: str = "FinMind <onboarding@resend.dev>"

    @field_validator("openai_api_key")
    @classmethod
    def _strip_api_key(cls, value: str) -> str:
        # Secret Manager / env files can introduce a trailing newline, which
        # httpx rejects as an illegal HTTP header value when sent as
        # "Bearer <key>" — strip it so a clean secret is always used.
        return value.strip()


settings = Settings()
