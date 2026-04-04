#!/usr/bin/env python3
import argparse
import datetime as dt
import json
import os
import socket
import sys
from pathlib import Path


def default_socket() -> Path:
    return Path.home() / "Library" / "Application Support" / "ClaudeIsland" / "agent-bridge.sock"


def send_payload(socket_path: Path, payload: dict) -> None:
    data = (json.dumps(payload, ensure_ascii=True) + "\n").encode("utf-8")
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        client.connect(str(socket_path))
        client.sendall(data)
    finally:
        client.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="Send a Claude Island bridge message")
    parser.add_argument("--socket", default=os.environ.get("CLAUDE_ISLAND_SOCKET", str(default_socket())))
    parser.add_argument("--file", help="Read a JSON payload from a file instead of stdin")
    parser.add_argument("--type")
    parser.add_argument("--run-id")
    parser.add_argument("--provider")
    parser.add_argument("--title")
    parser.add_argument("--detail")
    parser.add_argument("--status")
    parser.add_argument("--project-path")
    parser.add_argument("--latest-message")
    parser.add_argument("--error")
    args = parser.parse_args()

    if args.file:
        payload = json.loads(Path(args.file).read_text())
    elif not sys.stdin.isatty():
        payload = json.loads(sys.stdin.read())
    else:
        payload = {
            "type": args.type,
            "run_id": args.run_id,
            "provider": args.provider,
            "title": args.title,
            "detail": args.detail,
            "status": args.status,
            "project_path": args.project_path,
            "latest_message": args.latest_message,
            "error": args.error,
        }

    payload = {key: value for key, value in payload.items() if value not in (None, "", [], {})}
    payload.setdefault("timestamp", dt.datetime.now(dt.timezone.utc).isoformat())

    send_payload(Path(args.socket), payload)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
