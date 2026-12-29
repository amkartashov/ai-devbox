# Architecture

## What runs

`.devcontainer/compose.yaml` defines two services in the Dev Containers Compose project:

- `editor` (`container_name: ai-devbox-editor`) — VS Code Server and the developer's terminal. Mounts the repo and sandbox, plus the `ai-devbox-vscode-server` volume.
- `dsh` (`container_name: ai-devbox-dsh`) — DeepSeek Harness Web UI on port 3080. No VS Code Server, no IPC sockets, no sudo; `cap_drop: ALL` and `no-new-privileges`. Mounts the repo read-only, the sandbox read-write, and the `ai-devbox-dsh-home` volume.

`.devcontainer/devcontainer.json` selects `service: editor`, runs both services, forwards `dsh:3080` (auto-open once), and waits for the DSH port in `postStartCommand`.

## Mounts

| Host path | `editor` | `dsh` |
| --- | --- | --- |
| repo root | `/workspaces/ai-devbox` (rw) | `/workspaces/ai-devbox` (ro) |
| `ai-sandbox/` | `/workspaces/ai-sandbox` (rw, `rslave`) | `/workspaces/ai-sandbox` (rw, `rslave`) |
| VS Code state | volume `ai-devbox-vscode-server` → `/home/vscode/.vscode-server` | — |
| DSH state | — | volume `ai-devbox-dsh-home` → `/home/vscode/.dsh` |

Target repositories are bind-mounted by the host helper at `ai-devbox/ai-sandbox/<name>`, so they appear in both containers at `/workspaces/ai-sandbox/<name>`. The `rslave` propagation on `ai-sandbox` is what makes new binds visible without restarting containers.

## Host helper (`scripts/ai-repo.sh`)

- `ai-attach <path>` — `sudo mount --bind` the source directory into `ai-devbox/ai-sandbox/<basename>` and add `<name>` → `/workspaces/ai-sandbox/<name>` to `local.code-workspace`.
- `ai-detach <name>` — unmount, remove the now-empty directory, and remove the workspace entry.
- `dsh-open` — open the URL from `~/.dsh/web-url.txt` in the DSH container.
- `dsh-logs` — follow the DSH container logs.

Workspace updates go through `scripts/ai-workspace.py` (Python 3 preferred) or an inline `jq` fallback. `AI_WORKSPACE_FILE` overrides the workspace file path.

## Flows

- **First run:** VS Code builds `editor` and `dsh` images, starts both services, and forwards port 3080.
- **Attach:** host bind mount plus workspace entry; reload VS Code to add the folder; DSH sees it through `rslave` propagation.
- **Working on the workbench:** the main checkout is read-only in DSH, so DSH edits an attached worktree and a human commits on the host.
- **Security boundary:** DSH is intentionally outside the VS Code Server/IPC trust domain; see [decisions/0001-dsh-sidecar-isolation.md](decisions/0001-dsh-sidecar-isolation.md).

## See also

- `README.md` for user-facing setup and usage.
- `AGENTS.md` for agent working rules.
