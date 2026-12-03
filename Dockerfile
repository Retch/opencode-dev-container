FROM fedora:45

RUN dnf install -y \
        curl \
        git \
        tar \
        gzip \
        bzip2 \
        procps-ng \
        libatomic \
        chromium \
        bubblewrap \
        socat \
        ripgrep \
    && dnf clean all

ARG NODE_VERSION=24
ENV NODE_VERSION=${NODE_VERSION}
ARG EXTRA_NODE_VERSIONS=""
ARG PYTHON_VERSION=3.13
ARG EXTRA_PYTHON_VERSIONS=""

ENV NVM_DIR="/usr/local/nvm"
RUN mkdir -p $NVM_DIR && \
    nvm_version="$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/nvm-sh/nvm/releases/latest)" && \
    nvm_version="${nvm_version##*/}" && \
    curl -o- "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_version}/install.sh" | bash

RUN bash -c 'source $NVM_DIR/nvm.sh && \
    for v in $EXTRA_NODE_VERSIONS; do \
        nvm install "$v"; \
    done && \
    nvm install $NODE_VERSION && \
    nvm alias default $NODE_VERSION && \
    curl -fsSL https://opencode.ai/v2/install | bash -s -- --no-modify-path'

RUN bash -c 'source $NVM_DIR/nvm.sh && nvm use default && \
    npm install -g chrome-devtools-mcp && \
    ln -sf "$(npm prefix -g)/bin/chrome-devtools-mcp" /usr/local/bin/chrome-devtools-mcp && \
    test -x /usr/local/bin/chrome-devtools-mcp'

RUN bash -c 'source $NVM_DIR/nvm.sh && \
    ln -sf "$(nvm which default)" /usr/local/bin/node && \
    ln -sf "$(dirname "$(nvm which default)")/npm" /usr/local/bin/npm && \
    ln -sf "$(dirname "$(nvm which default)")/npx" /usr/local/bin/npx'

RUN printf '#!/usr/bin/env bash\nexport NVM_DIR="/usr/local/nvm"\n. "$NVM_DIR/nvm.sh" --no-use\nnvm "$@"\n' > /usr/local/bin/nvm && \
    chmod +x /usr/local/bin/nvm

RUN mkdir -p /etc/opencode && cat > /etc/opencode/opencode.jsonc <<'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "chrome-devtools": {
      "type": "local",
      "enabled": true,
      "command": [
        "/usr/local/bin/chrome-devtools-mcp",
        "--executable-path=/usr/bin/chromium-browser",
        "--headless",
        "--isolated",
        "--chromeArg=--no-sandbox",
        "--no-usage-statistics"
      ],
      "environment": {
        "CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS": "1"
      }
    }
  }
}
EOF

ENV UV_PYTHON_INSTALL_DIR="/usr/local/share/uv/python"
ENV UV_PYTHON=${PYTHON_VERSION}

RUN curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh && \
    uv python install ${PYTHON_VERSION} ${EXTRA_PYTHON_VERSIONS} && \
    py="$(uv python find "${PYTHON_VERSION}")" && \
    ln -sf "${py}" /usr/local/bin/python3 && \
    ln -sf "${py}" /usr/local/bin/python

ENV PATH="/root/.local/bin:/root/.opencode/bin:$PATH"
ENV OPENCODE_BINARY="/root/.opencode/bin/opencode"

ENV BASH_ENV=/root/.bashrc
ENV ENV=/etc/profile.d/nvm.sh

RUN cat > /etc/profile.d/nvm.sh <<'EOF'
export NVM_DIR="/usr/local/nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

nvm_use_cd() {
    if [ -f "$PWD/.nvmrc" ]; then
        nvm use --silent "$(cat "$PWD/.nvmrc")" >/dev/null 2>&1
    else
        nvm use --silent default >/dev/null 2>&1
    fi
}
cd() { builtin cd "$@" && nvm_use_cd; }
nvm_use_cd
EOF
RUN chmod +x /etc/profile.d/nvm.sh && \
    cat /etc/profile.d/nvm.sh >> /root/.bashrc

WORKDIR /root/projects
EXPOSE 4096

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

CMD ["/usr/local/bin/entrypoint.sh"]
