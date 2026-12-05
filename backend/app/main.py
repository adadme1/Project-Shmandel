from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone
from io import BytesIO
from pathlib import Path
from typing import Optional
from uuid import uuid4

from fastapi import APIRouter, Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse
from PIL import Image, ImageOps, UnidentifiedImageError
from sqlmodel import Session, or_, select

from app.auth import get_current_user, get_session
from app.config import Settings, load_settings
from app.db import build_engine, init_db
from app.fcm import FcmSender
from app.models import Relic, RelicStatus, Spot, User, utcnow
from app.schemas import (
    FcmTokenRequest,
    MeResponse,
    RelicDTO,
    RelicsResponse,
    SpotCreate,
    SpotDTO,
    SpotsResponse,
    to_relic_dto,
)


def _as_utc(dt: datetime) -> datetime:
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)


def _expire_stale_relics(session: Session, now: datetime) -> None:
    developing = session.exec(select(Relic).where(Relic.status == RelicStatus.DEVELOPING)).all()
    changed = False
    for relic in developing:
        if _as_utc(relic.expires_at) <= now:
            relic.status = RelicStatus.EXPIRED
            changed = True
    if changed:
        session.commit()


def _save_jpeg_and_thumb(raw_bytes: bytes, media_dir: Path) -> tuple[str, str]:
    try:
        img = Image.open(BytesIO(raw_bytes))
        img = ImageOps.exif_transpose(img).convert("RGB")
    except (UnidentifiedImageError, OSError) as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid image file") from exc

    media_dir.mkdir(parents=True, exist_ok=True)
    stem = str(uuid4())
    photo_name = f"{stem}.jpg"
    thumb_name = f"{stem}_thumb.jpg"

    img.save(media_dir / photo_name, format="JPEG", quality=88)
    thumb = img.copy()
    thumb.thumbnail((400, 400))
    thumb.save(media_dir / thumb_name, format="JPEG", quality=82)
    return photo_name, thumb_name


def _partner_id(user_id: str) -> str:
    return "u2" if user_id == "u1" else "u1"


router = APIRouter(prefix="/api/v1")


@router.get("/me", response_model=MeResponse)
def get_me(user: User = Depends(get_current_user)) -> MeResponse:
    return MeResponse(id=user.id, name=user.name)


@router.post("/fcm-token", status_code=status.HTTP_204_NO_CONTENT)
def set_fcm_token(
    body: FcmTokenRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Response:
    user.fcm_token = body.fcm_token
    session.add(user)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/spots", response_model=SpotsResponse)
def list_spots(
    _: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> SpotsResponse:
    spots = session.exec(select(Spot).order_by(Spot.created_at.desc())).all()
    return SpotsResponse(items=[SpotDTO.model_validate(s) for s in spots])


@router.post("/spots", response_model=SpotDTO, status_code=status.HTTP_201_CREATED)
def create_spot(
    body: SpotCreate,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> SpotDTO:
    spot = Spot(**body.model_dump(), created_by=user.id)
    session.add(spot)
    session.commit()
    session.refresh(spot)
    return SpotDTO.model_validate(spot)


@router.get("/relics", response_model=RelicsResponse)
def list_relics(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> RelicsResponse:
    _expire_stale_relics(session, utcnow())
    relics = session.exec(select(Relic).order_by(Relic.created_at.desc())).all()
    return RelicsResponse(items=[to_relic_dto(r, user.id) for r in relics])


@router.post("/relics/upload", response_model=RelicDTO, status_code=status.HTTP_201_CREATED)
async def upload_relic(
    request: Request,
    file: UploadFile = File(...),
    caption: str = Form(""),
    relic_id: Optional[str] = Form(None),
    quest_id: Optional[str] = Form(None),
    lat: Optional[float] = Form(None),
    lng: Optional[float] = Form(None),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> RelicDTO:
    now = utcnow()
    _expire_stale_relics(session, now)
    raw = await file.read()
    photo_name, thumb_name = _save_jpeg_and_thumb(raw, request.app.state.settings.media_dir)
    fcm: FcmSender = request.app.state.fcm
    partner = session.get(User, _partner_id(user.id))

    if relic_id is None:
        relic = Relic(
            quest_id=quest_id,
            status=RelicStatus.DEVELOPING,
            initiator_id=user.id,
            lat=lat,
            lng=lng,
            expires_at=now + timedelta(hours=24),
        )
        if user.id == "u1":
            relic.u1_photo, relic.u1_thumb, relic.u1_caption = photo_name, thumb_name, caption
        else:
            relic.u2_photo, relic.u2_thumb, relic.u2_caption = photo_name, thumb_name, caption
        session.add(relic)
        session.commit()
        session.refresh(relic)

        if partner is not None:
            fcm.send_data(
                partner.fcm_token,
                {
                    "type": "RELIC_UNEXPOSED",
                    "relic_id": relic.id,
                    "initiator_name": user.name,
                    "expires_at": _as_utc(relic.expires_at).isoformat(),
                },
            )
        return to_relic_dto(relic, user.id)

    relic = session.get(Relic, relic_id)
    if relic is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Relic not found")
    if relic.status != RelicStatus.DEVELOPING:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Relic is not developing")

    if user.id == "u1":
        relic.u1_photo, relic.u1_thumb, relic.u1_caption = photo_name, thumb_name, caption
    else:
        relic.u2_photo, relic.u2_thumb, relic.u2_caption = photo_name, thumb_name, caption

    if relic.lat is None and lat is not None:
        relic.lat = lat
    if relic.lng is None and lng is not None:
        relic.lng = lng

    crystallized = bool(relic.u1_photo and relic.u2_photo)
    if crystallized:
        relic.status = RelicStatus.CRYSTALLIZED
        relic.crystallized_at = now

    session.add(relic)
    session.commit()
    session.refresh(relic)

    if crystallized:
        payload = {
            "type": "RELIC_CRYSTALLIZED",
            "relic_id": relic.id,
            "thumb_u1": relic.u1_thumb,
            "thumb_u2": relic.u2_thumb,
        }
        fcm.send_data(user.fcm_token, payload)
        if partner is not None:
            fcm.send_data(partner.fcm_token, payload)

    return to_relic_dto(relic, user.id)


@router.get("/media/{filename}")
def get_media(
    filename: str,
    request: Request,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> FileResponse:
    if Path(filename).name != filename or filename in ("", ".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid filename")

    if user.id == "u1":
        partner_match = or_(Relic.u2_photo == filename, Relic.u2_thumb == filename)
    else:
        partner_match = or_(Relic.u1_photo == filename, Relic.u1_thumb == filename)

    locked = session.exec(
        select(Relic).where(Relic.status == RelicStatus.DEVELOPING, partner_match)
    ).first()
    if locked is not None:
        raise HTTPException(status_code=status.HTTP_423_LOCKED, detail="Relic is still developing")

    file_path = request.app.state.settings.media_dir / filename
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Media not found")

    return FileResponse(file_path, media_type="image/jpeg")


def create_app(settings: Settings | None = None, fcm_sender: FcmSender | None = None) -> FastAPI:
    cfg = settings or load_settings()
    engine = build_engine(cfg.database_url)
    sender = fcm_sender or FcmSender(cfg)

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        cfg.media_dir.mkdir(parents=True, exist_ok=True)
        init_db(engine, cfg)
        yield
        engine.dispose()

    app = FastAPI(title="Shmandel API", lifespan=lifespan)
    app.state.settings = cfg
    app.state.engine = engine
    app.state.fcm = sender
    app.include_router(router)
    return app


app = create_app()
