#!/usr/bin/env bash
# Entrypoint for the isolated dsh container: runs DSH Web and records its
# one-time launch URL for first-time browser sign-in.
set -euo pipefail

export HOME="${HOME:-/home/vscode}"
DSH_HOME_DIR="${DSH_HOME:-${HOME}/.dsh}"
export DSH_HOME="${DSH_HOME_DIR}"

# Link home paths into the persisted state volume. The first
# argument is the state type (file or dir), the second is the path name.
link_state() {
  local kind="$1"
  local name="$2"
  local target="/state/${name}"
  local link="${HOME}/${name}"

  case "${kind}" in
    file)
      mkdir -p "$(dirname "${target}")"
      [ -e "${target}" ] || touch "${target}"
      ;;
    dir)
      mkdir -p "${target}"
      ;;
    *)
      echo "dsh: link_state expects 'file' or 'dir'" >&2
      return 2
      ;;
  esac
  mkdir -p "$(dirname "${link}")"
  ln -sfT "${target}" "${link}"
}

link_state dir ".dsh"
link_state file ".gitconfig"
link_state dir ".local/share/containers"

WEB_PORT="${DSH_WEB_PORT:-3080}"
BIND_HOST="${DSH_BIND_HOST:-}"

if [ -z "${BIND_HOST}" ]; then
  BIND_HOST="$(node -e '
const os = require("node:os");
for (const addresses of Object.values(os.networkInterfaces())) {
  for (const address of addresses || []) {
    if (address.family === "IPv4" && !address.internal) {
      console.log(address.address);
      process.exit(0);
    }
  }
}
process.exit(1);
')" || true
fi

if [ -z "${BIND_HOST}" ]; then
  echo "dsh: could not determine the container IPv4 address" >&2
  exit 1
fi

WEB_LOG="${DSH_HOME_DIR}/web.log"
WEB_URL_FILE="${DSH_HOME_DIR}/web-url.txt"

mkdir -p "${DSH_HOME_DIR}"
rm -f "${WEB_URL_FILE}"
install -m 600 /dev/null "${WEB_LOG}"

exec > >(tee -a "${WEB_LOG}") 2>&1

# DSH prints the launch URL once ready; keep it for first-time sign-in.
(
  for _ in $(seq 1 60); do
    if grep -q '^dsh web: http' "${WEB_LOG}" 2>/dev/null; then
      url="$(grep -m1 '^dsh web: http' "${WEB_LOG}" | sed 's/^dsh web: //')"
      ( umask 077; printf '%s\n' "${url}" > "${WEB_URL_FILE}" )
      exit 0
    fi
    sleep 0.5
  done
) &

exec dsh web --no-open --host "${BIND_HOST}" --port "${WEB_PORT}" \
  --public-url "http://localhost:${WEB_PORT}/" \
  --trusted-host "dsh:${WEB_PORT}"
