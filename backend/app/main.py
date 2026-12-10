import json
import math
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone
from io import BytesIO
from pathlib import Path
from typing import Optional
from uuid import uuid4

from fastapi import APIRouter, Body, Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse
from PIL import Image, ImageFilter, ImageOps, UnidentifiedImageError
from sqlmodel import Session, or_, select

from app.auth import get_current_user, get_session
from app.config import Settings, load_settings
from app.db import build_engine, init_db
from app.fcm import FcmSender
from app.models import (
    DraftSession,
    DraftStatus,
    Quest,
    QuestStatus,
    Relic,
    RelicStatus,
    Spot,
    User,
    Vote,
    VoteType,
    WebPushSubscription,
    utcnow,
)
from app.schemas import (
    CheckinRequest,
    DraftDTO,
    DraftFiltersRequest,
    DraftFiltersResponse,
    DraftStartRequest,
    FcmTokenRequest,
    LockResponse,
    MeResponse,
    QuestDTO,
    RelicDTO,
    RelicsResponse,
    SpotCreate,
    SpotDTO,
    SpotsResponse,
    VapidPublicKeyResponse,
    VoteRequest,
    VoteResponse,
    WebPushSubscribeRequest,
    WebPushTestRequest,
    WebPushUnsubscribeRequest,
    to_draft_dto,
    to_quest_dto,
    to_relic_dto,
)
from app.webpush import WebPushSender


MAX_AUDIO_BYTES = 5 * 1024 * 1024
MAX_AUDIO_DURATION_MS = 60_000

_AUDIO_EXT_MIME = {
    ".m4a": "audio/mp4",
    ".mp4": "audio/mp4",
    ".aac": "audio/aac",
    ".mp3": "audio/mpeg",
    ".ogg": "audio/ogg",
    ".wav": "audio/wav",
    ".webm": "audio/webm",
}


def _media_type_for_filename(filename: str) -> str:
    return _AUDIO_EXT_MIME.get(Path(filename).suffix.lower(), "image/jpeg")


def _normalize_audio_duration_ms(duration_ms: Optional[int]) -> Optional[int]:
    if duration_ms is None:
        return None
    return max(0, min(MAX_AUDIO_DURATION_MS, int(duration_ms)))


def _has_valid_audio_header(raw_bytes: bytes, ext: str) -> bool:
    if len(raw_bytes) < 4:
        return False
    if ext in (".m4a", ".mp4"):
        return b"ftyp" in raw_bytes[:32]
    if ext == ".aac":
        return raw_bytes[:2] in (b"\xff\xf1", b"\xff\xf9") or raw_bytes.startswith(b"ADIF")
    if ext == ".mp3":
        return raw_bytes.startswith(b"ID3") or (raw_bytes[0] == 0xFF and (raw_bytes[1] & 0xE0) == 0xE0)
    if ext == ".ogg":
        return raw_bytes.startswith(b"OggS")
    if ext == ".wav":
        return raw_bytes.startswith(b"RIFF")
    if ext == ".webm":
        return raw_bytes.startswith(b"\x1a\x45\xdf\xa3")
    return False


def _save_voice_note(
    raw_bytes: bytes,
    filename: Optional[str],
    content_type: Optional[str],
    media_dir: Path,
) -> str:
    if not raw_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Empty audio file")
    if len(raw_bytes) > MAX_AUDIO_BYTES:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Audio file exceeds 5 MB limit")

    ext = Path(filename or "").suffix.lower()
    ct = (content_type or "").split(";", 1)[0].strip().lower()
    if ext not in _AUDIO_EXT_MIME:
        if ct in ("audio/mp4", "audio/m4a", "audio/x-m4a", "audio/aac"):
            ext = ".m4a"
        elif ct == "audio/mpeg":
            ext = ".mp3"
        elif ct == "audio/ogg":
            ext = ".ogg"
        elif ct in ("audio/wav", "audio/x-wav"):
            ext = ".wav"
        elif ct == "audio/webm":
            ext = ".webm"
        else:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Unsupported audio format")

    if not _has_valid_audio_header(raw_bytes, ext):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid audio file")

    media_dir.mkdir(parents=True, exist_ok=True)
    audio_name = f"{uuid4()}_voice{ext}"
    (media_dir / audio_name).write_bytes(raw_bytes)
    return audio_name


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


def _save_blur_thumb_from_image(img: Image.Image, stem: str, media_dir: Path) -> str:
    media_dir.mkdir(parents=True, exist_ok=True)
    blur = img.copy()
    blur.thumbnail((320, 320))
    w, h = blur.size
    tiny = blur.resize((22, 22), Image.Resampling.BICUBIC)
    up = tiny.resize((max(1, w), max(1, h)), Image.Resampling.BICUBIC)
    blurred = up.filter(ImageFilter.GaussianBlur(radius=18))
    tint = Image.new("RGB", blurred.size, (28, 6, 13))
    final_blur = Image.blend(blurred, tint, alpha=0.38)
    blur_name = f"{stem}_blur.jpg"
    final_blur.save(media_dir / blur_name, format="JPEG", quality=78)
    return blur_name


def _save_media_variants(
    raw_bytes: bytes,
    media_dir: Path,
    spicy: bool = False,
) -> tuple[str, str, Optional[str]]:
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
    blur_name = _save_blur_thumb_from_image(img, stem, media_dir) if spicy else None
    return photo_name, thumb_name, blur_name


def _save_jpeg_and_thumb(raw_bytes: bytes, media_dir: Path) -> tuple[str, str]:
    photo_name, thumb_name, _ = _save_media_variants(raw_bytes, media_dir, spicy=False)
    return photo_name, thumb_name


def _ensure_blur_thumb_for_existing(photo_name: str, media_dir: Path) -> Optional[str]:
    if not photo_name:
        return None
    stem = Path(photo_name).stem
    blur_name = f"{stem}_blur.jpg"
    blur_path = media_dir / blur_name
    if blur_path.is_file():
        return blur_name
    photo_path = media_dir / Path(photo_name).name
    if not photo_path.is_file():
        return None
    with Image.open(photo_path) as raw_img:
        img = ImageOps.exif_transpose(raw_img).convert("RGB")
        return _save_blur_thumb_from_image(img, stem, media_dir)


def _partner_id(user_id: str) -> str:
    return "u2" if user_id == "u1" else "u1"


def _haversine_meters(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6_371_000.0
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lng2 - lng1)
    a = math.sin(dphi / 2.0) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2.0) ** 2
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def _filter_candidates(spots: list[Spot], filters_json: str) -> list[Spot]:
    try:
        flt = json.loads(filters_json or "{}")
    except json.JSONDecodeError:
        flt = {}
    if not flt:
        return spots

    max_budget = flt.get("max_budget")
    max_radius_km = flt.get("max_radius_km")
    origin_lat = flt.get("origin_lat")
    origin_lng = flt.get("origin_lng")
    env = flt.get("environment")
    vibe = (flt.get("vibe") or "").strip().lower()

    out: list[Spot] = []
    for s in spots:
        if max_budget is not None and s.budget > int(max_budget):
            continue
        if env and s.environment.value != env:
            continue
        if vibe and vibe not in s.vibe.lower():
            continue
        if max_radius_km is not None and origin_lat is not None and origin_lng is not None:
            dist_km = _haversine_meters(float(origin_lat), float(origin_lng), s.lat, s.lng) / 1000.0
            if dist_km > float(max_radius_km):
                continue
        out.append(s)
    return out


def _get_open_draft(session: Session) -> Optional[DraftSession]:
    return session.exec(
        select(DraftSession)
        .where(or_(DraftSession.status == DraftStatus.DRAFTING, DraftSession.status == DraftStatus.LOCKED_ONE))
        .order_by(DraftSession.created_at.desc())
    ).first()


def _draft_candidates_for_viewer(session: Session, draft: DraftSession, viewer_id: str) -> list[Spot]:
    spots = list(session.exec(select(Spot).order_by(Spot.created_at.desc())).all())
    raw = draft.filters_u1_json if viewer_id == "u1" else draft.filters_u2_json
    return _filter_candidates(spots, raw)


def _match_rank(v1: VoteType, v2: VoteType) -> int:
    if v1 == VoteType.NO or v2 == VoteType.NO:
        return 0
    if v1 == VoteType.SUPER and v2 == VoteType.SUPER:
        return 3
    if v1 == VoteType.SUPER or v2 == VoteType.SUPER:
        return 2
    return 1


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


@router.post("/drafts/active", response_model=DraftDTO)
def start_or_get_active_draft(
    body: DraftStartRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> DraftDTO:
    draft = _get_open_draft(session)
    if draft is None:
        draft = DraftSession(fog_of_war=body.fog_of_war, status=DraftStatus.DRAFTING)
        session.add(draft)
        session.commit()
        session.refresh(draft)
    candidates = _draft_candidates_for_viewer(session, draft, user.id)
    return to_draft_dto(draft, user.id, candidates)


@router.get("/drafts/active", response_model=Optional[DraftDTO])
def get_active_draft(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Optional[DraftDTO]:
    draft = _get_open_draft(session)
    if draft is None:
        return None
    candidates = _draft_candidates_for_viewer(session, draft, user.id)
    return to_draft_dto(draft, user.id, candidates)


@router.put("/drafts/{draft_id}/filters", response_model=DraftFiltersResponse)
def update_draft_filters(
    draft_id: str,
    body: DraftFiltersRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> DraftFiltersResponse:
    draft = session.get(DraftSession, draft_id)
    if draft is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Draft not found")
    if draft.status not in (DraftStatus.DRAFTING, DraftStatus.LOCKED_ONE):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Draft is not active")

    payload = json.dumps(body.model_dump(mode="json"))
    if user.id == "u1":
        draft.filters_u1_json = payload
    else:
        draft.filters_u2_json = payload
    session.add(draft)
    session.commit()
    candidates = _draft_candidates_for_viewer(session, draft, user.id)
    return DraftFiltersResponse(candidates=[SpotDTO.model_validate(s) for s in candidates])


@router.post("/drafts/{draft_id}/vote", response_model=VoteResponse)
def vote_draft_spot(
    draft_id: str,
    body: VoteRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> VoteResponse:
    draft = session.get(DraftSession, draft_id)
    if draft is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Draft not found")
    if draft.status not in (DraftStatus.DRAFTING, DraftStatus.LOCKED_ONE):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Draft is not active")
    if session.get(Spot, body.spot_id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Spot not found")

    existing = session.exec(
        select(Vote).where(
            Vote.session_id == draft_id,
            Vote.user_id == user.id,
            Vote.spot_id == body.spot_id,
        )
    ).first()
    if existing is None:
        session.add(Vote(session_id=draft_id, user_id=user.id, spot_id=body.spot_id, vote=body.vote))
    else:
        existing.vote = body.vote
        session.add(existing)
    session.commit()
    return VoteResponse(ok=True)


@router.post("/drafts/{draft_id}/lock", response_model=LockResponse)
def lock_draft(
    draft_id: str,
    request: Request,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> LockResponse:
    draft = session.get(DraftSession, draft_id)
    if draft is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Draft not found")
    if draft.status == DraftStatus.MATCHED:
        existing_quest = session.exec(select(Quest).where(Quest.session_id == draft.id)).first()
        return LockResponse(
            status=draft.status,
            quest=to_quest_dto(existing_quest) if existing_quest is not None else None,
        )
    if draft.status == DraftStatus.CANCELLED:
        return LockResponse(status=draft.status, quest=None)

    if user.id == "u1":
        draft.u1_locked = True
    else:
        draft.u2_locked = True

    fcm: FcmSender = request.app.state.fcm
    web_push: WebPushSender = request.app.state.web_push
    partner = session.get(User, _partner_id(user.id))

    if not (draft.u1_locked and draft.u2_locked):
        draft.status = DraftStatus.LOCKED_ONE
        session.add(draft)
        session.commit()
        if partner is not None:
            fcm.send_data(
                partner.fcm_token,
                {
                    "type": "DRAFT_PARTNER_LOCKED",
                    "draft_id": draft.id,
                    "partner_name": user.name,
                },
            )
            web_push.send_to_user(
                session,
                partner.id,
                {
                    "title": "Forge · Partner locked in",
                    "body": f"{user.name} locked votes — lock yours to match.",
                    "tag": f"draft-{draft.id}",
                    "spicy": False,
                    "url": "/",
                },
                spicy_burst=False,
            )
        return LockResponse(status=draft.status, quest=None)

    votes = list(session.exec(select(Vote).where(Vote.session_id == draft.id)).all())
    u1_votes = {v.spot_id: v.vote for v in votes if v.user_id == "u1"}
    u2_votes = {v.spot_id: v.vote for v in votes if v.user_id == "u2"}

    best_spot_id: Optional[str] = None
    best_rank = 0
    for spot_id in sorted(set(u1_votes.keys()) & set(u2_votes.keys())):
        rank = _match_rank(u1_votes[spot_id], u2_votes[spot_id])
        if rank > best_rank:
            best_rank = rank
            best_spot_id = spot_id

    if best_spot_id is None:
        draft.status = DraftStatus.CANCELLED
        session.add(draft)
        session.commit()
        return LockResponse(status=draft.status, quest=None)

    spot = session.get(Spot, best_spot_id)
    if spot is None:
        draft.status = DraftStatus.CANCELLED
        session.add(draft)
        session.commit()
        return LockResponse(status=draft.status, quest=None)

    waypoints = [
        {
            "seq": 0,
            "title": spot.title,
            "clue": f"Find the {spot.vibe} {spot.category} ({spot.environment.value.lower()})",
            "lat": spot.lat,
            "lng": spot.lng,
        }
    ]
    if draft.fog_of_war:
        waypoints.append(
            {
                "seq": 1,
                "title": f"{spot.title} — Final Reveal",
                "clue": "Check in again once inside to complete the quest",
                "lat": spot.lat,
                "lng": spot.lng,
            }
        )

    quest = Quest(
        session_id=draft.id,
        spot_id=spot.id,
        title=spot.title,
        status=QuestStatus.ACTIVE,
        fog_of_war=draft.fog_of_war,
        waypoints_json=json.dumps(waypoints),
        current_step=0,
    )
    draft.matched_spot_id = spot.id
    draft.status = DraftStatus.MATCHED
    session.add(draft)
    session.add(quest)
    session.commit()
    session.refresh(quest)

    payload = {
        "type": "QUEST_MATCHED",
        "quest_id": quest.id,
        "title": quest.title,
    }
    fcm.send_data(user.fcm_token, payload)
    if partner is not None:
        fcm.send_data(partner.fcm_token, payload)

    wp_payload = {
        "title": "Quest Matched",
        "body": quest.title,
        "tag": f"quest-{quest.id}",
        "spicy": False,
        "url": "/",
    }
    web_push.send_to_user(session, user.id, wp_payload, spicy_burst=False)
    if partner is not None:
        web_push.send_to_user(session, partner.id, wp_payload, spicy_burst=False)

    return LockResponse(status=draft.status, quest=to_quest_dto(quest))


@router.get("/quests/active", response_model=Optional[QuestDTO])
def get_active_quest(
    _: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Optional[QuestDTO]:
    quest = session.exec(
        select(Quest).where(Quest.status == QuestStatus.ACTIVE).order_by(Quest.created_at.desc())
    ).first()
    if quest is None:
        return None
    return to_quest_dto(quest)


@router.post("/quests/{quest_id}/checkin", response_model=QuestDTO)
def checkin_quest(
    quest_id: str,
    body: CheckinRequest,
    _: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> QuestDTO:
    quest = session.get(Quest, quest_id)
    if quest is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quest not found")
    if quest.status != QuestStatus.ACTIVE:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Quest is not active")

    waypoints = json.loads(quest.waypoints_json or "[]")
    if not waypoints or quest.current_step >= len(waypoints):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No remaining waypoints")

    target = waypoints[quest.current_step]
    dist = _haversine_meters(body.lat, body.lng, float(target["lat"]), float(target["lng"]))
    if dist >= 150.0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Check-in requires < 150m distance (currently {int(dist)}m)",
        )

    if quest.current_step + 1 < len(waypoints):
        quest.current_step += 1
    else:
        quest.status = QuestStatus.COMPLETED
        quest.completed_at = utcnow()

    session.add(quest)
    session.commit()
    session.refresh(quest)
    return to_quest_dto(quest)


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
    is_spicy: bool = Form(False),
    audio: Optional[UploadFile] = File(None),
    audio_duration_ms: Optional[int] = Form(None),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> RelicDTO:
    now = utcnow()
    relic_id = (relic_id or "").strip() or None
    quest_id = (quest_id or "").strip() or None
    _expire_stale_relics(session, now)
    raw = await file.read()
    media_dir: Path = request.app.state.settings.media_dir
    fcm: FcmSender = request.app.state.fcm
    web_push: WebPushSender = request.app.state.web_push
    partner = session.get(User, _partner_id(user.id))

    audio_name: Optional[str] = None
    norm_duration_ms: Optional[int] = None
    if audio is not None:
        audio_raw = await audio.read()
        if audio_raw:
            audio_name = _save_voice_note(audio_raw, audio.filename, audio.content_type, media_dir)
            norm_duration_ms = _normalize_audio_duration_ms(audio_duration_ms)

    if relic_id is None:
        spicy = bool(is_spicy)
        photo_name, thumb_name, blur_name = _save_media_variants(raw, media_dir, spicy=spicy)
        relic = Relic(
            quest_id=quest_id,
            status=RelicStatus.DEVELOPING,
            initiator_id=user.id,
            is_spicy=spicy,
            lat=None if spicy else lat,
            lng=None if spicy else lng,
            expires_at=now + timedelta(hours=24),
        )
        if user.id == "u1":
            relic.u1_photo, relic.u1_thumb, relic.u1_blur_thumb, relic.u1_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
            relic.u1_audio, relic.u1_audio_duration_ms = audio_name, norm_duration_ms
        else:
            relic.u2_photo, relic.u2_thumb, relic.u2_blur_thumb, relic.u2_caption = (
                photo_name,
                thumb_name,
                blur_name,
                caption,
            )
            relic.u2_audio, relic.u2_audio_duration_ms = audio_name, norm_duration_ms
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
                    "is_spicy": "true" if relic.is_spicy else "false",
                },
            )
            if relic.is_spicy:
                web_push.send_to_user(
                    session,
                    partner.id,
                    {
                        "title": "Red Room · Velvet film waiting",
                        "body": "Expose your half · 24h seal",
                        "tag": f"redroom-{relic.id}",
                        "spicy": True,
                        "url": f"/?relic_id={relic.id}&spicy=1",
                    },
                    spicy_burst=True,
                )
            else:
                web_push.send_to_user(
                    session,
                    partner.id,
                    {
                        "title": "Darkroom · Partner snapped a moment",
                        "body": "Take your photo to reveal both frames together.",
                        "tag": f"darkroom-{relic.id}",
                        "spicy": False,
                        "url": f"/?relic_id={relic.id}",
                    },
                    spicy_burst=False,
                )
        return to_relic_dto(relic, user.id)

    relic = session.get(Relic, relic_id)
    if relic is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Relic not found")
    if relic.status != RelicStatus.DEVELOPING:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Relic is not developing")

    effective_spicy = relic.is_spicy or bool(is_spicy)
    photo_name, thumb_name, blur_name = _save_media_variants(raw, media_dir, spicy=effective_spicy)

    if user.id == "u1":
        relic.u1_photo, relic.u1_thumb, relic.u1_blur_thumb, relic.u1_caption = (
            photo_name,
            thumb_name,
            blur_name,
            caption,
        )
        relic.u1_audio, relic.u1_audio_duration_ms = audio_name, norm_duration_ms
    else:
        relic.u2_photo, relic.u2_thumb, relic.u2_blur_thumb, relic.u2_caption = (
            photo_name,
            thumb_name,
            blur_name,
            caption,
        )
        relic.u2_audio, relic.u2_audio_duration_ms = audio_name, norm_duration_ms

    if effective_spicy:
        relic.is_spicy = True
        relic.lat = None
        relic.lng = None
        if user.id == "u1" and relic.u2_photo and not relic.u2_blur_thumb:
            relic.u2_blur_thumb = _ensure_blur_thumb_for_existing(relic.u2_photo, media_dir)
        elif user.id == "u2" and relic.u1_photo and not relic.u1_blur_thumb:
            relic.u1_blur_thumb = _ensure_blur_thumb_for_existing(relic.u1_photo, media_dir)
    else:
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
            "is_spicy": "true" if relic.is_spicy else "false",
            "blur_u1": relic.u1_blur_thumb,
            "blur_u2": relic.u2_blur_thumb,
        }
        fcm.send_data(user.fcm_token, payload)
        if partner is not None:
            fcm.send_data(partner.fcm_token, payload)

        if relic.is_spicy:
            wp_cryst = {
                "title": "Red Room · Velvet film developed",
                "body": "Hold inside app to reveal.",
                "tag": f"redroom-cryst-{relic.id}",
                "spicy": True,
                "url": f"/?relic_id={relic.id}&spicy=1",
            }
        else:
            wp_cryst = {
                "title": "Relic Crystallized",
                "body": "Both frames are developed — open Codex to reveal.",
                "tag": f"cryst-{relic.id}",
                "spicy": False,
                "url": f"/?relic_id={relic.id}",
            }
        web_push.send_to_user(session, user.id, wp_cryst, spicy_burst=False)
        if partner is not None:
            web_push.send_to_user(session, partner.id, wp_cryst, spicy_burst=False)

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
        partner_match = or_(
            Relic.u2_photo == filename,
            Relic.u2_thumb == filename,
            Relic.u2_blur_thumb == filename,
            Relic.u2_audio == filename,
        )
    else:
        partner_match = or_(
            Relic.u1_photo == filename,
            Relic.u1_thumb == filename,
            Relic.u1_blur_thumb == filename,
            Relic.u1_audio == filename,
        )

    locked = session.exec(
        select(Relic).where(Relic.status == RelicStatus.DEVELOPING, partner_match)
    ).first()
    if locked is not None:
        raise HTTPException(status_code=status.HTTP_423_LOCKED, detail="Relic is still developing")

    file_path = request.app.state.settings.media_dir / filename
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Media not found")

    return FileResponse(file_path, media_type=_media_type_for_filename(filename))


@router.get("/web-push/vapid-public-key", response_model=VapidPublicKeyResponse)
def get_vapid_public_key(
    request: Request,
    _: User = Depends(get_current_user),
) -> VapidPublicKeyResponse:
    web_push: WebPushSender = request.app.state.web_push
    return VapidPublicKeyResponse(public_key=web_push.public_key)


@router.post("/web-push/subscribe", status_code=status.HTTP_204_NO_CONTENT)
def subscribe_web_push(
    body: WebPushSubscribeRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Response:
    existing = session.exec(
        select(WebPushSubscription).where(WebPushSubscription.endpoint == body.endpoint)
    ).first()
    if existing is None:
        session.add(
            WebPushSubscription(
                user_id=user.id,
                endpoint=body.endpoint,
                p256dh=body.keys.p256dh,
                auth=body.keys.auth,
            )
        )
    else:
        existing.user_id = user.id
        existing.p256dh = body.keys.p256dh
        existing.auth = body.keys.auth
        session.add(existing)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete("/web-push/subscribe", status_code=status.HTTP_204_NO_CONTENT)
def unsubscribe_web_push(
    body: WebPushUnsubscribeRequest,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Response:
    existing = session.exec(
        select(WebPushSubscription).where(
            WebPushSubscription.endpoint == body.endpoint,
            WebPushSubscription.user_id == user.id,
        )
    ).first()
    if existing is not None:
        session.delete(existing)
        session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/web-push/test")
def test_web_push(
    request: Request,
    body: WebPushTestRequest = Body(default_factory=WebPushTestRequest),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> dict[str, int]:
    web_push: WebPushSender = request.app.state.web_push
    if body.spicy:
        payload = {
            "title": "Red Room · Test Buzz",
            "body": "Velvet pulse check",
            "tag": "redroom-test",
            "spicy": True,
            "url": "/?spicy=1",
        }
    else:
        payload = {
            "title": "Shmandel · Test Alert",
            "body": "Instant alerts connected.",
            "tag": "shmandel-test",
            "spicy": False,
            "url": "/",
        }
    sent = web_push.send_to_user(session, user.id, payload, spicy_burst=body.spicy)
    return {"sent": sent}


def create_app(
    settings: Settings | None = None,
    fcm_sender: FcmSender | None = None,
    web_push_sender: WebPushSender | None = None,
) -> FastAPI:
    cfg = settings or load_settings()
    engine = build_engine(cfg.database_url)
    sender = fcm_sender or FcmSender(cfg)
    web_push = web_push_sender or WebPushSender(cfg, engine)

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        cfg.media_dir.mkdir(parents=True, exist_ok=True)
        init_db(engine, cfg)
        web_push.ensure_keys()
        yield
        engine.dispose()

    app = FastAPI(
        title="Shmandel API",
        lifespan=lifespan,
        docs_url="/docs" if cfg.enable_docs else None,
        redoc_url="/redoc" if cfg.enable_docs else None,
        openapi_url="/openapi.json" if cfg.enable_docs else None,
    )
    app.state.settings = cfg
    app.state.engine = engine
    app.state.fcm = sender
    app.state.web_push = web_push

    @app.middleware("http")
    async def add_security_headers(request: Request, call_next):
        response = await call_next(request)
        response.headers.setdefault("X-Robots-Tag", "noindex, nofollow")
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        return response

    app.include_router(router)

    if cfg.enable_pwa:
        web_dir = Path(__file__).resolve().parent / "web"

        @app.get("/", include_in_schema=False)
        def pwa_index() -> FileResponse:
            return FileResponse(web_dir / "index.html", media_type="text/html")

        @app.get("/manifest.webmanifest", include_in_schema=False)
        def pwa_manifest() -> FileResponse:
            return FileResponse(web_dir / "manifest.webmanifest", media_type="application/manifest+json")

        @app.get("/sw.js", include_in_schema=False)
        def pwa_sw() -> FileResponse:
            return FileResponse(web_dir / "sw.js", media_type="application/javascript")

        @app.get("/icon.svg", include_in_schema=False)
        def pwa_icon() -> FileResponse:
            return FileResponse(web_dir / "icon.svg", media_type="image/svg+xml")

    return app


app = create_app()
