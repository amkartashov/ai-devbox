# 0009 — Copy the host Git identity into DSH per attached project

## Status

Accepted. Amends the Git identity handling in [0007](0007-use-clone-for-workbench-work.md); extends the state layout in [0008](0008-single-state-volume.md) with `/state/gitconfig`.

## Context

DSH has its own Git config, separate from the host. Setting `user.name`/`user.email` in the clone's local config would override the host's global identity for that clone. The host can resolve an identity per repository (local config, global config, or `includeIf`), and attached projects should use that same identity inside DSH without touching the clone.

## Decision

- `ai-attach` resolves the attached project's effective `user.name`/`user.email` on the host with `git -C <path>`.
- It writes them to `/state/gitconfig/<name>` in the DSH state volume.
- It adds or replaces an `includeIf "gitdir:/home/vscode/projects/<name>/"` entry in DSH's `~/.gitconfig` pointing to `/state/gitconfig/<name>`.
- The step uses `docker exec` into the running `dsh` container. If the container is not running or the state volume/symlinks are not ready, `ai-attach` warns and skips the identity step without failing the mount.
- The clone's local Git config is not modified.
- A DSH global `[user]` remains only a fallback for repositories without a per-project include. Since includeIf sections are appended, a global `[user]` added later can override them.
- `ai-detach` does not remove per-project includeIf entries or `/state/gitconfig/<name>`.

## Consequences

- DSH commits in an attached project use the host project's identity.
- Host identity changes require re-running `ai-attach` for that project.
- `ai-attach` needs Docker and a running `dsh` container for the identity step; mount and workspace updates still work without them.
- Identity files live in the state volume and survive dev container rebuilds.
- Detached projects leave `includeIf` entries and `/state/gitconfig/<name>` behind until removed manually.
- The trust boundary is unchanged: only `user.name`/`user.email` are copied into the private state volume.

## Alternatives considered

- Set the identity in the clone's local config: rejected; it would override the host identity for that clone.
- Use a single DSH-wide global identity: rejected; it loses per-project identities.
- Mount the host's global Git config into `dsh`: rejected; it exposes host config and does not provide per-project control.
- Configure each project manually inside DSH: rejected; `ai-attach` should preserve the host's effective identity automatically.
