#!/usr/bin/env bash
# Editor-container post-start hook: wait for the dsh sidecar's Web UI so VS Code
# opens the forwarded port on a ready server.
set -euo pipefail

for _ in $(seq 1 60); do
  if curl -s --max-time 1 -o /dev/null http://dsh:3080/; then
    exit 0
  fi
  sleep 0.5
done

echo "DSH Web UI is not reachable on dsh:3080 yet." >&2
