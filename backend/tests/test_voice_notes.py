import sqlite3
from io import BytesIO
from pathlib import Path

from fastapi.testclient import TestClient
from PIL import Image

from app.admin import create_admin_app
from app.config import Settings
from app.db import build_engine, init_db
from app.main import MAX_AUDIO_BYTES, create_app


def _make_jpeg() -> bytes:
    buf = BytesIO()
    Image.new("RGB", (600, 400), (180, 40, 80)).save(buf, format="JPEG")
    return buf.getvalue()


def _make_m4a() -> bytes:
    # Minimal valid ISO BMFF / M4A ftyp header + dummy mdat payload
    return b"\x00\x00\x00\x18ftypM4A \x00\x00\x00\x00M4A isom\x00\x00\x00\x10mdat" + b"\xaa" * 64


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _make_settings(tmp_path: Path) -> Settings:
    return Settings(
        database_url=f"sqlite:///{tmp_path / 'voice.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
        vapid_keys_file=tmp_path / "vapid_keys.json",
    )


def test_legacy_sqlite_migration_adds_audio_columns(tmp_path: Path) -> None:
    db_file = tmp_path / "legacy_voice.db"
    conn = sqlite3.connect(db_file)
    conn.execute(
        """
        CREATE TABLE relics (
            id TEXT PRIMARY KEY,
            quest_id TEXT,
            spot_id TEXT,
            status TEXT NOT NULL,
            initiator_id TEXT NOT NULL,
            is_spicy INTEGER NOT NULL DEFAULT 0,
            u1_photo TEXT,
            u1_thumb TEXT,
            u1_blur_thumb TEXT,
            u1_caption TEXT,
            u2_photo TEXT,
            u2_thumb TEXT,
            u2_blur_thumb TEXT,
            u2_caption TEXT,
            lat REAL,
            lng REAL,
            expires_at TEXT NOT NULL,
            crystallized_at TEXT,
            created_at TEXT NOT NULL
        )
        """
    )
    conn.commit()
    conn.close()

    settings = Settings(
        database_url=f"sqlite:///{db_file}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
        vapid_keys_file=tmp_path / "vapid_keys.json",
    )
    engine = build_engine(settings.database_url)
    init_db(engine, settings)
    init_db(engine, settings)
    engine.dispose()

    conn = sqlite3.connect(db_file)
    cols = {row[1] for row in conn.execute("PRAGMA table_info(relics)").fetchall()}
    conn.close()
    assert {"u1_audio", "u1_audio_duration_ms", "u2_audio", "u2_audio_duration_ms"} <= cols


def test_voice_note_double_blind_and_crystallize_flow(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    with TestClient(app) as client:
        r1 = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u1"),
            data={"caption": "First half", "audio_duration_ms": "12345"},
            files={
                "file": ("photo1.jpg", _make_jpeg(), "image/jpeg"),
                "audio": ("note1.m4a", _make_m4a(), "audio/mp4"),
            },
        )
        assert r1.status_code == 201, r1.text
        d1 = r1.json()
        relic_id = d1["id"]
        u1_audio = d1["u1_audio"]
        assert u1_audio is not None and u1_audio.endswith("_voice.m4a")
        assert d1["u1_audio_duration_ms"] == 12345
        assert d1["u2_audio"] is None

        # Initiator can stream own audio; partner is masked & 423 locked while DEVELOPING
        m1_self = client.get(f"/api/v1/media/{u1_audio}", headers=_auth("tok-u1"))
        assert m1_self.status_code == 200
        assert m1_self.headers["content-type"].startswith("audio/mp4")

        list_u2 = client.get("/api/v1/relics", headers=_auth("tok-u2"))
        assert list_u2.status_code == 200
        item_u2 = list_u2.json()["items"][0]
        assert item_u2["u1_audio"] is None
        assert item_u2["u1_audio_duration_ms"] is None

        m1_partner = client.get(f"/api/v1/media/{u1_audio}", headers=_auth("tok-u2"))
        assert m1_partner.status_code == 423

        # Responder uploads photo + voice note -> crystallizes
        r2 = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u2"),
            data={"relic_id": relic_id, "caption": "Second half", "audio_duration_ms": "99999"},
            files={
                "file": ("photo2.jpg", _make_jpeg(), "image/jpeg"),
                "audio": ("note2.m4a", _make_m4a(), "audio/mp4"),
            },
        )
        assert r2.status_code == 201, r2.text
        d2 = r2.json()
        assert d2["status"] == "CRYSTALLIZED"
        u2_audio = d2["u2_audio"]
        assert u2_audio is not None and u2_audio.endswith("_voice.m4a")
        assert d2["u2_audio_duration_ms"] == 60000

        # Both users can now download both voice notes
        for tok in ("tok-u1", "tok-u2"):
            for fn in (u1_audio, u2_audio):
                resp = client.get(f"/api/v1/media/{fn}", headers=_auth(tok))
                assert resp.status_code == 200
                assert resp.headers["content-type"].startswith("audio/mp4")


def test_voice_note_optional_and_validation_errors(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    with TestClient(app) as client:
        # Invalid audio header rejected
        bad = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u1"),
            data={"caption": "Bad audio"},
            files={
                "file": ("photo.jpg", _make_jpeg(), "image/jpeg"),
                "audio": ("bad.m4a", b"not-an-audio-file", "audio/mp4"),
            },
        )
        assert bad.status_code == 400

        # Oversized audio rejected
        big = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u1"),
            data={"caption": "Big audio"},
            files={
                "file": ("photo.jpg", _make_jpeg(), "image/jpeg"),
                "audio": ("big.m4a", _make_m4a() + b"\x00" * MAX_AUDIO_BYTES, "audio/mp4"),
            },
        )
        assert big.status_code == 400

        # Initiator without audio, responder without audio -> still works
        r1 = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u1"),
            data={"caption": "Silent 1"},
            files={"file": ("p1.jpg", _make_jpeg(), "image/jpeg")},
        )
        assert r1.status_code == 201
        rid = r1.json()["id"]

        r2 = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u2"),
            data={"relic_id": rid, "caption": "Silent 2"},
            files={"file": ("p2.jpg", _make_jpeg(), "image/jpeg")},
        )
        assert r2.status_code == 201
        assert r2.json()["u1_audio"] is None
        assert r2.json()["u2_audio"] is None


def test_admin_overview_and_delete_handles_voice_notes(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    with TestClient(app) as client:
        r1 = client.post(
            "/api/v1/relics/upload",
            headers=_auth("tok-u1"),
            data={"caption": "Admin check", "audio_duration_ms": "4500"},
            files={
                "file": ("photo1.jpg", _make_jpeg(), "image/jpeg"),
                "audio": ("note1.m4a", _make_m4a(), "audio/mp4"),
            },
        )
        assert r1.status_code == 201
        relic = r1.json()
        audio_name = relic["u1_audio"]
        assert (settings.media_dir / audio_name).is_file()

    admin_app = create_admin_app(settings)
    with TestClient(admin_app) as admin_client:
        ov = admin_client.get("/admin/api/overview")
        assert ov.status_code == 200
        media_map = {m["name"]: m for m in ov.json()["media"]}
        assert media_map[audio_name]["in_use"] is True

        stream = admin_client.get(f"/admin/api/media/{audio_name}")
        assert stream.status_code == 200
        assert stream.headers["content-type"].startswith("audio/mp4")

        del_resp = admin_client.delete(f"/admin/api/relics/{relic['id']}")
        assert del_resp.status_code == 204
        assert not (settings.media_dir / audio_name).is_file()
