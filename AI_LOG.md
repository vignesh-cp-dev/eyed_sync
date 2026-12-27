---

### `AI_LOG.md`

```markdown
# AI Usage Log

## Tools Used
- Python 3.13 / FastAPI / Uvicorn
- Flutter / Drift (SQLite)
- PowerShell (Windows 11)
- VS Code / GitHub Copilot & Gemini assistant

## Timeline & Verification

### Day 1 — 2026-12-19
- **Prompt / Task:** Environment setup (Flutter SDK, Android `cmdline-tools`, Python 3.13 + FastAPI/Uvicorn) and initial `server/main.py` with LWW merge and `server_seq` cursor.
- **Verification:** Tested `POST /sync/push` (confirmed idempotency with `{"applied": 0}` on duplicate push, then `{"applied": 1}` on newer `updated_at`) and `GET /sync/pull?since=1` (confirmed `cursor: 2`).
- **Issues caught:**
  1. VS Code's integrated terminal had a stale `.venv` from a previous project (`surpluslink-ui`) whose `pip.exe` launcher pointed to another user's path. Resolved by running `python -m pip` and `uvicorn` from a fresh Windows PowerShell window using global Python 3.13.
  2. Cloned `eyed_sync` (underscore) instead of `eyed-sync` (hyphen) to match the GitHub repo URL.

### Day 2 — 2026-12-21
- **Prompt / Task:** Added `scripts/fake_extension.py` to simulate a second device and scaffolded `app/lib/data/db.dart` with Drift `EyeBreaks` and `SyncMeta` tables and local SQLite connection.

### Final Build, UI & Verification — 2026-12-26 to 2026-12-27
- **Prompt / Task:** Completed Flutter UI must-haves (`Today` / `This week` totals card, `Log Taken`, `Snooze Latest`, `Skip Latest`, `Delete Latest`, soft-delete filtering, `DIRTY · offline` / `SYNCED` badges, and live `Cursor` indicator) and built `app-release.apk`.
- **Verification:**
  - `python scripts/fake_extension.py` confirmed idempotent push (`PUSH 1: {'applied': 1}`, `PUSH 2 (idempotent): {'applied': 0}`) and monotonic pull (`cursor` advancing).
  - Verified bidirectional sync and offline/reconnect transitions on a physical **Realme RMX3842** over local Wi-Fi (`Sync complete`, `Cursor: 22`, `taken`/`skipped`/`snoozed` all `SYNCED`).
  - Recorded side-by-side demo video (RMX3842 + VS Code terminal) under 3 minutes.

## 5 Best Prompts
1. **Server LWW & cursor:** *"Build a FastAPI + SQLite sync server (`eyed.db`) with `POST /sync/push` and `GET /sync/pull?since=N` using Last-Write-Wins on ISO-8601 UTC `updated_at`, `device_id` tie-breaking, soft deletes (`deleted = true`), and a monotonic `server_seq` cursor."*
2. **Drift schema:** *"Create a Drift (SQLite) database schema in `app/lib/data/db.dart` with `EyeBreaks` (matching the exact JSON format plus local `dirty` flag) and `SyncMeta` for storing the pull cursor."*
3. **Sync UI wiring:** *"Wire `sync_service.dart` and `main.dart` to push only `dirty = true` rows, clear `dirty` after server ack, pull changes since the stored `server_seq` cursor, and display `DIRTY · offline` vs `SYNCED` badges with the live cursor."*
4. **Totals card & actions:** *"Add a `Today` / `This week` totals card, `Skip Latest` and `Delete Latest` buttons (soft-deleting via `deleted = true`), and filter deleted rows out of the active UI list."*
5. **Emulator vs. device triage:** *"Diagnose why `emulator-5554` throws `SocketException: Operation not permitted (errno = 1)` on `/sync/push` across `10.0.2.2`, `127.0.0.1`, and host LAN IP while `/docs` returns `200`, and verify server round-trip via `fake_extension.py`."*

## Real AI Mistakes & Catches
1. **Wrong working directory for Uvicorn:** Running `uvicorn main:app` from `C:\eyed_sync` instead of `C:\eyed_sync\server` (caught immediately by `ModuleNotFoundError` / ASGI import error).
2. **PowerShell quote-stripping:** Inline `python -c` commands stripped inner quotes in PowerShell (caught by switching to a piped here-string / standalone script).
3. **Emulator networking assumptions:** Initial troubleshooting assumed `10.0.2.2` vs `127.0.0.1` + `adb reverse` would fix the Android 17 emulator's `SocketException`. After all three addresses (including LAN IP) returned `errno = 1`, we stopped chasing the emulator, verified the backend with `fake_extension.py`, and moved the live test and demo to the physical **Realme RMX3842**.