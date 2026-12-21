# AI Usage Log

## Day 1 — 2026-12-19
- **Prompt / Task:** Environment setup (Flutter SDK, Android `cmdline-tools`, Python 3.13 + FastAPI/Uvicorn) and initial `server/main.py` with LWW merge and `server_seq` cursor.
- **Verification:** Tested `POST /sync/push` (confirmed idempotency with `{"applied": 0}` on duplicate push, then `{"applied": 1}` on newer `updated_at`) and `GET /sync/pull?since=1` (confirmed `cursor: 2`).
- **Issues caught / Notes:**
  1. VS Code's integrated terminal had a stale `.venv` from a previous project (`surpluslink-ui`) whose `pip.exe` launcher pointed to another user's path. Resolved by running `python -m pip` and `uvicorn` from a fresh Windows PowerShell window using global Python 3.13.
  2. Cloned `eyed_sync` (underscore) instead of `eyed-sync` (hyphen) to match the GitHub repo URL.

## Day 2 — 2026-12-21
- **Scaffold:** Added `scripts/fake_extension.py` to simulate sync requests and `app/lib/data/db.dart` with the Drift `EyeBreaks` and `SyncMeta` tables and local SQLite connection.
- **Verification:** Flutter code generation and database tests: not run.