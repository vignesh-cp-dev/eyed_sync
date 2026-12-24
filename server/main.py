import sqlite3
from datetime import datetime, timezone
from typing import List, Literal

from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="EyeD Sync Server")
DB = "eyed.db"


def conn():
    c = sqlite3.connect(DB)
    c.row_factory = sqlite3.Row
    return c


with conn() as c:
    c.execute(
        """CREATE TABLE IF NOT EXISTS records(
            id TEXT PRIMARY KEY,
            device_id TEXT,
            type TEXT,
            status TEXT,
            started_at TEXT,
            duration_s INTEGER,
            updated_at TEXT,
            deleted INTEGER,
            server_seq INTEGER
        )"""
    )
    c.execute("CREATE INDEX IF NOT EXISTS idx_seq ON records(server_seq)")


class Record(BaseModel):
    id: str
    device_id: str
    type: Literal["eye_break"]
    status: Literal["taken", "snoozed", "skipped"]
    started_at: str
    duration_s: int
    updated_at: str
    deleted: bool = False


def ts(s: str | None) -> datetime:
    if not s:
        return datetime.min.replace(tzinfo=timezone.utc)
    try:
        dt = datetime.fromisoformat(s.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return datetime.min.replace(tzinfo=timezone.utc)


@app.post("/sync/push")
def push(records: List[Record]):
    applied = 0
    with conn() as c:
        for r in records:
            row = c.execute(
                "SELECT updated_at, device_id FROM records WHERE id=?",
                (r.id,),
            ).fetchone()
            if row:
                old = (ts(row["updated_at"]), row["device_id"])
                new = (ts(r.updated_at), r.device_id)
                if new <= old:  # later updated_at wins; tie -> higher device_id
                    continue
            seq = c.execute(
                "SELECT COALESCE(MAX(server_seq), 0) + 1 FROM records"
            ).fetchone()[0]
            c.execute(
                "INSERT OR REPLACE INTO records VALUES (?,?,?,?,?,?,?,?,?)",
                (
                    r.id,
                    r.device_id,
                    r.type,
                    r.status,
                    r.started_at,
                    r.duration_s,
                    r.updated_at,
                    int(r.deleted),
                    seq,
                ),
            )
            applied += 1
    return {"applied": applied}


@app.get("/sync/pull")
def pull(since: int = 0):
    with conn() as c:
        rows = c.execute(
            "SELECT * FROM records WHERE server_seq > ? ORDER BY server_seq",
            (since,),
        ).fetchall()
    out = [{**dict(r), "deleted": bool(r["deleted"])} for r in rows]
    cursor = rows[-1]["server_seq"] if rows else since
    return {"records": out, "cursor": cursor}