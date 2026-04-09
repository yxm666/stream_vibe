# Capability Control Plane V1

## Product Definition

Claude Island V1 is a cross-agent capability control plane.

It does not replace native host runtimes.
It does not require capabilities to execute from Claude Island-managed directories.
It only discovers, installs, tracks, and repairs capabilities in host-native locations.

## MVP Scope

- Input:
  - GitHub repository URL or `owner/repo`
- Supported hosts:
  - Claude Code
  - Codex
- Supported capability types:
  - Skill
- Supported actions:
  - Detect
  - Install
  - Status
  - Reinstall

## Non-Goals

- No custom runtime
- No marketplace
- No uninstall flow yet
- No team policy layer yet
- No cloud sync yet
- No MCP or Hook execution support yet

## Core Value

The user installs a capability once from one surface.
Claude Island then deploys it into the native locations used by supported hosts and keeps a unified status table.

## Architecture

### Capability Registry

Stores the desired capability state derived from:

- GitHub repository input
- Parsed capability candidates
- Persisted installed capability records

### Host Adapter

Each host adapter is responsible for:

- Detecting whether the host is available
- Finding the native install directory
- Installing with the host-native strategy
- Validating installation health
- Reporting status back to the control plane

### Install Resolver

V1 resolver behavior:

- Parse skill-like repositories from:
  - root `SKILL.md`
  - root `AGENTS.md`
  - `skills/*/SKILL.md`
- Convert those into `CapabilitySpec`
- Map each candidate to supported hosts through host adapters

### State Store

Persisted locally under:

`~/Library/Application Support/ClaudeIsland/capabilities`

Tracks:

- capability spec
- source repo
- checked out revision
- host install paths
- health state
- last checked time

## Data Model

### `CapabilitySpec`

- `id`
- `name`
- `kind`
- `source`
- `relativePath`
- `definitionFileName`
- `supportedHosts`

### `CapabilityHost`

- `claude_code`
- `codex`

### `InstalledCapability`

- `spec`
- `checkoutPath`
- `sourceRevision`
- `installations`
- `updatedAt`

### `CapabilityInstallation`

- `host`
- `installPath`
- `sourcePath`
- `health`
- `detail`
- `installedRevision`
- `lastCheckedAt`

## User Flow

1. User pastes a GitHub repo.
2. Claude Island parses capability candidates from the repo.
3. Claude Island detects which hosts exist locally.
4. Claude Island computes which hosts support the parsed capability.
5. User installs to selected hosts.
6. Claude Island deploys to host-native directories.
7. Claude Island writes unified install state and health data.

## Current Native Install Strategy

V1 strategy for `Skill`:

- Claude Code:
  - symlink into `~/.claude/skills`
- Codex:
  - symlink into `~/.codex/skills` or `$CODEX_HOME/skills`

This is an implementation detail behind the host adapter layer, not the product abstraction.

## Next Steps

After V1 is stable:

1. Add a second capability type: Hook or MCP
2. Expand host support beyond Claude Code and Codex
3. Add upgrade and repair flows
4. Add machine restore from persisted desired state
