# Conventions

## Paths and names

- Repo in the `editor` container: `/workspaces/ai-devbox`. The `dsh` container does not mount it. Both containers mount the sandbox at `/home/vscode/projects` (under the `vscode` home directory, so DSH's workspace picker can browse it).
- Target repo path: `/home/vscode/projects/<repo-name>` in both `editor` and `dsh`; host source: `ai-devbox/ai-sandbox/<repo-name>`.
- DSH sessions start in a Web UI workspace; for workbench work select the attached clone (for example `/home/vscode/projects/ai-devbox-work`). The clone's `.git` is inside the mount, so DSH can commit.
- Services: `editor`, `dsh`. Containers: `ai-devbox-editor`, `ai-devbox-dsh`.
- DSH state volume: `ai-devbox-dsh-state`, mounted at `/state`; the entrypoint symlinks `/home/vscode/.dsh`, `/home/vscode/.gitconfig`, and `/home/vscode/.local/share/containers` into it.
- DSH home: `/home/vscode/.dsh` → `/state/.dsh`; Podman image store: `/home/vscode/.local/share/containers` → `/state/.local/share/containers`; Git identity: `/home/vscode/.gitconfig` → `/state/.gitconfig`.
- Per-project DSH Git identity: `ai-attach` writes `/state/gitconfig/<name>` from the host project's `git -C user.name`/`user.email` and adds an `includeIf "gitdir:/home/vscode/projects/<name>/"` entry to DSH's `~/.gitconfig`.
- Helper functions: `ai-attach`, `ai-detach`, `dsh-open`, `dsh-logs`; they live in `scripts/ai-repo.sh` and are sourced from the host shell.
- Do not mount the main `ai-devbox` checkout in `dsh`; the workbench is reached through an attached clone under `/home/vscode/projects`. In `editor`, keep the repo at `/workspaces/ai-devbox` and never mount the sandbox over it.
- The old `/workspaces/ai-sandbox` path is retired; update existing `local.code-workspace` entries to `/home/vscode/projects/...` manually.

## Code

- Shell: bash, sourced file style; `AI_DEVBOX_DIR` anchors repo files. Helpers must be safe to source from a host shell and should not exit on success paths.
- Python: standard library only (`scripts/ai-workspace.py`), atomic writes via `os.replace`, preserve file mode.
- Prefer `python3`, fall back to `jq`; never require both.
- Container tooling in `dsh` is rootless Podman; do not add a Docker daemon, `/var/run/docker.sock`, or `privileged: true`. Keep the capability/device exception in Compose to what Podman needs. Do not remove the sysctl drop-in or unmask `/proc`; builds default to chroot isolation to work within the read-only `/proc/sys`.
- `vscode` has passwordless sudo for container-local installs. Installs are ephemeral across rebuilds; add persistent tools to the DSH Dockerfile. Do not use sudo to reach host-side files; the main checkout is not mounted.
- DSH's tool sandbox sets `no_new_privs` and restricts writes when its file policy is not full access; use a full-access session for `sudo` and `podman`.
- Examples and docs use `podman` and fully qualified images (`docker.io/...`) rather than `docker`.
- Dockerfiles use BuildKit cache mounts for apt (and npm in `dsh`); remove `docker-clean` in its own layer so the caches persist.
- Pin the DSH version with `ARG DSH_VERSION`.
- Keep `# syntax=docker/dockerfile:1` at the top of the Dockerfiles.

## Documentation

- `README.md` has a table of contents covering sections and subsections; update anchors when headings change.
- Curated memory lives in `docs/ai-memory/`; agent instructions live in `AGENTS.md`.
- Keep the README and memory factual; if they disagree with the code, fix them.

## Git

- `local.code-workspace` and `ai-sandbox/*` are ignored; never commit them.
- Workbench work uses a clone under `ai-sandbox` (created with `--no-hardlinks`), not a linked worktree, so `.git` is inside the mount and DSH can commit. The clone's `origin` is the host checkout path, so DSH cannot push; sync commits into the main checkout from the host.
- DSH Git identity is per attached project: `ai-attach` copies the host project's `user.name`/`user.email` (resolved with `git -C`) into `/state/gitconfig/<name>` and adds an `includeIf` entry to DSH's `~/.gitconfig`; do not set identity in the clone, so host-side Git still inherits the host global config. This requires the `dsh` container to be running. A DSH global `[user]` is only a fallback and can override the includes if added later.
- Commit messages: short imperative subject; body explains what and why. Examples: `Cache apt and npm installs in Docker builds`, `Make ai-devbox read-only in the DSH container`.
- Security-relevant changes should state the trust-boundary impact in the body.
