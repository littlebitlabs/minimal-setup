#!/bin/sh
# One-time setup: creates .env (keys and passwords), config/ (relay.yml, minimal.yml) and
# license/license.json. Nothing here is committed (see ../.gitignore). The schema and the
# binaries come from fetch-binaries.sh.
#   ./setup.sh <slug> <license.json> <license-secret.json>
#   MINIMAL_PORT=13045 MCP_PORT=13046 ./setup.sh ...   publish Minimal and its MCP server on other host ports
#   MINIMAL_BIND=0.0.0.0 ./setup.sh ...    listen on every interface (plain HTTP, see the guide)
set -eu

[ $# -eq 3 ] || { sed -n 's/^#   //p' "$0"; exit 1; }
# absolute path of an existing file, resolved before the cd below so relative paths work from any folder
abs() { [ -f "$1" ] || { echo "FATAL: $1 not found" >&2; exit 1; }; echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
slug=$1; license=$(abs "$2"); secret_file=$(abs "$3")
cd "$(dirname "$0")"
[ ! -e .env ] || { echo "FATAL: .env exists. It holds the encryption key: keep it, or delete it only together with the pgdata volume." >&2; exit 1; }

rand_hex() { openssl rand -hex 16; }
rand_key() { openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-56; }

license_secret=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['LICENSE_SECRET'])" "$secret_file")
case "$license_secret" in ''|*[\'\$\ ]*) echo "FATAL: unexpected characters in LICENSE_SECRET" >&2; exit 1 ;; esac

mkdir -p config license
install -m 644 "$license" license/license.json

db_pw=$(rand_hex)
sed -e "s#__RELAY_KEY__#relay.service.$(rand_key)#" -e "s#__SLUG__#$slug#" templates/relay.yml.tpl > config/relay.yml
sed -e "s#__MINIMAL_KEY__#minimal_$(rand_key)#" -e "s#__SLUG__#$slug#" -e "s#__DB_PW__#$db_pw#" templates/minimal.yml.tpl > config/minimal.yml
chmod 644 config/relay.yml config/minimal.yml   # the container user must read them; keep the folder private
chmod 700 config

umask 077
cat > .env <<ENV
LICENSE_SECRET='$license_secret'
MINIMAL_ENCRYPTION_KEY=$(openssl rand -base64 32)
POSTGRES_PASSWORD=$(rand_hex)
MINIMALIST_PASSWORD=$db_pw
MINIMAL_BIND=${MINIMAL_BIND:-127.0.0.1}
MINIMAL_PORT=${MINIMAL_PORT:-3045}
MCP_BIND=${MCP_BIND:-127.0.0.1}
MCP_PORT=${MCP_PORT:-3046}
ENV

echo "setup done. Next:"
echo "  ./fetch-binaries.sh"
echo "  docker compose up -d --build        (prefix with sudo if your user is not in the docker group)"
echo "Server key for the client UI:  grep -m1 server_key config/minimal.yml"
echo "MCP server (on by default): http://${MCP_BIND:-127.0.0.1}:${MCP_PORT:-3046}/minimal/mcp/rpc/v1   health: .../minimal/mcp/ops/v1/health   needs an access token, see guides/mcp.md"
