#!/bin/bash
set -euo pipefail

export NVM_DIR="/usr/local/nvm"
source "$NVM_DIR/nvm.sh"
nvm use default >/dev/null

if [ "$#" -gt 0 ]; then
    exec "$@"
fi

opencode serve --hostname 0.0.0.0 --port 4096 &
serve_pid=$!

trap 'kill -TERM "${serve_pid}" 2>/dev/null || true' TERM INT

wait "${serve_pid}"
