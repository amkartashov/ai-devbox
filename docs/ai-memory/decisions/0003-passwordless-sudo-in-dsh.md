# 0003 — Enable passwordless sudo in `dsh`

## Status

Accepted. Amended by [0004](0004-remove-workbench-mount-from-dsh.md): the main workbench checkout is no longer mounted, so the read-only-guardrail concern no longer applies. Amended by [0005](0005-dsh-sandbox-mount-under-home.md): the sandbox is now mounted at `/home/vscode/projects`. Amended by [0008](0008-single-state-volume.md): the DSH state volumes were consolidated.

## Context

The agent needs to install software for ad hoc project work. The original sidecar design allowed no sudo. The user asked to loosen restrictions so packages can be installed inside the container.

Docker Desktop's Compose setup has no per-service user-namespace mapping, and a daemon-wide `userns-remap` would shift UID ownership of the bind mounts. Container root therefore maps to root in the Docker Desktop Linux VM, not to a non-root host UID.

## Decision

- Install `sudo` in the `dsh` image.
- Add `/etc/sudoers.d/vscode` with `vscode ALL=(ALL:ALL) NOPASSWD:ALL`, mode 0440, verified with `visudo` at build time.
- Keep `sudo` setuid; continue stripping setuid from other helpers except `newuidmap`, `newgidmap`, and `fusermount3`.
- Keep the read-only workbench mount, no `privileged: true`, no host Docker socket, and no host PID/network namespace.
- Do not add per-service userns remapping in this Compose setup.

## Consequences

- The agent can `sudo apt-get install` and otherwise modify the container root filesystem; those changes are lost on rebuild.
- Root in `dsh` has Docker's default capabilities plus `SYS_ADMIN` and can modify `/workspaces/ai-sandbox/`; the main workbench mount was removed in 0004, so it is not exposed.
- Container root is not mapped to a non-root host UID. Mapping it would require DSH to run inside its own rootless user namespace (for example, a rootless Podman/Docker container) rather than this Compose service.
- Rootful Podman is not configured or verified; the supported Podman setup remains rootless as `vscode`.
- DSH sessions and credentials remain in the `ai-devbox-dsh-home` volume.

## Alternatives considered

- No sudo: rejected; the agent needs to install packages.
- Dropping `SYS_ADMIN` for sudo commands: would keep the read-only repo guardrail effective, but is incompatible with the current requirement for `SYS_ADMIN` in the container's bounding set and with running rootful Podman; not chosen.
- Daemon-wide `userns-remap`: would map container root to an unprivileged UID in the Docker VM, but shifts bind-mount UID ownership and breaks the existing editor/sandbox mounts without further idmapping; not used.
- Running DSH in its own rootless Podman/Docker container: would provide root-to-non-root host mapping, but is a larger architecture change.
