#!/usr/bin/env bash
set -euo pipefail

install_from_openvsx() {
  local ext_id="$1"
  local target_platform="${2:-}"
  local publisher="${ext_id%%.*}"
  local name="${ext_id#*.}"

  local installed
  installed="$(code --list-extensions)"
  if grep -qi "^${ext_id}$" <<< "$installed"; then
    echo "Extension already installed: ${ext_id}"
    return 0
  fi

  echo "Installing ${ext_id} from Open VSX..."
  local base="https://open-vsx.org"
  local api_path="/api/${publisher}/${name}"
  if [ -n "$target_platform" ]; then
    api_path="${api_path}/${target_platform}"
  fi

  local download_url
  download_url=$(curl -fsSL "${base}${api_path}" | jq -r '.files.download')

  if [ -z "$download_url" ] || [ "$download_url" = "null" ]; then
    echo "Failed to resolve Open VSX download URL for ${ext_id}" >&2
    return 1
  fi

  local tmp_vsix="/tmp/${ext_id}.vsix"
  curl -fsSL "$download_url" -o "$tmp_vsix"
  code --install-extension "$tmp_vsix" --force
  rm -f "$tmp_vsix"
}

install_from_openvsx "saoudrizwan.claude-dev"
install_from_openvsx "anthropic.claude-code" "linux-x64"
