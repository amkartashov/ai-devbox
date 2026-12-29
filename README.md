# ai-devbox

Workbench for running **DeepSeek Harness** against local repositories via `--bind` mounts, without polluting target repos. DSH runs as the `dsh` sidecar service in the dev container's Compose project, with no VS Code Server, so it has no access to VS Code's host IPC bridge.

> **Warning:** Do not install or run Claude Code, Cline, or other AI coding extensions in the `editor` container if you rely on host isolation. They execute inside that container's extension host with shell access and can use VS Code's host bridge to act on your host machine; VS Code's Dev Containers/Remote model is not a host-isolation boundary. AI VS Code extensions are deliberately not installed by this setup; if you previously installed them, uninstall them from VS Code. Use the isolated `dsh` sidecar instead. See [microsoft/vscode-remote-release#11446](https://github.com/microsoft/vscode-remote-release/issues/11446), [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/), and [Daniel Demmel's write-up](https://www.danieldemmel.me/blog/coding-agents-in-secured-vscode-dev-containers).

## Table of Contents

- [Why `ai-devbox`?](#why-ai-devbox)
- [Repository Structure](#repository-structure)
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
  - [Create and attach the AI worktree (on the host)](#create-and-attach-the-ai-worktree-on-the-host)
  - [Edit with DSH](#edit-with-dsh)
  - [Commit on the host](#commit-on-the-host)
  - [Sync into the main worktree](#sync-into-the-main-worktree)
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

## Repository Structure

```text
ai-devbox/
├── .devcontainer/
│   ├── compose.yaml
│   ├── devcontainer.json
│   ├── Dockerfile
│   └── dsh/
│       ├── Dockerfile
│       └── entrypoint.sh
├── ai-sandbox/
│   └── .keep
├── docs/
│   └── ai-memory/
│       ├── INDEX.md
│       ├── architecture.md
│       ├── conventions.md
│       ├── pitfalls.md
│       └── decisions/
│           ├── 0001-dsh-sidecar-isolation.md
│           ├── 0002-rootless-podman-in-dsh.md
│           ├── 0003-passwordless-sudo-in-dsh.md
│           ├── 0004-remove-workbench-mount-from-dsh.md
│           ├── 0005-dsh-sandbox-mount-under-home.md
│           └── 0006-same-sandbox-path-in-editor-and-dsh.md
├── scripts/
│   ├── ai-repo.sh
│   ├── ai-workspace.py
│   └── devcontainer/
│       ├── postStart.sh
│       └── postAttach.sh
├── AGENTS.md
├── workspace.code-workspace.example
├── .gitignore
└── README.md
```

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

`ai-attach` bind-mounts the project and adds it to `local.code-workspace`; reload the VS Code window if it is already open.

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

> **Path change:** both containers now mount the sandbox at `/home/vscode/projects`. Rebuild/recreate the dev container after pulling this change to apply the new mounts. Update existing `/workspaces/ai-sandbox/<name>` entries in `local.code-workspace` to `/home/vscode/projects/<name>` manually and reload VS Code; DSH workspaces that still point at `/workspaces/ai-sandbox/...` must be re-added under `/home/vscode/projects/...`.

> **Note:** Linux `--bind` mounts reset when WSL2 restarts (`wsl --shutdown` or Windows reboot). Re-run `ai-attach <path>` after a reboot. Both containers mount the sandbox at `/home/vscode/projects/` with `rslave` propagation, so newly attached repositories are visible without restarting them; if one still does not appear, restart the dev container.

---

## Agent Setup

### DeepSeek Harness (`dsh`) — isolated sidecar

DSH runs as the `dsh` service in the dev container Compose project. It has no VS Code Server or IPC sockets and runs as `vscode` (uid 1000), which has passwordless sudo. It mounts the sandbox at `/home/vscode/projects/` read-write (under the `vscode` home directory, so DSH's workspace picker can browse attached repositories), the `ai-devbox-dsh-home` volume, and the `ai-devbox-dsh-podman` image store; the `ai-devbox` checkout is not mounted in `dsh`.

For rootless Podman, the service keeps Docker's default capabilities plus `SYS_ADMIN` in the bounding set, uses `seccomp=unconfined`, receives `/dev/fuse` and `/dev/net/tun`, and turns off `no-new-privileges` so `newuidmap`/`newgidmap`, `fusermount3`, and `sudo` can run. The image removes setuid from the login and mount helpers; only the UID-mapping, FUSE, and sudo helpers keep it. There is no `--privileged`, no host Docker socket, and no host PID/network namespace. See [Security model](#security-model).

* **Start/stop:** It starts and stops with the dev container; VS Code forwards `dsh:3080` and opens `http://localhost:3080` once per session.
* **Web UI:** configure your DeepSeek API key in **Settings → Models**. The key is stored in `~/.dsh/.credentials.yaml` in the `ai-devbox-dsh-home` volume. The launch URL is also written to `~/.dsh/web-url.txt` inside the container (`dsh-open` reads it).
* **Workspaces:** sessions start in a workspace selected in the DSH Web UI. Add a mounted repository, or for workbench work the attached worktree at `/home/vscode/projects/ai-devbox-work`, as a workspace; `/workspaces/ai-devbox` is no longer mounted.
* **Logs:** `dsh-logs`; the log is also at `~/.dsh/web.log` inside the container.
* **Version:** set `ARG DSH_VERSION` in `.devcontainer/dsh/Dockerfile`, then rebuild the dev container.
* **Sudo:** the `vscode` user has passwordless sudo (`vscode ALL=(ALL:ALL) NOPASSWD:ALL`) for container-local package installs. DSH's own file sandbox can still block `sudo` when the session policy is not full access; use a full-access session for agent-run sudo commands. Installed packages and other root-filesystem changes are lost when the dev container is rebuilt; add tools to `.devcontainer/dsh/Dockerfile` if they should persist. See [Security model](#security-model).
* **Headless terminal session:**
  ```bash
  docker exec -it ai-devbox-dsh sh -c 'cd /home/vscode/projects/my-service && dsh --profile headless "summarize this repo"'
  ```

### Container builds (`podman`)

The `dsh` image includes rootless Podman, Buildah, `fuse-overlayfs`, `slirp4netns`, and `uidmap`, so the agent can build images and run containers without a Docker daemon. Images and build output live in the `ai-devbox-dsh-podman` volume.

```bash
podman info
podman build -t my-app /home/vscode/projects/my-app
podman run --rm my-app
```

* Build contexts must live under `/home/vscode/projects/` (including attached worktrees); the `ai-devbox` checkout is not visible in `dsh`.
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

* `AGENTS.md` — project instructions loaded automatically by DSH for sessions whose workspace is the repository or the attached worktree.
* `docs/ai-memory/` — curated, reviewed project memory (`INDEX.md`, `architecture.md`, `conventions.md`, `pitfalls.md`, `decisions/`).

Keep `ai-devbox-dsh-home` (`~/.dsh`) private: it holds sessions, caches, and `.credentials.yaml` and is not designed for sharing. Share reviewed documentation and handoff notes via Git or your issue tracker instead. See [docs/ai-memory/INDEX.md](docs/ai-memory/INDEX.md) for what belongs in memory and how to update it.

---

## Working on `ai-devbox` with DSH

The main `ai-devbox` checkout (`~/ai-devbox`) is not mounted in the `dsh` container. To let DSH work on the workbench, attach a separate git worktree under the sandbox and let the agent edit that copy. Commits are done manually on the host.

### Create and attach the AI worktree (on the host)

```bash
cd ~/ai-devbox
git worktree add -b dsh-work ~/ai-devbox-work main
ai-attach ~/ai-devbox-work
```

`ai-attach` mounts it at `/home/vscode/projects/ai-devbox-work` and adds it to `local.code-workspace`; reload VS Code if it is open. In the DSH Web UI, add `/home/vscode/projects/ai-devbox-work` as a workspace (or point an existing workspace at it) and start a new session there. The original checkout (`~/ai-devbox`, `main`) is not visible to DSH.

### Edit with DSH

Work in `/home/vscode/projects/ai-devbox-work`. The agent can edit files there but cannot commit: the worktree's `.git` points to the main repository's git directory on the host, which is not mounted in the container.

### Commit on the host

```bash
cd ~/ai-devbox-work
git status
git diff
git add -A
git commit -m "Describe the change"
```

If the worktree was created without `-b` and is on a detached HEAD, create a branch before committing:

```bash
git switch -c dsh-work
```

### Sync into the main worktree

Fast-forward when `main` has not moved:

```bash
cd ~/ai-devbox
git switch main
git merge --ff-only dsh-work
```

If `main` has moved, rebase the AI branch first (or do a normal merge):

```bash
cd ~/ai-devbox-work
git rebase main
cd ~/ai-devbox
git merge --ff-only dsh-work
```

To sync a single commit instead:

```bash
cd ~/ai-devbox
git cherry-pick <commit>
```

### Clean up

After syncing:

```bash
ai-detach ai-devbox-work
git worktree remove ~/ai-devbox-work
git branch -d dsh-work
```

If the worktree has untracked files, remove them first; `git worktree remove` refuses to delete a dirty worktree.
