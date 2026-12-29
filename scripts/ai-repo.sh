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

_ai_git_identity() {
  local src="$1"
  local name="$2"
  local user_name user_email

  user_name="$(git -C "$src" config --get user.name 2>/dev/null || true)"
  user_email="$(git -C "$src" config --get user.email 2>/dev/null || true)"
  if [ -z "$user_name" ] || [ -z "$user_email" ]; then
    echo "Git user.name/user.email not set for $src; skipping DSH per-project identity." >&2
    return 0
  fi

  if ! docker exec "$DSH_CONTAINER" true 2>/dev/null; then
    echo "DSH container ($DSH_CONTAINER) is not running; skipping per-project Git identity. Re-run ai-attach after the dev container is running." >&2
    return 0
  fi
  if ! docker exec "$DSH_CONTAINER" sh -c 'test -d /state && test -L /home/vscode/.gitconfig' 2>/dev/null; then
    echo "DSH state volume is not ready in $DSH_CONTAINER; skipping per-project Git identity." >&2
    return 0
  fi

  if ! docker exec "$DSH_CONTAINER" sh -c '
    set -eu
    sandbox="$1"
    name="$2"
    user_name="$3"
    user_email="$4"
    config="/state/gitconfig/$name"
    mkdir -p /state/gitconfig
    git config --file "$config" user.name "$user_name"
    git config --file "$config" user.email "$user_email"
    key="includeIf.gitdir:${sandbox}/${name}/.path"
    git config --global --replace-all "$key" "$config"
  ' sh "$AI_WORKSPACE_SANDBOX" "$name" "$user_name" "$user_email"; then
    echo "Failed to configure DSH per-project Git identity for $name." >&2
    return 1
  fi

  echo "Configured DSH Git identity for $name."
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
  local target_real
  target_real="$(realpath -m "$target")"
  case "${target_real}/" in
    "${src}/"*)
      echo "Refusing to attach $src: target $target is inside the source. Run ai-attach from the main ai-devbox checkout." >&2
      return 1
      ;;
  esac
  case "${src}/" in
    "${target_real}/"*)
      echo "Refusing to attach $src: the source is inside target $target; this would create a recursive mount." >&2
      return 1
      ;;
  esac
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
  _ai_git_identity "$src" "$name" || true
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
      echo "Failed to unmount $target (target is busy). Stop the dev container and close any DSH/VS Code session or host shell using it, then retry." >&2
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
