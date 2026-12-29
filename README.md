# ai-devbox

Workbench for running AI coding agents (**Claude Code**, **Cline**, **DeepSeek Harness**) against local repositories via `--bind` mounts, without polluting target repos. **DeepSeek Harness runs as the `dsh` sidecar service in the dev container's Compose project, with no VS Code Server**, so it has no access to VS Code's host IPC bridge. Claude Code and Cline run as VS Code extensions and remain in the editor container — see [Security model](#security-model).

## Why `ai-devbox`?

* **Separate AI runtime:** DSH runs as the `dsh` service, a minimal container with no VS Code Server, no IPC sockets, and no sudo. It mounts the target repos and the `ai-devbox` repo itself so the agent can help maintain the workbench.
* **Scoped repo exposure:** The `dsh` container sees the `ai-devbox` repo and directories mounted under `ai-sandbox/`; your host home directory, SSH keys, and unrelated repositories stay outside the containers.
* **Zero pollution of target repositories:** Work on Java, Terraform, Rust, or any other project without adding `.devcontainer/` or agent config files to their Git trees.
* **Live multi-repo workflow (WSL2):** Attach or detach projects on the fly using `mount --bind` without rebuilding the container.
* **Persistent agent state:** Named Docker volumes preserve Claude Code, Cline, and DeepSeek Harness settings, history, and authentication across container rebuilds.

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
│   ├── install-extensions.sh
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
* API key for your chosen provider (e.g., `DEEPSEEK_API_KEY` or `RU_OPENROUTER_API_KEY`)

---

## Quick Start

### 1. Clone and initialize workspace config

```bash
git clone <your-repo-url> ~/ai-devbox
cd ~/ai-devbox
cp workspace.code-workspace.example local.code-workspace
```

### 2. Configure host environment variables

Add your API key and helper functions to `~/.bashrc` (or `~/.zshrc`):

```bash
export DEEPSEEK_API_KEY="sk-your-deepseek-key"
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

When VS Code opens:

1. Run **Dev Containers: Reopen in Container** (`Ctrl+Shift+P`). The first run builds both images; VS Code starts `editor` and `dsh`, forwards `dsh:3080`, and opens the DSH Web UI.
2. Add the mounted project to your workspace via **File → Add Folder to Workspace...** and select `/workspaces/ai-devbox/ai-sandbox/your-project`.

---

## Daily Usage (`scripts/ai-repo.sh`)

* **Attach a repository** (exposes it at `/workspaces/ai-devbox/ai-sandbox/<repo-name>` inside both containers):
  ```bash
  ai-attach ~/code/my-service
  ```
* **Detach a repository:**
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

> **Note:** Linux `--bind` mounts reset when WSL2 restarts (`wsl --shutdown` or Windows reboot). Re-run `ai-attach <path>` after a reboot. The `dsh` service mounts `ai-sandbox/` with `rslave` propagation, so newly attached repositories are visible without restarting it; if one still does not appear, restart the dev container.

---

## Agent Setup

### DeepSeek Harness (`dsh`) — isolated sidecar

DSH runs as the `dsh` service in the dev container Compose project. It has no VS Code Server or IPC sockets, has no sudo, drops all capabilities, and sets `no-new-privileges`. It mounts the `ai-devbox` repo (so the agent can work on the workbench), `ai-sandbox/`, and the `ai-devbox-dsh-home` volume.

* **Start/stop:** It starts and stops with the dev container; VS Code forwards `dsh:3080` and opens `http://localhost:3080` once per session.
* **Web UI:** configure your DeepSeek API key in **Settings → Models**. The key is stored in `~/.dsh/.credentials.yaml` in the `ai-devbox-dsh-home` volume. The launch URL is also written to `~/.dsh/web-url.txt` inside the container (`dsh-open` reads it).
* **Logs:** `dsh-logs`; the log is also at `~/.dsh/web.log` inside the container.
* **Version:** set `ARG DSH_VERSION` in `.devcontainer/dsh/Dockerfile`, then rebuild the dev container.
* **Headless terminal session:**
  ```bash
  docker exec -it ai-devbox-dsh dsh --profile headless "summarize this repo"
  ```

### VS Code extensions (Claude Code, Cline)

Both extensions are installed from Open VSX automatically when VS Code attaches. They run in the VS Code container's extension host and are **not** isolated from the host bridge; see [Security model](#security-model).

#### Cline (`saoudrizwan.claude-dev`)

Configured once via the Cline sidebar (persisted in the `ai-devbox-cline-home` volume):

1. Open **Cline → Settings**.
2. Set **API Provider** to `DeepSeek` and enter your API key.
3. Enable **Use different models for Plan and Act modes**:
   * **Plan Mode:** `deepseek-v4-pro`
   * **Act Mode:** `deepseek-flash`

#### Claude Code (`anthropic.claude-code`)

Endpoint and model defaults are set through `containerEnv` in `.devcontainer/devcontainer.json`. The auth token is configured separately in VS Code via **Preferences: Open Remote Settings (JSON)** (persisted in the `ai-devbox-vscode-server` volume):

```json
"claudeCode.environmentVariables": [
  { "name": "ANTHROPIC_AUTH_TOKEN", "value": "sk-your-deepseek-key" }
]
```

* Open the **Claude Code** sidebar and run `/status` to verify the active endpoint (`ANTHROPIC_BASE_URL`) and model mappings.

---

## Security model

VS Code's remote/Dev Containers model is not a security boundary. The VS Code Server in the editor container can ask your desktop client to open files or URLs, open local terminals, and use forwarded credentials; the `vscode-*.sock` and `vscode-remote-containers-ipc-*.sock` sockets are part of that bridge. See [issue #11446](https://github.com/microsoft/vscode-remote-release/issues/11446) and [The Red Guild's research](https://blog.theredguild.org/leveraging-vscode-internals-to-escape-containers/).

This repo removes DSH from that trust domain: the `dsh` service has no VS Code Server, IPC sockets, or host bridge. It mounts the `ai-devbox` repo and `ai-sandbox/`, so it can edit the workbench configuration (including `.devcontainer/`) as well as target repositories; that is a deliberate tradeoff so the agent can help maintain the workbench. Remove the repo bind mount from the `dsh` service if you want to keep it out of the workbench. It still has network access (needed for model APIs) and read-write access to the mounted repositories; it is not a VM.

Cline and Claude Code are VS Code extensions, so they execute inside the VS Code container and remain within that bridge's trust boundary. If they must be isolated too, run the whole VS Code client and server inside a dedicated VM (or a web-only IDE) instead of connecting desktop VS Code to the container.

---

## Switching Providers

To switch between **Direct DeepSeek** and **OpenRouter / `ru-openrouter.ru`**, update `containerEnv` in `.devcontainer/devcontainer.json` and `claudeCode.environmentVariables` in Remote Settings, then run **Dev Containers: Rebuild Container**:

DSH is configured independently in its own container via **Settings → Models**.

| Provider | `ANTHROPIC_BASE_URL` | `ANTHROPIC_AUTH_TOKEN` | Typical Model Slugs |
| :--- | :--- | :--- | :--- |
| **Direct DeepSeek** | `https://api.deepseek.com/anthropic` | `${localEnv:DEEPSEEK_API_KEY}` | `deepseek-flash`, `deepseek-v4-pro` |
| **`ru-openrouter.ru`** | `https://ru-openrouter.ru` | `${localEnv:RU_OPENROUTER_API_KEY}` | `anthropic/claude-sonnet-4.6`, `anthropic/claude-opus-5.6` |

*(Always keep `"ANTHROPIC_API_KEY": ""` in `containerEnv` so Claude Code does not send conflicting authentication headers.)*
