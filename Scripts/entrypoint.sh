#!/bin/sh
# Hosts such as Fly.io mount volumes owned by root. Hand the data directory to the service user,
# keep it private, and run the service as that user.
set -eu
DATA="${HOMERUN_DATA_DIR:-/data}"
if [ "$(id -u)" = "0" ]; then
    mkdir -p "$DATA"
    chown homerun:homerun "$DATA"
    chmod 700 "$DATA"
    exec setpriv --reuid=homerun --regid=homerun --init-groups /app/homerun-service "$@"
fi
exec /app/homerun-service "$@"
