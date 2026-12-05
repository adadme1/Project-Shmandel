from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.models import EnvironmentType, Relic, RelicStatus


class MeResponse(BaseModel):
    id: str
    name: str


class FcmTokenRequest(BaseModel):
    fcm_token: str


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
    u1_photo: Optional[str] = None
    u1_thumb: Optional[str] = None
    u1_caption: Optional[str] = None
    u2_photo: Optional[str] = None
    u2_thumb: Optional[str] = None
    u2_caption: Optional[str] = None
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
        u1_photo=None if (hide_partner and not is_u1) else relic.u1_photo,
        u1_thumb=None if (hide_partner and not is_u1) else relic.u1_thumb,
        u1_caption=None if (hide_partner and not is_u1) else relic.u1_caption,
        u2_photo=None if (hide_partner and is_u1) else relic.u2_photo,
        u2_thumb=None if (hide_partner and is_u1) else relic.u2_thumb,
        u2_caption=None if (hide_partner and is_u1) else relic.u2_caption,
        lat=relic.lat,
        lng=relic.lng,
        expires_at=relic.expires_at,
        crystallized_at=relic.crystallized_at,
        created_at=relic.created_at,
        partner_submitted=partner_submitted,
    )
