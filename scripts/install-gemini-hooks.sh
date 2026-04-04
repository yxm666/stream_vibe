#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$ROOT/.gemini/hooks/gemini-island-hook.py"
SETTINGS="$ROOT/.gemini/settings.json"

chmod +x "$HOOK"

cat <<EOF
Gemini CLI project hooks are configured at:
  $SETTINGS

Once Gemini CLI is installed, start it from this project directory.

Optional terminal mapping:
  export CLAUDE_ISLAND_TERMINAL_TYPE=ghostty
  export CLAUDE_ISLAND_SESSION_ID=ghostty-<window-id>
EOF
