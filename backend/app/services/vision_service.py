from google.cloud import vision
from google.oauth2 import service_account

from app.core.config import settings

_credentials = service_account.Credentials.from_service_account_file(
    settings.google_application_credentials
)


def extract_text(image_bytes: bytes) -> str:
    client = vision.ImageAnnotatorClient(credentials=_credentials)
    image = vision.Image(content=image_bytes)
    response = client.document_text_detection(image=image)
    if response.error.message:
        raise RuntimeError(response.error.message)
    return response.full_text_annotation.text
