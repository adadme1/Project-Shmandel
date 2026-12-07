# Project Shmandel — Agent Handoff Document

> **Purpose:** Complete, harness-agnostic technical handoff covering everything built to date, repository layout, contracts, hard constraints, build/release/deploy runbooks, workspace state, and known discrepancies.

---

## 1. Project Overview & Current Status

- **Product:** Project Shmandel is a private, two-user (`u1`, `u2`) couples/close-friends app implementing a three-stage loop — **Draft → Develop → Crystallize** (**The Forge / Tonight**, **The Darkroom**, **The Codex / Vault**) — with no public signup, OAuth, feeds, or social graph.
- **Repository:** `https://github.com/adadme1/Project-Shmandel`
- **Production Backend URL:** `https://app.yassuo.uk` (default `baseUrl` / `BASE_URL` in both Android and iOS clients), hosted via Docker Compose on VPS `ayoub-riahi` (`ssh vps`, `/opt/shmandel`).
- **Current `main` HEAD:** `v0.5.0` — Darkroom Voice Notes across backend, Android, and iOS.
- **Latest Published GitHub Release:** **`v0.5.0` (`Shmandel v0.5.0 - Darkroom Voice Notes`)** containing both `shmandel.apk` and `Shmandel.ipa`.
- **Current App Versions:**
  - **Android:** `versionCode = 8`, `versionName = "0.5.0"` (`android/app/build.gradle.kts`)
  - **iOS:** `MARKETING_VERSION = "0.5.0"`, `CURRENT_PROJECT_VERSION = "13"` (`ios/project.yml`)
- **Backend Test Status:** 21/21 passing via `backend/.venv/Scripts/pytest.exe -q`.
- **Key Companion Docs in Repo:**
  - `AGENTS.md` — hard technical constraints, build/test discipline, Android signing/release rules, VPS deployment rules.
  - `SPEC.md` — original SQLite schema, REST API contract, FCM data payloads, Android package architecture, and vertical slices (updated with Red Room & Web Push endpoints).
  - `README.md` — human-facing overview and `/releases/latest/download/{shmandel.apk,Shmandel.ipa}` download links.

---

## 2. Chronological Summary of Everything Built

1. **Slice 1 — Core Backend, Darkroom, Codex & Glance Widget (`f277134` → `dd84be5`)**
   - **Backend:** FastAPI + SQLModel + SQLite auto-created on startup (no Alembic). Tables: `users`, `spots`, `draft_sessions`, `votes`, `quests`, `relics`. Constant-time Bearer token auth (`secrets.compare_digest` in `backend/app/auth.py`). Local disk JPEG saving with EXIF transpose and `<=400x400px` thumbnail generation (`backend/app/main.py`). Double-blind `423 Locked` guard on `/api/v1/media/{filename}` and nullified partner fields while a relic is `DEVELOPING`. High-priority data-only FCM HTTP v1 sender (`backend/app/fcm.py`) with dry-run logging fallback when credentials are absent, plus Docker setup (`Dockerfile`, `docker-compose.yml`).
   - **Android (`com.shmandel.app`):** Jetpack Compose + Room offline-first DB + Retrofit/OkHttp + Coil. `ActivityResultContracts.TakePicture` capture + multipart upload, Codex list + detail dialog, Glance widget with Coil `<=400x400 INEXACT allowHardware(false)`, and `ShmandelFcmService`.

2. **Slice 2 (Forge Resolver & Quests), Slice 3 (Codex Map), & Web PWA (`2d6ef1a`)**
   - **Forge & Quests:** Blind per-user draft filters (`PUT /api/v1/drafts/{id}/filters`), private `YES | NO | SUPER` voting (`POST /api/v1/drafts/{id}/vote`), deterministic intersection ranking (`SUPER+SUPER` > `SUPER+YES` > `YES+YES` on `POST /api/v1/drafts/{id}/lock`), and `<150m` Haversine GPS quest check-ins (`POST /api/v1/quests/{id}/checkin`). When `fog_of_war` is enabled, `GET /api/v1/quests/active` hides future waypoints (`seq > current_step`) as `title="???"`, `lat=null`, `lng=null`.
   - **Android Map & Forge:** `ResolverScreen.kt`, `QuestScreen.kt` (one-shot `FusedLocationProviderClient`), and `CodexMapScreen.kt` using MapLibre (`org.maplibre.gl:android-sdk:11.5.1`) with OpenFreeMap dark vector style (`https://tiles.openfreemap.org/styles/dark`).
   - **Web PWA:** Lightweight installable PWA (`backend/app/web/index.html`, `sw.js`, `manifest.webmanifest`, `icon.svg`) served conditionally when `ENABLE_PWA=true`.

3. **iOS Native App, AVFoundation Camera, Widgets & CI Pipeline (`26352b8` → `bbad49c`)**
   - **SwiftUI App (`iOS 16.0+`, `Swift 5.9`):** Xcode project generated via XcodeGen (`ios/project.yml`). Unsigned Release `.ipa` built on GitHub Actions `macos-15` (`.github/workflows/build-ios-ipa.yml`) and committed to `ios/dist/Shmandel.ipa` for Sideloadly installation.
   - **Custom Camera (`ios/Shmandel/Features/CaptureView.swift`):** Replaced `UIImagePickerController` with `AVFoundation` (`AVCaptureSession` + `AVCapturePhotoOutput`) supporting flash cycling, front/back switching, mirrored front-camera selfies, upload downscaling (`maxDimension = 1440`), and keyboard dismissal.
   - **3 WidgetKit Widgets (`iOS 17.0` extension, `ios/ShmandelWidget/`):** `ShmandelWidget` (Pulse), `ShmandelPolaroidWidget`, and `ShmandelLockWidget`, backed by interactive `AppIntents` (`ios/Shmandel/Core/WidgetIntents.swift`: refresh, mode switching, mark-seen, relic paging, inline draft voting).
   - **3-Tier Sideloadly Storage Bridge (`ios/Shmandel/Core/WidgetShared.swift`):** Resolves Shared App Group (`group.com.shmandel.app`, parsed dynamically from `embedded.mobileprovision`) → Shared Keychain (with wildcard `*.com.shmandel.shared` resolution) → per-widget `ShmandelWidgetConfigIntent` manual server URL / Bearer token overrides (for free Apple ID sideloads without App Groups).
   - **Offline & Background:** JSON `OfflineCache` (`ShmandelStore.swift`), `BGAppRefreshTask` (`com.shmandel.app.refresh` every 15 min in `ShmandelApp.swift`), and rich local `UNUserNotificationCenter` alerts (`NotificationManager.swift`).

4. **Local Admin Panel & Public API Lockdown (`72f72ae`)**
   - **Local Admin (`backend/app/admin.py`, `backend/app/web/admin.html`):** Runs as a separate `admin` container (`uvicorn app.admin:app`, port `8001` mapped to `8089`). Provides full CRUD across Relics, Spots, Quests, Drafts & Votes, Users & Tokens, Media Files (shows orphan vs. in-use status), and a Raw SQL console.
   - **Cloudflare Middleware Guard:** `admin.py` rejects requests carrying Cloudflare proxy headers (`cf-connecting-ip`, `cf-ray`, `cf-visitor`) with `403` unless verified via a valid Cloudflare Access RS256 JWT (`CF_ACCESS_TEAM_DOMAIN` + `CF_ACCESS_AUD` JWKS verification).
   - **Public API Hardening (`backend/app/main.py`):** `ENABLE_PWA=false` and `ENABLE_DOCS=false` by default (disables `/`, `/docs`, `/redoc`, `/openapi.json`), plus response headers `X-Robots-Tag: noindex, nofollow` and `X-Content-Type-Options: nosniff`.

5. **Android Widgets, Notifications, Deep Links, Release Signing & Auto-Updater (`435a8b5` → `0636489`, `v0.2.0`)**
   - **3 Glance Widgets (`android/.../widget/`):** `ShmandelWidget` (Pulse), `ShmandelPolaroidWidget`, and `ShmandelLockWidget` sharing `ShmandelWidgetState.kt` with unseen-first priority ordering (`UNEXPOSED_PENDING`, `UNSEEN_RELIC`, `PARTNER_LOCKED`, `UNSEEN_QUEST`, `UNSEEN_DRAFT`, `QUEST_ACTIVE`, `DRAFT_ACTIVE`, `LATEST_RELIC`, `EMPTY`).
   - **Notifications & Workers:** `ShmandelNotifications.kt` (`shmandel_darkroom`, `shmandel_forge`, `shmandel_spicy` channels), `DarkroomExpiryWorker.kt` (schedules 2h pre-expiry reminder), and `BackgroundSyncWorker.kt` (WorkManager 15-min periodic sync).
   - **Runtime Config & Deep Links:** `ShmandelConfig.kt` + `SettingsDialog.kt` + dynamic OkHttp host-rewriting interceptor in `ShmandelApp.kt` (rewrites scheme/host/port to `ShmandelConfig.baseUrl` at request time). Supports `shmandel://capture`, `shmandel://forge`, and `shmandel://codex` (`MainActivity.kt`).
   - **Release Signing & 1-Tap Auto-Updater:** Persistent `android/shmandel-release.jks` configured via `android/local.properties`. `AppUpdater.kt` checks GitHub `/releases/latest` for `shmandel.apk` using a standalone `OkHttpClient`, verifies SHA-256 checksum, downloads to cache, and triggers `FileProvider` install (`REQUEST_INSTALL_PACKAGES`).

6. **Map Place Search & Google Maps Import (`a0ba795`, `v0.2.1`)**
   - **Android (`SpotLocationHelper.kt`, `CodexMapScreen.kt`) & iOS (`CodexMapView.swift`):** Three spot-pinning modes (`Map Pin`, `My GPS`, `Maps Link`), place text search (MapKit on iOS), raw coordinate parsing (`lat, lng`), and Google Maps link resolution (`maps.app.goo.gl`, `goo.gl/maps`, `google.com/maps`, `g.co/kgs`) with redirect following and `consent.google.*` `continue=` unwrapping.
   - **Android Share Target:** `MainActivity.kt` handles `ACTION_SEND` (`text/plain`), switches to the Places map tab, and pre-fills the shared Maps text/URL (`incomingMapQuery`).

7. **Red Room Spicy Mode, Barbed Briar Vines & Plan B Web Push (`b6d1236`, `b5656c1`, `ed25f37`, `v0.3.0` & `v0.3.2`)**
   - **Spicy Relics Backend:** Startup SQLite migration `_migrate_relics_table` in `backend/app/db.py` idempotently adds `is_spicy`, `u1_blur_thumb`, and `u2_blur_thumb` to `relics`. Room DB bumped to `version = 3` (`AppDatabase.kt`, `fallbackToDestructiveMigration()`).
   - **Blur & Privacy Guarantees:** When `is_spicy=true` (or replying to a spicy developing relic), backend generates `*_blur.jpg` (`_save_blur_thumb_from_image`: 22×22 downscale → upscale → Gaussian blur radius 18 → blended with dark crimson `(28, 6, 13)`), strips GPS (`lat=null, lng=null`), and retroactively blurs an initiator's non-spicy photo if the responder upgrades the relic to spicy.
   - **Client Privacy & Sensory Feedback:**
     - Android sets `WindowManager.LayoutParams.FLAG_SECURE` when viewing or capturing spicy relics (`MainActivity.kt`).
     - iOS shows a privacy veil when `scenePhase != .active` while viewing or capturing spicy relics (`ShmandelApp.swift`).
     - Widgets on both platforms strictly load ONLY `*_blur.jpg` (never clear thumbs) for spicy relics.
     - Hold-to-reveal gesture with pulsing heartbeat haptics (`RedRoomHaptics.kt` / `RedRoomHaptics.swift`), obsidian-crimson barbed briar vines (`RedRoomDesign.kt` / `RedRoomDesign.swift`), custom iOS `redroom_pulse.wav` alert sound, and ambient `RedRoomBackdrop` whenever an unexposed incoming spicy relic awaits.
   - **Plan B Web Push (`backend/app/webpush.py`, `web_push_subscriptions`, `sw.js`):** Pure-Python RFC 8291 (`aes128gcm`) + RFC 8292 (VAPID `ES256`, subject `mailto:alerts@shmandel.app` fixed for Apple Push compatibility in `v0.3.2`) with auto-persisted `vapid_keys.json`, spicy multi-pulse bursts (`burst_delays=(2.2, 4.4)`), automatic cleanup on `404`/`410`, and optional `NTFY_URL_U1`/`NTFY_URL_U2` fallback.

8. **Swipeable Relic Card Deck (`9b59ae0`, `v0.3.1`)**
   - Added `RelicCardDeck.kt` (Android) and `RelicCardDeck.swift` (iOS) replacing side-by-side photo rows with interactive stacked swipe-to-flip dual-photo decks, dynamic aspect-ratio caching (`RelicAspectRatioCache`), full-resolution image URLs, active-card caption display, and Red Room hold-to-reveal overlay.

9. **Velvet Rouge Aesthetic Redesign (`6de753c` PR #4 & `95d9213`, `v0.4.2`)**
   - Unified **Velvet Rouge** romantic boudoir redesign across iOS (`bb7b494`, `0fa3536`, PR #4) and Android (`95d9213`) including all 3 widgets on each platform:
     - **Palette:** Velvet Mulberry `#1A0812` background; `#270D1B` / `#311223` / `#391529` surfaces; `#C8144E` crimson-rose accent; `#F6C6B8` champagne rose hairlines; `#FFF2F5` blush satin polaroid paper; Red Room `#18030A` obsidian surface and `#D40F3A` forbidden scarlet accent.
     - **Typography & Motifs:** Editorial serif/italic headers, handwritten serif captions, wax-seal medallions, sculpted crimson heart launcher icons (`ic_launcher_velvet.xml` on Android; CI Python-generated 1024×1024 `AppIcon.png` on iOS), and a floating `Vault` / `Tonight` dock with a raised capture button.

10. **Darkroom Voice Notes (`v0.5.0`)**
    - **Backend (`backend/app/`):** Added `u1_audio`, `u1_audio_duration_ms`, `u2_audio`, `u2_audio_duration_ms` to `Relic` with idempotent SQLite migration (`db.py`), optional `audio` (M4A/AAC/MP3/OGG/WAV/WEBM, <= 5 MB) + `audio_duration_ms` (0..60000) on `POST /api/v1/relics/upload`, double-blind masking in `GET /api/v1/relics`, `423 Locked` + MIME-type streaming in `GET /api/v1/media/{filename}`, and orphan/delete cleanup in `admin.py`.
    - **Android (`VoiceNoteHelper.kt`, `CaptureScreen.kt`, `RelicCardDeck.kt`, `RelicDetailDialog.kt`, `AppDatabase.kt` v4):** Native `MediaRecorder` (M4A/AAC, <= 60s) + `MediaPlayer` with authenticated OkHttp disk caching, `RECORD_AUDIO` permission, and Red Room hold-to-reveal lock on voice note playback.
    - **iOS (`VoiceNoteAudio.swift`, `CaptureView.swift`, `RelicCardDeck.swift`, `CodexView.swift`):** Native `AVAudioRecorder` (M4A/AAC, <= 60s) + `AVAudioPlayer` with `Caches/voice_cache/`, `NSMicrophoneUsageDescription`, and Red Room hold-to-reveal lock on voice note playback.

---

## 3. Architecture & File Map

```text
Project-Shmandel/
├── AGENTS.md                         # Engineering constraints, build discipline, signing & VPS deploy rules
├── SPEC.md                           # Base API/schema contract (plus Red Room & Web Push additions)
├── README.md                         # Product summary + direct latest release APK/IPA links
├── HANDOFF.md                        # This handoff document
├── .github/workflows/
│   └── build-ios-ipa.yml             # macOS-15 CI: generates AppIcon, runs xcodegen, builds unsigned Shmandel.ipa
│
├── backend/
│   ├── Dockerfile                    # python:3.12-slim, uvicorn app.main:app on :8000
│   ├── docker-compose.yml            # Services: api (8088:8000) & admin (8089:8001), mounts ./data & ./media
│   ├── requirements.txt              # FastAPI, Uvicorn, SQLModel, Pillow, httpx, google-auth, cryptography, pytest
│   ├── .env.example                  # Env template (production .env is local-only / gitignored)
│   ├── pytest.ini
│   ├── app/
│   │   ├── main.py                   # Public REST API (/api/v1/*), media processing, 423 guard, optional PWA
│   │   ├── admin.py                  # Local Admin API (/admin/api/*) + Cloudflare Access JWT guard
│   │   ├── auth.py                   # Bearer auth (secrets.compare_digest) + DB session dependency
│   │   ├── config.py                 # Env-driven immutable Settings dataclass
│   │   ├── db.py                     # SQLite engine, auto-create tables, idempotent spicy migration, u1/u2 seeding
│   │   ├── models.py                 # SQLModel tables & enums
│   │   ├── schemas.py                # Pydantic DTOs & double-blind/fog-of-war serializers
│   │   ├── fcm.py                    # FCM HTTP v1 data-only sender (dry-run when unconfigured)
│   │   ├── webpush.py                # Pure-Python RFC 8291/8292 Web Push + spicy burst + ntfy fallback
│   │   └── web/
│   │       ├── index.html            # Lightweight mobile Web PWA (older terracotta palette)
│   │       ├── sw.js                 # Service worker: shell cache + push handler + notification click
│   │       ├── manifest.webmanifest  # PWA manifest
│   │       ├── icon.svg              # PWA vector icon
│   │       └── admin.html            # Single-page Local Admin UI
│   └── tests/
│       ├── test_slice1.py            # Auth, spots CRUD, double-blind 423, crystallize, FCM dry-run, PWA
│       ├── test_slice2.py            # Draft ranking, FCM, Fog-of-War, <150m Haversine check-in
│       ├── test_admin_and_lockdown.py# Public lockdown, CF header block & JWT verification, admin CRUD/SQL
│       └── test_spicy_and_webpush.py # Spicy blur, GPS strip, retroactive blur, migration, RFC 8291/8292, 410 cleanup
│
├── android/
│   ├── build.gradle.kts / settings.gradle.kts / gradle.properties
│   └── app/
│       ├── build.gradle.kts          # compileSdk/targetSdk 34, minSdk 26, versionCode 7, versionName "0.4.2", signing config
│       └── src/main/
│           ├── AndroidManifest.xml   # Permissions, FileProvider, FCM service, 3 AppWidget receivers, deep links + ACTION_SEND
│           ├── java/com/shmandel/app/
│           │   ├── ShmandelApp.kt    # Application: Room, dynamic baseUrl OkHttp interceptor, AuthInterceptor, Coil, bg sync
│           │   ├── MainActivity.kt   # Root Compose UI, Vault/Tonight dock, FLAG_SECURE, deep links, AutoUpdater prompt
│           │   ├── core/db/          # AppDatabase (v3), Daos, SpotEntity, QuestEntity, RelicEntity
│           │   ├── core/network/     # ApiService, AuthInterceptor, Dtos, ShmandelConfig, ShmandelRepository
│           │   ├── core/fcm/         # ShmandelFcmService, ShmandelNotifications, BackgroundSyncWorker, DarkroomExpiryWorker, RedRoomHaptics
│           │   ├── core/theme/       # Theme.kt (Velvet Rouge palette + icons/cards), RedRoomDesign.kt (briar vines/silk veil)
│           │   ├── core/update/      # AppUpdater.kt (GitHub latest release check, SHA-256 verify, APK install)
│           │   ├── feature/codex/    # CodexListScreen, CodexMapScreen (MapLibre), RelicCardDeck, RelicDetailDialog, SpotLocationHelper
│           │   ├── feature/darkroom/ # CaptureScreen (TakePicture), CaptureHelpers, DevelopingCard
│           │   ├── feature/forge/    # ResolverScreen, QuestScreen (FusedLocation check-in)
│           │   ├── feature/settings/ # SettingsDialog
│           │   └── widget/           # ShmandelWidget, ShmandelPolaroidWidget, ShmandelLockWidget, WidgetState/Actions/Components
│           └── res/                  # Velvet launcher icon, widget drawables/XML info, FileProvider paths, strings/themes
│
└── ios/
    ├── project.yml                   # XcodeGen spec: Shmandel (iOS 16.0) + ShmandelWidgetExtension (iOS 17.0), v0.4.2 (12)
    ├── dist/Shmandel.ipa             # Latest packaged unsigned IPA committed in repo
    ├── Shmandel/
    │   ├── ShmandelApp.swift         # App lifecycle, BGAppRefreshTask, privacy veil, RootView dock
    │   ├── Shmandel.entitlements     # group.com.shmandel.app
    │   ├── Resources/redroom_pulse.wav
    │   ├── Assets.xcassets/          # AppIcon + bg_candlelight / bg_redroom / redroom_seal_bg
    │   ├── Core/                     # ApiClient, Models, ShmandelStore, NotificationManager, Theme, RedRoomDesign, RedRoomHaptics, WidgetShared, WidgetIntents
    │   └── Features/                 # CaptureView (AVFoundation), CodexView, CodexMapView (MapKit), ForgeView, RelicCardDeck
    └── ShmandelWidget/
        ├── ShmandelWidgetBundle.swift# Registers ShmandelWidget, ShmandelPolaroidWidget, ShmandelLockWidget
        ├── ShmandelWidget.swift
        ├── ShmandelPolaroidWidget.swift
        ├── ShmandelLockWidget.swift
        └── ShmandelWidgetExtension.entitlements
```

---

## 4. Database, API, Push & Deep-Link Contracts

### SQLite Schema (`backend/app/models.py`)

- **Enums:**
  - `EnvironmentType`: `INDOOR | OUTDOOR | HYBRID`
  - `DraftStatus`: `DRAFTING | LOCKED_ONE | MATCHED | CANCELLED`
  - `VoteType`: `YES | NO | SUPER`
  - `QuestStatus`: `ACTIVE | COMPLETED`
  - `RelicStatus`: `DEVELOPING | CRYSTALLIZED | EXPIRED`
- **Tables:**
  - `users`: `id` (`"u1"`/`"u2"`), `name`, `token` (unique), `fcm_token` (nullable)
  - `web_push_subscriptions`: `id`, `user_id`, `endpoint` (unique), `p256dh`, `auth`, `created_at`
  - `spots`: `id`, `title`, `category`, `environment`, `budget` (1..4), `vibe`, `lat`, `lng`, `created_by`, `created_at`
  - `draft_sessions`: `id`, `status`, `fog_of_war`, `filters_u1_json`, `filters_u2_json`, `u1_locked`, `u2_locked`, `matched_spot_id`, `created_at`
  - `votes`: `id`, `session_id`, `user_id`, `spot_id`, `vote` (`UNIQUE(session_id, user_id, spot_id)`)
  - `quests`: `id`, `session_id`, `spot_id`, `title`, `status`, `fog_of_war`, `waypoints_json`, `current_step`, `created_at`, `completed_at`
  - `relics`: `id`, `quest_id`, `spot_id`, `status`, `initiator_id`, `is_spicy`, `u1_photo`, `u1_thumb`, `u1_blur_thumb`, `u1_caption`, `u2_photo`, `u2_thumb`, `u2_blur_thumb`, `u2_caption`, `lat`, `lng`, `expires_at`, `crystallized_at`, `created_at`

### Public REST Endpoints (`/api/v1`, `Authorization: Bearer <token>`)

| Area | Endpoint | Purpose |
|---|---|---|
| Auth & Push | `GET /me`, `POST /fcm-token` | Verify identity (`u1`/`u2`), store FCM token |
| Web Push | `GET /web-push/vapid-public-key`, `POST /web-push/subscribe`, `DELETE /web-push/subscribe`, `POST /web-push/test` | Manage VAPID subscriptions and test normal/spicy buzz |
| Spots | `GET /spots`, `POST /spots` | List and create saved places |
| Forge & Quests | `POST /drafts/active`, `GET /drafts/active`, `PUT /drafts/{id}/filters`, `POST /drafts/{id}/vote`, `POST /drafts/{id}/lock`, `GET /quests/active`, `POST /quests/{id}/checkin` | Double-blind filtering/voting, intersection matching, `<150m` GPS check-in |
| Darkroom & Codex | `GET /relics`, `POST /relics/upload`, `GET /media/{filename}` | List relics (masked if `DEVELOPING`), upload multipart JPEG + spicy blur + 24h window, stream JPEG (`423` if partner unexposed) |

### Local Admin Endpoints (`/admin/api`, no Bearer auth; LAN/CF-Access-gated)

- `GET /admin/api/overview` (full DB dump + media inventory)
- `PUT /admin/api/users/{user_id}`
- `POST/PUT/DELETE /admin/api/spots...`
- `POST /admin/api/relics/upload`, `PUT/DELETE /admin/api/relics/{relic_id}`
- `POST/PUT/DELETE /admin/api/quests...`
- `DELETE /admin/api/drafts/{draft_id}`, `DELETE /admin/api/votes/{vote_id}`
- `GET/DELETE /admin/api/media/{filename}`
- `POST /admin/api/sql`

### Environment Variables (`backend/app/config.py`)

- Core: `DATABASE_URL`, `MEDIA_DIR`
- Users: `U1_NAME`, `U1_TOKEN` (or `USER_1_TOKEN`), `U2_NAME`, `U2_TOKEN` (or `USER_2_TOKEN`)
- Lockdown & Access: `ENABLE_PWA` (`false` default), `ENABLE_DOCS` (`false` default), `CF_ACCESS_TEAM_DOMAIN`, `CF_ACCESS_AUD`
- Push: `FCM_PROJECT_ID`, `FCM_SERVICE_ACCOUNT_FILE`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` (default `mailto:alerts@shmandel.app`), `VAPID_KEYS_FILE`, `NTFY_URL_U1`, `NTFY_URL_U2`

### FCM Data-Only Payloads (`android.priority = "high"`, no `notification` key)

| `type` | Keys | Effect |
|---|---|---|
| `RELIC_UNEXPOSED` | `type`, `relic_id`, `initiator_name`, `expires_at`, `is_spicy` (`"true"`/`"false"`) | Upserts `DEVELOPING` relic in Room, schedules 2h expiry reminder, shows notification, refreshes widgets |
| `RELIC_CRYSTALLIZED` | `type`, `relic_id`, `thumb_u1`, `thumb_u2`, `is_spicy`, `blur_u1`, `blur_u2` | Syncs relics to Room, cancels expiry reminder, notifies partner (skipping self-crystallizer), refreshes widgets |
| `DRAFT_PARTNER_LOCKED` | `type`, `draft_id`, `partner_name` | Prompts caller to lock votes and updates widgets |
| `QUEST_MATCHED` | `type`, `quest_id`, `title` | Clears partner lock prompt, syncs active quest, notifies non-locking partner, updates widgets |

### Deep Links & Intents

- `shmandel://capture?relic_id=...&quest_id=...&source=...` (opens Darkroom capture screen)
- `shmandel://forge` (opens Tonight / Forge tab)
- `shmandel://codex?relic_id=...` (opens Vault / Codex tab, optionally opens Relic detail)
- Android `ACTION_SEND` (`text/plain`): imports shared Google Maps link / place text directly into the Places map creation flow.

---

## 5. Hard Technical Constraints (`AGENTS.md` Summary)

- **Auth:** Strictly 2 pre-seeded users (`u1`, `u2`) from env config with static Bearer tokens; never add signup, OAuth, or password reset.
- **Backend Stack:** FastAPI + SQLite (SQLModel/SQLAlchemy auto-create + lightweight idempotent `PRAGMA table_info` migrations only — **NO Alembic**), local disk media, FCM HTTP v1 / Web Push. **NO WebSockets.**
- **Double-Blind Invariant:** Never expose partner votes/filters before both users lock in, and never serve partner's unexposed photo, thumb, blur_thumb, or caption while a relic is `DEVELOPING`.
- **Android Capture & Location:** Use `ActivityResultContracts.TakePicture` only (**NO CameraX, NO audio recording**). Use one-shot `FusedLocationProviderClient` check-in (**NO `GeofencingClient`**).
- **Android Glance Widgets:** Coil bitmaps MUST use `.size(400, 400).precision(Precision.INEXACT).allowHardware(false)` to stay under Android's 1MB `RemoteViews` binder limit.
- **Silent FCM:** Send `data`-only payloads (no `notification` block) so `ShmandelFcmService.onMessageReceived` runs in the background.
- **Build & Test Discipline:** Batch edits per slice; run `./gradlew compileDebugKotlin` max once per slice; never run full APK builds mid-task; run backend `pytest` max once per slice.
- **Keystore & VPS Rules:** Never commit `.jks` or `local.properties` and never rotate `android/shmandel-release.jks`. Never spawn remote agents on the weak VPS (`ayoub-riahi`).

---

## 6. Build, Test, Release & VPS Deployment Runbooks

### Run Backend Tests (Windows)
> Note: Global Python does not have dependencies installed; use the backend virtualenv.
```powershell
cd C:\Users\Ayoub\Project-Shmandel\backend
.\.venv\Scripts\pytest.exe -q
```

### Android Compile Check & Signed Release APK
1. Compile check (after batching edits):
   ```powershell
   cd C:\Users\Ayoub\Project-Shmandel\android
   .\gradlew.bat compileDebugKotlin
   ```
2. Shipping an Android release:
   - Bump `versionCode` and `versionName` in `android/app/build.gradle.kts`.
   - Build signed release APK:
     ```powershell
     cd C:\Users\Ayoub\Project-Shmandel\android
     .\gradlew.bat assembleRelease
     ```
   - Verify signing certificate before publishing:
     ```powershell
     keytool -printcert -jarfile app\build\outputs\apk\release\app-release.apk
     ```

### Build iOS Unsigned `.ipa` (GitHub Actions)
1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/project.yml`.
2. Push changes under `ios/**` (without `[skip ci]`) or trigger `.github/workflows/build-ios-ipa.yml` via `workflow_dispatch`.
3. Download the `Shmandel-ipa` artifact and store it at `ios/dist/Shmandel.ipa`.

### Publish a GitHub Release
- Tag the release `v<versionName>` and attach **BOTH**:
  - `shmandel.apk` (renamed from `android/app/build.gradle.kts` release output `app-release.apk`)
  - `Shmandel.ipa` (from `ios/dist/Shmandel.ipa`)
- Both files are required so `README.md` `/releases/latest/download/...` badges and Android's in-app `AppUpdater` continue working.

### Deploy Backend to VPS (`ssh vps` → `/opt/shmandel`)
Always deploy directly from Windows (never spawn remote agents on `ayoub-riahi`):
1. Back up `/opt/shmandel/data/shmandel.db` into `/opt/shmandel/backups/` on the VPS.
2. Sync **only** `backend/requirements.txt` and `backend/app/` to `/opt/shmandel/` — **never overwrite** VPS `/opt/shmandel/docker-compose.yml`, `.env`, `data/`, or `media/`.
3. Rebuild and restart on VPS:
   ```bash
   cd /opt/shmandel && docker compose up -d --build
   ```

---

## 7. Current Workspace State, Worktrees & Known Discrepancies

### Active Git Worktrees & Branches on This Machine
- `C:\Users\Ayoub\Project-Shmandel` → `main` at `95d9213` (current production Velvet Rouge codebase)
- `C:\Users\Ayoub\Project-Shmandel-ios-velvet-rouge` → `feat/ios-redesign-velvet-rouge` (`0fa3536`, already merged into `main` via PR #4; safe to prune if desired)
- `C:\Users\Ayoub\Project-Shmandel-ios-bauhaus` → `feat/ios-redesign-bauhaus-press` (`1de90a4`, unmerged experimental iOS "Bauhaus Press & Safelight" v0.5.0 redesign)
- `C:\Users\Ayoub\Project-Shmandel-ios-redesign` → `feat/ios-redesign-ui-ux-pro-max` (`d529259`, unmerged experimental iOS "Noir Atelier" v0.4.0 redesign)
- `docs/add-spec-and-agent-rules` → historical merged Slice 1 branch

### Local Gitignored Files Present (Do Not Delete, Commit, or Rotate)
- `android/shmandel-release.jks`
- `android/local.properties`
- `android/app/google-services.json`
- `backend/.env`
- Built artifacts present locally: `android/app/build/outputs/apk/release/app-release.apk` and `ios/dist/Shmandel.ipa`

### Known Code / Doc Discrepancies to Watch Out For
1. **Android Keystore Property Name Mismatch:** `AGENTS.md` refers to `SHMANDEL_KEYSTORE_ALIAS`, whereas `android/app/build.gradle.kts` (line 40) actually reads `SHMANDEL_KEY_ALIAS` (keep `SHMANDEL_KEY_ALIAS` in `local.properties`).
2. **FCM Offline Fallback Key Mismatch for Spicy Blur:** In `RELIC_CRYSTALLIZED`, `backend/app/main.py` (lines 672–673) and `SPEC.md` send `"blur_u1"` / `"blur_u2"`, whereas `android/.../ShmandelFcmService.kt` (lines 112–113) reads `data["blur_thumb_u1"]` / `data["blur_thumb_u2"]` in its offline fallback branch (only triggers if `syncRelics()` times out during FCM delivery; normal sync pulls the full `RelicDTO`).
3. **`SPEC.md` vs. Current Implementation:** `SPEC.md` still describes a single Android widget and does not document the iOS app, the 3 widgets per platform, the Local Admin service (`backend/app/admin.py`), map place search / Google Maps link import, `RelicCardDeck`, or the Velvet Rouge redesign. Follow `SPEC.md` for API/schema/double-blind invariants, and check the actual source files (and this `HANDOFF.md`) for UI/feature behavior.
4. **Local Tags Behind Remote Releases:** GitHub Releases includes `v0.4.2` (`Latest`), while local git tags only show up to `v0.3.2` (`git fetch --tags` will sync remote tags).
5. **Web PWA Palette & Default Flag:** `backend/app/web/index.html` still uses the older terracotta/dark theme (`#0C080A` / `#E07A5F`) rather than Velvet Rouge, and `ENABLE_PWA` defaults to `false` in `backend/app/config.py` (must be `true` in VPS `.env` if the Web PWA / Safari Home Screen Web Push is active).
6. **Stray Tracked Log File:** `android/.kotlin/errors/errors-1796561032494.log` is currently tracked in git (from commit `3e0c26e`); harmless, can be `git rm`ed during cleanup.
