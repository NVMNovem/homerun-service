# Contributing to the Homerun service

Thanks for helping. The Homerun service is open source (Apache-2.0) and published by Novem. It is
the server half of [Homerun](https://github.com/NVMNovem/homerun).

## Before you start

- **Bugs and ideas:** open an issue first for anything bigger than a small fix, so we can agree on
  the approach before you spend time on it.
- **Security problems:** do not open a public issue. Report them privately through
  [GitHub's private vulnerability reporting](../../security/advisories/new). See also
  [Docs/Security.md](Docs/Security.md).

## How changes land

`main` is protected. Every change goes through a pull request that:

1. passes CI (`test` and `image`), and
2. is approved by a maintainer.

Force-pushes to `main` and deleting it are blocked. Keep pull requests small and about one thing,
and say in the description what changed and how you tested it.

## Building and testing

Everything builds and tests on Linux or macOS; nothing here needs a Mac.

```sh
swift build
swift test   # GitHub is FakeGitHub from github-access-vapor
HOMERUN_PUBLIC_URL=http://localhost:8080 HOMERUN_DATA_DIR=./data swift run homerun-service
docker build -t homerun-service .   # the image CI builds
```

## Rules the code depends on

These are checked in review, so please read them before you change anything near them.

- **Never return or log a token.** The Mac gets a JIT runner config and nothing else. The
  installation token, the App key, client and webhook secrets, user tokens and sessions never appear
  in a response, a log line or the audit log. Sessions are stored as SHA-256 only.
- **Every `/v1` call checks the admin** of its target through `AdminCheck`; anything unclear is a
  refusal.
- **Minting refuses** public repositories (unless the Mac sends `allow_public_repository`), runner
  groups that allow public repositories, and labels without `self-hosted` and `homerun`.
- **Macs may only set `HOMERUN_` variables.**
- **The API contract** is [Docs/API.md](Docs/API.md), mirrored by `HomerunServiceClient` in
  [homerun](https://github.com/NVMNovem/homerun). Change both together.
- Data files are 0600 in `HOMERUN_DATA_DIR`. No telemetry, no crash upload.
- Tests run against `FakeGitHub`; never against the real GitHub.

## Code style

- Code lives in `Backend/` and `Frontend/`, in plural role folders (`Models/`, `Services/`, …), one file per primary
  type, named after it.
- Tests mirror the source tree in `HomerunServiceTests`.

## Licence

By contributing you agree that your contribution is licensed under the
[Apache License 2.0](LICENSE), as section 5 of that licence describes. There is no CLA.
