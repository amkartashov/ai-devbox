# 0001 — Run DSH in an isolated Compose sidecar

## Status

Accepted. The capability and seccomp settings were amended by [0002](0002-rootless-podman-in-dsh.md); the no-sudo restriction was removed by [0003](0003-passwordless-sudo-in-dsh.md); the read-only workbench mount was removed by [0004](0004-remove-workbench-mount-from-dsh.md); the sandbox mount path was moved by [0005](0005-dsh-sandbox-mount-under-home.md) and [0006](0006-same-sandbox-path-in-editor-and-dsh.md); the workbench copy is a clone that DSH can commit from, by [0007](0007-use-clone-for-workbench-work.md); and the state volumes were consolidated by [0008](0008-single-state-volume.md). The isolation boundary (no VS Code Server/IPC, no host Docker socket) still holds.

## Context

Running an AI coding agent inside the VS Code `editor` container puts it in the same trust domain as the VS Code Server. The server can ask the desktop client to open files or URLs, open local terminals, and use forwarded credentials; the `vscode-*.sock` and `vscode-remote-containers-ipc-*.sock` sockets are part of that bridge. Dev Containers are not a host-isolation boundary.

## Decision

Run DeepSeek Harness as a separate `dsh` service:

- No VS Code Server, IPC sockets, host bridge, or sudo.
- `cap_drop: ALL`, `no-new-privileges`.
- Mounts the workbench repo read-only, `/workspaces/ai-sandbox` read-write (`rslave`), and its own state volume.
- AI VS Code extensions (Claude Code, Cline, etc.) are not installed or supported in `editor`.

## Consequences

- The agent can read the workbench but cannot modify host-side scripts (`ai-attach`/`ai-detach`), `local.code-workspace`, or `.devcontainer/`.
- Target repositories remain writable so the agent can do its work.
- DSH still has network access (needed for model APIs) and is not a VM.
- Editing the workbench itself requires an attached separate worktree and host-side commits.
- DSH sessions and credentials stay in the `ai-devbox-dsh-home` volume and are not shared via Git.

## Alternatives considered

- Running the agent in the `editor` extension host: rejected; it would sit inside the host bridge's trust domain.
- Removing the repo mount from `dsh`: rejected in favor of a read-only mount so the agent can read the workbench.
- Mounting the repo read-write: rejected; the agent could alter host-side helpers.
