import os
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Settings:
    database_url: str
    media_dir: Path
    u1_name: str
    u1_token: str
    u2_name: str
    u2_token: str
    fcm_project_id: str | None
    fcm_service_account_file: str | None
    enable_pwa: bool = False
    enable_docs: bool = False
    cf_access_team_domain: str | None = None
    cf_access_aud: str | None = None


def _env_bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in ("1", "true", "yes", "on")


def load_settings() -> Settings:
    return Settings(
        database_url=os.getenv("DATABASE_URL", "sqlite:///./shmandel.db"),
        media_dir=Path(os.getenv("MEDIA_DIR", "./media")),
        u1_name=os.getenv("U1_NAME", "User 1"),
        u1_token=os.getenv("U1_TOKEN") or os.getenv("USER_1_TOKEN") or "dev-token-u1",
        u2_name=os.getenv("U2_NAME", "User 2"),
        u2_token=os.getenv("U2_TOKEN") or os.getenv("USER_2_TOKEN") or "dev-token-u2",
        fcm_project_id=os.getenv("FCM_PROJECT_ID") or None,
        fcm_service_account_file=os.getenv("FCM_SERVICE_ACCOUNT_FILE") or None,
        enable_pwa=_env_bool("ENABLE_PWA", False),
        enable_docs=_env_bool("ENABLE_DOCS", False),
        cf_access_team_domain=os.getenv("CF_ACCESS_TEAM_DOMAIN") or None,
        cf_access_aud=os.getenv("CF_ACCESS_AUD") or None,
    )
