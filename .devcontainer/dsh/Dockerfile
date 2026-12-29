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
        buildah \
        ca-certificates \
        catatonit \
        curl \
        fd-find \
        fuse-overlayfs \
        git \
        jq \
        podman \
        procps \
        python3 \
        ripgrep \
        slirp4netns \
        sudo \
        tree \
        uidmap \
    && ln -sf "$(command -v fdfind)" /usr/local/bin/fd

# The dsh container's /proc/sys is read-only, so rootless Podman cannot set
# default sysctls such as net.ipv4.ping_group_range when starting a container.
# Keep /proc masked and disable those defaults instead of using
# systempaths=unconfined.
RUN install -d /etc/containers/containers.conf.d \
    && printf '[containers]\ndefault_sysctls = []\n' \
        > /etc/containers/containers.conf.d/ai-devbox.conf

ARG DSH_VERSION=0.4.0-rc.1
RUN --mount=type=cache,target=/root/.npm \
    --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    export DEBIAN_FRONTEND=noninteractive \
    && npm install -g "@deepseek-ai/dsh@${DSH_VERSION}" \
    && apt-get purge -y --auto-remove build-essential

# Keep uid/gid 1000 and the same home path as the VS Code container so the
# existing state volume and the target-repo bind mounts work. The entrypoint
# symlinks ~/.dsh, ~/.gitconfig, and ~/.local/share/containers into /state.
RUN if id -u node >/dev/null 2>&1; then \
        usermod -l vscode -d /home/vscode -m node \
        && groupmod -n vscode node; \
    else \
        groupadd --gid 1000 vscode \
        && useradd --uid 1000 --gid 1000 --create-home --shell /bin/bash vscode; \
    fi \
    && touch /etc/subuid /etc/subgid \
    && sed -i -E '/^(node|vscode):/d' /etc/subuid /etc/subgid \
    && printf 'vscode:100000:65536\n' >> /etc/subuid \
    && printf 'vscode:100000:65536\n' >> /etc/subgid \
    && mkdir -p \
        /home/vscode/projects \
        /run/user/1000 \
        /state \
    && chown -R 1000:1000 /home/vscode /run/user/1000 /state

# The agent may install software inside the container with sudo. These changes
# are lost when the dev container is rebuilt.
RUN install -d -m 0750 /etc/sudoers.d \
    && printf 'vscode ALL=(ALL:ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/vscode \
    && chown root:root /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode \
    && visudo -cf /etc/sudoers.d/vscode

# Rootless Podman needs newuidmap/newgidmap and can use fusermount3; sudo is
# needed for the vscode user. Drop setuid from the other helpers so they
# cannot exercise the capability bounding set now that no-new-privileges is
# off.
RUN find / -xdev -perm -4000 -type f \
        ! -name newuidmap ! -name newgidmap \
        ! -name fusermount ! -name fusermount3 \
        ! -name sudo ! -name sudoedit \
        -exec chmod u-s {} +

COPY entrypoint.sh /usr/local/bin/dsh-entrypoint
RUN chmod 0755 /usr/local/bin/dsh-entrypoint

USER vscode
ENV HOME=/home/vscode
ENV XDG_RUNTIME_DIR=/run/user/1000

EXPOSE 3080

ENTRYPOINT ["/usr/local/bin/dsh-entrypoint"]
