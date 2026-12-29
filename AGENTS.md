# Agent Instructions

This repository is `ai-devbox`, a workbench for running DeepSeek Harness (DSH) against local repositories. Read [docs/ai-memory/INDEX.md](docs/ai-memory/INDEX.md) before changing code or documentation.

## Shared memory

- Curated project knowledge lives in `docs/ai-memory/`. Treat it as reviewed documentation: read what is relevant, and update it when a change alters architecture, conventions, or known pitfalls.
- Never put credentials, API keys, session transcripts, or raw tool output in `docs/ai-memory/` or anywhere else in the repo. DSH runtime state lives in the `ai-devbox-dsh-state` volume (`/state`), outside Git.
- Propose memory updates alongside the code change they describe. Do not silently rewrite unrelated memory.

## Working rules

- The main checkout is not mounted in the `dsh` container. When working from DSH, edit the attached clone under `/home/vscode/projects/` and use that path as the DSH workspace. The clone has its own `.git` inside the mount, so DSH can commit; a human syncs those commits into the main checkout on the host (see README, "Working on `ai-devbox` with DSH").
- The workbench is only reachable through an attached clone under `/home/vscode/projects/`; target repositories there are writable. Use a clone, not a linked worktree, so `.git` is inside the sandbox and DSH can commit. The main `ai-devbox` checkout is not mounted.
- DSH state lives in the `ai-devbox-dsh-state` volume mounted at `/state`; the entrypoint symlinks `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers` into it. Per-project Git identity files are under `/state/gitconfig/`.
- DSH's Git identity is per attached project: `ai-attach` resolves the host project's `user.name`/`user.email` with `git -C`, writes them to `/state/gitconfig/<name>`, and adds an `includeIf` entry to DSH's `~/.gitconfig` (symlink to `/state/.gitconfig`). Do not set `user.name`/`user.email` in the clone. This requires the `dsh` container to be running; a DSH global `[user]` is only a fallback and can override the includes if added later.
- Preserve the security boundaries in the README. The `dsh` service must not gain a VS Code Server, IPC sockets, `privileged: true`, or a host Docker socket, and must not mount the main `ai-devbox` checkout. Rootless Podman deliberately needs `SYS_ADMIN`, Docker's default capabilities, `seccomp=unconfined`, `/dev/fuse`, and `/dev/net/tun`; passwordless sudo is intentionally enabled for container-local installs. Keep those exceptions narrow. Do not add Claude Code, Cline, or other AI VS Code extensions.
- The `vscode` user has passwordless sudo for container-local package installs. Installs are lost when the dev container is rebuilt; add persistent tools to the DSH Dockerfile (in the clone). Do not use sudo to reach host-side files; the main checkout is not mounted.
- DSH's tool sandbox sets `no_new_privs` and restricts writes when its file policy is not full access, which blocks `sudo` and rootless Podman (`newuidmap`/`/run/user/1000`). Use a full-access session for `sudo` and `podman`.
- Host helpers (`scripts/ai-repo.sh`, `scripts/ai-workspace.py`) and the mount layout in `.devcontainer/compose.yaml` must stay consistent with the paths in the README: the repo at `/workspaces/ai-devbox` and the sandbox at `/home/vscode/projects` in both `editor` and `dsh`. The host source directory is `ai-sandbox/`.
- `container_name` values are part of the interface: `scripts/ai-repo.sh` and the README commands reference `ai-devbox-dsh`; `editor` is `ai-devbox-editor`.
- Use `local.code-workspace` for personal workspace configuration; never commit it.

## Checks

Docker is not available inside the `dsh` container. Rootless `podman` is available there for testing target-repo image builds and running images; rebuilding the workbench's own dev container still happens from the host. `podman build` defaults to chroot isolation (`BUILDAH_ISOLATION=chroot`); use `--isolation=rootless --network=host` if you need the OCI runtime. Run what applies before handing off:

```bash
bash -n scripts/ai-repo.sh scripts/devcontainer/postStart.sh scripts/devcontainer/postAttach.sh .devcontainer/dsh/entrypoint.sh
python3 -c 'import ast, pathlib; ast.parse(pathlib.Path("scripts/ai-workspace.py").read_text())'
```

Validate YAML/JSON for the `.devcontainer/` files, and keep the README table of contents in sync with its headings.
