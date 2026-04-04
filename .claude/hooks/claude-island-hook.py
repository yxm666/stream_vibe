#!/usr/bin/env python3
import datetime as dt
import json
import os
import socket
import sys
from pathlib import Path


SOCKET_PATH = Path(os.environ.get(
    "CLAUDE_ISLAND_SOCKET",
    str(Path.home() / "Library" / "Application Support" / "ClaudeIsland" / "agent-bridge.sock"),
))
LOG_PATH = Path.home() / "Library" / "Application Support" / "ClaudeIsland" / "hook-debug.log"


def log(message: str) -> None:
    LOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    with LOG_PATH.open("a", encoding="utf-8") as handle:
        handle.write(f"[claude] {message}\n")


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
        # Hooks should stay non-blocking even when the app is not running.
    finally:
        client.close()


def terminal_link() -> dict | None:
    terminal_type = os.environ.get("CLAUDE_ISLAND_TERMINAL_TYPE")
    session_id = os.environ.get("CLAUDE_ISLAND_SESSION_ID")
    if terminal_type and session_id:
        return {"terminal_type": terminal_type, "session_id": session_id}
    return None


def run_id(payload: dict) -> str:
    return (
        payload.get("session_id")
        or payload.get("transcript_path")
        or payload.get("cwd")
        or f"claude-{os.getpid()}"
    )


def title(payload: dict) -> str:
    cwd = payload.get("cwd")
    if cwd:
        return f"Claude Code · {Path(cwd).name}"
    return "Claude Code Run"


def base_message(event_name: str, payload: dict) -> dict:
    message = {
        "run_id": run_id(payload),
        "provider": "claude_code",
        "title": title(payload),
        "project_path": payload.get("cwd") or os.getcwd(),
        "terminal": terminal_link(),
    }
    if payload.get("hook_event_name"):
        message["detail"] = payload.get("hook_event_name")
    return message


def plan_lines(payload: dict) -> list[str]:
    items = payload.get("plan") or payload.get("todo_items") or []
    lines: list[str] = []
    for item in items:
        if isinstance(item, str):
            lines.append(item)
        elif isinstance(item, dict):
            text = item.get("content") or item.get("text") or item.get("title")
            if text:
                lines.append(text)
    return lines


def notification_message(payload: dict, base: dict) -> dict:
    message = dict(base)
    notification = payload.get("message") or payload.get("notification") or "Claude Code sent a notification"
    lower = notification.lower()
    message["latest_message"] = notification
    if "permission" in lower or "approve" in lower:
        message["type"] = "approval_requested"
        message["approval"] = {
            "id": f"{message['run_id']}:notification",
            "summary": notification,
            "command": None,
        }
    elif "input" in lower or "question" in lower or "answer" in lower:
        message["type"] = "question_asked"
        message["question"] = {
            "id": f"{message['run_id']}:notification",
            "prompt": notification,
            "placeholder": "Reply in Claude Island",
        }
    else:
        message["type"] = "status"
        message["status"] = "running"
    return message


def permission_message(payload: dict, base: dict) -> dict:
    tool_name = payload.get("tool_name") or payload.get("tool") or "Tool call"
    tool_input = payload.get("tool_input")
    command = None
    if isinstance(tool_input, dict):
        command = tool_input.get("command") or tool_input.get("cmd")
    elif isinstance(tool_input, str):
        command = tool_input

    message = dict(base)
    message["type"] = "approval_requested"
    message["approval"] = {
        "id": payload.get("tool_use_id") or f"{message['run_id']}:permission",
        "summary": f"{tool_name} needs approval",
        "command": command,
    }
    message["latest_message"] = f"Waiting for approval: {tool_name}"
    message["status"] = "waiting_approval"
    return message


def stop_message(payload: dict, base: dict) -> dict:
    message = dict(base)
    stop_hook_active = bool(payload.get("stop_hook_active"))
    message["type"] = "status" if stop_hook_active else "completed"
    message["status"] = "running" if stop_hook_active else "completed"
    message["latest_message"] = "Waiting on stop hook" if stop_hook_active else "Claude Code run completed"
    return message


def subagent_message(payload: dict, base: dict) -> dict:
    name = payload.get("subagent_type") or payload.get("agent_type") or "subagent"
    message = dict(base)
    message["latest_message"] = f"{name} is running"
    message["plan"] = plan_lines(payload)
    message["type"] = "status"
    message["status"] = "running"
    return message


def map_event(event_name: str, payload: dict) -> dict:
    base = base_message(event_name, payload)

    if event_name == "SessionStart":
        message = dict(base)
        message["type"] = "upsert_run"
        message["status"] = "starting"
        message["latest_message"] = "Claude Code session started"
        return message

    if event_name == "UserPromptSubmit":
        message = dict(base)
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = payload.get("prompt") or "User sent a prompt"
        message["plan"] = plan_lines(payload)
        return message

    if event_name == "Notification":
        return notification_message(payload, base)

    if event_name == "PreToolUse":
        message = dict(base)
        tool_name = payload.get("tool_name") or payload.get("tool") or "Tool call"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = f"Running {tool_name}"
        message["plan"] = plan_lines(payload)
        return message

    if event_name == "PermissionRequest":
        return permission_message(payload, base)

    if event_name == "PermissionDenied":
        message = dict(base)
        message["type"] = "failed"
        message["status"] = "failed"
        message["error"] = payload.get("message") or "Permission denied"
        message["latest_message"] = message["error"]
        return message

    if event_name == "TaskCreated":
        message = dict(base)
        task = payload.get("task") or payload.get("description") or "Task created"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = f"Task created: {task}"
        message["plan"] = plan_lines(payload)
        return message

    if event_name == "TaskCompleted":
        message = dict(base)
        task = payload.get("task") or payload.get("description") or "Task completed"
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = f"Task completed: {task}"
        return message

    if event_name == "Elicitation":
        message = dict(base)
        prompt = payload.get("prompt") or payload.get("message") or "Claude needs input"
        message["type"] = "question_asked"
        message["status"] = "waiting_input"
        message["question"] = {
            "id": payload.get("request_id") or f"{message['run_id']}:elicitation",
            "prompt": prompt,
            "placeholder": "Reply in Claude Island",
        }
        message["latest_message"] = prompt
        return message

    if event_name == "ElicitationResult":
        message = dict(base)
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = payload.get("response") or "Elicitation answered"
        return message

    if event_name == "SubagentStop":
        message = dict(base)
        message["type"] = "status"
        message["status"] = "running"
        message["latest_message"] = "Subagent completed"
        return message

    if event_name == "SubagentStart":
        return subagent_message(payload, base)

    if event_name == "Stop":
        return stop_message(payload, base)

    if event_name == "StopFailure" or event_name == "PostToolUseFailure":
        message = dict(base)
        message["type"] = "failed"
        message["status"] = "failed"
        message["error"] = payload.get("error") or payload.get("message") or "Claude Code failed"
        message["latest_message"] = message["error"]
        return message

    if event_name == "SessionEnd":
        message = dict(base)
        message["type"] = "dismissed"
        return message

    if event_name == "Error" or event_name == "Crash":
        message = dict(base)
        message["type"] = "failed"
        message["status"] = "failed"
        message["error"] = payload.get("error") or payload.get("message") or "Claude Code failed"
        message["latest_message"] = message["error"]
        return message

    message = dict(base)
    message["type"] = "status"
    message["status"] = "running"
    message["latest_message"] = payload.get("message") or payload.get("hook_event_name") or event_name
    return message


def main() -> int:
    payload = read_input()
    log(f"hook-input {json.dumps(payload, ensure_ascii=True)}")
    event_name = payload.get("hook_event_name") or os.environ.get("CLAUDE_HOOK_EVENT_NAME") or "Notification"
    message = map_event(event_name, payload)
    send_message(message)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
