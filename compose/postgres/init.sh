#!/bin/bash
# Runs once, on an empty data volume. Creates the app role and database, the three
# extensions, then loads the schema as the app role (so it owns the tables).
# The password reaches psql on stdin, never in the command line.
set -euo pipefail

psql -v ON_ERROR_STOP=1 -U postgres -d postgres <<SQL
CREATE ROLE minimalist LOGIN PASSWORD '${MINIMALIST_PASSWORD}';
CREATE DATABASE minimal OWNER minimalist;
SQL

psql -v ON_ERROR_STOP=1 -U postgres -d minimal <<'SQL'
CREATE EXTENSION vector;
CREATE EXTENSION pg_trgm;
CREATE EXTENSION pg_cron;   -- needs shared_preload_libraries and cron.database_name (set in docker-compose.yml)
GRANT USAGE ON SCHEMA cron TO minimalist;
SQL

# during init the server listens on its unix socket only (no TCP yet), and the socket is trust, so no -h and no password
psql -v ON_ERROR_STOP=1 -q -U minimalist -d minimal -f /schema/postgres.sql >/dev/null
echo "init: schema loaded, $(psql -U postgres -d minimal -Atc "select count(*) from pg_tables where schemaname='public'") tables"
