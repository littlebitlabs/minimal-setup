#!/usr/bin/env bash
# Stop Minimal, Relay, then Postgres (in that order).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"

for port in 3045 3099; do
  pid="$(lsof -tiTCP:$port -sTCP:LISTEN || true)"
  [ -n "$pid" ] && kill $pid
done
sleep 2

LC_ALL=en_US.UTF-8 /opt/homebrew/opt/postgresql@18/bin/pg_ctl -D "$HERE/pgdata" stop -m fast >/dev/null 2>&1 || true
echo "stopped"
