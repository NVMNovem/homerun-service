# Homerun service API

What the Mac's `HomerunServiceClient` (NVMNovem/homerun) calls. Every `/v1` call except the device
flow and status carries `Authorization: Bearer <session>`. The service checks that the signed-in user
administers the target and never returns a token.

A target is `{"owner": "funico-nv"}` (an organisation) or `{"owner": "vdk", "repository": "app"}`; in
a query: `owner=…&repository=…`. Personal accounts have no account-level runners, so they use
repository targets.

## Sign-in

| Call | Request | Answer |
|---|---|---|
| Start | `POST /v1/device/start` | 200 `{device_code, user_code, verification_uri, expires_in, interval}` |
| Poll | `POST /v1/device/poll` `{device_code, machine?}` | 200 `{status: "pending"}`, 200 `{status: "slow_down", interval}`, 201 `{status: "complete", login, session}`, 403 cancelled, 410 expired |
| Sign out | `DELETE /v1/session` | 204 |
| Status | `GET /v1/status` | 200 `{version, configured, app_slug}` |

Show `user_code` and open `verification_uri`; poll every `interval` seconds.

## Runners

| Call | Request | Answer |
|---|---|---|
| Mint a runner | `POST /v1/runners/jitconfig` `{target, name, labels, runner_group_id?, allow_public_repository?}` | 201 `{runner_id, encoded_jit_config}` |
| One runner | `GET /v1/runners/{id}?target` | 200 `{id, name, status, busy, labels}`, 404 when gone |
| List runners | `GET /v1/runners?target` | 200 `{runners: [...]}` |
| Remove a runner | `DELETE /v1/runners/{id}?target` | 204, 404 when gone, 409 while busy |
| Set a variable | `PUT /v1/variables/{name}` `{target, value}` | 204; only names starting `HOMERUN_` |
| Repository facts | `GET /v1/repositories/{owner}/{repo}` | 200 `{full_name, visibility, fork_pull_request_workflows}` |
| Runner group | `GET /v1/orgs/{org}/runner-groups/{id}` | 200 `{id, name, allows_public_repositories}` |
| Queued jobs | `GET /v1/queued-jobs?target` | 200 `{jobs: [{id, run_id, labels}]}` |

Minting refuses (403, audited):

- labels without `self-hosted` and `homerun` (`homerun-macos` for macOS runners, `homerun-x64` for X64 ones), or more than 20 labels;
- a public repository, unless `allow_public_repository` is `true` (the Mac sends it only after its
  owner typed the confirmation);
- an organisation runner group that allows public repositories (`runner_group_id` defaults to 1,
  the Default group, which allows them unless restricted).

Queued jobs come from `workflow_job` webhooks. For a repository no webhook has mentioned since the
service started, GitHub is asked instead. A Mac connected to `/v1/events` gets them pushed and polls
only as a safety net.

## Job events and the watchdog

`GET /v1/events` upgrades to a WebSocket (same `Authorization: Bearer` session). Each frame is one
JSON text object with a `type`. The Mac must say `hello` within 10 seconds; anything invalid gets an
`error` frame and the socket closes. The service pings every 30 seconds.

| From | Frame | Fields |
|---|---|---|
| Mac | `hello` | `mac` (runner-name prefix), `targets: [{owner, repository?}]` (1–50, each checked with `AdminCheck`), `variable: {name, serving_value, fallback_value}?` (`HOMERUN_` names only), `limit_seconds?` (default 600, clamped to 120–86,400), `serving` |
| Mac | `heartbeat` | `serving`. Every `heartbeat_seconds`; any frame counts as a sign of life |
| Mac | `bye` | none. The Mac stopped on purpose; it is no longer watched |
| Service | `welcome` | `heartbeat_seconds`, `limit_seconds`, `fallback_active: [target]`: where the watchdog set the fallback value while the Mac was away. The Mac sets its serving value there again |
| Service | `job` | `action` (`queued`, `in_progress`, `completed`, `waiting`), `repository`, `id`, `run_id`, `labels`. Only jobs that name `homerun`, `homerun-macos` or `homerun-x64`, only for the Mac's targets |
| Service | `error` | `reason`, then the socket closes |

The service keeps one watch per login and `mac` (in `watches.json`, 0600). A Mac is **overdue** when
it said it serves and has sent nothing for `limit_seconds`. A shorter outage changes nothing. Every 30
seconds, for an overdue Mac with a `variable` and jobs naming `homerun`, `homerun-macos` or `homerun-x64` waiting in one of its targets,
the watchdog:

1. sets the variable to `fallback_value` at that target (not where another connected Mac serves the
   same target), audited as `watchdog.fallback`;
2. reroutes each waiting job whose labels are exactly the serving value (a job routed by
   `runs-on: ${{ vars.HOMERUN_RUNNER || 'ubuntu-24.04' }}`): cancels its run and re-runs it, so
   `runs-on` is evaluated again. Jobs that name Homerun's labels directly keep waiting for the Mac.
   Audited as `watchdog.rerouted`. Needs the App's Actions permission to be read and write; without
   it the job keeps waiting and the log says so.

After a service restart every limit starts again, since nobody knows how long a Mac was silent while
the service was down.

## Setup pickers

What the Mac's setup offers, limited to what the signed-in user administers.

| Call | Request | Answer |
|---|---|---|
| Accounts | `GET /v1/accounts` | 200 `{accounts: [{login, type}]}`: accounts with the App installed that the user administers, organisations first; `type` is `Organization` or `User` |
| Runner groups | `GET /v1/orgs/{org}/runner-groups` | 200 `{runner_groups: [{id, name, allows_public_repositories}]}` |
| Repositories | `GET /v1/accounts/{owner}/repositories` | 200 `{repositories: [{full_name, private, default_branch}]}`: the account's repositories the App can see |

## Errors

| Status | Meaning |
|---|---|
| 401 | The session is unknown or expired: sign in again. |
| 403 | Not an admin of the target, or refused by a rule above. |
| 404 | The App is not installed on the target's account, or GitHub does not know it. |
| 409 | GitHub refused the change (for example, the runner is busy). |
| 429 | Too many calls; wait `Retry-After` seconds. |
| 502 | GitHub failed or the App lacks a permission. |
| 503 | The service has no App yet, or GitHub's rate limit is spent (`Retry-After`). |
