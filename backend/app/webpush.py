import base64
import json
import logging
import os
import struct
import threading
import time
from pathlib import Path
from urllib.parse import urlparse

import httpx
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from sqlalchemy import Engine
from sqlmodel import Session, select

from app.config import Settings, default_vapid_keys_file
from app.models import WebPushSubscription

logger = logging.getLogger(__name__)


def b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def b64url_decode(data: str) -> bytes:
    return base64.urlsafe_b64decode(data + "=" * (-len(data) % 4))


def _load_ec_private_key(raw: str) -> ec.EllipticCurvePrivateKey:
    text = raw.strip()
    if "-----BEGIN" in text:
        loaded = serialization.load_pem_private_key(text.encode("utf-8"), password=None)
        if not isinstance(loaded, ec.EllipticCurvePrivateKey):
            raise ValueError("VAPID private key must be an EC key")
        return loaded
    raw_bytes = b64url_decode(text)
    if len(raw_bytes) == 32:
        return ec.derive_private_key(int.from_bytes(raw_bytes, "big"), ec.SECP256R1())
    loaded = serialization.load_der_private_key(raw_bytes, password=None)
    if not isinstance(loaded, ec.EllipticCurvePrivateKey):
        raise ValueError("VAPID private key must be an EC key")
    return loaded


class WebPushSender:
    """RFC 8291 (aes128gcm) + RFC 8292 (VAPID ES256) Web Push sender with optional ntfy fallback."""

    def __init__(
        self,
        settings: Settings,
        engine: Engine,
        burst_delays: tuple[float, ...] = (2.2, 4.4),
    ) -> None:
        self._settings = settings
        self._engine = engine
        self._burst_delays = burst_delays
        self._subject = settings.vapid_subject or "mailto:alerts@shmandel.app"
        self._private_key: ec.EllipticCurvePrivateKey | None = None
        self._public_key_b64: str | None = None

    def ensure_keys(self) -> tuple[ec.EllipticCurvePrivateKey, str]:
        if self._private_key is None or self._public_key_b64 is None:
            self._private_key, self._public_key_b64 = self._load_or_create_keys(self._settings)
        return self._private_key, self._public_key_b64

    def _load_or_create_keys(self, settings: Settings) -> tuple[ec.EllipticCurvePrivateKey, str]:
        if settings.vapid_private_key:
            priv = _load_ec_private_key(settings.vapid_private_key)
            pub_b64 = settings.vapid_public_key or b64url_encode(
                priv.public_key().public_bytes(
                    serialization.Encoding.X962,
                    serialization.PublicFormat.UncompressedPoint,
                )
            )
            return priv, pub_b64

        keys_file = settings.vapid_keys_file or default_vapid_keys_file(settings.database_url, settings.media_dir)
        if keys_file.is_file():
            try:
                data = json.loads(keys_file.read_text(encoding="utf-8"))
                priv = _load_ec_private_key(data["private_pem"])
                pub_b64 = data.get("public_key_b64url") or b64url_encode(
                    priv.public_key().public_bytes(
                        serialization.Encoding.X962,
                        serialization.PublicFormat.UncompressedPoint,
                    )
                )
                return priv, pub_b64
            except Exception as exc:
                logger.warning("Failed reading VAPID keys from %s (%s); regenerating", keys_file, exc)

        priv = ec.generate_private_key(ec.SECP256R1())
        pub_b64 = b64url_encode(
            priv.public_key().public_bytes(
                serialization.Encoding.X962,
                serialization.PublicFormat.UncompressedPoint,
            )
        )
        priv_pem = priv.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ).decode("utf-8")
        try:
            keys_file.parent.mkdir(parents=True, exist_ok=True)
            keys_file.write_text(
                json.dumps({"public_key_b64url": pub_b64, "private_pem": priv_pem}, indent=2),
                encoding="utf-8",
            )
        except OSError as exc:
            logger.warning("Could not persist VAPID keys to %s: %s", keys_file, exc)
        return priv, pub_b64

    @property
    def public_key(self) -> str:
        _, pub_b64 = self.ensure_keys()
        return pub_b64

    def encrypt_payload(self, p256dh_b64: str, auth_b64: str, plaintext: bytes) -> bytes:
        ua_pub_bytes = b64url_decode(p256dh_b64)
        auth_secret = b64url_decode(auth_b64)
        ua_pub = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), ua_pub_bytes)

        as_priv = ec.generate_private_key(ec.SECP256R1())
        as_pub_bytes = as_priv.public_key().public_bytes(
            serialization.Encoding.X962,
            serialization.PublicFormat.UncompressedPoint,
        )
        shared_secret = as_priv.exchange(ec.ECDH(), ua_pub)

        ikm = HKDF(
            algorithm=hashes.SHA256(),
            length=32,
            salt=auth_secret,
            info=b"WebPush: info\x00" + ua_pub_bytes + as_pub_bytes,
        ).derive(shared_secret)

        salt = os.urandom(16)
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

        ciphertext = AESGCM(cek).encrypt(nonce, plaintext + b"\x02", None)
        header = salt + struct.pack(">I", 4096) + b"\x41" + as_pub_bytes
        return header + ciphertext

    def build_vapid_headers(self, endpoint: str) -> dict[str, str]:
        private_key, pub_b64 = self.ensure_keys()
        parsed = urlparse(endpoint)
        aud = f"{parsed.scheme}://{parsed.netloc}"
        exp = int(time.time()) + 12 * 3600

        header_b64 = b64url_encode(json.dumps({"typ": "JWT", "alg": "ES256"}, separators=(",", ":")).encode("utf-8"))
        claims_b64 = b64url_encode(
            json.dumps({"aud": aud, "exp": exp, "sub": self._subject}, separators=(",", ":")).encode("utf-8")
        )
        signing_input = f"{header_b64}.{claims_b64}".encode("ascii")
        der_sig = private_key.sign(signing_input, ec.ECDSA(hashes.SHA256()))
        r, s = decode_dss_signature(der_sig)
        raw_sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
        jwt_token = f"{header_b64}.{claims_b64}.{b64url_encode(raw_sig)}"
        return {"Authorization": f"vapid t={jwt_token}, k={pub_b64}"}

    def _post_push(self, endpoint: str, p256dh: str, auth: str, payload_bytes: bytes) -> int | None:
        headers = self.build_vapid_headers(endpoint)
        headers.update(
            {
                "Urgency": "high",
                "TTL": "86400",
                "Content-Encoding": "aes128gcm",
                "Content-Type": "application/octet-stream",
            }
        )
        try:
            resp = httpx.post(endpoint, headers=headers, content=payload_bytes, timeout=10.0)
            if not (200 <= resp.status_code < 300):
                logger.warning(
                    "Web Push non-2xx (%s) for %s: %s",
                    resp.status_code,
                    endpoint[:80],
                    (resp.text or "")[:200],
                )
            return resp.status_code
        except Exception as exc:
            logger.warning("Web Push POST failed for %s: %s", endpoint, exc)
            return None

    def _send_ntfy(self, user_id: str, payload: dict, spicy_burst: bool) -> None:
        ntfy_url = self._settings.ntfy_url_u1 if user_id == "u1" else self._settings.ntfy_url_u2
        if not ntfy_url:
            return
        title = str(payload.get("title", "Shmandel"))
        safe_title = title.replace("\u00b7", "-").encode("ascii", "ignore").decode("ascii").strip() or "Shmandel"
        body = str(payload.get("body", ""))
        priority = "urgent" if (payload.get("spicy") or spicy_burst) else "default"
        try:
            httpx.post(
                ntfy_url,
                headers={"Title": safe_title, "Priority": priority},
                content=body.encode("utf-8"),
                timeout=8.0,
            )
        except Exception as exc:
            logger.warning("ntfy POST failed for %s: %s", user_id, exc)

    def _run_spicy_burst(self, targets: list[tuple[str, str, str, str]], base_payload: dict) -> None:
        base_tag = str(base_payload.get("tag") or "redroom")
        for idx, delay in enumerate(self._burst_delays, start=2):
            time.sleep(delay)
            pulse_payload = dict(base_payload)
            pulse_payload["tag"] = f"{base_tag}-pulse-{idx}"
            raw_payload = json.dumps(pulse_payload).encode("utf-8")
            stale_ids: list[str] = []
            for sub_id, endpoint, p256dh, auth in targets:
                try:
                    encrypted = self.encrypt_payload(p256dh, auth, raw_payload)
                    status_code = self._post_push(endpoint, p256dh, auth, encrypted)
                    if status_code in (404, 410):
                        stale_ids.append(sub_id)
                except Exception as exc:
                    logger.warning("Web Push burst pulse failed: %s", exc)
            if stale_ids:
                with Session(self._engine) as bg_session:
                    for sub_id in stale_ids:
                        row = bg_session.get(WebPushSubscription, sub_id)
                        if row is not None:
                            bg_session.delete(row)
                    bg_session.commit()

    def send_to_user(self, session: Session, user_id: str, payload: dict, spicy_burst: bool = False) -> int:
        subs = list(session.exec(select(WebPushSubscription).where(WebPushSubscription.user_id == user_id)).all())
        sent_count = 0
        raw_payload = json.dumps(payload).encode("utf-8")
        surviving: list[tuple[str, str, str, str]] = []
        deleted_any = False

        for sub in subs:
            try:
                encrypted = self.encrypt_payload(sub.p256dh, sub.auth, raw_payload)
                status_code = self._post_push(sub.endpoint, sub.p256dh, sub.auth, encrypted)
            except Exception as exc:
                logger.warning("Web Push encrypt/send error for %s: %s", sub.id, exc)
                status_code = None

            if status_code in (404, 410):
                session.delete(sub)
                deleted_any = True
            else:
                surviving.append((sub.id, sub.endpoint, sub.p256dh, sub.auth))
                if status_code is not None and 200 <= status_code < 300:
                    sent_count += 1

        if deleted_any:
            session.commit()

        if spicy_burst and self._burst_delays and surviving:
            t = threading.Thread(
                target=self._run_spicy_burst,
                args=(surviving, dict(payload)),
                daemon=True,
            )
            t.start()

        self._send_ntfy(user_id, payload, spicy_burst)
        return sent_count
