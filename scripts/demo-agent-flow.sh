#!/bin/bash
set -euo pipefail

SOCKET="${CLAUDE_ISLAND_SOCKET:-$HOME/Library/Application Support/ClaudeIsland/agent-bridge.sock}"
RUN_ID="${1:-demo-run}"

send_event() {
  printf '%s\n' "$1" | nc -U "$SOCKET"
}

send_event "{\"type\":\"upsert_run\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"detail\":\"Sync notch cards with incoming bridge events\",\"status\":\"running\",\"project_path\":\"$(pwd)\",\"terminal\":{\"terminal_type\":\"ghostty\",\"session_id\":\"ghostty-demo\"},\"plan\":[\"Model agent runs\",\"Render inbox cards\",\"Write responses to outbox\"],\"latest_message\":\"Bootstrapping agent run\"}"
sleep 1
send_event "{\"type\":\"approval_requested\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"approval\":{\"id\":\"approval-1\",\"summary\":\"Allow dependency install for Swift package metadata\",\"command\":\"swift package resolve\"},\"latest_message\":\"Waiting on user approval\"}"
sleep 1
send_event "{\"type\":\"question_asked\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"question\":{\"id\":\"question-1\",\"prompt\":\"Should I keep Ghostty support best-effort for now?\",\"placeholder\":\"yes, keep it best-effort\"},\"latest_message\":\"Need product direction before continuing\"}"
