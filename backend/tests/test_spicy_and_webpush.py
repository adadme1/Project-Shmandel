import json
import os
import sqlite3
import struct
import time
from io import BytesIO
from pathlib import Path

import httpx
import pytest
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session, select

from app.config import Settings
from app.db import build_engine, init_db
from app.main import create_app
from app.models import WebPushSubscription
from app.webpush import WebPushSender, b64url_decode, b64url_encode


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


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _make_settings(tmp_path: Path, **extra) -> Settings:
    return Settings(
        database_url=f"sqlite:///{tmp_path / 'spicy.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
        vapid_keys_file=tmp_path / "vapid_keys.json",
        **extra,
    )


def _decrypt_rfc8291(ua_priv: ec.EllipticCurvePrivateKey, auth_secret: bytes, payload: bytes) -> bytes:
    salt = payload[:16]
    (rs,) = struct.unpack(">I", payload[16:20])
    idlen = payload[20]
    assert rs == 4096
    assert idlen == 65
    as_pub_bytes = payload[21 : 21 + idlen]
    ciphertext = payload[21 + idlen :]

    ua_pub_bytes = ua_priv.public_key().public_bytes(
        serialization.Encoding.X962,
        serialization.PublicFormat.UncompressedPoint,
    )
    as_pub = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), as_pub_bytes)
    shared_secret = ua_priv.exchange(ec.ECDH(), as_pub)

    ikm = HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=auth_secret,
        info=b"WebPush: info\x00" + ua_pub_bytes + as_pub_bytes,
    ).derive(shared_secret)
    cek = HKDF(
        algorithm=hashes.SHA256(),
        length=16,
        salt=salt,
        info=b"Content-Encoding: aes128gcm\x00",
    ).derive(ikm)
    nonce = HKDF(
        algorithm=hashes.SHA256(),
        length=12,
        salt=salt,
        info=b"Content-Encoding: nonce\x00",
    ).derive(ikm)

    padded = AESGCM(cek).decrypt(nonce, ciphertext, None)
    assert padded.endswith(b"\x02")
    return padded[:-1]


def test_spicy_upload_blur_gps_strip_423_and_fcm(tmp_path: Path):
    settings = _make_settings(tmp_path)
    fcm = FakeFcm()
    app = create_app(settings=settings, fcm_sender=fcm)

    with TestClient(app) as client:
        client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u1"}, headers=_auth("tok-u1"))
        client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u2"}, headers=_auth("tok-u2"))

        r1 = client.post(
            "/api/v1/relics/upload",
            data={"caption": "Velvet secret", "lat": "37.77", "lng": "-122.41", "is_spicy": "true"},
            files={"file": ("s1.jpg", _make_jpeg(900, 700), "image/jpeg")},
            headers=_auth("tok-u1"),
        )
        assert r1.status_code == 201
        d1 = r1.json()
        assert d1["is_spicy"] is True
        assert d1["lat"] is None
        assert d1["lng"] is None
        assert d1["u1_blur_thumb"].endswith("_blur.jpg")
        assert (settings.media_dir / d1["u1_blur_thumb"]).is_file()

        # FCM RELIC_UNEXPOSED includes is_spicy="true"
        assert fcm.sent[0][0] == "fcm-u2"
        assert fcm.sent[0][1]["type"] == "RELIC_UNEXPOSED"
        assert fcm.sent[0][1]["is_spicy"] == "true"

        # Double-blind: partner sees is_spicy=True, but blur_thumb/photo/thumb/caption masked
        u2_list = client.get("/api/v1/relics", headers=_auth("tok-u2")).json()["items"]
        assert u2_list[0]["is_spicy"] is True
        assert u2_list[0]["partner_submitted"] is True
        assert u2_list[0]["u1_blur_thumb"] is None
        assert u2_list[0]["u1_photo"] is None

        # 423 Locked on partner's blur thumb while DEVELOPING; initiator can access it
        assert client.get(f"/api/v1/media/{d1['u1_blur_thumb']}", headers=_auth("tok-u2")).status_code == 423
        assert client.get(f"/api/v1/media/{d1['u1_blur_thumb']}", headers=_auth("tok-u1")).status_code == 200

        # Auto-match spice: responder sends is_spicy=false, relic stays spicy + generates u2_blur_thumb
        r2 = client.post(
            "/api/v1/relics/upload",
            data={"relic_id": d1["id"], "caption": "Reply", "lat": "37.78", "lng": "-122.42", "is_spicy": "false"},
            files={"file": ("s2.jpg", _make_jpeg(700, 900), "image/jpeg")},
            headers=_auth("tok-u2"),
        )
        assert r2.status_code == 201
        cryst = r2.json()
        assert cryst["status"] == "CRYSTALLIZED"
        assert cryst["is_spicy"] is True
        assert cryst["lat"] is None
        assert cryst["lng"] is None
        assert cryst["u1_blur_thumb"] == d1["u1_blur_thumb"]
        assert cryst["u2_blur_thumb"].endswith("_blur.jpg")
        assert (settings.media_dir / cryst["u2_blur_thumb"]).is_file()

        # FCM RELIC_CRYSTALLIZED includes is_spicy + blur keys
        cryst_fcm = [data for _, data in fcm.sent[1:] if data["type"] == "RELIC_CRYSTALLIZED"]
        assert len(cryst_fcm) == 2
        for msg in cryst_fcm:
            assert msg["is_spicy"] == "true"
            assert msg["blur_u1"] == cryst["u1_blur_thumb"]
            assert msg["blur_u2"] == cryst["u2_blur_thumb"]

        assert client.get(f"/api/v1/media/{d1['u1_blur_thumb']}", headers=_auth("tok-u2")).status_code == 200


def test_responder_upgrades_normal_relic_to_spicy_retroactive_blur(tmp_path: Path):
    settings = _make_settings(tmp_path)
    fcm = FakeFcm()
    app = create_app(settings=settings, fcm_sender=fcm)

    with TestClient(app) as client:
        r1 = client.post(
            "/api/v1/relics/upload",
            data={"caption": "Normal start", "lat": "40.71", "lng": "-74.00", "is_spicy": "false"},
            files={"file": ("n1.jpg", _make_jpeg(), "image/jpeg")},
            headers=_auth("tok-u1"),
        )
        assert r1.status_code == 201
        d1 = r1.json()
        assert d1["is_spicy"] is False
        assert d1["u1_blur_thumb"] is None
        assert d1["lat"] == pytest.approx(40.71)

        # Responder upgrades to spicy
        r2 = client.post(
            "/api/v1/relics/upload",
            data={"relic_id": d1["id"], "caption": "Make it spicy", "is_spicy": "true"},
            files={"file": ("n2.jpg", _make_jpeg(), "image/jpeg")},
            headers=_auth("tok-u2"),
        )
        assert r2.status_code == 201
        cryst = r2.json()
        assert cryst["status"] == "CRYSTALLIZED"
        assert cryst["is_spicy"] is True
        assert cryst["lat"] is None
        assert cryst["lng"] is None
        assert cryst["u1_blur_thumb"] is not None
        assert cryst["u1_blur_thumb"].endswith("_blur.jpg")
        assert cryst["u2_blur_thumb"] is not None
        assert cryst["u2_blur_thumb"].endswith("_blur.jpg")
        assert (settings.media_dir / cryst["u1_blur_thumb"]).is_file()
        assert (settings.media_dir / cryst["u2_blur_thumb"]).is_file()


def test_legacy_sqlite_migration_idempotent(tmp_path: Path):
    db_path = tmp_path / "legacy.db"
    conn = sqlite3.connect(db_path)
    conn.execute(
        """
        CREATE TABLE users (
            id VARCHAR PRIMARY KEY,
            name VARCHAR NOT NULL,
            token VARCHAR NOT NULL UNIQUE,
            fcm_token VARCHAR
        )
        """
    )
    conn.execute(
        """
        CREATE TABLE relics (
            id VARCHAR PRIMARY KEY,
            quest_id VARCHAR,
            spot_id VARCHAR,
            status VARCHAR NOT NULL,
            initiator_id VARCHAR NOT NULL,
            u1_photo VARCHAR,
            u1_thumb VARCHAR,
            u1_caption VARCHAR,
            u2_photo VARCHAR,
            u2_thumb VARCHAR,
            u2_caption VARCHAR,
            lat FLOAT,
            lng FLOAT,
            expires_at DATETIME NOT NULL,
            crystallized_at DATETIME,
            created_at DATETIME NOT NULL
        )
        """
    )
    conn.execute(
        "INSERT INTO relics (id, status, initiator_id, expires_at, created_at) "
        "VALUES ('legacy-1', 'DEVELOPING', 'u1', '2030-01-01T00:00:00Z', '2025-01-01T00:00:00Z')"
    )
    conn.commit()
    conn.close()

    settings = Settings(
        database_url=f"sqlite:///{db_path}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
    )
    engine = build_engine(settings.database_url)
    init_db(engine, settings)
    init_db(engine, settings)  # Idempotent second run
    engine.dispose()

    conn = sqlite3.connect(db_path)
    cols = {row[1] for row in conn.execute("PRAGMA table_info(relics)").fetchall()}
    assert {"is_spicy", "u1_blur_thumb", "u2_blur_thumb"}.issubset(cols)
    row = conn.execute("SELECT id, is_spicy, u1_blur_thumb, u2_blur_thumb FROM relics WHERE id='legacy-1'").fetchone()
    assert row == ("legacy-1", 0, None, None)
    conn.close()


def test_rfc8291_encryption_roundtrip_and_vapid_jwt_verification(tmp_path: Path):
    settings = _make_settings(tmp_path, vapid_subject="mailto:test@shmandel.local")
    engine = build_engine(settings.database_url)
    sender = WebPushSender(settings, engine)

    # Verify public key is 65-byte uncompressed P-256 b64url without padding
    pub_raw = b64url_decode(sender.public_key)
    assert len(pub_raw) == 65
    assert pub_raw[0] == 0x04
    assert "=" not in sender.public_key
    assert (tmp_path / "vapid_keys.json").is_file()

    # Reloading from persisted file yields the exact same public key
    sender2 = WebPushSender(settings, engine)
    assert sender2.public_key == sender.public_key

    # RFC 8291 encryption round-trip decryption
    ua_priv = ec.generate_private_key(ec.SECP256R1())
    ua_pub_b64 = b64url_encode(
        ua_priv.public_key().public_bytes(
            serialization.Encoding.X962,
            serialization.PublicFormat.UncompressedPoint,
        )
    )
    auth_secret = os.urandom(16)
    auth_b64 = b64url_encode(auth_secret)
    plaintext = json.dumps({"title": "Red Room", "body": "Velvet"}).encode("utf-8")

    encrypted = sender.encrypt_payload(ua_pub_b64, auth_b64, plaintext)
    decrypted = _decrypt_rfc8291(ua_priv, auth_secret, encrypted)
    assert decrypted == plaintext

    # RFC 8292 ES256 VAPID JWT signature verification
    headers = sender.build_vapid_headers("https://web.push.apple.com/QTestEndpoint123")
    auth_hdr = headers["Authorization"]
    assert auth_hdr.startswith("vapid t=")
    t_part, k_part = auth_hdr.removeprefix("vapid ").split(", ")
    jwt_token = t_part.removeprefix("t=")
    pub_k = k_part.removeprefix("k=")
    assert pub_k == sender.public_key

    h_b64, c_b64, s_b64 = jwt_token.split(".")
    jwt_header = json.loads(b64url_decode(h_b64))
    jwt_claims = json.loads(b64url_decode(c_b64))
    assert jwt_header == {"typ": "JWT", "alg": "ES256"}
    assert jwt_claims["aud"] == "https://web.push.apple.com"
    assert jwt_claims["sub"] == "mailto:test@shmandel.local"
    assert jwt_claims["exp"] > time.time()

    raw_sig = b64url_decode(s_b64)
    assert len(raw_sig) == 64
    r = int.from_bytes(raw_sig[:32], "big")
    s = int.from_bytes(raw_sig[32:], "big")
    der_sig = encode_dss_signature(r, s)
    pub_key = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), pub_raw)
    pub_key.verify(der_sig, f"{h_b64}.{c_b64}".encode("ascii"), ec.ECDSA(hashes.SHA256()))
    engine.dispose()


def test_web_push_subscribe_unsubscribe_spicy_dispatch_and_burst(tmp_path: Path, monkeypatch):
    settings = _make_settings(tmp_path, ntfy_url_u2="https://ntfy.example/shmandel-u2")
    engine = build_engine(settings.database_url)
    sender = WebPushSender(settings, engine, burst_delays=(0.05, 0.05))
    app = create_app(settings=settings, fcm_sender=FakeFcm(), web_push_sender=sender)

    ua_priv = ec.generate_private_key(ec.SECP256R1())
    ua_pub_b64 = b64url_encode(
        ua_priv.public_key().public_bytes(
            serialization.Encoding.X962,
            serialization.PublicFormat.UncompressedPoint,
        )
    )
    auth_secret = os.urandom(16)
    auth_b64 = b64url_encode(auth_secret)

    posted: list[tuple[str, dict, bytes]] = []

    def fake_post(url: str, headers: dict | None = None, content: bytes = b"", **kwargs):
        posted.append((url, dict(headers or {}), content))
        return httpx.Response(201, request=httpx.Request("POST", url))

    monkeypatch.setattr("app.webpush.httpx.post", fake_post)

    with TestClient(app) as client:
        key_res = client.get("/api/v1/web-push/vapid-public-key", headers=_auth("tok-u2"))
        assert key_res.status_code == 200
        assert key_res.json()["public_key"] == sender.public_key

        sub_payload = {
            "endpoint": "https://web.push.apple.com/sub-u2",
            "keys": {"p256dh": ua_pub_b64, "auth": auth_b64},
        }
        assert client.post("/api/v1/web-push/subscribe", json=sub_payload, headers=_auth("tok-u2")).status_code == 204
        # Upsert same endpoint updates cleanly without error
        assert client.post("/api/v1/web-push/subscribe", json=sub_payload, headers=_auth("tok-u2")).status_code == 204

        # Test endpoint sends spicy buzz
        test_res = client.post("/api/v1/web-push/test", json={"spicy": True}, headers=_auth("tok-u2"))
        assert test_res.status_code == 200
        assert test_res.json() == {"sent": 1}

        # Spicy upload by u1 dispatches Web Push + burst + ntfy to u2
        r1 = client.post(
            "/api/v1/relics/upload",
            data={"caption": "Hot", "is_spicy": "true"},
            files={"file": ("s.jpg", _make_jpeg(), "image/jpeg")},
            headers=_auth("tok-u1"),
        )
        assert r1.status_code == 201
        time.sleep(0.25)

        push_posts = [p for p in posted if p[0] == "https://web.push.apple.com/sub-u2"]
        ntfy_posts = [p for p in posted if p[0] == "https://ntfy.example/shmandel-u2"]
        assert len(ntfy_posts) >= 2
        assert ntfy_posts[-1][1]["Priority"] == "urgent"

        # 3 from /test (initial + 2 burst) + 3 from spicy upload (initial + 2 burst) = 6
        assert len(push_posts) == 6
        decrypted_tags = [
            json.loads(_decrypt_rfc8291(ua_priv, auth_secret, body).decode("utf-8"))["tag"]
            for _, _, body in push_posts
        ]
        assert "redroom-test" in decrypted_tags
        assert "redroom-test-pulse-2" in decrypted_tags
        assert "redroom-test-pulse-3" in decrypted_tags
        relic_id = r1.json()["id"]
        assert f"redroom-{relic_id}" in decrypted_tags
        assert f"redroom-{relic_id}-pulse-2" in decrypted_tags
        assert f"redroom-{relic_id}-pulse-3" in decrypted_tags

        # Unsubscribe deletes row
        assert (
            client.request(
                "DELETE",
                "/api/v1/web-push/subscribe",
                json={"endpoint": "https://web.push.apple.com/sub-u2"},
                headers=_auth("tok-u2"),
            ).status_code
            == 204
        )
        with Session(app.state.engine) as s:
            assert s.exec(select(WebPushSubscription)).all() == []


def test_web_push_410_deletes_stale_subscription(tmp_path: Path, monkeypatch):
    settings = _make_settings(tmp_path)
    engine = build_engine(settings.database_url)
    sender = WebPushSender(settings, engine, burst_delays=())
    app = create_app(settings=settings, fcm_sender=FakeFcm(), web_push_sender=sender)

    ua_priv = ec.generate_private_key(ec.SECP256R1())
    ua_pub_b64 = b64url_encode(
        ua_priv.public_key().public_bytes(
            serialization.Encoding.X962,
            serialization.PublicFormat.UncompressedPoint,
        )
    )
    auth_b64 = b64url_encode(os.urandom(16))

    def fake_410(url: str, **kwargs):
        return httpx.Response(410, request=httpx.Request("POST", url))

    monkeypatch.setattr("app.webpush.httpx.post", fake_410)

    with TestClient(app) as client:
        client.post(
            "/api/v1/web-push/subscribe",
            json={"endpoint": "https://web.push.apple.com/gone", "keys": {"p256dh": ua_pub_b64, "auth": auth_b64}},
            headers=_auth("tok-u1"),
        )
        res = client.post("/api/v1/web-push/test", json={"spicy": False}, headers=_auth("tok-u1"))
        assert res.status_code == 200
        assert res.json() == {"sent": 0}
        with Session(app.state.engine) as s:
            assert s.exec(select(WebPushSubscription)).all() == []
