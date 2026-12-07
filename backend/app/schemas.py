import json
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models import (
    DraftSession,
    DraftStatus,
    EnvironmentType,
    Quest,
    QuestStatus,
    Relic,
    RelicStatus,
    Spot,
    VoteType,
)


class MeResponse(BaseModel):
    id: str
    name: str


class FcmTokenRequest(BaseModel):
    fcm_token: str


class VapidPublicKeyResponse(BaseModel):
    public_key: str


class WebPushKeys(BaseModel):
    p256dh: str
    auth: str


class WebPushSubscribeRequest(BaseModel):
    endpoint: str
    keys: WebPushKeys


class WebPushUnsubscribeRequest(BaseModel):
    endpoint: str


class WebPushTestRequest(BaseModel):
    spicy: bool = False


class SpotCreate(BaseModel):
    title: str
    category: str
    environment: EnvironmentType
    budget: int = Field(ge=1, le=4)
    vibe: str
    lat: float
    lng: float


class SpotDTO(BaseModel):
    id: str
    title: str
    category: str
    environment: EnvironmentType
    budget: int
    vibe: str
    lat: float
    lng: float
    created_by: str
    created_at: datetime

    model_config = {"from_attributes": True}


class SpotsResponse(BaseModel):
    items: list[SpotDTO]


class RelicDTO(BaseModel):
    id: str
    quest_id: Optional[str] = None
    spot_id: Optional[str] = None
    status: RelicStatus
    initiator_id: str
    is_spicy: bool = False
    u1_photo: Optional[str] = None
    u1_thumb: Optional[str] = None
    u1_blur_thumb: Optional[str] = None
    u1_caption: Optional[str] = None
    u1_audio: Optional[str] = None
    u1_audio_duration_ms: Optional[int] = None
    u2_photo: Optional[str] = None
    u2_thumb: Optional[str] = None
    u2_blur_thumb: Optional[str] = None
    u2_caption: Optional[str] = None
    u2_audio: Optional[str] = None
    u2_audio_duration_ms: Optional[int] = None
    lat: Optional[float] = None
    lng: Optional[float] = None
    expires_at: datetime
    crystallized_at: Optional[datetime] = None
    created_at: datetime
    partner_submitted: bool


class RelicsResponse(BaseModel):
    items: list[RelicDTO]


def to_relic_dto(relic: Relic, viewer_id: str) -> RelicDTO:
    is_u1 = viewer_id == "u1"
    partner_submitted = bool(relic.u2_photo if is_u1 else relic.u1_photo)
    hide_partner = relic.status == RelicStatus.DEVELOPING

    return RelicDTO(
        id=relic.id,
        quest_id=relic.quest_id,
        spot_id=relic.spot_id,
        status=relic.status,
        initiator_id=relic.initiator_id,
        is_spicy=relic.is_spicy,
        u1_photo=None if (hide_partner and not is_u1) else relic.u1_photo,
        u1_thumb=None if (hide_partner and not is_u1) else relic.u1_thumb,
        u1_blur_thumb=None if (hide_partner and not is_u1) else relic.u1_blur_thumb,
        u1_caption=None if (hide_partner and not is_u1) else relic.u1_caption,
        u1_audio=None if (hide_partner and not is_u1) else relic.u1_audio,
        u1_audio_duration_ms=None if (hide_partner and not is_u1) else relic.u1_audio_duration_ms,
        u2_photo=None if (hide_partner and is_u1) else relic.u2_photo,
        u2_thumb=None if (hide_partner and is_u1) else relic.u2_thumb,
        u2_blur_thumb=None if (hide_partner and is_u1) else relic.u2_blur_thumb,
        u2_caption=None if (hide_partner and is_u1) else relic.u2_caption,
        u2_audio=None if (hide_partner and is_u1) else relic.u2_audio,
        u2_audio_duration_ms=None if (hide_partner and is_u1) else relic.u2_audio_duration_ms,
        lat=relic.lat,
        lng=relic.lng,
        expires_at=relic.expires_at,
        crystallized_at=relic.crystallized_at,
        created_at=relic.created_at,
        partner_submitted=partner_submitted,
    )


class DraftStartRequest(BaseModel):
    fog_of_war: bool = False


class DraftFiltersRequest(BaseModel):
    max_budget: int = Field(ge=1, le=4)
    max_radius_km: float = Field(gt=0)
    origin_lat: float
    origin_lng: float
    environment: Optional[EnvironmentType] = None
    vibe: Optional[str] = None


class DraftFiltersResponse(BaseModel):
    candidates: list[SpotDTO]


class VoteRequest(BaseModel):
    spot_id: str
    vote: VoteType


class VoteResponse(BaseModel):
    ok: bool = True


class WaypointDTO(BaseModel):
    seq: int
    title: str
    clue: str
    lat: Optional[float] = None
    lng: Optional[float] = None


class QuestDTO(BaseModel):
    id: str
    session_id: Optional[str] = None
    spot_id: str
    title: str
    status: QuestStatus
    fog_of_war: bool
    waypoints: list[WaypointDTO]
    current_step: int
    created_at: datetime
    completed_at: Optional[datetime] = None


class DraftDTO(BaseModel):
    id: str
    status: DraftStatus
    fog_of_war: bool
    my_locked: bool
    partner_locked: bool
    candidates: list[SpotDTO]
    matched_quest_id: Optional[str] = None


class LockResponse(BaseModel):
    status: DraftStatus
    quest: Optional[QuestDTO] = None


class CheckinRequest(BaseModel):
    lat: float
    lng: float


def to_quest_dto(quest: Quest) -> QuestDTO:
    raw_waypoints = json.loads(quest.waypoints_json or "[]")
    waypoints: list[WaypointDTO] = []
    for wp in raw_waypoints:
        seq = int(wp["seq"])
        hide = quest.fog_of_war and quest.status == QuestStatus.ACTIVE and seq > quest.current_step
        waypoints.append(
            WaypointDTO(
                seq=seq,
                title="???" if hide else str(wp["title"]),
                clue=str(wp.get("clue", "")),
                lat=None if hide else wp.get("lat"),
                lng=None if hide else wp.get("lng"),
            )
        )
    return QuestDTO(
        id=quest.id,
        session_id=quest.session_id,
        spot_id=quest.spot_id,
        title=quest.title,
        status=quest.status,
        fog_of_war=quest.fog_of_war,
        waypoints=waypoints,
        current_step=quest.current_step,
        created_at=quest.created_at,
        completed_at=quest.completed_at,
    )


def to_draft_dto(
    draft: DraftSession,
    viewer_id: str,
    candidates: list[Spot],
    matched_quest_id: Optional[str] = None,
) -> DraftDTO:
    is_u1 = viewer_id == "u1"
    return DraftDTO(
        id=draft.id,
        status=draft.status,
        fog_of_war=draft.fog_of_war,
        my_locked=draft.u1_locked if is_u1 else draft.u2_locked,
        partner_locked=draft.u2_locked if is_u1 else draft.u1_locked,
        candidates=[SpotDTO.model_validate(s) for s in candidates],
        matched_quest_id=matched_quest_id,
    )
