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
        handle.write(f"[gemini] {message}\n")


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


def allow_output() -> None:
    sys.stdout.write(json.dumps({"decision": "allow"}))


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
        os.environ.get("GEMINI_SESSION_ID")
        or payload_get(payload, "session_id", "id")
        or payload_get(payload, "cwd", "projectDir")
        or f"gemini-{os.getpid()}"
    )


def title(payload: dict) -> str:
    project_dir = os.environ.get("GEMINI_PROJECT_DIR") or payload_get(payload, "cwd", "projectDir")
    if project_dir:
        return f"Gemini CLI · {Path(project_dir).name}"
    return "Gemini CLI Run"


def base_message(event_name: str, payload: dict) -> dict:
    return {
        "run_id": run_id(payload),
        "provider": "gemini_cli",
        "title": title(payload),
        "detail": event_name,
        "project_path": os.environ.get("GEMINI_PROJECT_DIR") or payload_get(payload, "cwd", "projectDir") or os.getcwd(),
        "terminal": terminal_link(),
    }


def map_event(event_name: str, payload: dict) -> dict:
    message = base_message(event_name, payload)

    if event_name == "SessionStart":
        message["type"] = "upsert_run"
        message["status"] = "starting"
        message["latest_message"] = "Gemini session started"
        return message

    if event_name == "BeforeAgent":
        prompt = payload_get(payload, "prompt", "message")
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = prompt or "Gemini is planning"
        return message

    if event_name == "BeforeTool":
        tool_name = payload_get(payload, "tool", "tool_name", "name") or "Tool"
        args = payload_get(payload, "toolArgs", "tool_input", "arguments", "params")
        command = None
        if isinstance(args, dict):
            command = args.get("command") or args.get("cmd")
        elif isinstance(args, str):
            command = args

        message["latest_message"] = f"Preparing {tool_name}"
        if command:
            message["type"] = "approval_requested"
            message["status"] = "waiting_approval"
            message["approval"] = {
                "id": f"{message['run_id']}:{tool_name}",
                "summary": f"{tool_name} wants to run",
                "command": command,
            }
        else:
            message["type"] = "status"
            message["status"] = "running"
        return message

    if event_name == "AfterTool":
        tool_name = payload_get(payload, "tool", "tool_name", "name") or "Tool"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = f"Finished {tool_name}"
        return message

    if event_name == "Notification":
        note = payload_get(payload, "message", "notification") or "Gemini notification"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = note
        return message

    if event_name == "AfterAgent":
        result = payload_get(payload, "response", "message", "summary") or "Gemini finished a turn"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = result
        return message

    if event_name == "SessionEnd":
        message["type"] = "completed"
        message["status"] = "completed"
        message["latest_message"] = "Gemini session ended"
        return message

    message["type"] = "status"
    message["status"] = "running"
    message["latest_message"] = payload_get(payload, "message", "summary") or event_name
    return message


def main() -> int:
    payload = read_input()
    log(f"hook-input {json.dumps(payload, ensure_ascii=True)}")
    event_name = payload_get(payload, "hookEventName", "hook_event_name") or os.environ.get("GEMINI_HOOK_EVENT_NAME") or "Notification"
    message = map_event(event_name, payload)
    send_message(message)
    allow_output()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
