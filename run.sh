#!/usr/bin/env bash

set -e

# ==========================================
# CONFIGURATION
# ==========================================
IMAGE_NAME="opencode-dev:latest"
CONTAINER_NAME="opencode-dev"
# Port opencode serve listens on inside the container (entrypoint.sh)
SERVE_PORT="4096"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

# --rebuild forces a rebuild even when the image exists
REBUILD="yes"
for arg in "$@"; do
    case "${arg}" in
        --rebuild) REBUILD="yes" ;;
        *) echo "ERROR: unknown argument: ${arg}" >&2; exit 1 ;;
    esac
done

# Defaults; the conf files below override them when present
NODE_VERSION="24"
EXTRA_NODE_VERSIONS=""
PYTHON_VERSION="3.13"
EXTRA_PYTHON_VERSIONS=""
HOST_PORT="4096"
UI_PASSWORD="SecurePassword42"

load_config() {
    local config_file="$1"
    if [ -f "${config_file}" ]; then
        # shellcheck source=/dev/null
        source "${config_file}"
    fi
}

load_config "${SCRIPT_DIR}/node-versions.conf"
load_config "${SCRIPT_DIR}/python-versions.conf"
load_config "${SCRIPT_DIR}/container.conf"

# The environment variable wins over the config file
UI_PASSWORD="${OPENCODE_UI_PASSWORD:-${UI_PASSWORD}}"

# Bind mount sources; gitconfig is a file and gets created empty if missing
PROJECTS_DIR="./projects"
DATA_DIR="./data_opencode"
CONFIG_DIR="./config"
SSH_DIR="./ssh"
GITCONFIG_FILE="./gitconfig"

mkdir -p "${PROJECTS_DIR}" "${DATA_DIR}" "${CONFIG_DIR}" "${SSH_DIR}"
if [ ! -f "${GITCONFIG_FILE}" ]; then
    touch "${GITCONFIG_FILE}"
fi

# Build only when the image is missing or --rebuild was given; the build uses
# the layer cache.
if ! podman image exists "${IMAGE_NAME}" || [ "${REBUILD}" = "yes" ]; then
    echo "==> Build container image (${IMAGE_NAME})..."
    echo "    Node ${NODE_VERSION} (default), additional: ${EXTRA_NODE_VERSIONS:-none}"
    echo "    Python ${PYTHON_VERSION} (default), additional: ${EXTRA_PYTHON_VERSIONS:-none}"
    podman build \
        --build-arg "NODE_VERSION=${NODE_VERSION}" \
        --build-arg "EXTRA_NODE_VERSIONS=${EXTRA_NODE_VERSIONS}" \
        --build-arg "PYTHON_VERSION=${PYTHON_VERSION}" \
        --build-arg "EXTRA_PYTHON_VERSIONS=${EXTRA_PYTHON_VERSIONS}" \
        -t "${IMAGE_NAME}" "${SCRIPT_DIR}"
else
    echo "==> Image ${IMAGE_NAME} already exists, skip build (use --rebuild to force)."
fi

if podman ps -a --format '{{.Names}}' | grep -Eq "^${CONTAINER_NAME}\$"; then
    echo "==> Found container. Stop and remove..."
    podman stop "${CONTAINER_NAME}" >/dev/null 2>&1 || true
    podman rm "${CONTAINER_NAME}" >/dev/null 2>&1 || true
fi

echo "==> Start opencode in background..."
# HOST_PORT is the host side of the mapping, the serve port is fixed inside
# the container. The mounts keep projects, opencode data, config, ssh and
# gitconfig across container recreations. OPENCODE_PASSWORD is the web UI
# login (basic auth, user name "opencode").
podman run -d \
    --name "${CONTAINER_NAME}" \
    --restart unless-stopped \
    -p "127.0.0.1:${HOST_PORT}:${SERVE_PORT}" \
    -v "${PROJECTS_DIR}:/root/projects:Z" \
    -v "${DATA_DIR}:/root/.local/share/opencode:Z" \
    -v "${CONFIG_DIR}:/root/.config:Z" \
    -v "${SSH_DIR}:/root/.ssh:Z" \
    -v "${GITCONFIG_FILE}:/root/.gitconfig:Z" \
    -e OPENCODE_PASSWORD="${UI_PASSWORD}" \
    "${IMAGE_NAME}"

echo "--------------------------------------------------"
echo "Success! opencode runs in the background."
echo "   URL: http://127.0.0.1:${HOST_PORT}"
echo "--------------------------------------------------"
