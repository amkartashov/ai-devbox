# ai-devbox

Isolated VS Code Dev Container workbench for running AI coding agents (**Claude Code**, **Cline**) against local repositories via `--bind` mounts—keeping agent execution, extensions, and state isolated from your host machine and preventing `.devcontainer` pollution in target repos.

## Why `ai-devbox`?

* **Host & repo isolation:** Only the directories explicitly mounted into `ai-sandbox/` are visible inside the container; your host home directory, SSH keys, and unrelated repositories stay inaccessible.
* **Zero pollution of target repositories:** Work on Java, Terraform, Rust, or any other project without adding `.devcontainer/` or agent config files to their Git trees.
* **Live multi-repo workflow (WSL2):** Attach or detach projects on the fly using `mount --bind` without rebuilding the container.
* **Persistent agent state:** Named Docker volumes preserve Claude Code and Cline settings, history, and authentication across container rebuilds.

---

## Repository Structure

```text
ai-devbox/
├── .devcontainer/
│   ├── devcontainer.json
│   └── Dockerfile
├── ai-sandbox/
│   └── .keep
├── scripts/
│   ├── ai-repo.sh
│   └── install-extensions.sh
├── workspace.code-workspace.example
├── .gitignore
└── README.md
```

---

## Prerequisites

* **Windows 11/10 with WSL2** (Ubuntu or another Linux distro)
* **Docker Desktop** with WSL2 integration enabled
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

### 3. Attach a target repository and launch

```bash
ai-attach ~/code/your-project
code ~/ai-devbox/local.code-workspace
```

When VS Code opens:

1. Run **Dev Containers: Reopen in Container** (`Ctrl+Shift+P`).
2. Add the mounted project to your workspace via **File → Add Folder to Workspace...** and select `/workspaces/ai-devbox/ai-sandbox/your-project`.
---

## Daily Usage (`scripts/ai-repo.sh`)

* **Attach a repository** (exposes it at `/workspaces/ai-devbox/ai-sandbox/<repo-name>` inside the container):
  ```bash
  ai-attach ~/code/my-service
  ```
* **Detach a repository:**
  ```bash
  ai-detach my-service
  ```

> **Note:** Linux `--bind` mounts reset when WSL2 restarts (`wsl --shutdown` or Windows reboot). Re-run `ai-attach <path>` after a reboot. If a newly attached repository does not appear inside an already-running container, start the container after attaching or rebuild it.

---

## Agent Setup Inside the Container

### Cline (`saoudrizwan.claude-dev`)

Configured once via the Cline sidebar (persisted in the `ai-devbox-cline-state` volume):

1. Open **Cline → Settings**.
2. Set **API Provider** to `DeepSeek` and enter your API key.
3. Enable **Use different models for Plan and Act modes**:
   * **Plan Mode:** `deepseek-v4-pro`
   * **Act Mode:** `deepseek-flash`

### Claude Code (`anthropic.claude-code`)

Endpoint and model defaults are set through `containerEnv` in `.devcontainer/devcontainer.json`. The auth token is configured separately in VS Code via **Preferences: Open Remote Settings (JSON)** (persisted in the `ai-devbox-vscode-server` volume):

```json
"claudeCode.environmentVariables": [
  { "name": "ANTHROPIC_AUTH_TOKEN", "value": "sk-your-deepseek-key" }
]
```

* Open the **Claude Code** sidebar and run `/status` to verify the active endpoint (`ANTHROPIC_BASE_URL`) and model mappings.

---

## Switching Providers

To switch between **Direct DeepSeek** and **OpenRouter / `ru-openrouter.ru`**, update `containerEnv` in `.devcontainer/devcontainer.json` and `claudeCode.environmentVariables` in Remote Settings, then run **Dev Containers: Rebuild Container**:

| Provider | `ANTHROPIC_BASE_URL` | `ANTHROPIC_AUTH_TOKEN` | Typical Model Slugs |
| :--- | :--- | :--- | :--- |
| **Direct DeepSeek** | `https://api.deepseek.com/anthropic` | `${localEnv:DEEPSEEK_API_KEY}` | `deepseek-flash`, `deepseek-v4-pro` |
| **`ru-openrouter.ru`** | `https://ru-openrouter.ru` | `${localEnv:RU_OPENROUTER_API_KEY}` | `anthropic/claude-sonnet-4.6`, `anthropic/claude-opus-5.6` |

*(Always keep `"ANTHROPIC_API_KEY": ""` in `containerEnv` so Claude Code does not send conflicting authentication headers.)*
