# ai-devbox

Workbench for running **DeepSeek Harness** against local repositories via `--bind` mounts, without polluting target repos. DSH runs as the `dsh` sidecar service in the dev container's Compose project, with no VS Code Server, so it has no access to VS Code's host IPC bridge.

> **Warning:** Do not install or run Claude Code, Cline, or other AI coding extensions in the `editor` container if you rely on host isolation. They execute inside that container's extension host with shell access and can use VS Code's host bridge to act on your host machine; VS Code's Dev Containers/Remote model is not a host-isolation boundary. AI VS Code extensions are deliberately not installed by this setup; if you previously installed them, uninstall them from VS Code. Use the isolated `dsh` sidecar instead. See [microsoft/vscode-remote-release#11446](https://github.com/microsoft/vscode-remote-release/issues/11446), [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/), and [Daniel Demmel's write-up](https://www.danieldemmel.me/blog/coding-agents-in-secured-vscode-dev-containers).

## Why `ai-devbox`?

* **Separate AI runtime:** DSH runs as the `dsh` service, a minimal container with no VS Code Server, no IPC sockets, and no sudo. It mounts the target repos and the `ai-devbox` repo itself so the agent can help maintain the workbench.
* **Scoped repo exposure:** The `dsh` container sees the `ai-devbox` repo and directories mounted under `/workspaces/ai-sandbox/`; your host home directory, SSH keys, and unrelated repositories stay outside the containers.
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
├── scripts/
│   ├── ai-repo.sh
│   ├── ai-workspace.py
│   └── devcontainer/
│       ├── postStart.sh
│       └── postAttach.sh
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

* **Attach a repository** (bind-mounts it at `/workspaces/ai-sandbox/<repo-name>` and adds it to `local.code-workspace`):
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

> **Note:** Linux `--bind` mounts reset when WSL2 restarts (`wsl --shutdown` or Windows reboot). Re-run `ai-attach <path>` after a reboot. Both containers mount `/workspaces/ai-sandbox/` with `rslave` propagation, so newly attached repositories are visible without restarting them; if one still does not appear, restart the dev container.

---

## Agent Setup

### DeepSeek Harness (`dsh`) — isolated sidecar

DSH runs as the `dsh` service in the dev container Compose project. It has no VS Code Server or IPC sockets, has no sudo, drops all capabilities, and sets `no-new-privileges`. It mounts the `ai-devbox` repo (so the agent can work on the workbench), `/workspaces/ai-sandbox/`, and the `ai-devbox-dsh-home` volume.

* **Start/stop:** It starts and stops with the dev container; VS Code forwards `dsh:3080` and opens `http://localhost:3080` once per session.
* **Web UI:** configure your DeepSeek API key in **Settings → Models**. The key is stored in `~/.dsh/.credentials.yaml` in the `ai-devbox-dsh-home` volume. The launch URL is also written to `~/.dsh/web-url.txt` inside the container (`dsh-open` reads it).
* **Logs:** `dsh-logs`; the log is also at `~/.dsh/web.log` inside the container.
* **Version:** set `ARG DSH_VERSION` in `.devcontainer/dsh/Dockerfile`, then rebuild the dev container.
* **Headless terminal session:**
  ```bash
  docker exec -it ai-devbox-dsh dsh --profile headless "summarize this repo"
  ```

---

## Security model

VS Code's remote/Dev Containers model is not a security boundary. The VS Code Server in the editor container can ask your desktop client to open files or URLs, open local terminals, and use forwarded credentials; the `vscode-*.sock` and `vscode-remote-containers-ipc-*.sock` sockets are part of that bridge. See [issue #11446](https://github.com/microsoft/vscode-remote-release/issues/11446) and [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/).

This repo removes DSH from that trust domain: the `dsh` service has no VS Code Server, IPC sockets, or host bridge. It mounts the `ai-devbox` repo and `/workspaces/ai-sandbox/`, so it can edit the workbench configuration (including `.devcontainer/`) as well as target repositories; that is a deliberate tradeoff so the agent can help maintain the workbench. Remove the repo bind mount from the `dsh` service if you want to keep it out of the workbench. It still has network access (needed for model APIs) and read-write access to the mounted repositories; it is not a VM.

AI VS Code extensions such as Claude Code and Cline are deliberately not installed by this repo. If you install them, they execute inside the editor container and remain inside that host bridge's trust boundary; see the warning at the top of this README.
