# AGENTS.md — homerun-service

The self-hosted Homerun service: a Vapor app on github-access-vapor that holds an owner's GitHub App
and hands their Macs one-job runner configurations. Open source (Apache-2.0), published by Novem.
Follow the `novem-architecture` skill (NVMNovem/skills): Backend/ with plural role folders, files
named after their primary type, tests mirroring the source tree in `HomerunServiceTests`.

## Rules that are load-bearing

- **Never return or log a token.** The Mac gets the JIT config and nothing else; the installation
  token, the App key, client and webhook secrets, user tokens and sessions never appear in a
  response, a log line or the audit log. Sessions are stored as SHA-256 only.
- **Every `/v1` call checks the admin** of its target through `AdminCheck`; anything unclear is a refusal.
- **Minting refuses** public repositories (unless the Mac sends `allow_public_repository`), runner
  groups that allow public repositories, and labels without `self-hosted` and `homerun`
  (`homerun-macos` for macOS runners, `homerun-x64` for X64 ones).
- **Macs may only set `HOMERUN_` variables.**
- **The API contract** is `Docs/API.md`, mirrored by `HomerunServiceClient` in NVMNovem/homerun.
  Change both together.
- Data files are 0600 in `HOMERUN_DATA_DIR`. No crash upload, no telemetry.
- **Runners are never Docker.** Homerun runs every job in Apple's Containerization (or a
  Virtualization.framework macOS VM) on the Mac; nothing here may start, configure or suggest Docker
  or another container runtime for runners or jobs. The `Dockerfile` only packages this service for
  hosting (Railway, Fly, a VPS) and is a separate matter.
- Tests run on Linux against `FakeGitHub`; nothing here may need a Mac.
- **Web pages are built with [swift-web-ui](https://github.com/NVMNovem/swift-web-ui).** Every
  page or website this service serves (landing, setup, privacy, install and callback pages on
  homerun.novem.international) is a SwiftWebUI `View` rendered with `SwiftWebUIStatic`, under
  `Frontend/Views`. No hand-written HTML strings, Leaf or other templating, and no JavaScript or
  CSS framework; if SwiftWebUI lacks something, add it to swift-web-ui rather than working around it.

## Branches and pull requests

### Branch naming
Name every branch you create `<type>/<short-description>`, in lowercase kebab-case, max ~50 characters.
Pick the type that best describes the main change:

| Type          | Use for                                                    |
|---------------|------------------------------------------------------------|
| `feat`        | A new feature or user-facing capability                    |
| `fix`         | A bug fix                                                  |
| `improvement` | Enhancing existing behaviour, performance or UX (not a bug) |
| `refactor`    | Code restructuring with no behaviour change                |
| `docs`        | Documentation only                                         |
| `tests`       | Adding or updating tests only                              |
| `chore`       | Build, CI, dependencies, config, tooling                   |

Examples: `feat/order-pickup-times`, `fix/basket-total-rounding`, `docs/api-setup`.

- If a change spans several types, use the type of the most significant change.
- If the session started on an automatically named branch (e.g. `claude/...`) and nothing has been pushed yet, rename it with `git branch -m <type>/<short-description>` before the first push.
- Never rename a branch that has already been pushed or has an open PR.

### Pull request titles
Use the same type as the branch, in conventional-commit style:
`<type>: <short summary in imperative mood>`, e.g. `fix: correct basket total rounding`.
