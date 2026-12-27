# EyeD Sync

Offline-first sync server and Android client for tracking eye breaks (`eye_break` records).

## Architecture
- `server/` — FastAPI + SQLite sync server (`server/eyed.db`, `records` table) exposing `POST /sync/push` and `GET /sync/pull`
- `app/` — Flutter Android app with local Drift (SQLite) persistence (`EyeBreaks` and `SyncMeta` tables)
- `scripts/` — Test script simulating a second device (`fake_extension.py`)

## Sync & Conflict Strategy (Stated Assumptions)
- **Conflict resolution (Two offline devices):** Last-Write-Wins (LWW) based on `updated_at` (ISO-8601 UTC timestamp). Ties break deterministically by higher `device_id`. Pushing the same record twice is a no-op (idempotent).
- **Soft deletes:** Records are marked with `deleted = true` rather than hard-deleted so deletions propagate cleanly across devices during sync. Deleted rows stay in SQLite and are filtered out of the active UI list.
- **Monotonic cursor:** `GET /sync/pull?since=N` uses a server-side sequence counter (`server_seq`) rather than a client clock timestamp. If a device is offline for hours and pushes records with older `updated_at` values, a client-clock cursor would cause other devices to miss them; `server_seq` ensures every newly accepted change is delivered.
- **UI traceability:** Each record card displays its sync status (`DIRTY · offline` / `SYNCED`), `updated_at` timestamp, and truncated `device_id` (first 8 characters) alongside the live `Cursor` value.

## Running the Server
```bash
cd server
python -m pip install fastapi uvicorn
python -m uvicorn main:app --reload --host 0.0.0.0 --port 8000