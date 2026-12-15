# Homerun service

[![CI](https://github.com/NVMNovem/homerun-service/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/NVMNovem/homerun-service/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138.svg?logo=swift&logoColor=white)
![Linux | macOS](https://img.shields.io/badge/platform-Linux%20%7C%20macOS-lightgrey.svg)
[![Docker image](https://img.shields.io/badge/Docker-Dockerfile-2496ED.svg?logo=docker&logoColor=white)](Dockerfile)

The server half of [Homerun](https://github.com/NVMNovem/homerun), which runs GitHub Actions jobs on
your own Apple silicon Macs.

It creates and holds **your own GitHub App**, signs your Macs in with GitHub's device flow, checks that
whoever signed in administers the organisation or repository, and hands each Mac **one-job runner
configurations**, never a token. It also receives `workflow_job` webhooks so Macs learn about queued
jobs without polling.

Novem runs a shared instance that Homerun uses by default: install the Homerun App and sign in, and
nothing needs hosting. This repository is for running your own instead, if you want your own App and
your own server. Without any service, Homerun also works with a fine-grained token on the Mac; see the
Homerun README.

## Run it

You need a host with a public HTTPS address (GitHub must reach the webhook) and a small persistent
volume. Guides:

- [Railway](Docs/Deploy-Railway.md), which is where Novem's instance runs
- [Fly.io](Docs/Deploy-Fly.md)
- [Any Docker host with Caddy](Docs/Deploy-Docker.md) (a VPS, a home server behind a tunnel, …)

Then:

1. Open `https://<your-address>/setup?code=<setup code>`. The setup code is in the service's log at
   start-up (or set `HOMERUN_SETUP_CODE`).
2. Name the App, pick your personal account or an organisation, and confirm on GitHub.
3. In the App's settings on GitHub, tick **Enable Device Flow**. (A manifest cannot set it.)
4. Install the App on the organisation or the repositories your Macs serve.
5. On each Mac: `homerun sign-in --service https://<your-address>`, then `homerun setup`.

## Configuration

| Variable | |
|---|---|
| `HOMERUN_PUBLIC_URL` | Required. The HTTPS address of the service. |
| `HOMERUN_DATA_DIR` | Default `/data`: the App registration, sessions and audit log. |
| `HOMERUN_SETUP_CODE` | Unlocks `/setup` before an App exists. Generated and logged if unset. |
| `HOMERUN_PUBLIC_APP` | `true` makes the setup page create a public App that any account can install, for a shared instance. Default: private. |
| `GITHUB_APP_ID`, `GITHUB_PRIVATE_KEY_PATH` or `GITHUB_PRIVATE_KEY`, `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `GITHUB_WEBHOOK_SECRET`, `GITHUB_APP_SLUG` | Use an App you created yourself instead of the setup page; nothing is written to disk then. |
| `GITHUB_URL`, `GITHUB_API_URL` | GitHub Enterprise Server. |
| `PORT` | Default 8080. |

Read [Security](Docs/Security.md) and [Privacy](Docs/Privacy.md) before you deploy, and [Upgrading](Docs/Upgrading.md) before you update.
The API the Mac calls is in [Docs/API.md](Docs/API.md).

## Develop

```sh
swift build
swift test   # Linux or macOS; GitHub is FakeGitHub from github-access-vapor
HOMERUN_PUBLIC_URL=http://localhost:8080 HOMERUN_DATA_DIR=./data swift run homerun-service
```

Apache-2.0. Published by Novem.
