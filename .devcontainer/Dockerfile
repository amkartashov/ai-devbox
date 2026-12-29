FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

RUN apt-get update && export DEBIAN_FRONTEND=noninteractive \
    && apt-get install -y --no-install-recommends \
        ripgrep \
        fd-find \
        jq \
        tree \
        ca-certificates \
        curl \
    && ln -s $(which fdfind) /usr/local/bin/fd \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /home/vscode/.claude /home/vscode/.cline /home/vscode/.vscode-server \
    && chown -R vscode:vscode /home/vscode/.claude /home/vscode/.cline /home/vscode/.vscode-server
