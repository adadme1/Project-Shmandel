from io import BytesIO
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.config import Settings
from app.main import create_app


class FakeFcm:
    def __init__(self) -> None:
        self.sent: list[tuple[str | None, dict[str, str | None]]] = []

    def send_data(self, fcm_token: str | None, data: dict[str, str | None]) -> bool:
        self.sent.append((fcm_token, dict(data)))
        return True


def _make_jpeg(width: int = 800, height: int = 600, color: tuple[int, int, int] = (200, 100, 50)) -> bytes:
    buf = BytesIO()
    Image.new("RGB", (width, height), color).save(buf, format="JPEG")
    return buf.getvalue()


@pytest.fixture
def ctx(tmp_path: Path):
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'test.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
    )
    fcm = FakeFcm()
    app = create_app(settings=settings, fcm_sender=fcm)
    with TestClient(app) as client:
        yield client, fcm, settings.media_dir


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_auth_me_and_fcm_token(ctx):
    client, _, _ = ctx
    assert client.get("/api/v1/me").status_code == 401
    assert client.get("/api/v1/me", headers=_auth("bad")).status_code == 401

    res = client.get("/api/v1/me", headers=_auth("tok-u1"))
    assert res.status_code == 200
    assert res.json() == {"id": "u1", "name": "Alice"}

    res = client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u1"}, headers=_auth("tok-u1"))
    assert res.status_code == 204
    res = client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u2"}, headers=_auth("tok-u2"))
    assert res.status_code == 204


def test_spots_crud(ctx):
    client, _, _ = ctx
    payload = {
        "title": "Hidden Cafe",
        "category": "cafe",
        "environment": "INDOOR",
        "budget": 2,
        "vibe": "cozy",
        "lat": 37.7749,
        "lng": -122.4194,
    }
    created = client.post("/api/v1/spots", json=payload, headers=_auth("tok-u1"))
    assert created.status_code == 201
    spot = created.json()
    assert spot["created_by"] == "u1"
    assert spot["title"] == "Hidden Cafe"

    listed = client.get("/api/v1/spots", headers=_auth("tok-u2"))
    assert listed.status_code == 200
    assert len(listed.json()["items"]) == 1
    assert listed.json()["items"][0]["id"] == spot["id"]


def test_relic_double_blind_423_and_crystallize(ctx):
    client, fcm, media_dir = ctx
    client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u1"}, headers=_auth("tok-u1"))
    client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u2"}, headers=_auth("tok-u2"))

    # u1 uploads first -> DEVELOPING + FCM RELIC_UNEXPOSED to u2
    r1 = client.post(
        "/api/v1/relics/upload",
        data={"caption": "Sunset", "lat": "10.5", "lng": "20.5"},
        files={"file": ("a.jpg", _make_jpeg(1200, 900), "image/jpeg")},
        headers=_auth("tok-u1"),
    )
    assert r1.status_code == 201
    relic = r1.json()
    assert relic["status"] == "DEVELOPING"
    assert relic["u1_photo"] is not None
    assert relic["u1_thumb"] is not None
    assert relic["u1_caption"] == "Sunset"
    assert relic["partner_submitted"] is False

    # Thumbnail is <= 400x400
    with Image.open(media_dir / relic["u1_thumb"]) as thumb:
        assert max(thumb.size) <= 400

    # FCM sent to u2
    assert len(fcm.sent) == 1
    assert fcm.sent[0][0] == "fcm-u2"
    assert fcm.sent[0][1]["type"] == "RELIC_UNEXPOSED"
    assert fcm.sent[0][1]["relic_id"] == relic["id"]

    # u2 sees partner_submitted=True, but u1's photo/thumb/caption are null
    u2_list = client.get("/api/v1/relics", headers=_auth("tok-u2")).json()["items"]
    assert len(u2_list) == 1
    assert u2_list[0]["partner_submitted"] is True
    assert u2_list[0]["u1_photo"] is None
    assert u2_list[0]["u1_thumb"] is None
    assert u2_list[0]["u1_caption"] is None

    # u2 is blocked with 423 on u1's photo and thumb; u1 can read own media
    assert client.get(f"/api/v1/media/{relic['u1_photo']}", headers=_auth("tok-u2")).status_code == 423
    assert client.get(f"/api/v1/media/{relic['u1_thumb']}", headers=_auth("tok-u2")).status_code == 423
    assert client.get(f"/api/v1/media/{relic['u1_photo']}", headers=_auth("tok-u1")).status_code == 200

    # u2 uploads second -> CRYSTALLIZED + FCM RELIC_CRYSTALLIZED to both
    r2 = client.post(
        "/api/v1/relics/upload",
        data={"relic_id": relic["id"], "caption": "My view"},
        files={"file": ("b.jpg", _make_jpeg(600, 800), "image/jpeg")},
        headers=_auth("tok-u2"),
    )
    assert r2.status_code == 201
    cryst = r2.json()
    assert cryst["status"] == "CRYSTALLIZED"
    assert cryst["u1_photo"] == relic["u1_photo"]
    assert cryst["u1_caption"] == "Sunset"
    assert cryst["u2_photo"] is not None
    assert cryst["u2_caption"] == "My view"
    assert cryst["crystallized_at"] is not None

    # Both users receive RELIC_CRYSTALLIZED
    assert len(fcm.sent) == 3
    cryst_targets = {tok for tok, data in fcm.sent[1:] if data["type"] == "RELIC_CRYSTALLIZED"}
    assert cryst_targets == {"fcm-u1", "fcm-u2"}

    # u2 can now fetch u1's media
    assert client.get(f"/api/v1/media/{relic['u1_photo']}", headers=_auth("tok-u2")).status_code == 200

    # Codex fetch returns the crystallized Relic with both sides visible
    codex = client.get("/api/v1/relics", headers=_auth("tok-u1")).json()["items"]
    assert len(codex) == 1
    assert codex[0]["id"] == relic["id"]
    assert codex[0]["status"] == "CRYSTALLIZED"
    assert codex[0]["u1_photo"] == relic["u1_photo"]
    assert codex[0]["u2_photo"] == cryst["u2_photo"]
    assert codex[0]["u2_caption"] == "My view"


def test_fcm_dry_run_logs_without_credentials(tmp_path: Path, caplog):
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'dryrun.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
    )
    app = create_app(settings=settings)
    with caplog.at_level("INFO", logger="app.fcm"):
        with TestClient(app) as client:
            client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u1"}, headers=_auth("tok-u1"))
            client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u2"}, headers=_auth("tok-u2"))

            r1 = client.post(
                "/api/v1/relics/upload",
                data={"caption": "First"},
                files={"file": ("a.jpg", _make_jpeg(), "image/jpeg")},
                headers=_auth("tok-u1"),
            )
            assert r1.status_code == 201
            relic_id = r1.json()["id"]

            r2 = client.post(
                "/api/v1/relics/upload",
                data={"relic_id": relic_id, "caption": "Second"},
                files={"file": ("b.jpg", _make_jpeg(), "image/jpeg")},
                headers=_auth("tok-u2"),
            )
            assert r2.status_code == 201
            assert r2.json()["status"] == "CRYSTALLIZED"

    assert any("FCM dry-run payload" in rec.message and "RELIC_UNEXPOSED" in rec.message for rec in caplog.records)
    assert any("FCM dry-run payload" in rec.message and "RELIC_CRYSTALLIZED" in rec.message for rec in caplog.records)


def test_pwa_shell_served(tmp_path: Path):
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'pwa.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
        enable_pwa=True,
    )
    with TestClient(create_app(settings=settings, fcm_sender=FakeFcm())) as client:
        assert client.get("/").status_code == 200
        assert "Shmandel" in client.get("/").text
        assert client.get("/manifest.webmanifest").status_code == 200
        assert client.get("/sw.js").status_code == 200
        assert client.get("/icon.svg").status_code == 200
