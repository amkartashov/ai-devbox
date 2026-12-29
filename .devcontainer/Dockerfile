# syntax=docker/dockerfile:1

FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

# Keep the apt cache mounts effective across builds.
RUN rm -f /etc/apt/apt.conf.d/docker-clean

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    export DEBIAN_FRONTEND=noninteractive \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        ripgrep \
        fd-find \
        jq \
        tree \
        ca-certificates \
        curl \
    && ln -s $(which fdfind) /usr/local/bin/fd

RUN mkdir -p /home/vscode/.vscode-server /home/vscode/projects \
    && chown -R vscode:vscode /home/vscode/.vscode-server /home/vscode/projects
