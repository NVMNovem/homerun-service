# Security

What the service holds, who can do what with it, and what happens if it leaks.

## What it holds

| What | Where | If it leaks |
|---|---|---|
| The App's private key, client secret, webhook secret | `app.json` (0600) in the data volume, or your host's secrets when you configure the App through the environment | Whoever has the key can act as the App on every account it is installed on: register runners, change Actions variables, administer repositories (`administration: write`). Revoke the key in the App's settings and generate a new one. |
| Mac sessions | `sessions.json`, as SHA-256 only | Nothing usable: the hashes cannot be presented as sessions. |
| Audit log | `audit.jsonl` | Who minted which runner where, when. No secrets. |
| Queued jobs | Memory only | |

The service never stores a GitHub user token: the device flow's token is used once to learn who
signed in, then revoked. Installation tokens are minted and cached in memory by github-access-vapor
and never leave the process.

## What a Mac can do with its session

Only what its signed-in user administers, checked on every call (reused for a minute):

- organisation targets: active organisation owners;
- repository targets: organisation owners and repository admins;
- personal accounts: the account itself.

A session can mint one-job runner configurations, list and remove runners, read repository and
runner-group facts, list queued jobs, and set variables whose names start with `HOMERUN_`. It cannot
get a token, read code, or change anything else. Sessions expire after 30 days unused; `DELETE
/v1/session` signs a Mac out.

Minting refuses public repositories (unless the Mac's owner confirmed one), runner groups that allow
public repositories, and runners without the `self-hosted` and `homerun` (or `homerun-macos`, `homerun-x64`) labels. Every mint and every
refusal is in the audit log.

## Before an App exists

`/setup` needs the setup code from the service's log (or `HOMERUN_SETUP_CODE`), so that whoever finds
a new deployment first cannot make it theirs. Once an App exists, setup is closed: the service never
replaces its App. To start over, stop the service, delete `app.json`, and delete the old App on GitHub.

## Recommendations

- Prefer configuring the App through your host's secret store over `app.json`, once it is created.
- Restrict the App's installation to the repositories your Macs serve.
- Restrict organisation runner groups to private repositories, and set the group in Homerun.
- Rate limits: 20 sign-in calls per address per minute, 240 API calls and 30 mints per session per minute.
- The service sends no telemetry and uploads no crash reports.

Report a vulnerability privately through GitHub's security advisories on this repository.
