#!/usr/bin/env bash
# Stop Minimal, Relay, then Postgres (in that order).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"

for port in 3045 3099; do
  pid="$(lsof -tiTCP:$port -sTCP:LISTEN || true)"
  [ -n "$pid" ] || continue
  kill $pid
  # wait for it to exit (up to 60 s): Minimal reports its usage to Relay on the way out
  for _ in $(seq 60); do kill -0 $pid 2>/dev/null || break; sleep 1; done
done

LC_ALL=en_US.UTF-8 /opt/homebrew/opt/postgresql@18/bin/pg_ctl -D "$HERE/pgdata" stop -m fast >/dev/null 2>&1 || true
echo "stopped"
