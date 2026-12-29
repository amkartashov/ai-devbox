# 0007 — Use a clone, not a linked worktree, for workbench work

## Status

Accepted. Supersedes the linked-worktree instructions in [0004](0004-remove-workbench-mount-from-dsh.md). The Git identity handling is extended by [0009](0009-per-project-git-identity.md).

## Context

Workbench work used a linked git worktree attached under the sandbox. A linked worktree's `.git` file points into the main repository's git directory on the host, which is not mounted in `dsh`, so `git status` and `git commit` fail in the agent container. Commits had to be made on the host. The agent needs to be able to create commits from inside the sandbox.

A clone placed in the sandbox has its own `.git` directory inside the mounted host directory, so DSH can run Git normally. The main checkout remains unmounted.

## Decision

- From the `ai-devbox` checkout, create the workbench copy with `git clone --no-hardlinks --branch main . ../ai-devbox-work` and create a `dsh-work` branch.
- Configure the DSH Git identity in its own global config at `~/.gitconfig` (for example with `git config --global` inside `dsh` or via `docker exec`); the state layout is described in [0008](0008-single-state-volume.md). Do not set them in the clone: clone-local config would override the host's global `user.name`/`user.email` for that clone.
- Attach the clone with `ai-attach ../ai-devbox-work`; DSH edits and commits in `/home/vscode/projects/ai-devbox-work`.
- Use `--no-hardlinks` so the clone's object store is independent of the main repository's `.git` and DSH cannot reach main-repo object files through shared hardlinks.
- DSH commits locally. The clone's `origin` is the host checkout path and is not accessible inside `dsh`; from the `ai-devbox` checkout, the host syncs with `git fetch ../ai-devbox-work dsh-work` followed by `git merge --ff-only FETCH_HEAD` (or a cherry-pick), rebasing the clone on `origin/main` first if `main` has moved.
- Clean up with `ai-detach ai-devbox-work` and remove the clone directory once synced.
- Keep the main checkout unmounted; the security boundary is unchanged.

## Consequences

- DSH can inspect history and create commits in the clone; the host remains the place where commits are merged into `main`.
- Host and DSH keep separate Git identities: host-side Git in the clone still inherits the host's global config, and the DSH identity survives container rebuilds.
- The clone duplicates the repository contents in the sandbox and can be deleted after syncing.
- The clone and the main checkout can diverge; the host must sync or rebase.
- DSH still cannot reach the main checkout or push to the clone's host-path origin.
- The clone's `.git` is writable by DSH, but `--no-hardlinks` prevents shared object files with the main repository.

## Alternatives considered

- Linked worktree with host-side commits (0004): rejected; the worktree's git metadata is outside the sandbox, so DSH cannot commit.
- Set the Git identity in the clone: rejected; clone-local `user.name`/`user.email` would override the host's global (including `includeIf`) identity for that clone.
- Bind-mounting the main repository's git directory into `dsh`: rejected; it exposes host-side repository state beyond the workbench copy.
- Cloning from a remote repository so DSH can push directly: possible if credentials are configured, but it adds credentials to `dsh` and bypasses the host-side merge step; not the default.
- Mount the main checkout read-write: rejected by 0004.
