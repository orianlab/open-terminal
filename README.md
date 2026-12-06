# Open Terminal — ORIAN-LAB

**A computer for your AI agents.**

Open Terminal provides the execution environment for AI agents in ORIAN-LAB. It exposes a self-hosted REST API for executing commands, searching and managing files, running code, and interacting with browsers and desktops.

It integrates with [Open WebUI](https://github.com/open-webui/open-webui) and supports coding agents such as Codex and Claude Code.

[Documentation](https://docs.openwebui.com/features/open-terminal/) · [Changelog](CHANGELOG.md) · [Report an issue](https://github.com/open-webui/open-terminal/issues)

[![Open Terminal in Open WebUI](https://docs.openwebui.com/assets/images/open-terminal-file-browser-54b7cab404a39c11532ca356b40ff6ed.png)](https://docs.openwebui.com/features/open-terminal/)

[![PyPI](https://img.shields.io/pypi/v/open-terminal)](https://pypi.org/project/open-terminal/)
[![License](https://img.shields.io/github/license/open-webui/open-terminal)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/open-webui/open-terminal?style=social)](https://github.com/open-webui/open-terminal)

## ORIAN-LAB Integration

Open Terminal is deployed as part of the ORIAN-LAB infrastructure.

The repository separates application source code from runtime deployments:

| Directory | Purpose |
| --- | --- |
| `projects/open-terminal/` | Dockerfiles, Compose configuration and application-related deployment files |
| `apps/open-terminal/` | Runtime application deployment and Git submodule |
| `projects/codex/` | Codex container configuration |
| `apps/codex/` | Codex runtime deployment |

The Open Terminal container mounts the ORIAN-LAB repository at `/orian-lab`, allowing agents to access the project workspace.

### User configuration

The container user is configured through the root `.env` file of ORIAN-LAB.

```dotenv
HOST_USER=your_host_username
HOST_UID=1000
HOST_GID=1000