#!/bin/bash
set -euo pipefail

SOCKET="${STREAM_VIBE_SOCKET:-$HOME/Library/Application Support/StreamVibe/agent-bridge.sock}"
RUN_ID="${1:-demo-run}"

send_event() {
  printf '%s\n' "$1" | nc -U "$SOCKET"
}

# 1. Start a running agent with activities
send_event "{\"type\":\"upsert_run\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"detail\":\"Sync notch cards with incoming bridge events\",\"status\":\"running\",\"project_path\":\"$(pwd)\",\"terminal\":{\"terminal_type\":\"ghostty\",\"session_id\":\"ghostty-demo\"},\"plan\":[\"Model agent runs\",\"Render inbox cards\",\"Write responses to outbox\"],\"current_action\":\"Reading middleware.ts\",\"activities\":[{\"type\":\"read\",\"description\":\"Reading src/auth/middleware.ts\",\"target\":\"src/auth/middleware.ts\",\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%S.000Z)\"},{\"type\":\"think\",\"description\":\"Analyzing auth flow\",\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%S.000Z)\"}],\"latest_message\":\"Planning changes\"}"
sleep 1

# 2. Approval request with diff and shortcuts
send_event "{\"type\":\"approval_requested\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"approval\":{\"id\":\"approval-1\",\"summary\":\"Edit src/auth/middleware.ts\",\"command\":\"npm install\",\"files\":[{\"path\":\"src/auth/middleware.ts\",\"diff\":\"- jwt.verify(token);\\n+ if (!token) throw new AuthError('missing');\\n+ return jwt.verify(token, secret);\",\"additions\":2,\"deletions\":1}],\"allowShortcut\":\"⌘Y\",\"denyShortcut\":\"⌘N\"},\"latest_message\":\"Waiting on user approval\"}"
sleep 2

# 3. Question with options
send_event "{\"type\":\"question_asked\",\"run_id\":\"$RUN_ID\",\"provider\":\"claude_code\",\"title\":\"Refactor overlay state\",\"question\":{\"id\":\"question-1\",\"prompt\":\"Should I keep Ghostty support best-effort for now?\",\"placeholder\":\"Type your answer\",\"options\":[{\"label\":\"Yes, keep it best-effort\",\"value\":\"yes\",\"shortcut\":\"⌘1\"},{\"label\":\"No, remove it\",\"value\":\"no\",\"shortcut\":\"⌘2\"}]},\"latest_message\":\"Need product direction before continuing\"}"
