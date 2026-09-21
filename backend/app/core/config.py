from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")

    openai_api_key: str = ""
    openai_model: str = "gpt-4o"
    google_application_credentials: str = "secrets/gcp-service-account.json"
    firebase_project_id: str = ""


settings = Settings()
