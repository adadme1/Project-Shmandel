# Project Shmandel

A lean, private 2-user Android + FastAPI/SQLite (+ Web PWA) app built around a three-stage shared loop: **Draft → Develop → Crystallize**.

## Overview

- **Forge (Double-Blind Resolver & Quests):** Maintain a shared catalog of spots, filter and vote independently (`YES` / `NO` / `SUPER`) without seeing each other's picks, and lock in to resolve the highest-ranked intersection into an active Quest. Supports optional **Fog of War** (hiding upcoming waypoints) and one-shot GPS check-ins verified within `< 150m` on the backend.
- **Darkroom (Double-Blind Dual-Frame Relics):** Capture a moment via Android's native `TakePicture` contract (or the Web PWA) with a caption. The first upload opens a 24-hour `DEVELOPING` window where the partner's photo and caption stay hidden (enforced on API responses and with `423 Locked` on media fetches). Once both partners upload, the Relic becomes `CRYSTALLIZED`.
- **Codex & Adaptive Glance Widget:** Browse crystallized dual-frame Relics offline via Room, explore lit Relic pins and shadowed Spot pins on a MapLibre dark vector map, and stay synced through a single 4×2 Jetpack Glance home-screen widget driven by silent data-only FCM pushes.

## Architecture

```text
Project-Shmandel/
├── backend/              # FastAPI + SQLite + local disk media + Web PWA
│   ├── app/
│   │   ├── main.py       # REST API (/api/v1) & PWA static routes (/)
│   │   ├── models.py     # SQLModel tables & enums (auto-created on startup)
│   │   ├── schemas.py    # Request/response DTOs
│   │   ├── auth.py       # 2-user static Bearer token auth
│   │   ├── fcm.py        # FCM HTTP v1 data-only push sender (dry-run when unconfigured)
│   │   └── web/          # Installable Web PWA (index.html, sw.js, manifest.webmanifest)
│   ├── tests/            # pytest suite
│   ├── Dockerfile
│   └── docker-compose.yml
├── android/              # Kotlin + Jetpack Compose Android client (com.shmandel.app)
│   └── app/src/main/java/com/shmandel/app/
│       ├── core/         # Room DB, Retrofit/OkHttp, FCM service, Theme.kt
│       ├── feature/      # darkroom/, forge/, codex/
│       └── widget/       # ShmandelWidget.kt (4x2 Glance widget)
├── SPEC.md               # Authoritative technical contract
└── AGENTS.md             # Project constraints & execution rules
```

## Tech Stack

| Layer | Technologies |
| --- | --- |
| **Backend** | Python 3.12, FastAPI, Uvicorn, SQLModel / SQLite, Pillow (`<=400x400px` thumbnails), FCM HTTP v1 (`google-auth`) |
| **Android** | Kotlin, Jetpack Compose (Material 3), Room, Retrofit + OkHttp, Coil, Jetpack Glance (`1.1.1`), FCM, `FusedLocationProviderClient`, MapLibre Android SDK |
| **Web PWA** | Vanilla HTML/JS + Service Worker served directly from FastAPI at `/` |

## Getting Started

### 1. Backend

Copy the environment template and set your two static user tokens:

```bash
cd backend
cp .env.example .env
```

Environment variables (`backend/.env`):

| Variable | Description |
| --- | --- |
| `DATABASE_URL` | SQLite URL (default: `sqlite:///./shmandel.db`) |
| `MEDIA_DIR` | Local directory for uploaded JPEGs and thumbnails (default: `./media`) |
| `U1_NAME`, `U1_TOKEN` | Display name and static Bearer token for user `u1` |
| `U2_NAME`, `U2_TOKEN` | Display name and static Bearer token for user `u2` |
| `FCM_PROJECT_ID` | Optional Firebase project ID (leaves FCM in dry-run mode if empty) |
| `FCM_SERVICE_ACCOUNT_FILE` | Optional path to Firebase service account JSON |

**Run locally:**

```bash
cd backend
python -m venv .venv
source .venv/bin/activate   # Windows: .venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8088 --reload
```

**Or run with Docker Compose:**

```bash
cd backend
docker compose up --build
```

The API is served at `http://localhost:8088/api/v1`, interactive OpenAPI docs at `http://localhost:8088/docs`, and the Web PWA at `http://localhost:8088/`.

**Run backend tests:**

```bash
cd backend
pytest
```

### 2. Android App

Requires JDK 17 and Android SDK 34 (`minSdk = 26`).

Configure the backend URL and user token via Gradle properties (e.g., in `android/gradle.properties` or `-P` flags):

- `SHMANDEL_BASE_URL` (default: `http://10.0.2.2:8088/`)
- `SHMANDEL_AUTH_TOKEN` (falls back to `USER_1_TOKEN` property/env var, or `dev-token-u1`)

Compile Kotlin sources:

```bash
cd android
./gradlew compileDebugKotlin
```

## API Summary (`/api/v1`)

All endpoints require `Authorization: Bearer <token>`. See [SPEC.md](SPEC.md) for full schemas, enums, and FCM payloads.

| Group | Endpoints |
| --- | --- |
| **Auth & Spots** | `GET /me`, `POST /fcm-token`, `GET /spots`, `POST /spots` |
| **Forge & Quests** | `POST /drafts/active`, `GET /drafts/active`, `PUT /drafts/{id}/filters`, `POST /drafts/{id}/vote`, `POST /drafts/{id}/lock`, `GET /quests/active`, `POST /quests/{id}/checkin` |
| **Darkroom & Codex** | `GET /relics`, `POST /relics/upload`, `GET /media/{filename}` |

## Glance Widget Priority States

The single 4×2 `ShmandelWidget` adapts automatically based on local Room state and silent FCM pushes:

1. **`UNEXPOSED_PENDING`** — Partner uploaded a `DEVELOPING` relic and you haven't yet; tapping deep-links straight to photo capture.
2. **`QUEST_ACTIVE`** — An active Quest is underway or your partner has locked in their draft; tapping opens Forge/Quest.
3. **`LATEST_RELIC`** — Displays the latest `CRYSTALLIZED` dual-frame relic with `<=400x400px` Coil-downsampled thumbnails; tapping opens Codex.
