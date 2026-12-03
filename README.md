# opencode-dev-container

A Fedora 45 container for working with [opencode](https://opencode.ai): Node via
nvm, Python via uv, Chromium with the chrome-devtools MCP, and the opencode web
UI running in the background.

## Usage

```sh
./run.sh
```

The web UI then runs on <http://127.0.0.1:4096> by default (port from
`container.conf`, bound to 127.0.0.1 only). The script builds the image when it
is missing, then recreates and starts the container `opencode-dev`. Pass
`--rebuild` to force a rebuild (with layer cache) after changing the
`Dockerfile` or the version conf files.

### Logging in

The web UI is password-protected (basic auth, user name `opencode`): log in
with the `UI_PASSWORD` from `container.conf` (default `SecurePassword42` —
change it there). For a single start, `OPENCODE_UI_PASSWORD` in the
environment overrides the config file:

```sh
OPENCODE_UI_PASSWORD=my-secret ./run.sh
```

Without any configured password opencode generates a random one per start and
prints it as `server password ...` to stdout; see `podman logs opencode-dev`.

For a shell in the container instead of the server:

```sh
podman run -it --rm opencode-dev:latest bash
```

With arguments the entrypoint runs them, so any command works this way.

## opencode CLI inside the container

The CLI talks to the running server when you point it at the serve URL, so the
same sessions show up in the web UI and in the CLI:

```sh
podman exec -it opencode-dev opencode --server http://127.0.0.1:4096
```

`OPENCODE_PASSWORD` is part of the container environment, so the CLI
authenticates automatically. `opencode api ...` makes raw requests against the
running server the same way.

## What persists where

The container is recreated on every start, so only the bind mounts of this
repository survive it:

| Mount          | Container path                 | Content                                     |
| -------------- | ------------------------------ | ------------------------------------------- |
| `projects`     | `/root/projects`               | your project files (the container workdir)  |
| `data_opencode`| `/root/.local/share/opencode`  | opencode sessions (chats), database, logs   |
| `config`       | `/root/.config`                | tool configuration                          |
| `ssh`          | `/root/.ssh`                   | SSH keys and config                         |
| `gitconfig`    | `/root/.gitconfig`             | git identity and settings (created empty)   |

Everything else lives in the image and is decided at build time.

## Changing versions

`node-versions.conf` and `python-versions.conf` hold the versions, both are
read by `run.sh` and passed to the build:

- **Node** (nvm, in `/usr/local/nvm`): `NODE_VERSION` is the default and backs
  `node`/`npm`/`npx`, `EXTRA_NODE_VERSIONS` installs more. `nvm use <version>`
  switches; a project's `.nvmrc` is honored on `cd`.
- **Python** (uv): `PYTHON_VERSION` is the default and backs `UV_PYTHON` and
  the `python`/`python3` links, `EXTRA_PYTHON_VERSIONS` installs more.
  `uv python install <version>` fetches further versions at runtime.

After editing a conf file, rebuild: `./run.sh --rebuild`. The Dockerfile build
args carry the same values as defaults, so `podman build .` alone works too.

## Inside the image

- **Base packages**: curl, git, tar, gzip, bzip2, procps-ng, libatomic, chromium
- **Node** via nvm (latest nvm release, resolved at build time)
- **opencode** (installed under `/root/.opencode/bin`, on `PATH`;
  `OPENCODE_BINARY` points at it)
- **chrome-devtools-mcp** (npm global, linked into `/usr/local/bin`),
  registered as the `chrome-devtools` MCP server in
  `/etc/opencode/opencode.jsonc`
- **uv** plus the configured Python versions

`entrypoint.sh` starts `opencode serve --hostname 0.0.0.0 --port 4096` when the
container gets no command.

## Chromium caveat

Chromium runs headless with `--no-sandbox`, because the container runs as root
and the Chromium sandbox does not work in that setup. That removes an import
security boundary of the browser: **only use it with trusted pages**.
Usage statistics and update checks of the MCP are disabled.

## OpenChamber project action

`.openchamber/project.json` registers a "Start Container" project action that
runs `./run.sh`.
