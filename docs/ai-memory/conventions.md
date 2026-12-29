# Conventions

## Paths and names

- Repo in the `editor` container: `/workspaces/ai-devbox`. The `dsh` container does not mount it. Both containers mount the sandbox at `/home/vscode/projects` (under the `vscode` home directory, so DSH's workspace picker can browse it).
- Target repo path: `/home/vscode/projects/<repo-name>` in both `editor` and `dsh`; host source: `ai-devbox/ai-sandbox/<repo-name>`.
- DSH sessions start in a Web UI workspace; for workbench work select the attached worktree (for example `/home/vscode/projects/ai-devbox-work`).
- Services: `editor`, `dsh`. Containers: `ai-devbox-editor`, `ai-devbox-dsh`.
- DSH home inside the container: `/home/vscode/.dsh`, backed by `ai-devbox-dsh-home`.
- DSH Podman image store: `/home/vscode/.local/share/containers`, backed by `ai-devbox-dsh-podman`.
- Helper functions: `ai-attach`, `ai-detach`, `dsh-open`, `dsh-logs`; they live in `scripts/ai-repo.sh` and are sourced from the host shell.
- Do not mount the main `ai-devbox` checkout in `dsh`; the workbench is reached through an attached worktree under `/home/vscode/projects`. In `editor`, keep the repo at `/workspaces/ai-devbox` and never mount the sandbox over it.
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
- DSH cannot commit from an attached worktree (git metadata is on the host and the main repo is not mounted in DSH). Commit from the host.
- Commit messages: short imperative subject; body explains what and why. Examples: `Cache apt and npm installs in Docker builds`, `Make ai-devbox read-only in the DSH container`.
- Security-relevant changes should state the trust-boundary impact in the body.
