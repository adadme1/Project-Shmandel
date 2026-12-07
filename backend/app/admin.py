import base64
import json
import time
from contextlib import asynccontextmanager
from datetime import timedelta
from pathlib import Path
from typing import Any, Optional

import httpx
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi import APIRouter, Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlmodel import Session, select

from app.auth import get_session
from app.config import Settings, load_settings
from app.db import build_engine, init_db
from app.main import _ensure_blur_thumb_for_existing, _media_type_for_filename, _save_media_variants
from app.models import (
    DraftSession,
    EnvironmentType,
    Quest,
    QuestStatus,
    Relic,
    RelicStatus,
    Spot,
    User,
    Vote,
    utcnow,
)

CF_PROXY_HEADERS = ("cf-connecting-ip", "cf-ray", "cf-visitor")


def _b64url_decode(data: str) -> bytes:
    return base64.urlsafe_b64decode(data + "=" * (-len(data) % 4))


class _CfAccessVerifier:
    def __init__(self, team_domain: str, aud: str) -> None:
        self.team_domain = team_domain.removeprefix("https://").removeprefix("http://").rstrip("/")
        self.aud = aud
        self._keys: dict[str, rsa.RSAPublicKey] = {}
        self._fetched_at: float = 0.0

    def _load_keys(self, force: bool = False) -> dict[str, rsa.RSAPublicKey]:
        now = time.time()
        if not force and self._keys and (now - self._fetched_at) < 3600:
            return self._keys
        resp = httpx.get(f"https://{self.team_domain}/cdn-cgi/access/certs", timeout=5.0)
        resp.raise_for_status()
        keys: dict[str, rsa.RSAPublicKey] = {}
        for jwk in resp.json().get("keys", []):
            if jwk.get("kty") == "RSA" and "kid" in jwk and "n" in jwk and "e" in jwk:
                n = int.from_bytes(_b64url_decode(jwk["n"]), "big")
                e = int.from_bytes(_b64url_decode(jwk["e"]), "big")
                keys[jwk["kid"]] = rsa.RSAPublicNumbers(e, n).public_key()
        self._keys = keys
        self._fetched_at = now
        return keys

    def verify(self, token: str) -> bool:
        try:
            parts = token.split(".")
            if len(parts) != 3:
                return False
            header = json.loads(_b64url_decode(parts[0]))
            payload = json.loads(_b64url_decode(parts[1]))
            sig = _b64url_decode(parts[2])
            if header.get("alg") != "RS256" or not header.get("kid"):
                return False
            keys = self._load_keys()
            key = keys.get(header["kid"])
            if key is None:
                key = self._load_keys(force=True).get(header["kid"])
            if key is None:
                return False
            signing_input = f"{parts[0]}.{parts[1]}".encode("ascii")
            key.verify(sig, signing_input, padding.PKCS1v15(), hashes.SHA256())
            aud = payload.get("aud")
            aud_ok = (self.aud in aud) if isinstance(aud, list) else (aud == self.aud)
            if not aud_ok:
                return False
            if payload.get("iss") != f"https://{self.team_domain}":
                return False
            if float(payload.get("exp", 0)) <= time.time():
                return False
            return True
        except Exception:
            return False


class UserUpdate(BaseModel):
    name: Optional[str] = None
    token: Optional[str] = None
    fcm_token: Optional[str] = None


class SpotAdminPayload(BaseModel):
    title: str
    category: str
    environment: EnvironmentType
    budget: int = Field(ge=1, le=4)
    vibe: str
    lat: float
    lng: float
    created_by: str = "u1"


class RelicUpdate(BaseModel):
    status: Optional[RelicStatus] = None
    is_spicy: Optional[bool] = None
    u1_caption: Optional[str] = None
    u2_caption: Optional[str] = None
    lat: Optional[float] = None
    lng: Optional[float] = None


class QuestCreatePayload(BaseModel):
    spot_id: str
    title: str
    status: QuestStatus = QuestStatus.ACTIVE
    fog_of_war: bool = False
    waypoints_json: str = "[]"
    current_step: int = 0


class QuestUpdatePayload(BaseModel):
    title: Optional[str] = None
    status: Optional[QuestStatus] = None
    fog_of_war: Optional[bool] = None
    waypoints_json: Optional[str] = None
    current_step: Optional[int] = None


class SqlRequest(BaseModel):
    query: str


def _safe_filename(filename: str) -> str:
    if Path(filename).name != filename or filename in ("", ".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid filename")
    return filename


def _remove_media_file(media_dir: Path, filename: Optional[str]) -> None:
    if not filename:
        return
    p = media_dir / Path(filename).name
    if p.is_file():
        p.unlink()


admin_router = APIRouter(prefix="/admin/api")


@admin_router.get("/overview")
def get_overview(request: Request, session: Session = Depends(get_session)) -> dict[str, Any]:
    users = session.exec(select(User).order_by(User.id)).all()
    spots = session.exec(select(Spot).order_by(Spot.created_at.desc())).all()
    relics = session.exec(select(Relic).order_by(Relic.created_at.desc())).all()
    quests = session.exec(select(Quest).order_by(Quest.created_at.desc())).all()
    drafts = session.exec(select(DraftSession).order_by(DraftSession.created_at.desc())).all()
    votes = session.exec(select(Vote)).all()

    referenced: set[str] = set()
    for r in relics:
        for fn in (r.u1_photo, r.u1_thumb, r.u1_blur_thumb, r.u1_audio, r.u2_photo, r.u2_thumb, r.u2_blur_thumb, r.u2_audio):
            if fn:
                referenced.add(fn)

    media_dir: Path = request.app.state.settings.media_dir
    media_files = []
    if media_dir.is_dir():
        for p in sorted(media_dir.iterdir(), key=lambda x: x.stat().st_mtime, reverse=True):
            if p.is_file():
                media_files.append(
                    {
                        "name": p.name,
                        "size_bytes": p.stat().st_size,
                        "in_use": p.name in referenced,
                    }
                )

    return {
        "users": [u.model_dump(mode="json") for u in users],
        "spots": [s.model_dump(mode="json") for s in spots],
        "relics": [r.model_dump(mode="json") for r in relics],
        "quests": [q.model_dump(mode="json") for q in quests],
        "draft_sessions": [d.model_dump(mode="json") for d in drafts],
        "votes": [v.model_dump(mode="json") for v in votes],
        "media": media_files,
    }


@admin_router.put("/users/{user_id}")
def update_user(user_id: str, body: UserUpdate, session: Session = Depends(get_session)) -> dict[str, Any]:
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    if body.name is not None:
        user.name = body.name.strip() or user.name
    if body.token is not None:
        tok = body.token.strip()
        if not tok:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Token cannot be empty")
        user.token = tok
    if body.fcm_token is not None:
        user.fcm_token = body.fcm_token.strip() or None
    session.add(user)
    session.commit()
    session.refresh(user)
    return user.model_dump(mode="json")


@admin_router.post("/spots", status_code=status.HTTP_201_CREATED)
def create_spot(body: SpotAdminPayload, session: Session = Depends(get_session)) -> dict[str, Any]:
    if session.get(User, body.created_by) is None:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid created_by user")
    spot = Spot(**body.model_dump())
    session.add(spot)
    session.commit()
    session.refresh(spot)
    return spot.model_dump(mode="json")


@admin_router.put("/spots/{spot_id}")
def update_spot(spot_id: str, body: SpotAdminPayload, session: Session = Depends(get_session)) -> dict[str, Any]:
    spot = session.get(Spot, spot_id)
    if spot is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Spot not found")
    for k, v in body.model_dump().items():
        setattr(spot, k, v)
    session.add(spot)
    session.commit()
    session.refresh(spot)
    return spot.model_dump(mode="json")


@admin_router.delete("/spots/{spot_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_spot(spot_id: str, session: Session = Depends(get_session)) -> Response:
    spot = session.get(Spot, spot_id)
    if spot is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Spot not found")
    for v in session.exec(select(Vote).where(Vote.spot_id == spot_id)).all():
        session.delete(v)
    for d in session.exec(select(DraftSession).where(DraftSession.matched_spot_id == spot_id)).all():
        d.matched_spot_id = None
        session.add(d)
    for r in session.exec(select(Relic).where(Relic.spot_id == spot_id)).all():
        r.spot_id = None
        session.add(r)
    for q in session.exec(select(Quest).where(Quest.spot_id == spot_id)).all():
        for r in session.exec(select(Relic).where(Relic.quest_id == q.id)).all():
            r.quest_id = None
            session.add(r)
        session.delete(q)
    session.delete(spot)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.post("/relics/upload", status_code=status.HTTP_201_CREATED)
async def upload_relic_admin(
    request: Request,
    file: UploadFile = File(...),
    user_id: str = Form("u1"),
    caption: str = Form(""),
    relic_id: Optional[str] = Form(None),
    lat: Optional[float] = Form(None),
    lng: Optional[float] = Form(None),
    is_spicy: bool = Form(False),
    session: Session = Depends(get_session),
) -> dict[str, Any]:
    if user_id not in ("u1", "u2"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="user_id must be u1 or u2")
    raw = await file.read()
    media_dir: Path = request.app.state.settings.media_dir
    now = utcnow()

    if not relic_id:
        spicy = bool(is_spicy)
        photo_name, thumb_name, blur_name = _save_media_variants(raw, media_dir, spicy=spicy)
        relic = Relic(
            status=RelicStatus.DEVELOPING,
            initiator_id=user_id,
            is_spicy=spicy,
            lat=None if spicy else lat,
            lng=None if spicy else lng,
            expires_at=now + timedelta(hours=24),
        )
        if user_id == "u1":
            relic.u1_photo, relic.u1_thumb, relic.u1_blur_thumb, relic.u1_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
        else:
            relic.u2_photo, relic.u2_thumb, relic.u2_blur_thumb, relic.u2_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
    else:
        relic = session.get(Relic, relic_id)
        if relic is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Relic not found")
        effective_spicy = relic.is_spicy or bool(is_spicy)
        photo_name, thumb_name, blur_name = _save_media_variants(raw, media_dir, spicy=effective_spicy)
        if user_id == "u1":
            relic.u1_photo, relic.u1_thumb, relic.u1_blur_thumb, relic.u1_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
        else:
            relic.u2_photo, relic.u2_thumb, relic.u2_blur_thumb, relic.u2_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
        if effective_spicy:
            relic.is_spicy = True
            relic.lat = None
            relic.lng = None
            if user_id == "u1" and relic.u2_photo and not relic.u2_blur_thumb:
                relic.u2_blur_thumb = _ensure_blur_thumb_for_existing(relic.u2_photo, media_dir)
            elif user_id == "u2" and relic.u1_photo and not relic.u1_blur_thumb:
                relic.u1_blur_thumb = _ensure_blur_thumb_for_existing(relic.u1_photo, media_dir)
        if relic.u1_photo and relic.u2_photo:
            relic.status = RelicStatus.CRYSTALLIZED
            relic.crystallized_at = now

    session.add(relic)
    session.commit()
    session.refresh(relic)
    return relic.model_dump(mode="json")


@admin_router.put("/relics/{relic_id}")
def update_relic(
    relic_id: str,
    body: RelicUpdate,
    request: Request,
    session: Session = Depends(get_session),
) -> dict[str, Any]:
    relic = session.get(Relic, relic_id)
    if relic is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Relic not found")
    if body.status is not None:
        relic.status = body.status
        if body.status == RelicStatus.CRYSTALLIZED and relic.crystallized_at is None:
            relic.crystallized_at = utcnow()
    if body.is_spicy is not None:
        relic.is_spicy = body.is_spicy
        if body.is_spicy:
            relic.lat = None
            relic.lng = None
            media_dir: Path = request.app.state.settings.media_dir
            if relic.u1_photo and not relic.u1_blur_thumb:
                relic.u1_blur_thumb = _ensure_blur_thumb_for_existing(relic.u1_photo, media_dir)
            if relic.u2_photo and not relic.u2_blur_thumb:
                relic.u2_blur_thumb = _ensure_blur_thumb_for_existing(relic.u2_photo, media_dir)
    if body.u1_caption is not None:
        relic.u1_caption = body.u1_caption
    if body.u2_caption is not None:
        relic.u2_caption = body.u2_caption
    if body.lat is not None and not relic.is_spicy:
        relic.lat = body.lat
    if body.lng is not None and not relic.is_spicy:
        relic.lng = body.lng
    session.add(relic)
    session.commit()
    session.refresh(relic)
    return relic.model_dump(mode="json")


@admin_router.delete("/relics/{relic_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_relic(
    relic_id: str,
    request: Request,
    delete_files: bool = True,
    session: Session = Depends(get_session),
) -> Response:
    relic = session.get(Relic, relic_id)
    if relic is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Relic not found")
    files = [
        relic.u1_photo,
        relic.u1_thumb,
        relic.u1_blur_thumb,
        relic.u1_audio,
        relic.u2_photo,
        relic.u2_thumb,
        relic.u2_blur_thumb,
        relic.u2_audio,
    ]
    session.delete(relic)
    session.commit()
    if delete_files:
        media_dir: Path = request.app.state.settings.media_dir
        for fn in files:
            _remove_media_file(media_dir, fn)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.post("/quests", status_code=status.HTTP_201_CREATED)
def create_quest(body: QuestCreatePayload, session: Session = Depends(get_session)) -> dict[str, Any]:
    if session.get(Spot, body.spot_id) is None:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Spot not found")
    try:
        json.loads(body.waypoints_json)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid waypoints_json") from exc
    quest = Quest(**body.model_dump())
    session.add(quest)
    session.commit()
    session.refresh(quest)
    return quest.model_dump(mode="json")


@admin_router.put("/quests/{quest_id}")
def update_quest(quest_id: str, body: QuestUpdatePayload, session: Session = Depends(get_session)) -> dict[str, Any]:
    quest = session.get(Quest, quest_id)
    if quest is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quest not found")
    if body.title is not None:
        quest.title = body.title
    if body.status is not None:
        quest.status = body.status
        if body.status == QuestStatus.COMPLETED and quest.completed_at is None:
            quest.completed_at = utcnow()
    if body.fog_of_war is not None:
        quest.fog_of_war = body.fog_of_war
    if body.waypoints_json is not None:
        try:
            json.loads(body.waypoints_json)
        except json.JSONDecodeError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid waypoints_json") from exc
        quest.waypoints_json = body.waypoints_json
    if body.current_step is not None:
        quest.current_step = body.current_step
    session.add(quest)
    session.commit()
    session.refresh(quest)
    return quest.model_dump(mode="json")


@admin_router.delete("/quests/{quest_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_quest(quest_id: str, session: Session = Depends(get_session)) -> Response:
    quest = session.get(Quest, quest_id)
    if quest is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quest not found")
    for r in session.exec(select(Relic).where(Relic.quest_id == quest_id)).all():
        r.quest_id = None
        session.add(r)
    session.delete(quest)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.delete("/drafts/{draft_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_draft(draft_id: str, session: Session = Depends(get_session)) -> Response:
    draft = session.get(DraftSession, draft_id)
    if draft is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Draft not found")
    for v in session.exec(select(Vote).where(Vote.session_id == draft_id)).all():
        session.delete(v)
    for q in session.exec(select(Quest).where(Quest.session_id == draft_id)).all():
        q.session_id = None
        session.add(q)
    session.delete(draft)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.delete("/votes/{vote_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_vote(vote_id: str, session: Session = Depends(get_session)) -> Response:
    vote = session.get(Vote, vote_id)
    if vote is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Vote not found")
    session.delete(vote)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.get("/media/{filename}")
def get_media_admin(filename: str, request: Request) -> FileResponse:
    safe = _safe_filename(filename)
    file_path = request.app.state.settings.media_dir / safe
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Media not found")
    return FileResponse(file_path, media_type=_media_type_for_filename(safe))


@admin_router.delete("/media/{filename}", status_code=status.HTTP_204_NO_CONTENT)
def delete_media_admin(filename: str, request: Request, session: Session = Depends(get_session)) -> Response:
    safe = _safe_filename(filename)
    file_path = request.app.state.settings.media_dir / safe
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Media not found")
    for r in session.exec(select(Relic)).all():
        changed = False
        for field in ("u1_photo", "u1_thumb", "u1_blur_thumb", "u1_audio", "u2_photo", "u2_thumb", "u2_blur_thumb", "u2_audio"):
            if getattr(r, field) == safe:
                setattr(r, field, None)
                changed = True
        if changed:
            session.add(r)
    session.commit()
    file_path.unlink()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@admin_router.post("/sql")
def run_sql(body: SqlRequest, session: Session = Depends(get_session)) -> dict[str, Any]:
    q = body.query.strip()
    if not q:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Empty query")
    try:
        res = session.exec(text(q))
        if res.returns_rows:
            cols = list(res.keys())
            rows = [list(row) for row in res.fetchall()]
            return {"columns": cols, "rows": rows, "rowcount": len(rows)}
        session.commit()
        return {"columns": [], "rows": [], "rowcount": res.rowcount}
    except Exception as exc:
        session.rollback()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc


def create_admin_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or load_settings()
    engine = build_engine(cfg.database_url)

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        cfg.media_dir.mkdir(parents=True, exist_ok=True)
        init_db(engine, cfg)
        yield
        engine.dispose()

    app = FastAPI(title="Shmandel Local Admin", lifespan=lifespan)
    app.state.settings = cfg
    app.state.engine = engine

    cf_verifier = (
        _CfAccessVerifier(cfg.cf_access_team_domain, cfg.cf_access_aud)
        if cfg.cf_access_team_domain and cfg.cf_access_aud
        else None
    )

    @app.middleware("http")
    async def block_cloudflare_proxy(request: Request, call_next):
        if any(hdr in request.headers for hdr in CF_PROXY_HEADERS):
            jwt_token = request.headers.get("cf-access-jwt-assertion")
            if cf_verifier and jwt_token and cf_verifier.verify(jwt_token):
                return await call_next(request)
            return JSONResponse(
                status_code=status.HTTP_403_FORBIDDEN,
                content={"detail": "Admin panel is restricted to local/LAN access only"},
            )
        return await call_next(request)

    app.include_router(admin_router)
    web_dir = Path(__file__).resolve().parent / "web"

    @app.get("/", include_in_schema=False)
    def admin_index() -> FileResponse:
        return FileResponse(web_dir / "admin.html", media_type="text/html")

    return app


app = create_admin_app()
