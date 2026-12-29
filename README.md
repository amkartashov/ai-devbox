# ai-devbox

Workbench for running **DeepSeek Harness** against local repositories via `--bind` mounts, without polluting target repos. DSH runs as the `dsh` sidecar service in the dev container's Compose project, with no VS Code Server, so it has no access to VS Code's host IPC bridge.

> **Warning:** Do not install or run Claude Code, Cline, or other AI coding extensions in the `editor` container if you rely on host isolation. They execute inside that container's extension host with shell access and can use VS Code's host bridge to act on your host machine; VS Code's Dev Containers/Remote model is not a host-isolation boundary. AI VS Code extensions are deliberately not installed by this setup; if you previously installed them, uninstall them from VS Code. Use the isolated `dsh` sidecar instead. See [microsoft/vscode-remote-release#11446](https://github.com/microsoft/vscode-remote-release/issues/11446), [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/), and [Daniel Demmel's write-up](https://www.danieldemmel.me/blog/coding-agents-in-secured-vscode-dev-containers).

## Table of Contents

- [Why `ai-devbox`?](#why-ai-devbox)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
  - [1. Clone and initialize workspace config](#1-clone-and-initialize-workspace-config)
  - [2. Configure host helper functions](#2-configure-host-helper-functions)
  - [3. Attach a target repository and open the dev container](#3-attach-a-target-repository-and-open-the-dev-container)
- [Daily Usage (`scripts/ai-repo.sh`)](#daily-usage-scriptsai-reposh)
- [Agent Setup](#agent-setup)
  - [DeepSeek Harness (`dsh`) — isolated sidecar](#deepseek-harness-dsh--isolated-sidecar)
  - [Container builds (`podman`)](#container-builds-podman)
- [Security model](#security-model)
- [Sharing AI memory](#sharing-ai-memory)
- [Working on `ai-devbox` with DSH](#working-on-ai-devbox-with-dsh)
  - [Create and attach the AI clone (on the host)](#create-and-attach-the-ai-clone-on-the-host)
  - [Edit and commit with DSH](#edit-and-commit-with-dsh)
  - [Sync into the main checkout](#sync-into-the-main-checkout)
  - [Clean up](#clean-up)

---

## Why `ai-devbox`?

* **Separate AI runtime:** DSH runs as the `dsh` service, an isolated container with no VS Code Server and no IPC sockets. It sees only the repositories mounted under `/home/vscode/projects/` and its own state volumes; the `ai-devbox` checkout itself is not mounted.
* **Container builds without the host daemon:** rootless Podman in the `dsh` container can build project images and run containers without mounting `/var/run/docker.sock` or exposing the host Docker daemon.
* **Scoped repo exposure:** The `dsh` container sees only the writable repositories mounted under `/home/vscode/projects/` and its own state volumes; the `ai-devbox` checkout is outside `dsh`, and your host home directory, SSH keys, and unrelated repositories stay outside both containers.
* **Zero pollution of target repositories:** Work on Java, Terraform, Rust, or any other project without adding `.devcontainer/` or agent config files to their Git trees.
* **Live multi-repo workflow (WSL2):** Attach or detach projects on the fly using `mount --bind` without rebuilding the container.
* **Persistent agent state:** Named Docker volumes preserve DeepSeek Harness settings, history, and authentication across container rebuilds.

---

## Prerequisites

* **Windows 11/10 with WSL2** (Ubuntu or another Linux distro)
* **Docker Desktop** with WSL2 integration enabled
* **Docker Compose v2** (bundled with Docker Desktop)
* **VS Code** with the Dev Containers extension (`ms-vscode-remote.remote-containers`)
* DeepSeek API key (configured in the DSH Web UI)
* **python3 or jq** on the host (optional; used by `ai-attach` to update `local.code-workspace`)

---

## Quick Start

### 1. Clone and initialize workspace config

```bash
git clone <your-repo-url> ~/ai-devbox
cd ~/ai-devbox
cp workspace.code-workspace.example local.code-workspace
```

The example workspace starts with no folders; `ai-attach` adds each mounted repository.

### 2. Configure host helper functions

Add the helper functions to `~/.bashrc` (or `~/.zshrc`):

```bash
source "$HOME/ai-devbox/scripts/ai-repo.sh"
```

Reload your shell:

```bash
source ~/.bashrc
```

### 3. Attach a target repository and open the dev container

```bash
ai-attach ~/code/your-project
code ~/ai-devbox/local.code-workspace
```

`ai-attach` bind-mounts the project and adds it to `local.code-workspace`; reload the VS Code window if it is already open. Its per-project DSH Git identity step needs the `dsh` container to be running, so on the first run re-run `ai-attach <path>` after the dev container starts.

When VS Code opens:

1. Run **Dev Containers: Reopen in Container** (`Ctrl+Shift+P`). The first run builds both images; VS Code starts `editor` and `dsh`, forwards `dsh:3080`, and opens the DSH Web UI.

---

## Daily Usage (`scripts/ai-repo.sh`)

* **Attach a repository** (bind-mounts it at `/home/vscode/projects/<repo-name>` in both containers and adds it to `local.code-workspace`):
  ```bash
  ai-attach ~/code/my-service
  ```
* **Detach a repository** (unmounts it and removes it from `local.code-workspace`):
  ```bash
  ai-detach my-service
  ```
* **Open DSH again** using the current launch URL (useful if the browser needs to sign in):
  ```bash
  dsh-open
  ```
* **Follow DSH logs:**
  ```bash
  dsh-logs
  ```

> `editor` and `dsh` are started and stopped together with the dev container; there is no separate start command.

> `ai-attach` and `ai-detach` update `local.code-workspace`; reload the VS Code window to apply the change. The workspace update needs `python3` or `jq` on the host.

> `ai-attach` also copies the project's effective host `user.name`/`user.email` (via `git -C`) into DSH at `/state/gitconfig/<repo-name>` and adds an `includeIf "gitdir:/home/vscode/projects/<repo-name>/"` entry to DSH's `~/.gitconfig`. This requires the `dsh` container to be running; otherwise it warns and skips the identity step.

> **Path change:** both containers now mount the sandbox at `/home/vscode/projects`. Rebuild/recreate the dev container after pulling this change to apply the new mounts. Update existing `/workspaces/ai-sandbox/<name>` entries in `local.code-workspace` to `/home/vscode/projects/<name>` manually and reload VS Code; DSH workspaces that still point at `/workspaces/ai-sandbox/...` must be re-added under `/home/vscode/projects/...`.

> **Note:** Linux `--bind` mounts reset when WSL2 restarts (`wsl --shutdown` or Windows reboot). Re-run `ai-attach <path>` after a reboot. Both containers mount the sandbox at `/home/vscode/projects/` with `rslave` propagation, so newly attached repositories are visible without restarting them; if one still does not appear, restart the dev container.

---

## Agent Setup

### DeepSeek Harness (`dsh`) — isolated sidecar

DSH runs as the `dsh` service in the dev container Compose project. It has no VS Code Server or IPC sockets and runs as `vscode` (uid 1000), which has passwordless sudo. It mounts the sandbox at `/home/vscode/projects/` read-write (under the `vscode` home directory, so DSH's workspace picker can browse attached repositories) and the single `ai-devbox-dsh-state` volume at `/state`; the entrypoint symlinks `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers` into that volume. The `ai-devbox` checkout is not mounted in `dsh`.

For rootless Podman, the service keeps Docker's default capabilities plus `SYS_ADMIN` in the bounding set, uses `seccomp=unconfined`, receives `/dev/fuse` and `/dev/net/tun`, and turns off `no-new-privileges` so `newuidmap`/`newgidmap`, `fusermount3`, and `sudo` can run. The image removes setuid from the login and mount helpers; only the UID-mapping, FUSE, and sudo helpers keep it. There is no `--privileged`, no host Docker socket, and no host PID/network namespace. See [Security model](#security-model).

* **Start/stop:** It starts and stops with the dev container; VS Code forwards `dsh:3080` and opens `http://localhost:3080` once per session.
* **Web UI:** configure your DeepSeek API key in **Settings → Models**. The key is stored in `~/.dsh/.credentials.yaml`, which is under `/state/.dsh` in the `ai-devbox-dsh-state` volume. The launch URL is also written to `~/.dsh/web-url.txt` inside the container (`dsh-open` reads it).
* **Workspaces:** sessions start in a workspace selected in the DSH Web UI. Add a mounted repository, or for workbench work the attached clone at `/home/vscode/projects/ai-devbox-work`, as a workspace; `/workspaces/ai-devbox` is no longer mounted.
* **Logs:** `dsh-logs`; the log is also at `~/.dsh/web.log` inside the container.
* **Version:** set `ARG DSH_VERSION` in `.devcontainer/dsh/Dockerfile`, then rebuild the dev container.
* **Sudo:** the `vscode` user has passwordless sudo (`vscode ALL=(ALL:ALL) NOPASSWD:ALL`) for container-local package installs. DSH's own file sandbox can still block `sudo` when the session policy is not full access; use a full-access session for agent-run sudo commands. Installed packages and other root-filesystem changes are lost when the dev container is rebuilt; add tools to `.devcontainer/dsh/Dockerfile` if they should persist. See [Security model](#security-model).
* **Headless terminal session:**
  ```bash
  docker exec -it ai-devbox-dsh sh -c 'cd /home/vscode/projects/my-service && dsh --profile headless "summarize this repo"'
  ```

> **State volume:** DSH state lives in the single `ai-devbox-dsh-state` volume mounted at `/state`; the entrypoint symlinks `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers` into it. `ai-attach` stores per-project Git identity files under `/state/gitconfig/`. Existing `ai-devbox-dsh-home`/`ai-devbox-dsh-podman` data is not migrated automatically; see [decision 0008](docs/ai-memory/decisions/0008-single-state-volume.md) for the manual copy commands. Only the `.dsh` data is needed to preserve sessions and credentials.

### Container builds (`podman`)

The `dsh` image includes rootless Podman, Buildah, `fuse-overlayfs`, `slirp4netns`, and `uidmap`, so the agent can build images and run containers without a Docker daemon. Images and build output live in the `ai-devbox-dsh-state` volume at `/state/.local/share/containers` (symlinked from `~/.local/share/containers`).

```bash
podman info
podman build -t my-app /home/vscode/projects/my-app
podman run --rm my-app
```

* Build contexts must live under `/home/vscode/projects/` (including attached clones); the `ai-devbox` checkout is not visible in `dsh`.
* Use `podman` instead of `docker`: there is no Docker daemon, `/var/run/docker.sock`, or `docker` CLI. Docker-specific features such as `buildx` are unavailable.
* The supported mode is rootless Podman as `vscode`; rootful `sudo podman` is not configured or verified.
* Use fully qualified image names (for example `docker.io/library/alpine:3.20`) if short-name resolution prompts or fails.
* Default container sysctls are cleared in the image (`/etc/containers/containers.conf.d/ai-devbox.conf`) because `/proc/sys` is read-only inside `dsh`; `podman run` works without extra flags.
* `podman build` defaults to Buildah `chroot` isolation for the same reason (`BUILDAH_ISOLATION=chroot`), and to Docker image format (`BUILDAH_FORMAT=docker`) so Dockerfile `SHELL` instructions are honored. For the OCI runtime, use `podman build --isolation=rootless --network=host`.
* Images use the `vfs` storage driver in this nested environment, so they consume more disk than they would under Docker's `overlay2`.
* `/sys/fs/cgroup` is mounted read-only inside `dsh`, so cgroup limits may be unavailable. If a command fails on cgroup setup, try `--cgroups=disabled`.
* Podman may print a harmless warning that `/` is not a shared mount.
* The image store is persistent; clean it with `podman system prune -a` and `podman rmi` when needed.
* Rootless Podman is not a VM: containers run in nested user namespaces with the same `/home/vscode/projects/` files and network access as the agent.

---

## Security model

VS Code's remote/Dev Containers model is not a security boundary. The VS Code Server in the editor container can ask your desktop client to open files or URLs, open local terminals, and use forwarded credentials; the `vscode-*.sock` and `vscode-remote-containers-ipc-*.sock` sockets are part of that bridge. See [issue #11446](https://github.com/microsoft/vscode-remote-release/issues/11446) and [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/).

This repo removes DSH from that trust domain: the `dsh` service has no VS Code Server, IPC sockets, or host bridge. The service does not mount the `ai-devbox` checkout; it sees only `/home/vscode/projects/` and its own volumes, so host-side helper scripts (`ai-attach`/`ai-detach`) and `local.code-workspace` are not visible.

`dsh` is no longer a minimal, locked-down container. It has two deliberate relaxations:

* **Rootless Podman:** the service has `SYS_ADMIN` plus Docker's default capabilities in its bounding set, uses `seccomp=unconfined`, and receives `/dev/fuse` and `/dev/net/tun`. `no-new-privileges` is off so the setuid `newuidmap`/`newgidmap`, `fusermount3`, and `sudo` helpers can run; the image strips setuid from `su`, `mount`, `umount`, `passwd`, and the other login helpers.
* **Passwordless sudo:** `vscode` can run commands as root. Root inside the container has the default capabilities plus `SYS_ADMIN`, so it can install software, change container-local configuration, and modify anything under `/home/vscode/projects/`. Installed packages and other rootfs changes are lost when the dev container is rebuilt. The `ai-devbox` checkout is not mounted, so sudo does not expose host-side helper scripts or `local.code-workspace`.

The service still does not use `privileged: true` and has no host Docker socket or host PID/network namespace. Docker's `userns-remap` is a daemon-wide setting and Compose has no per-service mapping; a daemon-wide remap would also shift UID ownership of the bind mounts. Container root is therefore root in the Docker Desktop Linux VM, not a non-root UID on the host. Mapping root to a non-root host UID would require DSH to run inside a rootless user namespace (for example, its own rootless Podman/Docker container) rather than this Compose service.

Podman containers run in nested user namespaces and can reach the same `/home/vscode/projects/` files and network as the agent; treat the agent container as a build environment, not as a VM. The service still has network access (needed for model APIs), and the agent can pull and run images; it is not a VM.

AI VS Code extensions such as Claude Code and Cline are deliberately not installed by this repo. If you install them, they execute inside the editor container and remain inside that host bridge's trust boundary; see the warning at the top of this README.

---

## Sharing AI memory

Team knowledge lives in the repository, not in DSH's volume:

* `AGENTS.md` — project instructions loaded automatically by DSH for sessions whose workspace is the repository or the attached clone.
* `docs/ai-memory/` — curated, reviewed project memory (`INDEX.md`, `architecture.md`, `conventions.md`, `pitfalls.md`, `decisions/`).

Keep the DSH state volume (`ai-devbox-dsh-state`, including `/state/.dsh`) private: it holds sessions, caches, and `.credentials.yaml` and is not designed for sharing. Share reviewed documentation and handoff notes via Git or your issue tracker instead. See [docs/ai-memory/INDEX.md](docs/ai-memory/INDEX.md) for what belongs in memory and how to update it.

---

## Working on `ai-devbox` with DSH

The main `ai-devbox` checkout is not mounted in the `dsh` container. To let DSH work on the workbench, attach a separate clone under the sandbox. A clone has its own `.git` directory inside the mount, so DSH can commit; the host syncs those commits into the main checkout.

Use a clone rather than `git worktree add`: a linked worktree's `.git` file points into the main repository's git directory on the host, which DSH cannot see, so DSH cannot commit there.

### Create and attach the AI clone (on the host)

Run these commands from your `ai-devbox` checkout; the clone is created next to it at `../ai-devbox-work`.

```bash
git clone --no-hardlinks --branch main . ../ai-devbox-work
git -C ../ai-devbox-work switch -c dsh-work
ai-attach ../ai-devbox-work
```

`--no-hardlinks` keeps the clone's object store independent of the main repository's `.git`. If `../ai-devbox-work` already exists (for example from the old linked-worktree setup), sync any changes and remove it first. Commit any pending workbench changes on `main` before cloning if you want them in the clone.

Don't set `user.name`/`user.email` in the clone: clone-local config would override your host global Git identity for that clone. `ai-attach` configures a per-project DSH identity instead: it resolves the project's effective `user.name`/`user.email` on the host with `git -C`, writes them to `/state/gitconfig/<repo-name>`, and adds an `includeIf "gitdir:/home/vscode/projects/<repo-name>/"` entry to DSH's `~/.gitconfig` (symlinked to `/state/.gitconfig`). The clone's Git config stays clean, so host-side Git in the clone still inherits the host global config, and both the per-project files and includeIf entries live in the persisted `ai-devbox-dsh-state` volume.

The identity step requires the `dsh` container to be running when you run `ai-attach`; if it isn't, `ai-attach` warns and skips it. Re-run `ai-attach <path>` after the dev container is up. Rebuild/recreate the dev container after pulling this change to pick up the entrypoint and state-volume setup.

`ai-attach` mounts it at `/home/vscode/projects/ai-devbox-work` and adds it to `local.code-workspace`; reload VS Code if it is open. In the DSH Web UI, add `/home/vscode/projects/ai-devbox-work` as a workspace (or point an existing workspace at it) and start a new session there. The original `ai-devbox` checkout (`main`) is not visible to DSH.

### Edit and commit with DSH

Work in `/home/vscode/projects/ai-devbox-work`. The clone's `.git` is inside the mounted sandbox, so the agent can run Git normally, for example:

```bash
cd /home/vscode/projects/ai-devbox-work
git add -A
git commit -m "Describe the change"
```

DSH cannot push to the clone's `origin`: it points at the host checkout path, which is not mounted in the `dsh` container. Commit locally; sync from the host.

### Sync into the main checkout

From the `ai-devbox` checkout, fast-forward when `main` has not moved:

```bash
git switch main
git fetch ../ai-devbox-work dsh-work
git merge --ff-only FETCH_HEAD
```

If `main` has moved, rebase the clone first (from the `ai-devbox` checkout), then repeat the fast-forward commands above:

```bash
git -C ../ai-devbox-work fetch origin main
git -C ../ai-devbox-work rebase origin/main
```

To sync a single commit instead, from the `ai-devbox` checkout:

```bash
git fetch ../ai-devbox-work dsh-work
git cherry-pick <commit>
```

### Clean up

After syncing, detach the clone and remove its directory if you no longer need it (run these from the `ai-devbox` checkout):

The dev container keeps the sandbox mounted while it runs, so stop it (and close any DSH/VS Code session or host shell using the clone) before running `ai-detach`; otherwise `umount` reports `target is busy`. The per-project Git identity created by `ai-attach` (`/state/gitconfig/ai-devbox-work` and its `includeIf` entry) is not removed by `ai-detach`.

```bash
ai-detach ai-devbox-work
rm -rf ../ai-devbox-work
```

`rm -rf` deletes any unsynced commits or uncommitted changes in the clone. If you want to keep the clone for later changes, run only `ai-detach`; re-run `ai-attach ../ai-devbox-work` after a reboot.
