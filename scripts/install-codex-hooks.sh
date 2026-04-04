#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK_PATH="$ROOT/.codex/hooks/codex-island-hook.py"
TARGET_DIR="$HOME/.codex"
TARGET_FILE="$TARGET_DIR/hooks.json"

mkdir -p "$TARGET_DIR"
chmod +x "$HOOK_PATH"

python3 - "$HOOK_PATH" "$TARGET_FILE" <<'PY'
import json
import sys
from pathlib import Path

hook_path = Path(sys.argv[1]).resolve()
target_file = Path(sys.argv[2]).expanduser()

if target_file.exists():
    data = json.loads(target_file.read_text())
else:
    data = {"hooks": {}}

hooks = data.setdefault("hooks", {})
command = f"python3 '{hook_path}'"

events = ["SessionStart", "UserPromptSubmit", "Notification", "Stop"]

for event in events:
    groups = hooks.setdefault(event, [])
    existing = False
    for group in groups:
        for hook in group.get("hooks", []):
            if hook.get("command") == command:
                existing = True
                break
        if existing:
            break
    if not existing:
        groups.append({
            "hooks": [
                {
                    "type": "command",
                    "command": command,
                    "timeout": 5
                }
            ]
        })

target_file.write_text(json.dumps(data, indent=2) + "\n")
PY

cat <<EOF
Codex hooks installed to:
  $TARGET_FILE

Registered events:
  SessionStart, UserPromptSubmit, Notification, Stop

Optional terminal mapping before running codex:
  export CLAUDE_ISLAND_TERMINAL_TYPE=ghostty
  export CLAUDE_ISLAND_SESSION_ID=ghostty-<window-id>
EOF
