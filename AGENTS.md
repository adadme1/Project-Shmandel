# AGENTS.md — Execution Rules

## Contract & Scope
- Read `SPEC.md` first. Never invent endpoints, JSON keys, Room columns, or enum values.
- Optimize for minimal code, low complexity, and zero unnecessary abstractions.
- Keep all responses ultra-terse (bullet points, zero fluff, no narration).

## Build & Token Discipline
- Batch all file edits for a vertical slice before running any compiler or test command.
- Run `./gradlew compileDebugKotlin` **max ONCE per slice** (after all Kotlin/XML/Gradle edits).
- Never run full APK builds (`assembleDebug`, `assembleRelease`, `bundleRelease`, `installDebug`) mid-task.
- Run backend `pytest` **max ONCE per slice** after all Python edits.

## Hard Technical Constraints
- **Auth:** 2 pre-seeded users from env config with static Bearer tokens. No signup, OAuth, or password reset.
- **Backend:** FastAPI + SQLite (SQLModel/SQLAlchemy, auto-create tables on startup, no Alembic) + local disk media + FCM HTTP v1 data pushes. **NO WebSockets.**
- **Media Capture:** Native `ActivityResultContracts.TakePicture` only. **NO CameraX.** Optional Darkroom voice notes (M4A/AAC, <= 60s) are permitted via native platform audio APIs.
- **Location:** One-shot `FusedLocationProviderClient` check-in button verified `< 150m` on backend. **NO `GeofencingClient`.**
- **Glance Widget (4x2):** Single adaptive widget. Coil bitmaps MUST use `.size(400, 400).precision(Precision.INEXACT).allowHardware(false)` to stay under Android's 1MB `RemoteViews` binder cap.
- **Silent FCM:** Send `data`-only payloads (no `notification` block) so `onMessageReceived` runs in background.
- **Theme:** All colors in one semantic `Theme.kt` (neutral dark bg/surface + one `Accent` token). No custom font downloads.
- **Double-Blind:** Never return partner votes/filters before both lock in, or partner's unexposed photo/caption while `DEVELOPING`.

## Android Release Signing & Updates
- Always sign Android release APKs with the persistent keystore `android/shmandel-release.jks` configured in `android/local.properties` (`SHMANDEL_KEYSTORE_FILE`, `SHMANDEL_KEYSTORE_PASSWORD`, `SHMANDEL_KEYSTORE_ALIAS`, `SHMANDEL_KEY_PASSWORD`). Never commit `.jks` or `local.properties`, and never rotate the keystore (rotating breaks in-place updates on installed devices).
- When shipping an Android update: bump `versionCode` and `versionName` in `android/app/build.gradle.kts`, run `.\gradlew.bat assembleRelease` (verify signing certificate via `keytool -printcert -jarfile`), and publish a GitHub Release tagged `v<versionName>` with BOTH `shmandel.apk` (renamed from `app-release.apk`) and `Shmandel.ipa` (from `ios/dist/Shmandel.ipa`) so `README.md` `/releases/latest/download/...` links and the in-app `AppUpdater` keep working.

## VPS Backend Deployment
- Never spawn remote agents on the weak VPS (`ayoub-riahi`). Always deploy Docker updates directly from Windows desktop via `ssh vps` to `/opt/shmandel`.
- Back up `/opt/shmandel/data/shmandel.db` into `/opt/shmandel/backups/`, sync only `backend/requirements.txt` and `backend/app/` (never overwrite VPS `/opt/shmandel/docker-compose.yml`, `.env`, `data/`, or `media/`), then run `cd /opt/shmandel && docker compose up -d --build`.
