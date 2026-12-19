# Approximation of the Claude Code cloud ("ccr") session container, for
# iterating on claudeconfig.sh and the environment setup script locally.
#
# Built from what a live session shows, not from anything Anthropic publishes
# (they publish no image). The real thing is a Firecracker VM on Ubuntu 24.04
# x86_64, running as root, with HOME=/root and the repos cloned under /home/user.
#
# What this keeps: OS, user, HOME, PATH layout, the toolchains claudeconfig.sh
# and its helpers touch (claude, node, jq, git, gh, python, go, rust, bun, uv),
# the env vars a session sets, and the clone layout.
#
# What it leaves out on purpose (heavy, and irrelevant to claudeconfig.sh):
# Chrome, PostgreSQL, Redis, PHP, Ruby/rbenv, Java/Maven/Gradle, Docker,
# nix, gcloud, ffmpeg, the desktop/VNC bits. Add them if a script needs them.
#
# What it cannot reproduce: the egress proxy and its host allowlist (so network
# failures won't show up here), the runner's ~/.claude files (launcher-settings,
# hooks), and the environment-manager that runs the real setup script.
#
# Build:  docker build -t ccr-sim scripts/ccr-sim
# Run:    scripts/ccr-sim/run.sh            (mounts this repo at /home/user/dotfiles)
#
# Setup-time variant (CLAUDE_CODE_REMOTE unset, as the setup script may see it):
#         CCR_SETUP_TIME=1 scripts/ccr-sim/run.sh

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8

# Core packages. The real image has ~840 packages; this is the subset that
# matters here. build-essential covers gcc/g++/make as in the real image.
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash build-essential ca-certificates curl wget git git-lfs gnupg \
      jq yq ripgrep tmux vim nano less file unzip zip xz-utils bzip2 \
      openssl openssh-client sudo lsof procps netcat-openbsd \
      python3 python3-pip python3-venv \
      cmake ninja-build pkg-config clang \
    && rm -rf /var/lib/apt/lists/*

# gh (real image: /usr/local/bin/gh 2.89.0)
RUN mkdir -p -m 755 /etc/apt/keyrings \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
         -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
         > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update && apt-get install -y gh \
    && rm -rf /var/lib/apt/lists/*

# Node 22 lives in /opt/node22 and `claude` is installed globally into it,
# matching the real PATH (/opt/node22/bin/claude).
ARG NODE_VERSION=22.23.5
ARG CLAUDE_CODE_VERSION=latest
RUN mkdir -p /opt/node22 \
    && curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" \
       | tar -xJ -C /opt/node22 --strip-components=1 \
    && /opt/node22/bin/npm install -g "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" pnpm yarn

# Go (real image: /usr/local/go, 1.24.7)
ARG GO_VERSION=1.24.7
RUN curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" | tar -xz -C /usr/local

# Rust via rustup into /root/.cargo and /root/.rustup, as in the real image.
ENV RUSTUP_HOME=/root/.rustup
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal

# bun and uv, both under /root like the real image (/root/.bun, /root/.local/bin).
ENV BUN_INSTALL=/root/.bun
RUN curl -fsSL https://bun.sh/install | bash \
    && curl -LsSf https://astral.sh/uv/install.sh | sh

# PATH mirrors the real session's order (minus the runner's rm-guard dir).
ENV PATH=/root/.local/bin:/root/.cargo/bin:/usr/local/go/bin:/opt/node22/bin:/root/.bun/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# What a session exports. CLAUDE_CODE_REMOTE=true is what dotpickles_detect_role
# keys on; it may be absent when the real setup script runs (run.sh can unset it).
ENV CLAUDE_CODE_REMOTE=true \
    IS_SANDBOX=1 \
    HOME=/root

# Real image's global git identity (signing config omitted: it needs the
# runner's code-sign helper).
RUN git config --global user.name Claude \
    && git config --global user.email noreply@anthropic.com \
    && git config --global push.negotiate true

# Repos are cloned here in a real session; run.sh bind-mounts dotfiles over it.
RUN mkdir -p /home/user
WORKDIR /home/user

CMD ["bash"]
