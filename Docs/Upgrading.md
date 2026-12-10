# Upgrading

The service keeps its state in the data volume as plain JSON. Updates keep it compatible; a release
that changes it says so here, with what to do.

Before an update:

1. Back up the data volume (`app.json`, `sessions.json`, `audit.jsonl`).
2. Read the release notes and the sections below.
3. Update the service before the Macs when both change: Macs keep working against a newer service.

Running jobs are not affected by a restart. New runners wait until the service is back, and Macs show why.

## 0.1.0

First release.
