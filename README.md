# Stream Vibe

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

A macOS Dynamic Island-style overlay for managing AI coding agents and the terminal sessions behind them.

## Features

- Real-time agent cards for running, blocked, failed and completed AI runs
- Inline approval and question handling from the notch overlay
- Local Unix socket bridge for hook-driven agent events
- Terminal mapping for jump-to-terminal and interrupt actions
- Pluggable terminal adapter architecture for WezTerm, tmux and Ghostty

## Requirements

- macOS 13.0+ (Ventura or later)
- Swift 5.9+ / Xcode 15+
- At least one supported terminal: WezTerm, tmux

## Setup

### Option A: Xcode (recommended for full overlay)

1. Open Xcode and create a new macOS App project
2. Set deployment target to macOS 13.0
3. In Info.plist, add `Application is agent (UIElement)` = YES
4. Copy sources from `Sources/` into the project
5. Add the framework references (AppKit, SwiftUI)
6. Build & Run

### Option B: Swift Package (CLI only, no UI)

```bash
swift build
swift run StreamVibeApp
```

## Architecture

```
┌──────────────┐   ┌──────────────┐   ┌─────────────┐
│  SwiftUI UI  │ ← │ AgentManager │ → │ Adapters    │
│  (overlay)   │   │ + bridge     │   │ Wez/tmux    │
└──────────────┘   └──────────────┘   └─────────────┘
         ↑
         │
   Unix domain socket
         │
   Claude/Codex hooks
```

## Local Bridge Contract

The app listens on:

`~/Library/Application Support/StreamVibe/agent-bridge.sock`

Send newline-delimited JSON messages, for example:

```json
{"type":"upsert_run","run_id":"run-123","provider":"claude_code","title":"Fix auth redirect","status":"running","project_path":"/path/to/repo","latest_message":"Planning changes"}
{"type":"approval_requested","run_id":"run-123","approval":{"id":"approval-1","summary":"Allow package install","command":"npm install"}}
```

User actions in the overlay are appended to:

`~/Library/Application Support/StreamVibe/bridge-outbox.jsonl`

Use `scripts/demo-agent-flow.sh` to push a sample sequence into the socket once the app is running.

## Claude Code Hook Integration

This repo now includes project-level Claude Code hooks in:

`./.claude/settings.json`

The hook command is:

`python3 .claude/hooks/stream-vibe-hook.py`

It converts Claude Code hook payloads into Stream Vibe bridge events for:

- `SessionStart`
- `UserPromptSubmit`
- `Notification`
- `PreToolUse`
- `Stop`
- `SubagentStop`

Run the helper once after checkout:

```bash
./scripts/install-claude-hooks.sh
```

If you want Stream Vibe to handle `Allow / Deny / Reply` by sending keys back into the live terminal, export these before launching Claude Code:

```bash
export STREAM_VIBE_TERMINAL_TYPE=ghostty
export STREAM_VIBE_SESSION_ID=ghostty-<window-id>
```

When terminal mapping is unavailable, Stream Vibe still records the action in `bridge-outbox.jsonl` so another helper can consume it.

Stream Vibe now also tries to infer terminal links automatically from pane cwd, terminal title, project name, and agent provider, so manual mapping is no longer required in the common tmux / WezTerm / Ghostty cases.

## Codex Hook Integration

This machine already exposes Codex CLI hook support through `~/.codex/hooks.json`, and Stream Vibe now includes a Codex bridge hook at:

`./.codex/hooks/codex-island-hook.py`

Install it with:

```bash
./scripts/install-codex-hooks.sh
```

That installer merges the Stream Vibe hook into `~/.codex/hooks.json` for:

- `SessionStart`
- `UserPromptSubmit`
- `Notification`
- `Stop`

## Gemini CLI Hook Integration

Gemini CLI supports project-level hooks in `.gemini/settings.json`, so this repo now includes:

- `./.gemini/settings.json`
- `./.gemini/hooks/gemini-island-hook.py`

Enable them with:

```bash
./scripts/install-gemini-hooks.sh
```

Once `gemini` is installed, launch it from this project directory and Stream Vibe will receive `SessionStart`, `BeforeAgent`, `BeforeTool`, `AfterTool`, `AfterAgent`, `Notification`, and `SessionEnd` events.

## Notch-Aware Layout

The compact notch bar now derives its geometry directly from macOS screen APIs instead of project-local width tuning:

- `NSScreen.safeAreaInsets`
- `NSScreen.auxiliaryTopLeftArea`
- `NSScreen.auxiliaryTopRightArea`

Stream Vibe uses those runtime values to determine:

- how wide the real notch gap is
- how much left-side and right-side space is actually available
- where the compact bar should anchor horizontally on the current screen

The bar then measures its own left and right content widths and clamps them into those system-provided regions, so it behaves more like a native notch-aware top bar on both notch and non-notch displays.

## License

Original Stream Vibe code is available under the [Apache License 2.0](LICENSE). Any third-party code, assets, and notices retain their respective license terms.
