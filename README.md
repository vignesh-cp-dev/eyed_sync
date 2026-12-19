# EyeD Sync

Offline-first sync server and Android client for tracking eye breaks (`eye_break` records).

## Architecture
- `server/` — FastAPI + SQLite sync server (`POST /sync/push`, `GET /sync/pull`)
- `app/` — Flutter Android app with local Drift (SQLite) database
- `scripts/` — Test scripts simulating a second device (e.g., browser extension)

## Sync & Conflict Strategy (Stated Assumption)
- **Conflict resolution:** Last-Write-Wins (LWW) based on `updated_at` (ISO-8601 UTC timestamp). Ties break by higher `device_id`. Pushing the same record twice is a no-op (idempotent).
- **Cursor:** `GET /sync/pull?since=N` uses a monotonic server-side sequence counter (`server_seq`) rather than a client clock timestamp. If a device is offline for hours and pushes records with older `updated_at` values, a client-clock cursor would cause other devices to miss them; `server_seq` ensures every newly accepted change is delivered.

## Running the Server
```bash
cd server
python -m pip install fastapi uvicorn
python -m uvicorn main:app --reload
```
Open `http://localhost:8000/docs` to test endpoints interactively.