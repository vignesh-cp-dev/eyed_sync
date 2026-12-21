import json
import urllib.request
from datetime import datetime, timezone

BASE = "http://127.0.0.1:8000"


def post_json(path: str, payload):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        f"{BASE}{path}",
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req) as resp:
        return json.loads(resp.read().decode("utf-8"))


def get_json(path: str):
    with urllib.request.urlopen(f"{BASE}{path}") as resp:
        return json.loads(resp.read().decode("utf-8"))


def main():
    now = datetime.now(timezone.utc).isoformat()
    sample = [
        {
            "id": "33333333-3333-4333-8333-333333333333",
            "device_id": "99999999-9999-4999-8999-999999999999",
            "type": "eye_break",
            "status": "taken",
            "started_at": now,
            "duration_s": 20,
            "updated_at": now,
            "deleted": False,
        }
    ]
    print("PUSH 1:", post_json("/sync/push", sample))
    print("PUSH 2 (idempotent):", post_json("/sync/push", sample))
    print("PULL since 0:", get_json("/sync/pull?since=0"))


if __name__ == "__main__":
    main()
