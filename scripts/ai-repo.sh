AI_DEVBOX_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DSH_CONTAINER="ai-devbox-dsh"
AI_WORKSPACE_FILE="${AI_WORKSPACE_FILE:-$AI_DEVBOX_DIR/local.code-workspace}"
# editor and dsh mount the sandbox at the same path under the vscode home.
AI_WORKSPACE_SANDBOX="/home/vscode/projects"

_ai_workspace_update() {
  local action="$1"
  local name="$2"
  local path="$AI_WORKSPACE_SANDBOX/$name"
  local file="$AI_WORKSPACE_FILE"

  if [ ! -f "$file" ]; then
    echo "Workspace file not found: $file (skipping workspace update)." >&2
    return 0
  fi

  if command -v python3 >/dev/null 2>&1; then
    python3 "$AI_DEVBOX_DIR/scripts/ai-workspace.py" \
      "$file" "$action" "$name" "$path"
    return $?
  fi

  if command -v jq >/dev/null 2>&1; then
    local tmp
    tmp="$(mktemp "${file}.XXXXXX")" || return 1
    case "$action" in
      add)
        if ! jq --arg name "$name" --arg path "$path" '
          .folders = (
            (.folders // [])
            | if any(.[]; type == "object" and .path == $path)
              then .
              else . + [{"name": $name, "path": $path}]
              end
          )
        ' "$file" > "$tmp"; then
          rm -f "$tmp"
          return 1
        fi
        ;;
      remove)
        if ! jq --arg path "$path" '
          .folders = (
            (.folders // [])
            | map(select((type != "object") or (.path != $path)))
          )
        ' "$file" > "$tmp"; then
          rm -f "$tmp"
          return 1
        fi
        ;;
      *)
        rm -f "$tmp"
        return 2
        ;;
    esac
    if cmp -s "$file" "$tmp"; then
      rm -f "$tmp"
    else
      chmod --reference="$file" "$tmp" 2>/dev/null || true
      mv "$tmp" "$file"
      echo "Updated $(basename "$file"): ${action} ${name} (reload VS Code to apply)."
    fi
    return 0
  fi

  echo "Skipping workspace update: install python3 or jq on the host." >&2
  return 0
}

ai-attach() {
  if [ $# -lt 1 ]; then
    echo "Usage: ai-attach <path>" >&2
    return 1
  fi
  if [ ! -d "$1" ]; then
    echo "Directory not found: $1" >&2
    return 1
  fi
  local src="$(realpath "$1")"
  local name="$(basename "$src")"
  local target="$AI_DEVBOX_DIR/ai-sandbox/$name"
  mkdir -p "$target"
  if mountpoint -q "$target"; then
    echo "Already mounted: $name"
  else
    if ! sudo mount --bind "$src" "$target"; then
      echo "Failed to mount $src -> $target" >&2
      return 1
    fi
    echo "Mounted $src -> $target"
  fi
  _ai_workspace_update add "$name" || true
}

ai-detach() {
  if [ $# -lt 1 ]; then
    echo "Usage: ai-detach <name>" >&2
    return 1
  fi
  local name="$(basename "$1")"
  local target="$AI_DEVBOX_DIR/ai-sandbox/$name"
  if mountpoint -q "$target"; then
    if ! sudo umount "$target"; then
      echo "Failed to unmount $target" >&2
      return 1
    fi
    rmdir "$target"
    echo "Detached $name"
  else
    echo "Not mounted: $target"
  fi
  _ai_workspace_update remove "$name" || true
}

dsh-open() {
  local url="${1:-}"
  if [ -z "$url" ]; then
    if ! docker exec "$DSH_CONTAINER" true 2>/dev/null; then
      echo "DSH container ($DSH_CONTAINER) is not running. Reopen the dev container first." >&2
      return 1
    fi
    url="$(docker exec "$DSH_CONTAINER" cat /home/vscode/.dsh/web-url.txt 2>/dev/null | head -n 1 || true)"
  fi
  url="${url:-http://localhost:3080/}"
  if command -v wslview >/dev/null 2>&1; then
    wslview "$url" >/dev/null 2>&1 && return 0
  fi
  if [ -n "${WSL_DISTRO_NAME:-}" ] && command -v cmd.exe >/dev/null 2>&1; then
    cmd.exe /c start "" "$url" >/dev/null 2>&1 && return 0
  fi
  if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$url" >/dev/null 2>&1 && return 0
  fi
  printf 'Open this URL in your browser: %s\n' "$url"
}

dsh-logs() {
  docker logs -f --tail=100 "$DSH_CONTAINER"
}
