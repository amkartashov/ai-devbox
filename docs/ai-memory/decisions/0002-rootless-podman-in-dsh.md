# 0002 — Enable rootless Podman inside the `dsh` container

## Status

Accepted; runtime validated inside the built `dsh` container. Amended by [0003](0003-passwordless-sudo-in-dsh.md) (sudo added), [0004](0004-remove-workbench-mount-from-dsh.md) (main checkout mount removed), [0005](0005-dsh-sandbox-mount-under-home.md) (sandbox mount moved to `/home/vscode/projects`), and [0008](0008-single-state-volume.md) (Podman store moved into `/state`).

## Context

The agent needs to verify container builds and run images for target repositories. Docker Desktop's daemon is not reachable from `dsh`, and mounting `/var/run/docker.sock` would give the agent root-equivalent access to the host Docker VM. Rootless Podman inside `dsh` was chosen over a separate builder service to keep the setup to one agent container.

Rootless Podman needs user namespaces, mount operations, `/dev/fuse` for `fuse-overlayfs`, and `/dev/net/tun` for `slirp4netns`. The existing `dsh` service had `cap_drop: ALL`, `no-new-privileges`, and Docker's default seccomp profile, which blocks those operations.

## Decision

- Install `podman`, `buildah`, `fuse-overlayfs`, `slirp4netns`, `uidmap`, and `catatonit` in the `dsh` image.
- Give `vscode` subordinate UID/GID ranges (`100000:65536`) and create `XDG_RUNTIME_DIR=/run/user/1000`.
- Run Podman rootless as `vscode`; keep images in the `ai-devbox-dsh-podman` volume at `/home/vscode/.local/share/containers`.
- In Compose, keep Docker's default capabilities plus `SYS_ADMIN` in the bounding set, use `seccomp=unconfined`, and map `/dev/fuse` and `/dev/net/tun`. Do not use `privileged: true`, a host Docker socket, or host namespaces.
- Remove `no-new-privileges` so setuid `newuidmap`/`newgidmap` can create nested user namespaces; strip setuid from all other helpers except `fusermount3`.
- Clear default container sysctls in `/etc/containers/containers.conf.d/ai-devbox.conf`, set `BUILDAH_ISOLATION=chroot` and `BUILDAH_FORMAT=docker`, because the outer container's `/proc/sys` is read-only and Buildah's OCI format ignores Dockerfile `SHELL`. Do not unmask `/proc` with `systempaths=unconfined`.
- Document the capability and its limits in the README and memory.

## Consequences

- `dsh` is no longer a `cap_drop: ALL` / `no-new-privileges` container. It still has no VS Code Server, host bridge, or host Docker socket.
- The agent can build images and run containers with the same `/workspaces/ai-sandbox/` files and network it already has, using nested user namespaces.
- Image storage persists across restarts in a dedicated volume and must be pruned.
- `/sys/fs/cgroup` is read-only, so cgroup limits may be unavailable; Docker and Buildah differ on BuildKit-only features.
- Builds use chroot isolation by default (less isolation than the OCI runtime); use `podman build --isolation=rootless --network=host` when OCI isolation is needed.
- The storage driver is `vfs`, so image storage is larger than with overlay.
- The main workbench checkout is not mounted in `dsh` (0004).
- Rebuilding the workbench's own dev container still requires host Docker Desktop.

## Validation

Tested inside the rebuilt `dsh` container:

- `podman run --rm docker.io/library/alpine:3.20 echo ok` succeeds.
- `podman build` succeeds with `BUILDAH_ISOLATION=chroot`; network-using build steps and bind mounts from `/workspaces/ai-sandbox` work.
- `podman build --isolation=rootless --network=host` also works without the sysctl override.
- Without the sysctl drop-in, `podman run` fails with `open /proc/sys/net/ipv4/ping_group_range: Read-only file system`.
- A full Podman build of the `dsh` image was not completed: it was still installing the ~850 MB DSH npm package after 15 minutes. Small builds (apt, npm, network, and cache mounts) work.

## Alternatives considered

- Dedicated rootless Podman sidecar: stronger separation and no DSH credentials in the builder, but it adds another service and a remote socket; deferred in favor of keeping one agent container.
- Mounting the host Docker socket: rejected; it grants root-equivalent control of the host Docker VM and access to host paths.
- `privileged: true` in `dsh`: rejected; it disables the container's isolation boundary.
- Rootless Podman on the WSL2 host via a shared socket: rejected; rootless Podman can bind-mount any path the host user can read, which breaks scoped repo exposure.
