#!/usr/bin/env bash
# devcontainer postAttachCommand: runs after VS Code attaches to the container.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The VS Code remote CLI is only usable once the server is running, so the
# extension install happens here rather than in postStart.
bash "${SCRIPT_DIR}/../install-extensions.sh"
