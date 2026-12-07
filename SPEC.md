# SPEC.md — Technical Contract

Lean 2-user private Android + FastAPI/SQLite app: **Draft -> Develop -> Crystallize**.

---

## 1. SQLite Schema & Enums (Auto-Created on Startup)

### Enums
- `EnvironmentType`: `INDOOR | OUTDOOR | HYBRID`
- `DraftStatus`: `DRAFTING | LOCKED_ONE | MATCHED | CANCELLED`
- `VoteType`: `YES | NO | SUPER`
- `QuestStatus`: `ACTIVE | COMPLETED`
- `RelicStatus`: `DEVELOPING | CRYSTALLIZED | EXPIRED`

### Tables
- **`users`**: `id` (str PK, `"u1"|"u2"`), `name` (str), `token` (str unique, from env), `fcm_token` (str nullable)
- **`web_push_subscriptions`**: `id` (uuid str PK), `user_id` (str FK `users.id`), `endpoint` (str unique), `p256dh` (str), `auth` (str), `created_at` (datetime)
- **`spots`**: `id` (uuid str PK), `title` (str), `category` (str), `environment` (`EnvironmentType`), `budget` (int 1..4), `vibe` (str), `lat` (float), `lng` (float), `created_by` (str FK `users.id`), `created_at` (datetime)
- **`draft_sessions`**: `id` (uuid str PK), `status` (`DraftStatus`), `fog_of_war` (bool), `filters_u1_json` (str), `filters_u2_json` (str), `u1_locked` (bool), `u2_locked` (bool), `matched_spot_id` (str FK `spots.id` nullable), `created_at` (datetime)
- **`votes`**: `id` (uuid str PK), `session_id` (str FK `draft_sessions.id`), `user_id` (str FK `users.id`), `spot_id` (str FK `spots.id`), `vote` (`VoteType`), `UNIQUE(session_id, user_id, spot_id)`
- **`quests`**: `id` (uuid str PK), `session_id` (str FK `draft_sessions.id` nullable), `spot_id` (str FK `spots.id`), `title` (str), `status` (`QuestStatus`), `fog_of_war` (bool), `waypoints_json` (str: `[{seq, title, clue, lat, lng}]`), `current_step` (int default 0), `created_at` (datetime), `completed_at` (datetime nullable)
- **`relics`**: `id` (uuid str PK), `quest_id` (str FK `quests.id` nullable), `spot_id` (str FK `spots.id` nullable), `status` (`RelicStatus`), `initiator_id` (str FK `users.id`), `is_spicy` (bool default false), `u1_photo` (str nullable), `u1_thumb` (str nullable), `u1_blur_thumb` (str nullable), `u1_caption` (str nullable), `u1_audio` (str nullable), `u1_audio_duration_ms` (int nullable), `u2_photo` (str nullable), `u2_thumb` (str nullable), `u2_blur_thumb` (str nullable), `u2_caption` (str nullable), `u2_audio` (str nullable), `u2_audio_duration_ms` (int nullable), `lat` (float nullable), `lng` (float nullable), `expires_at` (datetime), `crystallized_at` (datetime nullable), `created_at` (datetime)

---

## 2. REST Endpoints & FCM Payloads (`/api/v1`, `Authorization: Bearer <token>`)

### Auth & Spots
- `GET /me` -> `{"id": "u1", "name": "..."}`
- `POST /fcm-token` -> Req `{"fcm_token": "..."}` -> `204`
- `GET /web-push/vapid-public-key` -> `{"public_key": "..."}`
- `POST /web-push/subscribe` -> Req `{"endpoint": "...", "keys": {"p256dh": "...", "auth": "..."}}` -> `204`
- `DELETE /web-push/subscribe` -> Req `{"endpoint": "..."}` -> `204`
- `POST /web-push/test` -> Req `{"spicy": bool}` -> `{"sent": int}`
- `GET /spots` -> `{"items": [SpotDTO]}`
- `POST /spots` -> Req `{"title", "category", "environment", "budget", "vibe", "lat", "lng"}` -> `201 SpotDTO`

### Stage 1 — Double-Blind Resolver & Quests
- `POST /drafts/active` -> Req `{"fog_of_war": bool}` -> `200 DraftDTO` (gets or creates active draft)
- `GET /drafts/active` -> `DraftDTO | null`: `{"id", "status", "fog_of_war", "my_locked", "partner_locked", "candidates": [SpotDTO], "matched_quest_id": str|null}`
- `PUT /drafts/{id}/filters` -> Req `{"max_budget": int, "max_radius_km": float, "origin_lat": float, "origin_lng": float, "environment": str|null, "vibe": str|null}` -> `{"candidates": [SpotDTO]}`
- `POST /drafts/{id}/vote` -> Req `{"spot_id": str, "vote": "YES|NO|SUPER"}` -> `{"ok": true}`
- `POST /drafts/{id}/lock` -> Locks caller. If partner not locked: `LOCKED_ONE` + FCM `DRAFT_PARTNER_LOCKED`. If both locked: computes intersection (`SUPER+SUPER` > `SUPER+YES` > `YES+YES`), creates `Quest`, sets `MATCHED`, sends FCM `QUEST_MATCHED`. Res: `{"status", "quest": QuestDTO|null}`.
- `GET /quests/active` -> `QuestDTO | null` (if `fog_of_war`, hides waypoints with `seq > current_step`: `title="???"`, `lat=null`, `lng=null`)
- `POST /quests/{id}/checkin` -> Req `{"lat": float, "lng": float}`. Verifies distance `< 150m` to `waypoints[current_step]`; increments `current_step` or completes quest -> `200 QuestDTO` (or `400` if `>= 150m`).

### Stage 2 & 3 — Darkroom & Codex
- `GET /relics` -> `{"items": [RelicDTO]}` (if `status == DEVELOPING`, partner's `photo`/`thumb`/`blur_thumb`/`caption`/`audio`/`audio_duration_ms` are `null`; `is_spicy` and `partner_submitted` bools are always returned)
- `POST /relics/upload` (`multipart/form-data`: `relic_id` optional, `quest_id` optional, `caption`, `lat` optional, `lng` optional, `is_spicy` bool default `false`, `file` JPEG, `audio` optional M4A/AAC <= 5 MB, `audio_duration_ms` optional int `0..60000`):
  - Saves file + `<=400x400px` JPEG thumb on disk, and optional `*_voice.m4a` audio file when `audio` is provided.
  - When `is_spicy` is true (or replying to a spicy developing relic, which auto-matches spice): generates server-side `*_blur.jpg` (`u1_blur_thumb`/`u2_blur_thumb`), strips GPS (`lat=null, lng=null`), and retroactively generates `*_blur.jpg` for the initiator if a responder upgrades a normal developing relic to spicy. 24h expiry is unchanged.
  - First upload: creates `DEVELOPING` relic (`expires_at = now + 24h`), sends FCM `RELIC_UNEXPOSED` + Web Push alert to partner.
  - Second upload: sets `CRYSTALLIZED`, sends FCM `RELIC_CRYSTALLIZED` + Web Push alert to both.
  - Res `201`: `RelicDTO`
- `GET /media/{filename}` -> Streams file (`audio/mp4`, etc. for voice notes; `image/jpeg` for images); returns `423 Locked` if file (`photo`, `thumb`, `blur_thumb`, or `audio`) belongs to partner's unexposed `DEVELOPING` relic.

### FCM Data-Only Payloads (`android.priority = "high"`, no `notification` key)
| `type` | Keys | Target |
|---|---|---|
| `RELIC_UNEXPOSED` | `type`, `relic_id`, `initiator_name`, `expires_at`, `is_spicy` (`"true"`/`"false"`) | Widget -> Priority 1 |
| `RELIC_CRYSTALLIZED` | `type`, `relic_id`, `thumb_u1`, `thumb_u2`, `is_spicy` (`"true"`/`"false"`), `blur_u1`, `blur_u2` | Widget -> Priority 3 + sync Room |
| `DRAFT_PARTNER_LOCKED` | `type`, `draft_id`, `partner_name` | Widget -> Priority 2 |
| `QUEST_MATCHED` | `type`, `quest_id`, `title` | Widget -> Priority 2 + sync Room |

---

## 3. Android Architecture (`com.shmandel.app`)

### Package Layout
```
com.shmandel.app/
├── core/
│   ├── db/        # AppDatabase, SpotEntity, QuestEntity, RelicEntity, DAOs
│   ├── fcm/       # ShmandelFcmService (updates Room + triggers Glance)
│   ├── network/   # ApiService (Retrofit), AuthInterceptor, DTOs
│   └── theme/     # Theme.kt (neutral dark bg/surface + single Accent token)
├── feature/
│   ├── darkroom/  # CaptureScreen (TakePicture), DevelopingCard
│   ├── forge/     # ResolverScreen (filters + swipe), QuestScreen (FusedLocation check-in)
│   └── codex/     # CodexListScreen, RelicDetailDialog, CodexMapScreen (MapLibre in Slice 3)
└── widget/
    └── ShmandelWidget.kt  # Single 4x2 GlanceAppWidget + Coil <=400x400px loader
```

### Room Entities (Offline-First)
- `SpotEntity` (`id`, `title`, `category`, `environment`, `budget`, `vibe`, `lat`, `lng`)
- `QuestEntity` (`id`, `title`, `status`, `fogOfWar`, `waypointsJson`, `currentStep`)
- `RelicEntity` (`id`, `questId`, `status`, `u1Thumb`, `u1Caption`, `u1Audio`, `u1AudioDurationMs`, `u2Thumb`, `u2Caption`, `u2Audio`, `u2AudioDurationMs`, `lat`, `lng`, `partnerSubmitted`, `mySubmitted`, `expiresAtEpochMs`, `crystallizedAtEpochMs`, `isSpicy`, `u1BlurThumb`, `u2BlurThumb`)

### Single Adaptive Glance Widget (`ShmandelWidget`, 4x2) — 3 Priority States
1. **Priority 1 (`UNEXPOSED_PENDING`):** Active `DEVELOPING` relic where partner uploaded & caller has NOT -> shows blurred prompt `"Partner snapped a moment"` -> tap deep-links to `TakePicture` capture.
2. **Priority 2 (`QUEST_ACTIVE`):** Active `Quest` OR partner waiting on draft lock -> shows quest title / next clue OR `"Partner locked in"` -> tap opens Resolver/Quest screen.
3. **Priority 3 (`LATEST_RELIC`):** Latest `CRYSTALLIZED` relic -> shows dual `<=400x400px` Coil-downsampled thumbnails + caption -> tap opens Codex.

---

## 4. Vertical Implementation Slices

- **Slice 1 (Backend + Polaroid + Codex List + Glance Widget):**
  - Backend: FastAPI app, SQLite auto-create, 2-user env auth, `/spots`, `/relics`, `/relics/upload` (400px thumb), `/media/{filename}` (423 guard), FCM HTTP v1 sender, `pytest`.
  - Android: Gradle setup, `Theme.kt`, Room (`SpotEntity`, `RelicEntity`), Retrofit, `TakePicture` capture + upload, Codex offline list + dual-frame detail, `ShmandelWidget` (Priority 1 & 3 + Coil `<=400x400px`), `ShmandelFcmService`.
- **Slice 2 (Double-Blind Resolver + GPS Check-in):**
  - Backend: `/drafts/*`, `/quests/*` (intersection solver, `<150m` Haversine check-in, Fog-of-War hiding), `pytest`.
  - Android: `QuestEntity`, Resolver filter + swipe UI, Active Quest screen + one-shot `FusedLocationProviderClient` check-in button, `ShmandelWidget` Priority 2 state.
- **Slice 3 (MapLibre Map + Polish):**
  - Android: `CodexMapScreen` with MapLibre dark vector style, lit Relic pins vs. shadowed `SpotEntity` pins, tap pin -> detail/add to draft.
