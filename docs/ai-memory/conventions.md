# Conventions

## Paths and names

- Repo in containers: `/workspaces/ai-devbox`. Sandbox: `/workspaces/ai-sandbox`.
- Target repo path: `/workspaces/ai-sandbox/<repo-name>`.
- Services: `editor`, `dsh`. Containers: `ai-devbox-editor`, `ai-devbox-dsh`.
- DSH home inside the container: `/home/vscode/.dsh`, backed by `ai-devbox-dsh-home`.
- Helper functions: `ai-attach`, `ai-detach`, `dsh-open`, `dsh-logs`; they live in `scripts/ai-repo.sh` and are sourced from the host shell.
- Keep `/workspaces/ai-sandbox` and `/workspaces/ai-devbox` distinct; do not mount either over the other.

## Code

- Shell: bash, sourced file style; `AI_DEVBOX_DIR` anchors repo files. Helpers must be safe to source from a host shell and should not exit on success paths.
- Python: standard library only (`scripts/ai-workspace.py`), atomic writes via `os.replace`, preserve file mode.
- Prefer `python3`, fall back to `jq`; never require both.
- Dockerfiles use BuildKit cache mounts for apt (and npm in `dsh`); remove `docker-clean` in its own layer so the caches persist.
- Pin the DSH version with `ARG DSH_VERSION`.
- Keep `# syntax=docker/dockerfile:1` at the top of the Dockerfiles.

## Documentation

- `README.md` has a table of contents covering sections and subsections; update anchors when headings change.
- Curated memory lives in `docs/ai-memory/`; agent instructions live in `AGENTS.md`.
- Keep the README and memory factual; if they disagree with the code, fix them.

## Git

- `local.code-workspace` and `ai-sandbox/*` are ignored; never commit them.
- DSH cannot commit from an attached worktree (git metadata is on the host and the main repo is read-only in DSH). Commit from the host.
- Commit messages: short imperative subject; body explains what and why. Examples: `Cache apt and npm installs in Docker builds`, `Make ai-devbox read-only in the DSH container`.
- Security-relevant changes should state the trust-boundary impact in the body.
