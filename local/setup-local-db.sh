#!/usr/bin/env bash
# Isolated Postgres 18 for Minimal on 127.0.0.1:5433, separate from any other Postgres on this Mac.
# Needs: brew postgresql@18 and pg_cron. Safe to re-run: each step skips what already exists.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCHEMA="$HERE/../downloads/minimal-schema-v0.69.2-postgres.sql"
PGBIN=/opt/homebrew/opt/postgresql@18/bin
DATA="$HERE/pgdata"
SOCK="$HERE/pgsock"
PORT=5433
DB=minimal
ROLE=minimalist
PSQL=("$PGBIN/psql" -v ON_ERROR_STOP=1 -h "$SOCK" -p "$PORT" -q)

# Postgres 18 on macOS refuses to start ("postmaster became multithreaded") without a valid locale.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8

mkdir -p "$SOCK"

if [ ! -d "$DATA" ]; then
  "$PGBIN/initdb" -D "$DATA" -E UTF8 --auth-local=trust --auth-host=scram-sha-256 >/dev/null
  cat >> "$DATA/postgresql.conf" <<EOF

# Minimal local setup
port = $PORT
listen_addresses = '127.0.0.1'
unix_socket_directories = '$SOCK'
shared_preload_libraries = 'pg_cron'
cron.database_name = '$DB'
EOF
fi

"$PGBIN/pg_ctl" -D "$DATA" status >/dev/null 2>&1 || "$PGBIN/pg_ctl" -D "$DATA" -l "$HERE/postgres.log" -w start >/dev/null

# role (password is printed nowhere; it goes straight into the Minimal config in the next step)
if [ "$("${PSQL[@]}" -d postgres -Atc "SELECT 1 FROM pg_roles WHERE rolname='$ROLE'")" != 1 ]; then
  PW="$(openssl rand -hex 16)"
  "${PSQL[@]}" -d postgres -c "CREATE ROLE $ROLE LOGIN PASSWORD '$PW'"
  printf '%s' "$PW" > "$HERE/.minimalist.pw" && chmod 600 "$HERE/.minimalist.pw"
fi

# database, extensions (need superuser), then the schema loaded as the app role
if [ "$("${PSQL[@]}" -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname='$DB'")" != 1 ]; then
  "${PSQL[@]}" -d postgres -c "CREATE DATABASE $DB OWNER $ROLE"
  "${PSQL[@]}" -d "$DB" -c "CREATE EXTENSION pg_cron; CREATE EXTENSION pg_trgm; CREATE EXTENSION vector; GRANT USAGE ON SCHEMA cron TO $ROLE"
  "${PSQL[@]}" -U "$ROLE" -d "$DB" -f "$SCHEMA"
fi

echo "ready: postgres on 127.0.0.1:$PORT, database $DB, role $ROLE"
