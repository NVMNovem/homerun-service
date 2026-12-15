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
  groups that allow public repositories, and labels without `self-hosted` and `homerun`.
- **Macs may only set `HOMERUN_` variables.**
- **The API contract** is `Docs/API.md`, mirrored by `HomerunServiceClient` in NVMNovem/homerun.
  Change both together.
- Data files are 0600 in `HOMERUN_DATA_DIR`. No crash upload, no telemetry.
- **Runners are never Docker.** Homerun runs every job in Apple's Containerization (or a
  Virtualization.framework macOS VM) on the Mac; nothing here may start, configure or suggest Docker
  or another container runtime for runners or jobs. The `Dockerfile` only packages this service for
  hosting (Railway, Fly, a VPS) and is a separate matter.
- Tests run on Linux against `FakeGitHub`; nothing here may need a Mac.
