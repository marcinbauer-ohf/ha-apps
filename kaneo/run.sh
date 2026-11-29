#!/bin/sh
# Starts the bundled PostgreSQL, prepares the kaneo database, then runs
# Kaneo's own entrypoint (API + nginx) as the unprivileged appuser.
set -eu

OPTIONS=/data/options.json
PGDATA=/data/postgres
SOCKET_DIR=/run/postgresql

log() { echo "[kaneo-app] $*"; }

secret() {
  # Create a persistent random hex secret in /data/<name> on first start.
  f="/data/$1"
  if [ ! -s "$f" ]; then
    head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$f"
    chmod 600 "$f"
  fi
  cat "$f"
}

CLIENT_URL="$(jq -r '.client_url // "http://homeassistant.local:5173"' "$OPTIONS")"
DISABLE_REGISTRATION="$(jq -r '.disable_registration // false' "$OPTIONS")"

DB_PASSWORD="$(secret db_password)"
AUTH_SECRET_VALUE="$(secret auth_secret)"

# --- PostgreSQL ---------------------------------------------------------
mkdir -p "$SOCKET_DIR"
chown postgres:postgres "$SOCKET_DIR"

if [ ! -s "$PGDATA/PG_VERSION" ]; then
  log "Initialising database in $PGDATA"
  mkdir -p "$PGDATA"
  chown postgres:postgres "$PGDATA"
  chmod 700 "$PGDATA"
  su-exec postgres initdb -D "$PGDATA" -U postgres -E UTF8 \
    --auth-local=trust --auth-host=scram-sha-256 >/dev/null
fi

log "Starting PostgreSQL"
su-exec postgres postgres -D "$PGDATA" \
  -c listen_addresses=127.0.0.1 \
  -c unix_socket_directories="$SOCKET_DIR" &
PG_PID=$!

i=0
until su-exec postgres pg_isready -q -h "$SOCKET_DIR"; do
  i=$((i + 1))
  if [ "$i" -gt 60 ] || ! kill -0 "$PG_PID" 2>/dev/null; then
    log "PostgreSQL did not start"
    exit 1
  fi
  sleep 1
done

psql_admin() { su-exec postgres psql -v ON_ERROR_STOP=1 -h "$SOCKET_DIR" -U postgres -qtA "$@"; }

if [ "$(psql_admin -c "SELECT 1 FROM pg_roles WHERE rolname='kaneo'")" != "1" ]; then
  log "Creating role kaneo"
  psql_admin -c "CREATE ROLE kaneo LOGIN PASSWORD '${DB_PASSWORD}'"
else
  psql_admin -c "ALTER ROLE kaneo PASSWORD '${DB_PASSWORD}'"
fi
if [ "$(psql_admin -c "SELECT 1 FROM pg_database WHERE datname='kaneo'")" != "1" ]; then
  log "Creating database kaneo"
  psql_admin -c "CREATE DATABASE kaneo OWNER kaneo"
fi

# --- Kaneo --------------------------------------------------------------
export DATABASE_URL="postgresql://kaneo:${DB_PASSWORD}@127.0.0.1:5432/kaneo"
export AUTH_SECRET="$AUTH_SECRET_VALUE"
export KANEO_CLIENT_URL="$CLIENT_URL"
if [ "$DISABLE_REGISTRATION" = "true" ]; then
  export DISABLE_REGISTRATION=true
fi

log "Starting Kaneo at $KANEO_CLIENT_URL"
su-exec appuser /usr/local/bin/kaneo-entrypoint.sh &
KANEO_PID=$!

shutdown() {
  log "Stopping"
  kill -TERM "$KANEO_PID" 2>/dev/null || true
  wait "$KANEO_PID" 2>/dev/null || true
  # SIGINT = PostgreSQL "fast" shutdown: clean, no recovery needed on next start.
  kill -INT "$PG_PID" 2>/dev/null || true
  wait "$PG_PID" 2>/dev/null || true
}
trap 'shutdown; exit 0' TERM INT

while kill -0 "$KANEO_PID" 2>/dev/null && kill -0 "$PG_PID" 2>/dev/null; do
  sleep 2
done

log "A process exited unexpectedly"
shutdown
exit 1
