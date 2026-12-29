#!/usr/bin/env bash
set -euo pipefail

TMP_VSIX=""
cleanup() {
  if [ -n "${TMP_VSIX:-}" ]; then
    rm -f "$TMP_VSIX"
  fi
}
trap cleanup EXIT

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
  download_url=$(curl -fsSL --retry 3 --retry-delay 2 "${base}${api_path}" | jq -r '.files.download')

  if [ -z "$download_url" ] || [ "$download_url" = "null" ]; then
    echo "Failed to resolve Open VSX download URL for ${ext_id}" >&2
    return 1
  fi

  TMP_VSIX="$(mktemp --suffix=.vsix)"
  curl -fsSL --retry 3 --retry-delay 2 "$download_url" -o "$TMP_VSIX"
  if [ ! -s "$TMP_VSIX" ]; then
    echo "Downloaded VSIX is empty: ${ext_id}" >&2
    return 1
  fi
  code --install-extension "$TMP_VSIX" --force
  rm -f "$TMP_VSIX"
  TMP_VSIX=""
}

install_from_openvsx "saoudrizwan.claude-dev"
install_from_openvsx "anthropic.claude-code" "linux-x64"
