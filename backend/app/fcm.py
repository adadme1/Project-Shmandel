import logging
from pathlib import Path
from typing import Mapping

import httpx
from google.oauth2 import service_account

from app.config import Settings

logger = logging.getLogger(__name__)
FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"


class FcmSender:
    def __init__(self, settings: Settings) -> None:
        self._project_id = settings.fcm_project_id
        self._credentials = None
        if self._project_id and settings.fcm_service_account_file:
            sa_path = Path(settings.fcm_service_account_file)
            if sa_path.is_file():
                self._credentials = service_account.Credentials.from_service_account_file(
                    str(sa_path),
                    scopes=[FCM_SCOPE],
                )
            else:
                logger.warning("FCM service account file not found (%s); running in dry-run mode", sa_path)

    def send_data(self, fcm_token: str | None, data: Mapping[str, str | None]) -> bool:
        payload = {
            "message": {
                "token": fcm_token,
                "data": {k: str(v) for k, v in data.items() if v is not None},
                "android": {"priority": "high"},
            }
        }
        if not self._project_id or self._credentials is None:
            logger.info("FCM dry-run payload: %s", payload)
            return False
        if not fcm_token:
            return False
        try:
            from google.auth.transport.requests import Request as GoogleAuthRequest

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
