# Minimal on a Mac: Minimal + Relay + one Postgres

This guide runs Minimal, Relay and Postgres directly on macOS — no Docker — and ends with Minimal answering on `127.0.0.1:3045`, the schema loaded, and Studio signed in. Choose it when Docker is not an option, or when you want to see each piece up close; the Docker path ([guides/compose.md](compose.md)) is shorter. This is **case 1 of 7** in the [setup table](../README.md#choose-your-setup). Before anything else, put your Mac's address on the Relay access list ([README](../README.md#before-you-start-allow-your-address)).

## 1. What runs where

```
Minimal Studio / curl ──► Minimal :3045 ──► Postgres :5433   (database "minimal")
                             │
                             └──► Relay :3099 ──► Littlebit license server
```

- Everything listens on `127.0.0.1` only.
- Postgres is a new, separate instance, so any Postgres you already have is not touched.
- Relay carries Minimal's license handshake and usage to Littlebit Labs. Minimal will not start without it.

## 2. What you need

- A Mac with Apple silicon and Homebrew.
- A project folder (below: `testing-minimal/`) holding:
  - `minimal/minimal-v0.62.13-2-g2b26815/`: the Minimal binaries, `config.yml`, `checksums-sha256.txt`
  - `minimal/minimal-db-v0.62.13/postgres.sql`: the schema (the same file is in the artifacts registry as package `minimal-schema` 0.62.13, see `guides/compose.md`)
  - `minimal-license-<slug>.json`: your sealed license file
  - `minimal-license-secret-<slug>.json`: the secret that opens it. Keep it apart from the license file.
- Both license files come from the portal, `https://license.littlebitlabs.com` → **Downloads** (sign in with Google or GitHub). Relay also comes from there.
- Your Mac's public address on the **Relay access** list in the portal (`curl -4 -s https://checkip.amazonaws.com` shows it). Without it the Relay exits with `license server returned unexpected status 403`. See the [README](../README.md#before-you-start-allow-your-address).
- Do not use the older `Relay/build` v0.0.3: it cannot read this license (see Troubleshooting 3).
- Do not use the portal's Minimal v0.54.3: it is older than the v0.62.13 schema.

All commands assume you start here (change the path to yours):

```bash
cd minimal-setup
```

## 3. Get Relay and check the files

- On the portal Downloads page, pick **macOS Apple silicon** and download **Relay v0.2.3**.
- Put `relay-v0.2.3-macos-arm64.tar.gz` in `downloads/`.
- The page shows the archive's SHA-256. Compare it:

```bash
shasum -a 256 downloads/relay-v0.2.3-macos-arm64.tar.gz
```

- Expected: `d74b5ecfbdb8e630aa5b56eeaa98a45fb63db91f32ff2256a3fb27d5033f54ae`
- Unpack into a new folder:

```bash
mkdir downloads/relay-v0.2.3 &&
  tar -xzf downloads/relay-v0.2.3-macos-arm64.tar.gz -C downloads/relay-v0.2.3
```

- Check the Minimal files against their list; every line must say `OK`:

```bash
(cd minimal/minimal-v0.62.13-2-g2b26815 && shasum -a 256 -c checksums-sha256.txt)
```

- The Relay archive holds `relay` and `relay.asc` (a signature by the Littlebit key, fingerprint `570A E584 3F5F BD9E FD07 2A23 F641 1C38 5CD8 E547`). Checking `relay.asc` needs that public key in gpg. **(not tested: the key was not in the keyring.)** Relay's own start-up banner reports the signature as verified.

## 4. Allow the two binaries (macOS blocks them)

- Files downloaded in a browser carry a quarantine flag. macOS then kills the program with no message (exit code 137).
- Only do this for files whose checksums matched above.

```bash
xattr -d com.apple.quarantine downloads/relay-v0.2.3/relay \
  minimal/minimal-v0.62.13-2-g2b26815/mac/minimal-darwin-arm64
```

- Check that both start and print their options (no output from the first command means the flag is gone):

```bash
xattr -l downloads/relay-v0.2.3/relay | grep quarantine
downloads/relay-v0.2.3/relay -h
```

## 5. Postgres

- Minimal's schema needs three extensions: `pg_cron`, `pg_trgm` and `vector` (pgvector).
- Install: `postgresql@18` and `pgvector` were already on the test Mac. Only `pg_cron` was installed:

```bash
brew install pg_cron
```

- On a Mac without them, also `brew install postgresql@18 pgvector`. **(not tested)**
- Heads-up: `brew install pg_cron` also installed `icu4c@79`, `openssl@4` and `libpq`, upgraded `ca-certificates`, `krb5` and `readline`, and unlinked `openssl@3` from the default Homebrew prefix. `openssl@3` is still installed and programs that use `/opt/homebrew/opt/openssl@3` keep working.
- Create the database with the script:

```bash
local/setup-local-db.sh
```

- What it does, in order:
  - creates a new cluster in `local/pgdata` (port `5433`, socket in `local/pgsock`, `shared_preload_libraries = 'pg_cron'`, `cron.database_name = 'minimal'`)
  - sets `LC_ALL=en_US.UTF-8`, which Postgres 18 needs on macOS (Troubleshooting 7)
  - creates the role `minimalist` with a random password, saved in `local/.minimalist.pw` (mode 600)
  - creates the database `minimal` owned by `minimalist`, and the three extensions as superuser
  - loads `postgres.sql` as `minimalist`
- It ends with `ready: postgres on 127.0.0.1:5433, database minimal, role minimalist`.
- Check it (expect `40`, then two cron jobs, then the extensions):

```bash
PSQL="/opt/homebrew/opt/postgresql@18/bin/psql \
  -h $PWD/local/pgsock -p 5433 -U minimalist -d minimal -Atc"
$PSQL "select count(*) from information_schema.tables where table_schema='public'"
$PSQL "select jobname, schedule from cron.job"
$PSQL "select extname||' '||extversion from pg_extension order by 1"
```

- The schema file never creates the database or the role (it refers to a `postgres_bootstrap.sql` that is not shipped), so the script does that part.

## 6. Configure Relay and Minimal

Two config files go in `local/`. Both are the shipped sample with a few lines changed. The server keys are fresh random values. Do not reuse the sample keys.

**Relay** (`local/relay.yml`). The portal's own snippet only replaces the `license_server` block. The rest is the sample:

```bash
cd local
ROOT="$(cd .. && pwd)"
KEY="relay.service.$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-56)"
cp ../Relay/build/sample/config.yml relay.yml
sed -i '' \
  -e "s#server_key: \".*\"#server_key: \"$KEY\"#" \
  -e 's#host: "0.0.0.0"#host: "127.0.0.1"#' \
  -e 's#url: http://localhost:7077#url: https://relay.license.littlebitlabs.com#' \
  -e 's#slug: acmelabs#slug: <slug>#' \
  -e "s#license_file: .*#license_file: $ROOT/minimal-license-<slug>.json#" \
  -e 's#strict_local_host: false#strict_local_host: true#' relay.yml
```

- Result, the parts that matter:

```yaml
service:
  host: "127.0.0.1"
  port: "3099"
license_server:
  url: https://relay.license.littlebitlabs.com
  slug: <slug>
  tls_version: v1.3
  retry_count: 10
  license_file: /…/testing-minimal/minimal-license-<slug>.json
```

**Minimal** (`local/minimal.yml`):

```bash
KEY="minimal_$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-56)"
cp ../minimal/minimal-v0.62.13-2-g2b26815/config.yml minimal.yml
sed -i '' \
  -e "s#^  password: '.*'#  password: '$(cat .minimalist.pw)'#" \
  -e "s#server_key: \".*\"#server_key: \"$KEY\"#" \
  -e '/^  encrypt_database: true$/d' \
  -e 's#url: http://localhost:3099#url: http://127.0.0.1:3099#' \
  -e 's#slug: acmelabs#slug: <slug>#' \
  -e "s#^  license_file: .*#  license_file: $ROOT/minimal-license-<slug>.json#" minimal.yml
printf 'MINIMAL_ENCRYPTION_KEY=%s\n' "$(openssl rand -base64 32)" > .env.local &&
  chmod 600 .env.local
cd ..
```

- What changed in `minimal.yml`:
  - `definition_store.password`: the generated database password (the file's `password_source: file` means the password sits in this file)
  - `service.server_key`: your own fresh key
  - the line `encrypt_database` is deleted; Minimal refuses to start with it (Troubleshooting 8)
  - `relay_server`: `url: http://127.0.0.1:3099`, `slug: <slug>`, `license_file` pointing at your license
- Already right in the shipped file: Postgres on `localhost:5433`, user `minimalist`, `schema: minimal`, Minimal on `127.0.0.1:3045`, `encryption_key_source: env`.
- **`MINIMAL_ENCRYPTION_KEY` seals everything Minimal stores in the database.** Back it up. If it is lost or changed after data exists, that data cannot be read.

## 7. Start, stop, check

```bash
SLUG=<slug> local/start.sh      # SLUG = your license slug; starts Postgres, Relay, Minimal
local/stop.sh       # Minimal, Relay, then Postgres
```

- `start.sh` reads `LICENSE_SECRET` from `minimal-license-secret-<slug>.json` into the environment of Relay and Minimal. It is never written to a config file. Only Minimal gets `MINIMAL_ENCRYPTION_KEY`.
- Logs: `local/relay.log`, `local/minimal.log`, `local/postgres.log`.
- Check that it works:

```bash
curl http://127.0.0.1:3045/minimal/proof/v1/ping          # expect: "message":"pong"
curl -i http://127.0.0.1:3099/system/health                           # HTTP/1.1 200 OK
lsof -nP -iTCP:3045 -iTCP:3099 -iTCP:5433 -sTCP:LISTEN                # three listeners
lsof -nP -iTCP -sTCP:ESTABLISHED | grep minimal-d         # Minimal holds :5433 and :3099
```

- The last line is the proof that Minimal reached Relay and Postgres. Relay writes no request lines to its log, and the `/debug/*` pages refuse access even with the server key.
- Restart test: `stop.sh`, then `start.sh`: everything came back and the organisation created in section 8 was still in the database.

## 8. First use (Minimal Studio)

Minimal Studio is Littlebit's web UI for Minimal, released separately. These steps were run in Studio (a v0.181.0 dev server pointed at this Minimal). Studio's interface is still changing, so the steps name the buttons and fields instead of showing them. The result was checked in Postgres: the organisation is there, created by `sys:provisioner-01`, and `audit_trail` has rows. How Studio itself is installed is not covered here. All data is fake.

**Sign in as admin**

1. **Admin** tab. Server URL `http://127.0.0.1:3045`, press **Ping**. It says "Reachable".

2. Paste Minimal's server key (from `local/minimal.yml`, `service.server_key`), press **Check**. It says "Key accepted". Roles: `admin`.

3. Set **User ID** to `sys:provisioner-01`, then **Enter Dashboard**. This id can create organisations. Left empty, the Organizations page says "missing required header".

**Create an organisation, project, space and feature**

4. **Organizations → New Org**. All fields are required. The **abbreviation is at most 3 characters**.

5. The organisation appears. A `sys:` id cannot edit it ("sign in as an ordinary user to edit").

6. Sign in again as an ordinary user, for example `usr001` with the server key and roles `admin`. Then create, in this order: a **Project** (with its database connection), a **Space**, a **Feature**.

7. Before Table Indexing, Schema Changes and Databases work, give the project's "Change the schema" and "Read the schema" roles a role (for example `admin`) under **Projects → Schema roles**. Until then they answer HTTP 403. Only a `sys:` user can set schema roles.

**Sign in as a user and read data**

8. **User** tab: no server key. Server URL, user id `usr001`, roles `admin`, and the org, project, space and feature ids. **Check access** lists what the roles may do.

9. **Auto API** lists generated endpoints for every table of the connected database. A `GET` returns rows.

- The Auto API check used a separate Postgres 16 scratch database with fake data as the project's connected database. The same steps worked against MySQL 8.4 and ClickHouse 26.10 **(reported by the testing session, not run by the author of this guide)**.
- Writes on a table: unlock create/update/delete under Table Governance first (they start locked). Then `POST` needs a JSON array with `"id": null`, `PUT` needs a filter and a set pair, `DELETE` needs a filter.
- Not tested: the Gateway tab, Lua modules, app sharing, anything that needs a model key (Conversation says "MCP offline"). Forge is "Coming soon". Custom API Deploy is refused when the database password is hidden and no other definition in the space uses that database.

## 9. Things to know

- **Trial:** the license is a trial until 2026-12-24. You may connect production databases to evaluate, not serve production traffic. Requests count against your balance once Minimal starts.
- **Relay access list:** the Relay must run from an address on your **Relay access** list in the portal (see the [README](../README.md#before-you-start-allow-your-address)). It worked from the test Mac with nothing added, probably because its address was already listed; a new address is refused until it is added.
- **Known issue, local socket:** `setup-local-db.sh` creates the Postgres socket folder `local/pgsock` with default permissions and sets `--auth-local=trust`, so on a shared Mac another user could connect as the database superuser through the socket. Fine on a personal Mac. A fix (not applied): `mkdir -m 700` for the folder and `unix_socket_permissions = 0700` in the Postgres config.
- **Three names that look alike:**
  - `https://license.littlebitlabs.com`: the portal (sign in, download)
  - `https://relay.license.littlebitlabs.com`: the license server Relay talks to
  - `relay.littlebitlabs.com`: the public name of a Relay you deploy yourself. It has no DNS record yet. Not used on the Mac.
- **Where each secret lives:**

| Secret | Lives in | Notes |
| --- | --- | --- |
| License secret | `minimal-license-secret-<slug>.json` | read into the environment by `start.sh`; move the file out of the project folder after setup |
| Encryption key | `local/.env.local` (mode 600) | back it up; losing it makes stored data unreadable |
| Database password | `local/.minimalist.pw` and `local/minimal.yml` | generated by the setup script |
| Server keys | `local/relay.yml`, `local/minimal.yml` | generated; Studio's Admin tab needs Minimal's |

- The local database holds test data from these steps (org `stt`, a project, space `dev`, feature `insight`, a permission template, an app). Remove it for a clean start.

## 10. Troubleshooting

All of these happened on the test Mac, and macOS causes the strangest ones — the quarantine and privacy rows are worth reading before anything breaks.

| # | What you see | Why | Fix |
| --- | --- | --- | --- |
| 1 | A binary dies at once with exit 137 and no message | macOS quarantine flag on a browser download (the files are unsigned, not notarized) | Section 4: `xattr -d com.apple.quarantine <file>`. Extracting an archive keeps the flag, so clear it on the extracted binary. Running it twice prints "No such xattr", which is harmless. |
| 2 | `Operation not permitted` when copying from `~/Downloads` | macOS privacy protection blocks some apps and terminals from that folder | Copy the file in Finder or from the Terminal app, or allow the app under System Settings → Privacy & Security → Files and Folders |
| 3 | Relay panics: `interface conversion: interface {} is float64, not string` (`config/init.go`) | The license file is the newer v2 format (`v`, `kdf`, `salt`, `nonce`, `blob`). Relay v0.0.3 only reads the older format | Use Relay v0.2.3 from the portal |
| 4 | Relay panics: `failed to reach license server … localhost:7077/attest/v1/identity: connection refused` | The sample config points at a license server on your own machine | Set `license_server.url: https://relay.license.littlebitlabs.com` |
| 5 | `relay -v` panics with `interface {} is nil, not string` (v0.0.3 only) | Missing version info in that build | Ignore; the start-up banner shows the version |
| 6 | (not seen, because it was installed first) loading `postgres.sql` without `pg_cron` | The schema runs `CREATE EXTENSION pg_cron` and `cron.schedule(...)`, so it is a hard requirement | `brew install pg_cron`, and `shared_preload_libraries = 'pg_cron'` (the setup script sets it) |
| 7 | Postgres 18 will not start: `FATAL: postmaster became multithreaded during startup`, hint to set `LC_ALL` | No valid locale in the environment | `export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8` before `initdb` and `pg_ctl` (the scripts do this). The Studio testing session fixed the same error with `initdb --locale=C`. |
| 8 | Minimal will not start: `config.yml still defines definition_store.encrypt_database, which was removed` | That setting is gone; encryption is always on | Delete the line. Keep `encryption_key_source: env` and set `MINIMAL_ENCRYPTION_KEY` (section 6). On a database that already has data, the same key must be used. |
| 9 | `database "minimal" does not exist` in `postgres.log`, once | pg_cron's launcher started before the database was created | None. It retries and logs `pg_cron scheduler started`. |
| 10 | Relay logs `traces export … connect: connection refused` to `localhost:4317`; Minimal warns `config.yml has no ddl section` | No OpenTelemetry collector; no `ddl` block in the config | Harmless. Both run on defaults. |
| 11 | Studio: Organizations says "missing required header" | The Admin tab was entered without a user id | Enter `sys:provisioner-01` (to create orgs) or `usr001` (everything else) |
| 12 | Studio: New Org fails with `value too long for type character varying(3)` | The abbreviation is limited to 3 characters; the error is a raw SQL message | Use 3 characters or fewer |
| 13 | Studio: Edit and Connections are greyed out | A `sys:` user is refused on those routes | Sign in as an ordinary user |
| 14 | Studio: Table Indexing, Schema Changes or Databases answer 403 | The project's schema roles are empty | Projects → Schema roles, as a provisioner (section 8, step 7) |

## 11. Next

The droplet (remote server) guide follows the same order, with Linux binaries and a public hostname for Relay. Not written yet.

## Tested environment

**Tested on:** a Mac (Apple Silicon, macOS 15.7) with Homebrew.
**Versions:** Minimal `v0.62.13-2-g2b26815`, Relay `v0.2.3`, Postgres `18.6`, schema `v0.62.13`.
**Last tested:** 2026-10-31. Every command below was run; anything that was not is marked **(not tested)**.
