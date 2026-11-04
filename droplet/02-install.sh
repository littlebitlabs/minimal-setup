#!/usr/bin/env bash
# Droplet step 2: install Relay and Minimal as systemd services (Ubuntu 24.04).
# Run ON the droplet as a sudo user, after 01-setup-db.sh:  SLUG=<your license slug> ./02-install.sh ~/stage
# The stage folder must hold: relay, minimal-linux-amd64, minimal-license-<slug>.json,
#   relay-sample-config.yml, minimal-shipped-config.yml, license-secret,
#   minimal-relay.service, minimal.service
# Existing config and env files are kept, so re-running never changes the encryption key.
set -euo pipefail

STAGE="${1:?usage: SLUG=<slug> 02-install.sh /path/to/stage}"
SLUG="${SLUG:?set SLUG to your license slug}"
ETC=/etc/minimal
KEYCHARS='A-Za-z0-9'

# service user: no login, no sudo
id minimal >/dev/null 2>&1 || sudo useradd --system --home-dir /var/lib/minimal --create-home --shell /usr/sbin/nologin minimal

sudo install -d -m 755 /opt/minimal
sudo install -m 755 "$STAGE/relay" /opt/minimal/relay
sudo install -m 755 "$STAGE/minimal-linux-amd64" /opt/minimal/minimal
sudo install -d -m 750 -o root -g minimal "$ETC"
sudo install -m 640 -o root -g minimal "$STAGE/minimal-license-$SLUG.json" "$ETC/"

# root-only DB password file (made by step 1) is read here, never printed
DBPW="$(sudo cat "$ETC/.minimalist.pw")"

if [ ! -f "$ETC/relay.yml" ]; then
  KEY="relay.service.$(openssl rand -base64 48 | tr -dc "$KEYCHARS" | cut -c1-56)"
  sed -e "s#server_key: \".*\"#server_key: \"$KEY\"#" \
      -e 's#host: "0.0.0.0"#host: "127.0.0.1"#' \
      -e 's#url: http://localhost:7077#url: https://relay.license.littlebitlabs.com#' \
      -e "s#slug: acmelabs#slug: $SLUG#" \
      -e "s#license_file: .*#license_file: $ETC/minimal-license-$SLUG.json#" \
      -e 's#strict_local_host: false#strict_local_host: true#' \
      "$STAGE/relay-sample-config.yml" | sudo install -m 640 -o root -g minimal /dev/stdin "$ETC/relay.yml"
fi

if [ ! -f "$ETC/minimal.yml" ]; then
  KEY="minimal_$(openssl rand -base64 48 | tr -dc "$KEYCHARS" | cut -c1-56)"
  sed -e "s#^  password: '.*'#  password: '$DBPW'#" \
      -e 's#^  port: "5433"#  port: "5432"#' \
      -e "s#server_key: \".*\"#server_key: \"$KEY\"#" \
      -e '/^  encrypt_database: true$/d' \
      -e 's#url: http://localhost:3099#url: http://127.0.0.1:3099#' \
      -e "s#slug: acmelabs#slug: $SLUG#" \
      -e "s#^  license_file: .*#  license_file: $ETC/minimal-license-$SLUG.json#" \
      "$STAGE/minimal-shipped-config.yml" | sudo install -m 640 -o root -g minimal /dev/stdin "$ETC/minimal.yml"
fi

# secrets as environment files for systemd (never in a config file)
[ -f "$ETC/license.env" ] || { printf 'LICENSE_SECRET=%s\n' "$(cat "$STAGE/license-secret")" | sudo install -m 640 -o root -g minimal /dev/stdin "$ETC/license.env"; }
[ -f "$ETC/minimal.env" ] || { printf 'MINIMAL_ENCRYPTION_KEY=%s\n' "$(openssl rand -base64 32)" | sudo install -m 640 -o root -g minimal /dev/stdin "$ETC/minimal.env"; }

sudo install -m 644 "$STAGE/minimal-relay.service" "$STAGE/minimal.service" /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now minimal-relay.service
sleep 3
sudo systemctl enable --now minimal.service
sleep 5

systemctl is-active minimal-relay.service minimal.service
