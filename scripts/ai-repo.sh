AI_DEVBOX_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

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
