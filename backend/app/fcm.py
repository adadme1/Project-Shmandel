import logging
from typing import Mapping

import httpx
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import service_account

from app.config import Settings

logger = logging.getLogger(__name__)
FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"


class FcmSender:
    def __init__(self, settings: Settings) -> None:
        self._project_id = settings.fcm_project_id
        self._credentials = None
        if self._project_id and settings.fcm_service_account_file:
            self._credentials = service_account.Credentials.from_service_account_file(
                settings.fcm_service_account_file,
                scopes=[FCM_SCOPE],
            )

    def send_data(self, fcm_token: str | None, data: Mapping[str, str | None]) -> bool:
        if not fcm_token or not self._project_id or self._credentials is None:
            return False
        payload = {
            "message": {
                "token": fcm_token,
                "data": {k: str(v) for k, v in data.items() if v is not None},
                "android": {"priority": "high"},
            }
        }
        try:
            self._credentials.refresh(GoogleAuthRequest())
            url = f"https://fcm.googleapis.com/v1/projects/{self._project_id}/messages:send"
            resp = httpx.post(
                url,
                headers={"Authorization": f"Bearer {self._credentials.token}"},
                json=payload,
                timeout=10.0,
            )
            resp.raise_for_status()
            return True
        except Exception as exc:
            logger.warning("FCM send failed: %s", exc)
            return False
