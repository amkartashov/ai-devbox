# 0004 — Remove the workbench mount from `dsh`

## Status

Accepted. The sandbox mount path and `working_dir` were moved by [0005](0005-dsh-sandbox-mount-under-home.md) and [0006](0006-same-sandbox-path-in-editor-and-dsh.md); workbench work uses a clone rather than a linked worktree by [0007](0007-use-clone-for-workbench-work.md); the state volumes were consolidated by [0008](0008-single-state-volume.md).

## Context

`dsh` previously mounted the `ai-devbox` checkout read-only at `/workspaces/ai-devbox`. That was a convenience while the workbench was maintained directly from the main checkout. It was not a hard boundary once `SYS_ADMIN` and passwordless sudo were added, because root may be able to remount the read-only bind.

Workbench changes are already made in an attached git worktree under `/workspaces/ai-sandbox/`, and the host-side helpers (`ai-attach`/`ai-detach`) run on the host, not in `dsh`. The DSH Web UI chooses the workspace for each session, so DSH does not need the main checkout to work on a target repository.

## Decision

- Remove the `..` → `/workspaces/ai-devbox` bind from the `dsh` service; the `editor` service keeps its mount for VS Code.
- Set the `dsh` service `working_dir` to `/workspaces/ai-sandbox`.
- Stop creating `/workspaces/ai-devbox` in the `dsh` image.
- For workbench work, add the attached worktree (for example `/workspaces/ai-sandbox/ai-devbox-work`) as the DSH Web UI workspace and start a new session there. Do not copy or migrate old sessions.
- Update the README, `AGENTS.md`, and `ai-memory` to describe the reduced exposure.

## Consequences

- `dsh` cannot read the main `ai-devbox` checkout, host-side helpers, `local.code-workspace`, or `.devcontainer/`.
- The read-only-mount guardrail concern no longer applies; the workbench is exposed only through an explicitly attached worktree in `/workspaces/ai-sandbox`.
- DSH sessions and workspaces previously tied to `/workspaces/ai-devbox` become unavailable for workbench edits; new sessions must select a mounted workspace. Session history remains in the `ai-devbox-dsh-home` volume.
- The `dsh` image no longer has a `/workspaces/ai-devbox` directory; its image build and entrypoint are unchanged otherwise.
- Passwordless sudo and rootless Podman remain; root can still modify the attached worktree and target repositories under `/workspaces/ai-sandbox/`.

## Alternatives considered

- Keep the read-only main mount: rejected; it added exposure without being a reliable boundary after sudo.
- Mount only `AGENTS.md` and `docs/ai-memory` read-only: unnecessary; the attached worktree already contains them and sessions can select it as the workspace.
- Copy existing sessions to the worktree workspace: rejected; sessions are keyed by workspace/cwd, and the user chose to start a new session instead.
