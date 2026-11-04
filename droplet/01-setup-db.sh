#!/usr/bin/env bash
# Droplet step 1: Postgres for Minimal (Ubuntu 24.04, Postgres 16 from Ubuntu's own packages).
# Run ON the droplet as a sudo user:  01-setup-db.sh /path/to/postgres.sql
# Needs: sudo apt-get install postgresql-16 postgresql-16-cron postgresql-16-pgvector
set -euo pipefail

SCHEMA="${1:?usage: 01-setup-db.sh /path/to/postgres.sql}"
DB=minimal
ROLE=minimalist
PSQL=(sudo -u postgres psql -v ON_ERROR_STOP=1 -q)

sudo install -d -m 750 -o root -g root /etc/minimal

# pg_cron must be preloaded, and told which database it works in
printf "shared_preload_libraries = 'pg_cron'\ncron.database_name = '%s'\n" "$DB" \
  | sudo tee /etc/postgresql/16/main/conf.d/minimal.conf >/dev/null
sudo systemctl restart postgresql@16-main
until sudo -u postgres pg_isready -q; do sleep 1; done

# role: random password kept only on this machine
if [ "$("${PSQL[@]}" -Atc "select 1 from pg_roles where rolname='$ROLE'")" != 1 ]; then
  PW="$(openssl rand -hex 16)"
  "${PSQL[@]}" -c "create role $ROLE login password '$PW'"
  printf '%s' "$PW" | sudo tee /etc/minimal/.minimalist.pw >/dev/null
  sudo chmod 600 /etc/minimal/.minimalist.pw
fi

# database, extensions (superuser), then the schema as the app role over TCP
if [ "$("${PSQL[@]}" -Atc "select 1 from pg_database where datname='$DB'")" != 1 ]; then
  "${PSQL[@]}" -c "create database $DB owner $ROLE"
  "${PSQL[@]}" -d "$DB" -c "create extension pg_cron; create extension pg_trgm; create extension vector; grant usage on schema cron to $ROLE"
  PGPASSWORD="$(sudo cat /etc/minimal/.minimalist.pw)" psql -v ON_ERROR_STOP=1 -q -h 127.0.0.1 -U "$ROLE" -d "$DB" -f "$SCHEMA"
fi

echo "ready: postgres 16 on 127.0.0.1:5432, database $DB, role $ROLE"
