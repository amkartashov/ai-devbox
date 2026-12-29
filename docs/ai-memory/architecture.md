# Architecture

## What runs

`.devcontainer/compose.yaml` defines two services in the Dev Containers Compose project:

- `editor` (`container_name: ai-devbox-editor`) — VS Code Server and the developer's terminal. Mounts the repo and sandbox, plus the `ai-devbox-vscode-server` volume.
- `dsh` (`container_name: ai-devbox-dsh`) — DeepSeek Harness Web UI on port 3080. No VS Code Server, no IPC sockets. Runs as `vscode`, which has passwordless sudo; rootless Podman requires Docker's default capabilities plus `SYS_ADMIN`, `seccomp=unconfined`, `/dev/fuse`, `/dev/net/tun`, and disabling `no-new-privileges`. Setuid is retained for `sudo`, `newuidmap`, `newgidmap`, and `fusermount3`, and stripped from other helpers. Mounts only the sandbox at `/home/vscode/projects` read-write and the `ai-devbox-dsh-state` volume at `/state`; the entrypoint symlinks `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers` into the volume. The `ai-devbox` checkout is not mounted. Its working directory is `/home/vscode/projects`.

`.devcontainer/devcontainer.json` selects `service: editor`, runs both services, forwards `dsh:3080` (auto-open once), and waits for the DSH port in `postStartCommand`.

## Mounts

| Host path | `editor` | `dsh` |
| --- | --- | --- |
| repo root | `/workspaces/ai-devbox` (rw) | — (not mounted) |
| `ai-sandbox/` | `/home/vscode/projects` (rw, `rslave`) | `/home/vscode/projects` (rw, `rslave`) |
| VS Code state | volume `ai-devbox-vscode-server` → `/home/vscode/.vscode-server` | — |
| DSH state | — | volume `ai-devbox-dsh-state` → `/state`; entrypoint symlinks `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers` into it; `/state/gitconfig/<name>` holds per-project Git identities |

Target repositories are bind-mounted by the host helper at `ai-devbox/ai-sandbox/<name>`, so they appear in both `editor` and `dsh` at `/home/vscode/projects/<name>`. The path is under the `vscode` home directory so DSH's workspace picker can browse attached repos and `local.code-workspace` entries match DSH workspaces. The `rslave` propagation on `ai-sandbox` is what makes new binds visible without restarting containers. The path moved from `/workspaces/ai-sandbox` in [0005](decisions/0005-dsh-sandbox-mount-under-home.md) (dsh) and [0006](decisions/0006-same-sandbox-path-in-editor-and-dsh.md) (editor).

DSH sessions start in a workspace selected in the Web UI. For workbench work, add the attached clone (for example `/home/vscode/projects/ai-devbox-work`) as the workspace; the clone's `.git` is inside the mount, so DSH can commit. `/workspaces/ai-devbox` is not available in `dsh`.

## Host helper (`scripts/ai-repo.sh`)

- `ai-attach <path>` — `sudo mount --bind` the source directory into `ai-devbox/ai-sandbox/<basename>` and add `<name>` → `/home/vscode/projects/<name>` to `local.code-workspace`. When the `dsh` container is running, it also resolves the host project's `git -C user.name`/`user.email`, writes `/state/gitconfig/<basename>`, and adds an `includeIf` entry for `/home/vscode/projects/<basename>/` to DSH's `~/.gitconfig`.
- `ai-detach <name>` — unmount, remove the now-empty directory, and remove the workspace entry.
- `dsh-open` — open the URL from `~/.dsh/web-url.txt` in the DSH container.
- `dsh-logs` — follow the DSH container logs.

Workspace updates go through `scripts/ai-workspace.py` (Python 3 preferred) or an inline `jq` fallback. `AI_WORKSPACE_FILE` overrides the workspace file path.

## Container builds inside `dsh`

Rootless Podman is installed in the `dsh` image and runs as `vscode`; there is no Docker daemon or host socket. The image provides `/etc/subuid` and `/etc/subgid` entries for `vscode`, a runtime directory (`XDG_RUNTIME_DIR=/run/user/1000`), and a volume-backed image store at `/state/.local/share/containers` (symlinked from `~/.local/share/containers`).

The Compose service keeps Docker's default capabilities plus `SYS_ADMIN`, sets `seccomp=unconfined`, maps `/dev/fuse` and `/dev/net/tun`, removes `no-new-privileges`, and strips setuid from login/mount helpers except `sudo`, `newuidmap`, `newgidmap`, and `fusermount3`. Because `/proc/sys` is read-only in `dsh`, the image clears Podman's default sysctls (`/etc/containers/containers.conf.d/ai-devbox.conf`) and Compose sets `BUILDAH_ISOLATION=chroot` and `BUILDAH_FORMAT=docker` for builds. This is documented in [decisions/0002-rootless-podman-in-dsh.md](decisions/0002-rootless-podman-in-dsh.md); keep the exception narrow.

## Sudo

`vscode` has passwordless sudo via `/etc/sudoers.d/vscode` (`vscode ALL=(ALL:ALL) NOPASSWD:ALL`) so the agent can install software inside the container. DSH's own tool sandbox sets `no_new_privs` and restricts writes when the session file policy is not full access, so agent-run `sudo` and rootless Podman require a full-access session. Installed packages and other root-filesystem changes are lost on rebuild. Root in `dsh` has Docker's default capabilities plus `SYS_ADMIN` and can modify `/home/vscode/projects/`; the main `ai-devbox` checkout is not mounted. This Compose service does not remap container root to a non-root host UID; that would require running DSH inside its own rootless user namespace. See [decisions/0003-passwordless-sudo-in-dsh.md](decisions/0003-passwordless-sudo-in-dsh.md) and [decisions/0004-remove-workbench-mount-from-dsh.md](decisions/0004-remove-workbench-mount-from-dsh.md).

## Flows

- **First run:** VS Code builds `editor` and `dsh` images, starts both services, and forwards port 3080.
- **Attach:** host bind mount, workspace entry, and per-project DSH Git identity when the `dsh` container is running; reload VS Code to add the folder; both containers see the same directory at `/home/vscode/projects/<name>` through `rslave` propagation.
- **Workspaces:** DSH sessions start in the workspace selected in the Web UI (for example a target repo or the attached clone `/home/vscode/projects/ai-devbox-work`); `/workspaces/ai-devbox` is not mounted.
- **Container builds:** DSH runs `podman build`/`podman run` against paths under `/home/vscode/projects` (target repos and attached clones); images live in the `ai-devbox-dsh-state` volume at `/state/.local/share/containers` (vfs storage driver; builds use chroot isolation by default).
- **Working on the workbench:** the main checkout is not mounted; DSH edits an attached clone under `/home/vscode/projects` and can commit there; a human syncs the clone's commits into the main checkout on the host. DSH's per-project Git identities come from `/state/gitconfig/<name>` via `includeIf` entries written by `ai-attach`, leaving the clone's config host-inherited.
- **Security boundary:** DSH is intentionally outside the VS Code Server/IPC trust domain; see [decisions/0001-dsh-sidecar-isolation.md](decisions/0001-dsh-sidecar-isolation.md), [decisions/0002-rootless-podman-in-dsh.md](decisions/0002-rootless-podman-in-dsh.md), [decisions/0003-passwordless-sudo-in-dsh.md](decisions/0003-passwordless-sudo-in-dsh.md), and [decisions/0004-remove-workbench-mount-from-dsh.md](decisions/0004-remove-workbench-mount-from-dsh.md).

## See also

- `README.md` for user-facing setup and usage.
- `AGENTS.md` for agent working rules.
