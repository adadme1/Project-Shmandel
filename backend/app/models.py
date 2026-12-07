from datetime import datetime, timezone
from enum import Enum
from typing import Optional
from uuid import uuid4

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def new_id() -> str:
    return str(uuid4())


class EnvironmentType(str, Enum):
    INDOOR = "INDOOR"
    OUTDOOR = "OUTDOOR"
    HYBRID = "HYBRID"


class DraftStatus(str, Enum):
    DRAFTING = "DRAFTING"
    LOCKED_ONE = "LOCKED_ONE"
    MATCHED = "MATCHED"
    CANCELLED = "CANCELLED"


class VoteType(str, Enum):
    YES = "YES"
    NO = "NO"
    SUPER = "SUPER"


class QuestStatus(str, Enum):
    ACTIVE = "ACTIVE"
    COMPLETED = "COMPLETED"


class RelicStatus(str, Enum):
    DEVELOPING = "DEVELOPING"
    CRYSTALLIZED = "CRYSTALLIZED"
    EXPIRED = "EXPIRED"


class User(SQLModel, table=True):
    __tablename__ = "users"

    id: str = Field(primary_key=True)
    name: str
    token: str = Field(unique=True, index=True)
    fcm_token: Optional[str] = None


class Spot(SQLModel, table=True):
    __tablename__ = "spots"

    id: str = Field(default_factory=new_id, primary_key=True)
    title: str
    category: str
    environment: EnvironmentType
    budget: int = Field(ge=1, le=4)
    vibe: str
    lat: float
    lng: float
    created_by: str = Field(foreign_key="users.id")
    created_at: datetime = Field(default_factory=utcnow)


class DraftSession(SQLModel, table=True):
    __tablename__ = "draft_sessions"

    id: str = Field(default_factory=new_id, primary_key=True)
    status: DraftStatus = DraftStatus.DRAFTING
    fog_of_war: bool = False
    filters_u1_json: str = "{}"
    filters_u2_json: str = "{}"
    u1_locked: bool = False
    u2_locked: bool = False
    matched_spot_id: Optional[str] = Field(default=None, foreign_key="spots.id")
    created_at: datetime = Field(default_factory=utcnow)


class Vote(SQLModel, table=True):
    __tablename__ = "votes"
    __table_args__ = (UniqueConstraint("session_id", "user_id", "spot_id"),)

    id: str = Field(default_factory=new_id, primary_key=True)
    session_id: str = Field(foreign_key="draft_sessions.id")
    user_id: str = Field(foreign_key="users.id")
    spot_id: str = Field(foreign_key="spots.id")
    vote: VoteType


class Quest(SQLModel, table=True):
    __tablename__ = "quests"

    id: str = Field(default_factory=new_id, primary_key=True)
    session_id: Optional[str] = Field(default=None, foreign_key="draft_sessions.id")
    spot_id: str = Field(foreign_key="spots.id")
    title: str
    status: QuestStatus = QuestStatus.ACTIVE
    fog_of_war: bool = False
    waypoints_json: str = "[]"
    current_step: int = 0
    created_at: datetime = Field(default_factory=utcnow)
    completed_at: Optional[datetime] = None


class Relic(SQLModel, table=True):
    __tablename__ = "relics"

    id: str = Field(default_factory=new_id, primary_key=True)
    quest_id: Optional[str] = Field(default=None, foreign_key="quests.id")
    spot_id: Optional[str] = Field(default=None, foreign_key="spots.id")
    status: RelicStatus = RelicStatus.DEVELOPING
    initiator_id: str = Field(foreign_key="users.id")
    is_spicy: bool = Field(default=False)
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
    created_at: datetime = Field(default_factory=utcnow)


class WebPushSubscription(SQLModel, table=True):
    __tablename__ = "web_push_subscriptions"

    id: str = Field(default_factory=new_id, primary_key=True)
    user_id: str = Field(foreign_key="users.id", index=True)
    endpoint: str = Field(unique=True, index=True)
    p256dh: str
    auth: str
    created_at: datetime = Field(default_factory=utcnow)
