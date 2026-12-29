# 0008 — Consolidate DSH state into one `/state` volume

## Status

Accepted. Supersedes the state-volume layout in [0001](0001-dsh-sidecar-isolation.md), [0002](0002-rootless-podman-in-dsh.md), [0003](0003-passwordless-sudo-in-dsh.md), [0004](0004-remove-workbench-mount-from-dsh.md), and [0007](0007-use-clone-for-workbench-work.md). Amended by [0009](0009-per-project-git-identity.md): per-project Git identity files live under `/state/gitconfig`.

## Context

DSH state was split across two named volumes: `ai-devbox-dsh-home` at `/home/vscode/.dsh` and `ai-devbox-dsh-podman` at `/home/vscode/.local/share/containers`. The Git identity was another home path. A single state volume mounted at `/state` gives one place to back up, prune, or remove, while the entrypoint keeps the default home paths available as symlinks.

## Decision

- Replace the two DSH volumes with a single `ai-devbox-dsh-state` volume mounted at `/state` in the `dsh` service.
- Have `entrypoint.sh` create and verify symlinks `/home/vscode/.dsh` → `/state/.dsh`, `/home/vscode/.gitconfig` → `/state/.gitconfig`, and `/home/vscode/.local/share/containers` → `/state/.local/share/containers`. The setup is idempotent: existing files and symlinks are replaced, while directories and mountpoints are refused.
- Create missing `/state/.dsh` and `/state/.local/share/containers` directories, and an empty `/state/.gitconfig` if missing.
- Remove the old home state directories and Git config symlink from the `dsh` Dockerfile; create `/state` owned by `vscode` there instead.
- Let Docker propagate `/state`'s `vscode` ownership into a new volume, and chown the volume root in the manual migration commands; the entrypoint stays unprivileged.
- Leave the `editor` volume and the sandbox bind mount unchanged.
- Migration is manual: copy the old `ai-devbox-dsh-home` contents into `/state/.dsh`; the Podman store and Git identity can be migrated separately or recreated.

## Consequences

- One state volume to back up, prune, and remove.
- DSH and the tools continue to use `~/.dsh`, `~/.gitconfig`, and `~/.local/share/containers`; those paths are symlinks into `/state`.
- Existing installs must migrate manually: `ai-devbox-dsh-home` and `ai-devbox-dsh-podman` are no longer mounted by Compose and remain only until removed.
- After migration, the DSH home is `/state/.dsh` on the volume, the Git identity is `/state/.gitconfig`, and the Podman store is `/state/.local/share/containers`.
- Only the `.dsh` data is required to preserve DSH sessions and credentials; the Podman store and Git identity can be recreated.
- The security boundary is unchanged: the same host `ai-sandbox/` directory is exposed, and the main checkout remains outside `dsh`.

## Migration

Only the `.dsh` data is needed for DSH sessions and credentials. Stop the dev container first, then:

```bash
docker volume create ai-devbox-dsh-state

docker run --rm \
  -v ai-devbox-dsh-home:/from:ro \
  -v ai-devbox-dsh-state:/state \
  docker.io/library/alpine:3.20 \
  sh -c 'set -e
    mkdir -p /state/.dsh
    cp -a /from/. /state/.dsh/
    chown 1000:1000 /state
    chown -R 1000:1000 /state/.dsh'
```

Start/rebuild the dev container with the new Compose file. After verifying the state, remove the old volumes:

```bash
docker volume rm ai-devbox-dsh-home ai-devbox-dsh-podman
```

The Podman image store is not copied by the commands above; it will be recreated under `/state/.local/share/containers`. To keep the existing images, copy `ai-devbox-dsh-podman` into `/state/.local/share/containers` before starting the new container:

```bash
docker run --rm \
  -v ai-devbox-dsh-podman:/from:ro \
  -v ai-devbox-dsh-state:/state \
  docker.io/library/alpine:3.20 \
  sh -c 'set -e
    mkdir -p /state/.local/share/containers
    cp -a /from/. /state/.local/share/containers/
    chown 1000:1000 /state /state/.local /state/.local/share /state/.local/share/containers'
```

## Alternatives considered

- Keep the two per-purpose volumes: rejected; more volume names to manage and migrate.
- Mount a host directory at `/state`: rejected; the named volume keeps DSH state outside the host tree.
- Point `DSH_HOME` directly at `/state/.dsh` and use `/state/...` paths for Git and Podman: rejected; DSH, Git, Podman, and user commands expect the default home paths.
- Keep `~/.gitconfig` symlinked into `~/.dsh/gitconfig`: rejected after this change; `/state/.gitconfig` is simpler and still leaves the default `~/.gitconfig` path in use.
