from io import BytesIO
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.admin import create_admin_app
from app.config import Settings
from app.main import create_app


def _make_jpeg() -> bytes:
    buf = BytesIO()
    Image.new("RGB", (600, 400), (120, 80, 200)).save(buf, format="JPEG")
    return buf.getvalue()


@pytest.fixture
def env(tmp_path: Path):
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'data' / 'test.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="secret-u1-xyz",
        u2_name="Bob",
        u2_token="secret-u2-xyz",
        fcm_project_id=None,
        fcm_service_account_file=None,
        enable_pwa=False,
        enable_docs=False,
    )
    api_app = create_app(settings=settings)
    admin_app = create_admin_app(settings=settings)
    with TestClient(api_app) as api_client, TestClient(admin_app) as admin_client:
        yield api_client, admin_client, settings


def test_public_api_lockdown(env):
    api_client, _, _ = env
    assert api_client.get("/").status_code == 404
    assert api_client.get("/docs").status_code == 404
    assert api_client.get("/redoc").status_code == 404
    assert api_client.get("/openapi.json").status_code == 404

    assert api_client.get("/api/v1/me").status_code == 401
    assert api_client.get("/api/v1/me", headers={"Authorization": "Bearer dev-token-u1"}).status_code == 401
    assert api_client.get("/api/v1/relics").status_code == 401
    assert api_client.get("/api/v1/media/anything.jpg").status_code == 401

    ok = api_client.get("/api/v1/me", headers={"Authorization": "Bearer secret-u1-xyz"})
    assert ok.status_code == 200
    assert ok.json() == {"id": "u1", "name": "Alice"}
    assert ok.headers["x-robots-tag"] == "noindex, nofollow"


def test_admin_blocks_cloudflare_headers(env):
    _, admin_client, _ = env
    assert admin_client.get("/").status_code == 200
    assert admin_client.get("/admin/api/overview", headers={"CF-Connecting-IP": "1.2.3.4"}).status_code == 403
    assert admin_client.get("/", headers={"CF-Ray": "abc123"}).status_code == 403


def test_admin_allows_verified_cf_access_jwt(tmp_path: Path, monkeypatch):
    import base64
    import json
    import time
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.asymmetric import padding, rsa
    from app import admin as admin_mod

    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    pub = priv.public_key()

    def _b64(b: bytes) -> str:
        return base64.urlsafe_b64encode(b).rstrip(b"=").decode("ascii")

    def _make_jwt(payload: dict) -> str:
        h = _b64(json.dumps({"alg": "RS256", "kid": "k1"}).encode())
        p = _b64(json.dumps(payload).encode())
        s = _b64(priv.sign(f"{h}.{p}".encode(), padding.PKCS1v15(), hashes.SHA256()))
        return f"{h}.{p}.{s}"

    monkeypatch.setattr(admin_mod._CfAccessVerifier, "_load_keys", lambda self, force=False: {"k1": pub})
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'data' / 'test.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="t1",
        u2_name="Bob",
        u2_token="t2",
        fcm_project_id=None,
        fcm_service_account_file=None,
        cf_access_team_domain="shmandel.cloudflareaccess.com",
        cf_access_aud="test-aud",
    )
    valid_jwt = _make_jwt({"aud": ["test-aud"], "iss": "https://shmandel.cloudflareaccess.com", "exp": time.time() + 60})
    bad_aud_jwt = _make_jwt({"aud": ["other-aud"], "iss": "https://shmandel.cloudflareaccess.com", "exp": time.time() + 60})
    with TestClient(create_admin_app(settings=settings)) as client:
        assert client.get("/", headers={"CF-Ray": "r1"}).status_code == 403
        assert client.get("/", headers={"CF-Ray": "r1", "Cf-Access-Jwt-Assertion": bad_aud_jwt}).status_code == 403
        assert client.get("/", headers={"CF-Ray": "r1", "Cf-Access-Jwt-Assertion": valid_jwt}).status_code == 200


def test_admin_crud_media_and_sql(env):
    api_client, admin_client, settings = env

    # Create spot via admin
    spot = admin_client.post(
        "/admin/api/spots",
        json={
            "title": "Secret Rooftop",
            "category": "bar",
            "environment": "OUTDOOR",
            "budget": 3,
            "vibe": "chill",
            "lat": 37.77,
            "lng": -122.41,
            "created_by": "u1",
        },
    )
    assert spot.status_code == 201
    spot_id = spot.json()["id"]

    # Upload relic photo via admin
    up = admin_client.post(
        "/admin/api/relics/upload",
        data={"user_id": "u1", "caption": "Admin shot"},
        files={"file": ("shot.jpg", _make_jpeg(), "image/jpeg")},
    )
    assert up.status_code == 201
    relic = up.json()
    assert (settings.media_dir / relic["u1_photo"]).is_file()

    # Admin can view media without 423 lock
    assert admin_client.get(f"/admin/api/media/{relic['u1_photo']}").status_code == 200

    # Update relic caption
    upd = admin_client.put(f"/admin/api/relics/{relic['id']}", json={"u1_caption": "Edited"})
    assert upd.status_code == 200
    assert upd.json()["u1_caption"] == "Edited"

    # Delete relic + files
    assert admin_client.delete(f"/admin/api/relics/{relic['id']}?delete_files=true").status_code == 204
    assert not (settings.media_dir / relic["u1_photo"]).exists()

    # Rotate user token via admin and verify API enforces new token immediately
    assert admin_client.put("/admin/api/users/u1", json={"token": "rotated-token-1"}).status_code == 200
    assert api_client.get("/api/v1/me", headers={"Authorization": "Bearer secret-u1-xyz"}).status_code == 401
    assert api_client.get("/api/v1/me", headers={"Authorization": "Bearer rotated-token-1"}).status_code == 200

    # Raw SQL query
    sql_res = admin_client.post("/admin/api/sql", json={"query": "SELECT title FROM spots"})
    assert sql_res.status_code == 200
    assert sql_res.json()["rows"] == [["Secret Rooftop"]]

    # Delete spot
    assert admin_client.delete(f"/admin/api/spots/{spot_id}").status_code == 204
    assert admin_client.get("/admin/api/overview").json()["spots"] == []
