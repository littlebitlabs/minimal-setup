#!/usr/bin/env bash
# Start Postgres, then Relay, then Minimal, each in the background. Logs: local/*.log
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HERE/.."
SLUG="${SLUG:?set SLUG to your license slug, for example: SLUG=acme local/start.sh}"
PGCTL=/opt/homebrew/opt/postgresql@18/bin/pg_ctl
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8

"$PGCTL" -D "$HERE/pgdata" status >/dev/null 2>&1 || "$PGCTL" -D "$HERE/pgdata" -l "$HERE/postgres.log" -w start >/dev/null

# Relay and Minimal both open the sealed license with this secret
export LICENSE_SECRET="$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['LICENSE_SECRET'])" "$ROOT/minimal-license-secret-$SLUG.json")"

nohup "$ROOT/downloads/relay-v0.2.3/relay" -c "$HERE/relay.yml" > "$HERE/relay.log" 2>&1 &
sleep 3

# Only Minimal gets MINIMAL_ENCRYPTION_KEY
( set -a; . "$HERE/.env.local"; set +a
  nohup "$ROOT/minimal/minimal-v0.62.13-2-g2b26815/mac/minimal-darwin-arm64" -c "$HERE/minimal.yml" > "$HERE/minimal.log" 2>&1 & )

echo "started: postgres :5433, relay :3099, minimal :3045 (check: curl http://127.0.0.1:3045/minimal/proof/v1/ping)"
