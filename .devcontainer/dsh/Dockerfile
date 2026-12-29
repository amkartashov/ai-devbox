# syntax=docker/dockerfile:1

FROM node:24-bookworm-slim

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Keep the apt cache mounts effective across builds.
RUN rm -f /etc/apt/apt.conf.d/docker-clean

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    export DEBIAN_FRONTEND=noninteractive \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        curl \
        fd-find \
        git \
        jq \
        procps \
        python3 \
        ripgrep \
        tree \
    && ln -sf "$(command -v fdfind)" /usr/local/bin/fd

ARG DSH_VERSION=0.4.0-rc.1
RUN --mount=type=cache,target=/root/.npm \
    --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    export DEBIAN_FRONTEND=noninteractive \
    && npm install -g "@deepseek-ai/dsh@${DSH_VERSION}" \
    && apt-get purge -y --auto-remove build-essential

# Keep uid/gid 1000 and the same home path as the VS Code container so the
# existing ai-devbox-dsh-home volume and the target-repo bind mounts work.
RUN if id -u node >/dev/null 2>&1; then \
        usermod -l vscode -d /home/vscode -m node \
        && groupmod -n vscode node; \
    else \
        groupadd --gid 1000 vscode \
        && useradd --uid 1000 --gid 1000 --create-home --shell /bin/bash vscode; \
    fi \
    && mkdir -p /home/vscode/.dsh /workspaces/ai-devbox /workspaces/ai-sandbox \
    && chown -R 1000:1000 /home/vscode /workspaces/ai-devbox /workspaces/ai-sandbox

COPY entrypoint.sh /usr/local/bin/dsh-entrypoint
RUN chmod 0755 /usr/local/bin/dsh-entrypoint

USER vscode
ENV HOME=/home/vscode

EXPOSE 3080

ENTRYPOINT ["/usr/local/bin/dsh-entrypoint"]
