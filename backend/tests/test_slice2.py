from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


class FakeFcm:
    def __init__(self) -> None:
        self.sent: list[tuple[str | None, dict[str, str | None]]] = []

    def send_data(self, fcm_token: str | None, data: dict[str, str | None]) -> bool:
        self.sent.append((fcm_token, dict(data)))
        return True


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def ctx(tmp_path: Path):
    settings = Settings(
        database_url=f"sqlite:///{tmp_path / 'slice2.db'}",
        media_dir=tmp_path / "media",
        u1_name="Alice",
        u1_token="tok-u1",
        u2_name="Bob",
        u2_token="tok-u2",
        fcm_project_id=None,
        fcm_service_account_file=None,
    )
    fcm = FakeFcm()
    app = create_app(settings=settings, fcm_sender=fcm)
    with TestClient(app) as client:
        client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u1"}, headers=_auth("tok-u1"))
        client.post("/api/v1/fcm-token", json={"fcm_token": "fcm-u2"}, headers=_auth("tok-u2"))
        yield client, fcm


def _seed_spots(client: TestClient) -> list[dict]:
    spots = [
        {
            "title": "Rooftop Vinyl Bar",
            "category": "bar",
            "environment": "OUTDOOR",
            "budget": 3,
            "vibe": "chill",
            "lat": 37.7750,
            "lng": -122.4194,
        },
        {
            "title": "Hidden Ramen Den",
            "category": "food",
            "environment": "INDOOR",
            "budget": 2,
            "vibe": "cozy",
            "lat": 37.7760,
            "lng": -122.4180,
        },
        {
            "title": "Far Cliffs",
            "category": "viewpoint",
            "environment": "OUTDOOR",
            "budget": 1,
            "vibe": "wild",
            "lat": 38.5000,
            "lng": -122.4194,
        },
    ]
    return [client.post("/api/v1/spots", json=s, headers=_auth("tok-u1")).json() for s in spots]


def test_double_blind_draft_ranking_and_fcm(ctx):
    client, fcm = ctx
    spots = _seed_spots(client)
    s0, s1, _ = spots

    # No active draft initially
    assert client.get("/api/v1/drafts/active", headers=_auth("tok-u1")).json() is None

    # Start draft
    d = client.post("/api/v1/drafts/active", json={"fog_of_war": False}, headers=_auth("tok-u1")).json()
    draft_id = d["id"]
    assert d["status"] == "DRAFTING"
    assert len(d["candidates"]) == 3

    # u1 applies strict filter; u2 still sees all 3 (double-blind: u1's filters not leaked)
    flt = client.put(
        f"/api/v1/drafts/{draft_id}/filters",
        json={
            "max_budget": 2,
            "max_radius_km": 5.0,
            "origin_lat": 37.7750,
            "origin_lng": -122.4194,
            "environment": "INDOOR",
            "vibe": "cozy",
        },
        headers=_auth("tok-u1"),
    )
    assert flt.status_code == 200
    assert [c["id"] for c in flt.json()["candidates"]] == [s1["id"]]

    u2_draft = client.get("/api/v1/drafts/active", headers=_auth("tok-u2")).json()
    assert len(u2_draft["candidates"]) == 3
    assert u2_draft["partner_locked"] is False

    # Votes: s0 gets YES+YES (rank 1), s1 gets SUPER+YES (rank 2) -> s1 must win
    assert client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s0["id"], "vote": "YES"}, headers=_auth("tok-u1")).json() == {"ok": True}
    assert client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s1["id"], "vote": "SUPER"}, headers=_auth("tok-u1")).json() == {"ok": True}
    assert client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s0["id"], "vote": "YES"}, headers=_auth("tok-u2")).json() == {"ok": True}
    assert client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s1["id"], "vote": "YES"}, headers=_auth("tok-u2")).json() == {"ok": True}

    # u1 locks -> LOCKED_ONE + FCM DRAFT_PARTNER_LOCKED to u2
    l1 = client.post(f"/api/v1/drafts/{draft_id}/lock", headers=_auth("tok-u1")).json()
    assert l1 == {"status": "LOCKED_ONE", "quest": None}
    assert len(fcm.sent) == 1
    assert fcm.sent[0][0] == "fcm-u2"
    assert fcm.sent[0][1]["type"] == "DRAFT_PARTNER_LOCKED"

    # u2 locks -> MATCHED + Quest on s1 + FCM QUEST_MATCHED to both
    l2 = client.post(f"/api/v1/drafts/{draft_id}/lock", headers=_auth("tok-u2")).json()
    assert l2["status"] == "MATCHED"
    assert l2["quest"]["spot_id"] == s1["id"]
    assert l2["quest"]["title"] == "Hidden Ramen Den"
    matched_targets = {tok for tok, data in fcm.sent[1:] if data["type"] == "QUEST_MATCHED"}
    assert matched_targets == {"fcm-u1", "fcm-u2"}


def test_fog_of_war_and_haversine_checkin(ctx):
    client, _ = ctx
    spots = _seed_spots(client)
    s0 = spots[0]

    d = client.post("/api/v1/drafts/active", json={"fog_of_war": True}, headers=_auth("tok-u1")).json()
    draft_id = d["id"]
    client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s0["id"], "vote": "SUPER"}, headers=_auth("tok-u1"))
    client.post(f"/api/v1/drafts/{draft_id}/vote", json={"spot_id": s0["id"], "vote": "SUPER"}, headers=_auth("tok-u2"))
    client.post(f"/api/v1/drafts/{draft_id}/lock", headers=_auth("tok-u1"))
    client.post(f"/api/v1/drafts/{draft_id}/lock", headers=_auth("tok-u2"))

    quest = client.get("/api/v1/quests/active", headers=_auth("tok-u1")).json()
    assert quest is not None
    assert quest["fog_of_war"] is True
    assert quest["current_step"] == 0
    assert len(quest["waypoints"]) == 2
    assert quest["waypoints"][0]["title"] == s0["title"]
    assert quest["waypoints"][1]["title"] == "???"
    assert quest["waypoints"][1]["lat"] is None
    assert quest["waypoints"][1]["lng"] is None

    # Too far (>150m) -> 400
    far = client.post(
        f"/api/v1/quests/{quest['id']}/checkin",
        json={"lat": s0["lat"] + 0.01, "lng": s0["lng"]},
        headers=_auth("tok-u1"),
    )
    assert far.status_code == 400

    # Within 150m -> advances to step 1 and reveals waypoint 1
    step1 = client.post(
        f"/api/v1/quests/{quest['id']}/checkin",
        json={"lat": s0["lat"] + 0.0005, "lng": s0["lng"]},
        headers=_auth("tok-u1"),
    )
    assert step1.status_code == 200
    q1 = step1.json()
    assert q1["current_step"] == 1
    assert q1["status"] == "ACTIVE"
    assert q1["waypoints"][1]["title"] != "???"
    assert q1["waypoints"][1]["lat"] == s0["lat"]

    # Final check-in -> COMPLETED
    done = client.post(
        f"/api/v1/quests/{quest['id']}/checkin",
        json={"lat": s0["lat"], "lng": s0["lng"]},
        headers=_auth("tok-u2"),
    )
    assert done.status_code == 200
    assert done.json()["status"] == "COMPLETED"
    assert client.get("/api/v1/quests/active", headers=_auth("tok-u1")).json() is None
