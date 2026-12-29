# Pitfalls

- **`ai-sandbox` needs its own `rslave` mount.** A nested host bind (for example `ai-sandbox/brx`) does not propagate into a container through the parent repo mount alone. Both services mount `../ai-sandbox` at `/workspaces/ai-sandbox` with `propagation: rslave`.
- **Attached repos disappeared after the path move.** Workspace entries and DSH sessions created before the move still point at `/workspaces/ai-devbox/ai-sandbox/...`. The current path is `/workspaces/ai-sandbox/...`.
- **Bind mounts do not survive a WSL2 restart.** Re-run `ai-attach <path>` after `wsl --shutdown` or a Windows reboot.
- **`sudo mount --bind` into a path inside the source causes a recursive mount.** Do not attach the main `~/ai-devbox` checkout to its own `ai-sandbox`; use a separate clone or git worktree.
- **Git worktree metadata is not available to DSH.** A linked worktree's `.git` file points into the main repo on the host, so `git status`/`commit` fail inside the container. Edit files and commit on the host; use `GIT_DIR=/workspaces/ai-devbox/.git/worktrees/<name>` only for read-only inspection.
- **The `dsh` container cannot write the workbench repo** (read-only by design). Do not "fix" this by mounting it read-write; errant agent edits to `scripts/ai-repo.sh` or `local.code-workspace` would affect the host.
- **`docker-clean` defeats apt cache mounts.** Remove `/etc/apt/apt.conf.d/docker-clean` before the apt step, or the BuildKit cache is wiped after every install.
- **Do not add `npm cache clean` or apt list cleanup** to steps that use cache mounts; it defeats reuse.
- **Fixed `container_name` values prevent multiple instances** of the Compose project. `ai-devbox-editor` and `ai-devbox-dsh` are part of the helper/README interface.
- **Python/jq are optional on the host.** Without one, attach/detach still mounts but prints a warning and skips the workspace update.
- **`docker` is unavailable inside the `dsh` container**, so image builds and container restarts cannot be tested from there.
- **VS Code extensions in `editor` are inside the host-bridge trust boundary.** Do not install AI coding extensions there; use the `dsh` sidecar.
