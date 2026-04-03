# Claude Island

A macOS Dynamic Island-style overlay for managing multiple terminal sessions.

## Features

- Real-time session status cards (idle/running/error) for WezTerm and tmux
- One-click command injection (Ctrl+C, Enter, etc.) without switching windows
- Pluggable adapter architecture for easy addition of iTerm2/Terminal.app/Ghostty support
- Non-focus-stealing overlay that respects your editor keyboard focus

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
swift run ClaudeIslandApp
```

## Architecture

```
┌─────────────┐   ┌──────────────┐   ┌─────────────┐
│  SwiftUI UI │ ← │ SessionMgr   │ → │ Adapters    │
│  (overlay)  │   │ (@Published) │   │ Wez/tmux    │
└─────────────┘   └──────────────┘   └─────────────┘
```

See `docs/` for detailed design documents.
