AI_DEVBOX_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DSH_CONTAINER="ai-devbox-dsh"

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
    sudo mount --bind "$src" "$target"
    echo "Mounted $src -> $target"
  fi
}

ai-detach() {
  if [ $# -lt 1 ]; then
    echo "Usage: ai-detach <name>" >&2
    return 1
  fi
  local name="$(basename "$1")"
  local target="$AI_DEVBOX_DIR/ai-sandbox/$name"
  if mountpoint -q "$target"; then
    sudo umount "$target" && rmdir "$target"
    echo "Detached $name"
  else
    echo "Not mounted: $target"
  fi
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
