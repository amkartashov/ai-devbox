# 0005 — Move the `dsh` sandbox mount under `/home/vscode/projects`

## Status

Accepted. Amended by [0006](0006-same-sandbox-path-in-editor-and-dsh.md): the `editor` service now uses the same `/home/vscode/projects` mount.

## Context

DSH's Web UI creates new projects from the user's home directory (`/home/vscode`). The sandbox was mounted at `/workspaces/ai-sandbox`, outside that tree, so attached repositories did not appear when browsing for a new project. The `editor` service must keep its `/workspaces/ai-sandbox` mount because `local.code-workspace` and the host helper (`ai-attach`) refer to that path.

## Decision

- In `.devcontainer/compose.yaml`, mount the host `ai-sandbox/` directory in `dsh` at `/home/vscode/projects` (still read-write with `rslave` propagation) and set the `dsh` service `working_dir` to `/home/vscode/projects`.
- Keep the `editor` mount at `/workspaces/ai-sandbox`; `ai-attach` continues to write `/workspaces/ai-sandbox/<name>` entries to `local.code-workspace`.
- Create `/home/vscode/projects` in the `dsh` image instead of `/workspaces/ai-sandbox`.
- Use `/home/vscode/projects/<name>` as DSH workspace paths. Update the README, `AGENTS.md`, host-helper comments, and `ai-memory` to distinguish editor and DSH paths.
- The host source (`ai-devbox/ai-sandbox/<name>`) and the security boundary are unchanged.

## Consequences

- Attached repositories are under `$HOME` in `dsh`, so DSH's workspace picker can browse them.
- The two containers see the same host files at different paths: `editor` at `/workspaces/ai-sandbox/<name>`, `dsh` at `/home/vscode/projects/<name>`. Documentation must say which container it means.
- DSH workspaces created before this move point at `/workspaces/ai-sandbox/...`; that directory is empty in `dsh`. Add a new workspace under `/home/vscode/projects/...`; do not migrate old sessions.
- The `dsh` image no longer creates `/workspaces/ai-sandbox`, so a stale workspace path fails clearly instead of showing an empty directory.
- Container rebuild/recreate is needed to apply the `working_dir` and image changes; the bind-mount target change is already in the running service.
- Passwordless sudo, rootless Podman, and the excluded workbench checkout are unaffected.

## Alternatives considered

- Keep `/workspaces/ai-sandbox` and browse to it manually: rejected; it is outside the home directory shown by the DSH project picker.
- Move both containers to `/home/vscode/projects`: rejected; it would invalidate existing `local.code-workspace` entries and the `editor` convention.
- Mount the sandbox at both paths: rejected; it duplicates the same host directory under two names and keeps both path vocabularies alive.
- Symlink `/home/vscode/projects` to `/workspaces/ai-sandbox`: rejected; a direct bind mount is clearer and avoids relying on symlink behavior in the workspace picker.
