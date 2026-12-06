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
    vapid_public_key: str | None = None
    vapid_private_key: str | None = None
    vapid_subject: str = "mailto:alerts@shmandel.app"
    vapid_keys_file: Path | None = None
    ntfy_url_u1: str | None = None
    ntfy_url_u2: str | None = None


def _env_bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in ("1", "true", "yes", "on")


def default_vapid_keys_file(database_url: str, media_dir: Path) -> Path:
    if database_url.startswith("sqlite:///"):
        db_path = database_url.removeprefix("sqlite:///")
        if db_path and db_path != ":memory:":
            return Path(db_path).parent / "vapid_keys.json"
    return media_dir / ".vapid_keys.json"


def load_settings() -> Settings:
    database_url = os.getenv("DATABASE_URL", "sqlite:///./shmandel.db")
    media_dir = Path(os.getenv("MEDIA_DIR", "./media"))
    vapid_keys_raw = os.getenv("VAPID_KEYS_FILE")
    vapid_keys_file = Path(vapid_keys_raw) if vapid_keys_raw else default_vapid_keys_file(database_url, media_dir)
    return Settings(
        database_url=database_url,
        media_dir=media_dir,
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
        vapid_public_key=os.getenv("VAPID_PUBLIC_KEY") or None,
        vapid_private_key=os.getenv("VAPID_PRIVATE_KEY") or None,
        vapid_subject=os.getenv("VAPID_SUBJECT") or "mailto:alerts@shmandel.app",
        vapid_keys_file=vapid_keys_file,
        ntfy_url_u1=os.getenv("NTFY_URL_U1") or None,
        ntfy_url_u2=os.getenv("NTFY_URL_U2") or None,
    )
