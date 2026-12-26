# EyeD Sync

Offline-first sync server and Android client for tracking eye breaks (`eye_break` records).

## Architecture
- `server/` — FastAPI + SQLite sync server (`server/eyed.db`, `records` table) exposing `POST /sync/push` and `GET /sync/pull`
- `app/` — Flutter Android app with local Drift (SQLite) persistence (`EyeBreaks` and `SyncMeta` tables)
- `scripts/` — Test scripts simulating a second device (`fake_extension.py`)

## Sync & Conflict Strategy (Stated Assumption)
- **Conflict resolution:** Last-Write-Wins (LWW) based on `updated_at` (ISO-8601 UTC timestamp). Ties break by higher `device_id`. Pushing the same record twice is a no-op (idempotent).
- **Soft deletes:** Records are marked with `deleted = true` rather than hard-deleted so deletions propagate cleanly across devices during sync.
- **Cursor:** `GET /sync/pull?since=N` uses a monotonic server-side sequence counter (`server_seq`) rather than a client clock timestamp. If a device is offline for hours and pushes records with older `updated_at` values, a client-clock cursor would cause other devices to miss them; `server_seq` ensures every newly accepted change is delivered.
- **UI Traceability:** Each record card displays its sync status (`DIRTY · offline` / `SYNCED`), `updated_at` timestamp, and truncated `device_id` (first 8 characters) alongside the live `Cursor` value.

## Running the Server
```bash
cd server
python -m pip install fastapi uvicorn
python -m uvicorn main:app --reload --host 0.0.0.0 --port 8000

App setup & APK build: flutter pub get, flutter devices, flutter run -d <device_id>, and flutter build apk (install via adb install build/app/outputs/flutter-apk/app-release.apk or debug APK).

Test script: Run python scripts/fake_extension.py against the FastAPI server to verify bidirectional push/pull with the phone/emulator.

Two-offline-devices conflict note: Two devices editing the same record offline converge via LWW (updated_at UTC, tie-break by higher device_id), while server_seq prevents missed pulls after clock skew or long offline gaps.

Stated assumptions & left out / why: Soft deletes (deleted = true) stay in SQLite for sync; WorkManager background sync and v2 UI/auth/deployment are deferred; note any deprecated Material import/API cleanup left for v2.