#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$ROOT/.claude/hooks/claude-island-hook.py"
SETTINGS="$ROOT/.claude/settings.json"

chmod +x "$HOOK" "$ROOT/scripts/agent-bridge-send.py"

cat <<EOF
Claude Code hooks are configured at:
  $SETTINGS

Before starting Claude Code, export terminal mapping if you want one-click approve/reply:
  export CLAUDE_ISLAND_TERMINAL_TYPE=ghostty
  export CLAUDE_ISLAND_SESSION_ID=ghostty-<window-id>

Then run Claude Code from this project directory.
EOF
