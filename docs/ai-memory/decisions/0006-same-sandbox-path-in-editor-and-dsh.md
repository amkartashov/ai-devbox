# 0006 — Use the same sandbox path in `editor` and `dsh`

## Status

Accepted. Supersedes the editor-path carve-out in [0005](0005-dsh-sandbox-mount-under-home.md).

## Context

0005 moved only the `dsh` sandbox mount to `/home/vscode/projects` so DSH's workspace picker, which starts in `/home/vscode`, could browse attached repositories. The `editor` retained `/workspaces/ai-sandbox`. That split requires docs and helpers to state which container a path belongs to and makes `local.code-workspace` entries differ from DSH workspace paths. The editor has no functional dependency on `/workspaces/ai-sandbox` other than the mount convention; the workbench checkout remains at `/workspaces/ai-devbox`.

## Decision

- Mount `../ai-sandbox` at `/home/vscode/projects` in `editor` too (same `rslave` propagation), so both containers use one path.
- Create and chown `/home/vscode/projects` in the `editor` image.
- Set `AI_WORKSPACE_SANDBOX` in `scripts/ai-repo.sh` to `/home/vscode/projects`.
- Keep the repo mount at `/workspaces/ai-devbox` and the devcontainer `workspaceFolder` unchanged.
- Update the README, `AGENTS.md`, host helpers, and `ai-memory`; 0005's editor carve-out is retired.

## Consequences

- Both containers see the same host files at `/home/vscode/projects/<name>`, so a workspace path works in VS Code and DSH.
- Existing `local.code-workspace` entries under `/workspaces/ai-sandbox` must be updated manually to `/home/vscode/projects/...`; the helper does not migrate them.
- DSH workspaces created under the old path still need to be re-added and a new session started (same as 0005); DSH session state is not migrated.
- The `editor` dev container must be rebuilt/recreated to apply the mount target and image change.
- `/workspaces/ai-sandbox` is no longer mounted in either container; scripts or notes that hardcode it are stale.
- The security boundary is unchanged: the same host `ai-sandbox/` directory is exposed read-write, and the main checkout stays outside `dsh`.

## Alternatives considered

- Keep the two-path split from 0005: rejected; the only benefit was avoiding a one-time workspace-file migration, at the cost of permanent path ambiguity.
- Mount the sandbox at both paths in `editor`: rejected; duplicate mounts for the same directory.
- Change the repo mount/`workspaceFolder` too: rejected; `/workspaces/ai-devbox` is the VS Code workspace and is unrelated to the sandbox move.
