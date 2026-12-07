#!/usr/bin/env python3
from __future__ import annotations

import datetime as dt
import json
import os
import socket
import sys
from pathlib import Path


SOCKET_PATH = Path(os.environ.get(
    "STREAM_VIBE_SOCKET",
    str(Path.home() / "Library" / "Application Support" / "StreamVibe" / "agent-bridge.sock"),
))
LOG_PATH = Path.home() / "Library" / "Application Support" / "StreamVibe" / "hook-debug.log"


def log(message: str) -> None:
    LOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    with LOG_PATH.open("a", encoding="utf-8") as handle:
        handle.write(f"[codex] {message}\n")


def read_input() -> dict:
    raw = sys.stdin.read().strip()
    if not raw:
        return {}
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return {"raw_text": raw}


def send_message(payload: dict) -> None:
    payload["timestamp"] = dt.datetime.now(dt.timezone.utc).isoformat()
    data = (json.dumps(payload, ensure_ascii=True) + "\n").encode("utf-8")
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        log(f"send type={payload.get('type')} run={payload.get('run_id')}")
        client.connect(str(SOCKET_PATH))
        client.sendall(data)
    except OSError as exc:
        log(f"send-error {exc}")
    finally:
        client.close()


def terminal_link() -> dict | None:
    terminal_type = os.environ.get("STREAM_VIBE_TERMINAL_TYPE")
    session_id = os.environ.get("STREAM_VIBE_SESSION_ID")
    if terminal_type and session_id:
        return {"terminal_type": terminal_type, "session_id": session_id}
    return None


def payload_get(payload: dict, *keys: str):
    for key in keys:
        if key in payload and payload[key] not in (None, ""):
            return payload[key]
    return None


def run_id(payload: dict) -> str:
    return (
        payload_get(payload, "session_id", "id", "conversation_id")
        or payload_get(payload, "cwd", "project_path")
        or f"codex-{os.getpid()}"
    )


def title(payload: dict) -> str:
    cwd = payload_get(payload, "cwd", "project_path")
    if cwd:
        return f"Codex · {Path(cwd).name}"
    return "Codex Run"


def base_message(payload: dict) -> dict:
    detail = payload_get(payload, "hook_event_name", "event", "type")
    return {
        "run_id": run_id(payload),
        "provider": "codex",
        "title": title(payload),
        "detail": detail,
        "project_path": payload_get(payload, "cwd", "project_path") or os.getcwd(),
        "terminal": terminal_link(),
    }


def map_event(payload: dict) -> dict:
    event_name = payload_get(payload, "hook_event_name", "event", "type") or "Notification"
    message = base_message(payload)

    if event_name == "SessionStart":
        message["type"] = "upsert_run"
        message["status"] = "starting"
        message["latest_message"] = "Codex session started"
        return message

    if event_name == "UserPromptSubmit":
        prompt = payload_get(payload, "prompt", "text", "message") or "User sent a prompt"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = prompt
        return message

    if event_name == "Notification":
        note = payload_get(payload, "message", "notification", "text") or "Codex sent a notification"
        lowered = str(note).lower()
        message["latest_message"] = note
        if "approval" in lowered or "permission" in lowered or "allow" in lowered:
            message["type"] = "approval_requested"
            message["status"] = "waiting_approval"
            message["approval"] = {
                "id": f"{message['run_id']}:notification",
                "summary": note,
                "command": payload_get(payload, "command", "cmd"),
            }
        elif "question" in lowered or "input" in lowered or "reply" in lowered:
            message["type"] = "question_asked"
            message["status"] = "waiting_input"
            message["question"] = {
                "id": f"{message['run_id']}:notification",
                "prompt": note,
                "placeholder": "Reply in Stream Vibe",
            }
        else:
            message["type"] = "status"
            message["status"] = "running"
        return message

    if event_name == "Stop":
        message["type"] = "completed"
        message["status"] = "completed"
        message["latest_message"] = payload_get(payload, "message", "summary") or "Codex run completed"
        return message

    if event_name in {"Error", "Failure"}:
        message["type"] = "failed"
        message["status"] = "failed"
        message["error"] = payload_get(payload, "error", "message") or "Codex run failed"
        message["latest_message"] = message["error"]
        return message

    message["type"] = "status"
    message["status"] = "running"
    message["latest_message"] = payload_get(payload, "message", "text") or str(event_name)
    return message


def main() -> int:
    payload = read_input()
    log(f"hook-input {json.dumps(payload, ensure_ascii=True)}")
    message = map_event(payload)
    send_message(message)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
