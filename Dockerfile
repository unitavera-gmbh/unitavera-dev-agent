# Generic disposable dev environment: one autonomous Claude Code agent, one GitHub issue, any repo.
# Toolchain versions come from the target repo's mise.toml (installed at run time); node/python below are fallbacks,
# so this image only needs rebuilding when the base tooling changes.
FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git jq less procps unzip xz-utils ripgrep tini \
        build-essential pkg-config libpq-dev \
        chromium fonts-liberation \
    && rm -rf /var/lib/apt/lists/*

# mise manages node/python/gh/claude for the agent user
RUN curl -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh

# Claude Code refuses --dangerously-skip-permissions as root, so run as uid 1000
# (matches the host user, so files in the mounted /logs stay readable for you).
RUN useradd -m -u 1000 -s /bin/bash agent \
    && mkdir -p /work /logs /home/agent/.cache \
    && chown -R agent:agent /work /logs /home/agent/.cache

USER agent
WORKDIR /work

ENV PATH=/home/agent/.local/share/mise/shims:/home/agent/.local/bin:$PATH \
    MISE_YES=1 \
    CHROME_BIN=/usr/bin/chromium \
    DISABLE_AUTOUPDATER=1

ARG NODE_VERSION=22
ARG PYTHON_VERSION=3.12
RUN mise use -g node@${NODE_VERSION} python@${PYTHON_VERSION} uv@latest gh@latest claude@latest \
    && claude --version && gh --version

COPY --chmod=755 agent-run.sh /usr/local/bin/agent-run.sh

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/agent-run.sh"]
