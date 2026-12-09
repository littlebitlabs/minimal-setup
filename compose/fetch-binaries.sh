#!/bin/sh
# Download what the images and the database need from the Littlebit artifacts registry,
# and check each file against binary-pins.txt:
#   - the Minimal and Relay Linux binaries, into <component>/bin/<platform>/
#   - the database schema, into schema/postgres.sql
#   ./fetch-binaries.sh                  platform of the Docker server (linux-amd64 or linux-arm64)
#   ./fetch-binaries.sh linux-amd64      a platform you choose
set -eu
cd "$(dirname "$0")"

URL="${ARTIFACT_URL:-https://artifacts.littlebitlabs.com/api/packages/littlebitlabs/generic}"
case "$URL" in https://*) ;; *) echo "FATAL: ARTIFACT_URL must be https://" >&2; exit 1 ;; esac

P="${1:-}"
if [ -z "$P" ]; then
  # asks Docker; falls back to the host CPU when the user cannot reach the Docker socket (not in the docker group)
  arch=$(docker info --format '{{.Architecture}}' 2>/dev/null) || arch=$(uname -m)
  case "$arch" in
    x86_64) P=linux-amd64 ;;
    aarch64|arm64) P=linux-arm64 ;;
    *) echo "FATAL: unknown Docker architecture; pass linux-amd64 or linux-arm64" >&2; exit 1 ;;
  esac
fi

SHA=$(command -v sha256sum >/dev/null 2>&1 && echo "sha256sum" || echo "shasum -a 256")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# pin <component> <platform>: print the pinned "version file sha256" (empty when there is none)
pin() { awk -v c="$1" -v p="$2" '$1 == c && $3 == p { print $2, $4, $5 }' binary-pins.txt; }

# fetch <component> <platform>: download into $TMP, check the pin; leaves $ver and $file set
fetch() {
  c=$1; p=$2
  set -- $(pin "$c" "$p")
  [ $# -eq 3 ] || { echo "FATAL: binary-pins.txt has no entry for $c on $p" >&2; exit 1; }
  ver=$1; file=$2; want=$3
  curl -fsSL --proto '=https' --proto-redir '=https' --tlsv1.2 --max-redirs 3 \
       --connect-timeout 10 --max-time 300 -o "$TMP/$file" "$URL/$c/$ver/$file"
  got=$($SHA "$TMP/$file" | cut -d' ' -f1)
  [ "$got" = "$want" ] || { echo "FATAL: $file does not match its pin (got $got)" >&2; exit 1; }
}

# <c>/bin/<platform>/<c>.pin records the pin line of the installed binary; a pin change re-fetches it
for c in minimal relay; do
  if [ -x "$c/bin/$P/$c" ] && [ "$(cat "$c/bin/$P/$c.pin" 2>/dev/null)" = "$(pin "$c" "$P")" ]; then
    echo "$c: already in $c/bin/$P"; continue
  fi
  fetch "$c" "$P"
  tar -xzf "$TMP/$file" -C "$TMP" "$c"
  mkdir -p "$c/bin/$P"
  install -m 755 "$TMP/$c" "$c/bin/$P/$c"
  pin "$c" "$P" > "$c/bin/$P/$c.pin"
  echo "$c $ver: installed in $c/bin/$P"
done

# the schema is one plain SQL file, the same on every CPU
if [ -f schema/postgres.sql ]; then
  have=$($SHA schema/postgres.sql | cut -d' ' -f1)
  want=$(awk '$1 == "minimal-schema" && $3 == "any" { print $5 }' binary-pins.txt)
  [ "$have" = "$want" ] || { echo "FATAL: schema/postgres.sql does not match the pinned schema (delete it to fetch the pinned one)" >&2; exit 1; }
  echo "minimal-schema: already in schema/"
else
  fetch minimal-schema any
  mkdir -p schema
  install -m 644 "$TMP/$file" schema/postgres.sql
  echo "minimal-schema $ver: installed in schema/"
fi
