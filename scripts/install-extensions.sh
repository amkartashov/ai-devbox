#!/usr/bin/env bash
# Installs the extensions from Open VSX. Invoked by postAttach.sh.
set -euo pipefail

# The VS Code remote CLI normally works only from a VS Code terminal: it needs
# the server's IPC hook and its own remote-cli directory on PATH. Lifecycle
# shells have neither, so recover both from the running VS Code server.
if [ -z "${VSCODE_IPC_HOOK_CLI:-}" ] || [ ! -S "${VSCODE_IPC_HOOK_CLI}" ]; then
  for _ in $(seq 1 10); do
    for envfile in /proc/[0-9]*/environ; do
      sock="$(tr '\0' '\n' 2>/dev/null < "${envfile}" | sed -n 's/^VSCODE_IPC_HOOK_CLI=//p')" || sock=""
      if [ -n "${sock}" ] && [ -S "${sock}" ]; then
        export VSCODE_IPC_HOOK_CLI="${sock}"
        break
      fi
    done
    if [ -n "${VSCODE_IPC_HOOK_CLI:-}" ] && [ -S "${VSCODE_IPC_HOOK_CLI}" ]; then
      break
    fi
    sleep 1
  done
fi

if [ -z "${VSCODE_IPC_HOOK_CLI:-}" ] || [ ! -S "${VSCODE_IPC_HOOK_CLI}" ]; then
  echo "Could not find a running VS Code IPC hook; cannot install extensions." >&2
  exit 1
fi

CODE_BIN=""
for server_link in "${HOME}"/.vscode-server/bin/*; do
  [ -e "${server_link}" ] || continue
  server_dir="$(readlink -f "${server_link}")"
  if [ -x "${server_dir}/bin/remote-cli/code" ]; then
    CODE_BIN="${server_dir}/bin/remote-cli/code"
    break
  fi
done

if [ -z "${CODE_BIN}" ]; then
  echo "Could not find the VS Code remote CLI; cannot install extensions." >&2
  exit 1
fi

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
  installed="$("${CODE_BIN}" --list-extensions)"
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
  "${CODE_BIN}" --install-extension "$TMP_VSIX" --force
  rm -f "$TMP_VSIX"
  TMP_VSIX=""
}

install_from_openvsx "saoudrizwan.claude-dev"
install_from_openvsx "anthropic.claude-code" "linux-x64"
