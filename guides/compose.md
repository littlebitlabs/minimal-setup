# Minimal + Relay + Postgres with Docker Compose

This guide is the long form of the README's quick start, and the server recipes that grow from it. By the end of section 3 the stack is up, checked, and reachable only from your machine; the later sections take the same three containers to a server. It covers **cases 2, 5 and 6** of the [setup table](../README.md#choose-your-setup): your Mac (sections 3 to 5), a remote server reached through an SSH tunnel (section 4b), and a remote server reached by its public IP (section 4c). Section 4d connects Minimal Studio to any of them; the MCP server (case 7) has its own guide, [guides/mcp.md](mcp.md). It is the same stack as [guides/mac.md](mac.md) and [guides/droplet.md](droplet.md), as three containers instead of three host processes — read the Mac guide for what each part does and for the first-use screens. Allow your address first ([README](../README.md#before-you-start-allow-your-address)).

## 1. What runs where

```
host :3045 (127.0.0.1 by default)
   │
   ▼
minimal ──► postgres :5432   database "minimal", role "minimalist"
   │
   └──► relay :3099 ──► license server  https://relay.license.littlebitlabs.com
```

![Minimal setup architecture: three containers on your machine, only Minimal reachable](../docs/architecture/minimal-setup-architecture.png)

- Three containers in one compose project (`minimal-setup`). Only Minimal's two ports are published on the host: 3045 (the API) and 3046 (its MCP server, on by default, see section 6b). Relay and Postgres are reachable inside the compose network only.
- Postgres data lives in the named volume `minimal-setup_pgdata`.
- A second copy on the same machine shares that project name and volume, and starting it replaces the first copy's containers. Give each copy its own name: `docker compose -p <name> up -d`, or `COMPOSE_PROJECT_NAME=<name>` in its `.env`.
- On a server, the same stack is reached through an SSH tunnel (section 4b) or by public IP, restricted to one address (section 4c).
- Config and license are mounted read-only from the host. Keys and passwords live in `compose/.env`. Nothing secret is baked into an image.

## 2. What you need

- Docker with Compose v2 or later. On Ubuntu 24.04 with `docker.io`, add the plugin with `sudo apt install docker-compose-v2`. The build worked without `docker-buildx`.
- `python3` and `openssl` on the host (used by `setup.sh`).
- Your machine's public address on the **Relay access** list in the license portal (see the [README](../README.md#before-you-start-allow-your-address)). For a remote server it is the server's address.
- From the [license portal](https://license.littlebitlabs.com) (self-service: sign in with Google or GitHub, then **Downloads**): `minimal-license-<slug>.json` and `minimal-license-secret-<slug>.json`.
- The binaries and the database schema are **not** downloaded by hand. `fetch-binaries.sh` gets them from the Littlebit artifacts registry (public, no login) and checks each one against a SHA-256 in `binary-pins.txt`. The schema is the registry package `minimal-schema`, a file byte-identical to `postgres.sql` in the portal's `minimal-db` download.

## 3. Steps

All commands run in the `compose/` folder.

![The install in five steps: license, setup.sh, fetch-binaries.sh, docker compose up, ping](../docs/architecture/minimal-setup-install-journey.png)

**1. Setup (once).** It writes `.env`, `config/` and `license/`, none of which is committed:

```bash
./setup.sh <slug> <license.json> <license-secret.json>
# example
./setup.sh <slug> ../minimal-license-<slug>.json ../minimal-license-secret-<slug>.json
```

- It generates fresh passwords, a new encryption key, and new server keys for Minimal and Relay.
- It refuses to run again while `.env` exists, so it can never replace the encryption key by accident.
- Port 3045 is taken (for example by the binary stack from the Mac guide)? Publish on another host port: `MINIMAL_PORT=13045 ./setup.sh ...`. The tested stacks used 13045. The MCP port works the same way: `MCP_PORT=13046`.

**2. Fetch the binaries and the schema:**

```bash
./fetch-binaries.sh
```

- It picks the platform of your Docker server: `linux-arm64` on an Apple Silicon Mac, `linux-amd64` on an Intel machine or an x86 server. Pass a platform to choose another, for example `./fetch-binaries.sh linux-amd64`.
- Each download is checked against `binary-pins.txt`. A wrong checksum stops the script (tested by changing a pin in a temporary copy: it stopped with `does not match its pin` and installed no schema).
- The schema goes to `schema/postgres.sql`. If that file already exists and is not the pinned one, the script stops (`does not match the pinned schema`), so a stale file cannot be loaded by mistake.
- Compose mounts `schema/postgres.sql` with `create_host_path: false`. If the file is missing, `docker compose up` fails with `bind source path does not exist` instead of quietly making a folder there.

**3. Build and start:**

```bash
docker compose up -d --build
docker compose ps
```

- Expected after about 30 seconds: all three `Up … (healthy)`.
- Minimal starts only after Postgres and Relay are healthy.

**4. Check:**

```bash
curl http://127.0.0.1:3045/minimal/proof/v1/ping      # expect "pong"; use your MINIMAL_PORT
docker compose exec postgres psql -U postgres -d minimal \
  -c "select count(*) from pg_tables where schemaname='public'"
docker compose logs postgres | grep "init:"              # init: schema loaded, 40 tables
```

**5. Sign in.** Server URL `http://127.0.0.1:3045` (or your port). The server key:

```bash
grep -m1 server_key config/minimal.yml
```

Then follow the Mac guide, section 8 (Admin tab, server key, user id `sys:provisioner-01`, roles `admin`). Signing in from Studio to the local compose stack at `http://127.0.0.1:13045` worked (tested).

## 4. Tested results

| Check | Result |
|---|---|
| `docker compose ps` | postgres, relay, minimal: `Up (healthy)` |
| ping at `127.0.0.1:13045` | `{"code":200,"status":"OK","message":"pong"}` |
| Postgres | 40 tables in `public`, all owned by `minimalist`; extensions `vector`, `pg_trgm`, `pg_cron`; `shared_preload_libraries = pg_cron` |
| Fresh run with the schema fetched from the registry (own project and port, 2026-11-01) | `setup.sh` with 3 arguments, `fetch-binaries.sh` installed the binaries and `schema/postgres.sql`, `init: schema loaded, 40 tables`, ping `pong`, 40 tables owned by `minimalist`. Same result as the manual file |
| Fresh droplet `DROPLET_IP` (Ubuntu 24.04, x86-64), registry schema, default port 3045, 2026-11-01 | `setup.sh` (3 arguments), `fetch-binaries.sh` (amd64 binaries and schema), `init: schema loaded, 40 tables`; Relay 403 until the IP was added to the access list, then all three `Up (healthy)`, Relay holds a connection to the license server on 443, loopback and public ping `pong` |
| Relay | one established connection to the license server on port 443; Minimal logs `license file opened` |
| Ports on the host | only `127.0.0.1:13045` published; 3099 and 5432 are not reachable |
| `docker compose down` then `up` (volume kept) | still 40 tables, `audit_trail` grew from 10 to 14 rows, the init script did not run again |
| Docker Desktop restarted | all three containers came back by themselves |
| A process that exits with an error | restarted by `restart: unless-stopped` (seen during testing, see Troubleshooting below) |

## 4b. A remote server, reached by an SSH tunnel (case 5)

A remote server here is a Linux server you can SSH into. These steps were tested on a DigitalOcean droplet running Ubuntu 24.04, so they say "droplet"; another Ubuntu 24.04 server should work but was not tested. The same files as case 2, with these differences. On a brand-new server, first make a sudo user and install Docker:

```bash
ssh root@DROPLET_IP 'adduser --disabled-password --gecos "" deploy &&
  usermod -aG sudo deploy &&
  echo "deploy ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-deploy &&
  chmod 440 /etc/sudoers.d/90-deploy &&
  install -d -m 700 -o deploy -g deploy /home/deploy/.ssh &&
  install -m 600 -o deploy -g deploy \
    /dev/stdin /home/deploy/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
ssh deploy@DROPLET_IP 'sudo apt-get update &&
  sudo apt-get install -y docker.io docker-compose-v2 rsync'
```

- Only your own public key goes to `deploy`. Change the path if you log in with another key. Do not copy root's `authorized_keys`: it may hold other people's keys.

Then:

```bash
# on your Mac: copy the tracked files and the two license files
git archive --format=tar HEAD:compose |
  ssh deploy@DROPLET_IP 'mkdir -p ~/minimal-compose &&
    tar -x -C ~/minimal-compose && mkdir -m 700 ~/minimal-compose/inputs'
scp minimal-license-<slug>.json minimal-license-secret-<slug>.json \
  deploy@DROPLET_IP:~/minimal-compose/inputs/

# on the droplet
ssh deploy@DROPLET_IP 'sudo apt-get install -y docker-compose-v2'
ssh deploy@DROPLET_IP 'cd ~/minimal-compose &&
  MINIMAL_PORT=13045 ./setup.sh <slug> inputs/minimal-license-<slug>.json \
    inputs/minimal-license-secret-<slug>.json &&
  shred -u inputs/minimal-license-secret-<slug>.json'
ssh deploy@DROPLET_IP 'cd ~/minimal-compose && ./fetch-binaries.sh &&
  sudo docker compose up -d --build'
```

- **`sudo` for Docker.** `deploy` is not in the `docker` group, so `docker` needs `sudo`. `fetch-binaries.sh` falls back to `uname -m` to choose `linux-amd64`, so it needs no `sudo`.
- **`MINIMAL_PORT=13045`** because the binary stack (`guides/droplet.md`) already holds 3045 on this droplet. Relay and Postgres need no change: inside Docker they are not published, so they cannot clash with the binary stack's 3099 and 5432.
- **Shred the license secret** after `setup.sh`. It is copied into `.env` (mode 600) and is no longer needed in `inputs/`.
- **Reach it through an SSH tunnel** (this is what makes it case 5). Open the tunnel and leave it running: `ssh -N -L 23045:127.0.0.1:13045 deploy@DROPLET_IP`. Then use `http://127.0.0.1:23045` as the Studio Server URL and check it with `curl http://127.0.0.1:23045/minimal/proof/v1/ping`. Local port 23045 avoids a clash with a Minimal already running on your Mac.

Tested results on the droplet:

| Check | Result |
|---|---|
| `docker compose ps` | postgres, relay, minimal: `Up (healthy)` |
| ping on the droplet, `127.0.0.1:13045` | `{"code":200,"status":"OK","message":"pong"}` |
| ping from the Mac through the SSH tunnel | `pong` |
| Postgres | 18.6 on x86_64; 40 tables owned by `minimalist`; `vector 0.8.7`, `pg_trgm 1.6`, `pg_cron 1.6` |
| Relay | one established connection to the license server on 443; Minimal logs `license file opened` |
| From the Mac, ports 13045, 3099, 5432 | all closed (Minimal is bound to the droplet's `127.0.0.1`) |
| `down` then `up` | 40 tables, `audit_trail` grew from 13 to 16 rows, init did not run again |
| The binary stack beside it | `minimal` and `minimal-relay` stayed `active`; the public ping at `http://DROPLET_IP:3045` still answered `pong` |
| Memory | used RAM went from 1278 MB to 1490 MB with the three containers |
| `systemctl is-enabled docker` | `enabled`. A reboot on the first droplet was not tested; it was tested on the second droplet (section 4c) |

## 4c. A remote server, reached by its public IP, no tunnel (case 6)

**Read this first:** the engine trusts the user and role headers of anyone who reaches the port (section 6), so the IP rule below is the only protection. Use this case for a short test, not for shared data.

Studio's Server URL becomes `http://DROPLET_IP:13045` and the server key is the Docker stack's own (`~/minimal-compose/config/minimal.yml`).

**Why `ufw` is not enough.** Docker publishes a port with its own firewall rules, and they run before `ufw`'s. On the droplet, `iptables -S FORWARD` lists `DOCKER-USER`, then `DOCKER-FORWARD`, then the `ufw-*-forward` chains. So `ufw allow from YOUR_IP to any port 13045` would not restrict anything, and the port would be open to the whole internet. The restriction goes in Docker's `DOCKER-USER` chain, which runs first.

1. Find your IP as the droplet sees it: `ssh deploy@DROPLET_IP 'echo ${SSH_CLIENT%% *}'`
2. **Add the rule first**, so the port is never open to everyone. It drops every connection to host port 13045 that does not come from your IP:

```bash
ssh deploy@DROPLET_IP 'sudo iptables -I DOCKER-USER -p tcp \
  -m conntrack --ctorigdstport 13045 --ctdir ORIGINAL ! -s YOUR_IP -j DROP'
```

3. Bind Minimal to all addresses, then recreate the container:

```bash
ssh deploy@DROPLET_IP 'cd ~/minimal-compose &&
  sed -i "s/^MINIMAL_BIND=.*/MINIMAL_BIND=0.0.0.0/" .env &&
  sudo docker compose up -d'
```

4. Make the rule survive a reboot. This unit creates the chain and adds the rule before Docker starts:

```bash
ssh deploy@DROPLET_IP 'sudo tee /etc/systemd/system/minimal-docker-fw.service >/dev/null <<"EOF"
[Unit]
Description=Only one IP may reach the Docker Minimal port (Docker bypasses ufw)
Before=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c "iptables -N DOCKER-USER 2>/dev/null || true; \
  iptables -C DOCKER-USER -p tcp -m conntrack --ctorigdstport 13045 \
    --ctdir ORIGINAL ! -s YOUR_IP -j DROP 2>/dev/null || \
  iptables -I DOCKER-USER -p tcp -m conntrack --ctorigdstport 13045 \
    --ctdir ORIGINAL ! -s YOUR_IP -j DROP"
ExecStop=-/bin/sh -c "iptables -D DOCKER-USER -p tcp -m conntrack \
  --ctorigdstport 13045 --ctdir ORIGINAL ! -s YOUR_IP -j DROP"

[Install]
WantedBy=multi-user.target docker.service
EOF
sudo systemctl daemon-reload && sudo systemctl enable --now minimal-docker-fw.service'
```

5. Check from your Mac: `curl http://DROPLET_IP:13045/minimal/proof/v1/ping`, then sign in to Studio.

**How the rule was tested.** A droplet cannot test its own rule, because its own traffic is not forwarded, and the test had one outside IP. So the rule was first added with a wrong allowed IP (`203.0.113.1`, a documentation address) and Minimal was bound to `0.0.0.0`. Then the real IP was swapped in: new rule inserted first, old one deleted after, so there was never an open moment.

| Check | Result |
|---|---|
| Rule allows only `203.0.113.1`, curl from the Mac | blocked: HTTP `000` after the 6 second timeout; the rule's counter showed 10 dropped packets |
| Rule allows the Mac's IP, curl from the Mac | `{"code":200,"status":"OK","message":"pong"}` |
| `ss -ltn` on the droplet | Minimal on `0.0.0.0:13045` (IPv4 only); Postgres on `127.0.0.1:5432`; Relay not listening on the host |
| From the Mac, ports 3099, 5432, 3045 | all closed |
| The unit's logic on a dummy port | run twice gives one rule (no duplicate); stop removes it |
| `systemctl enable --now` with the real rule already present | active, still exactly one rule |

- **Plain HTTP.** The server key and all data cross the internet unencrypted. The IP rule limits who can connect and does not encrypt. For anything beyond a demo, put a TLS reverse proxy in front and keep `MINIMAL_BIND=127.0.0.1` **(not done)**.
- **If your IP changes,** edit `YOUR_IP` in the unit, run `sudo systemctl daemon-reload && sudo systemctl restart minimal-docker-fw` (the stop line removes the old rule, the start line adds the new one), or insert the new rule and delete the old one by hand.
- **Reboot, tested on the second droplet (`DROPLET_IP`, 2026-11-01).** The unit is ordered `Before=docker.service` so the rule exists before Docker restarts the container. I rebooted that droplet with `sudo systemctl reboot`:

| Check after the reboot | Result |
|---|---|
| Boot time | `05:54:01` before, `06:17:39` after, so a real reboot |
| Order in the journal | `minimal-docker-fw` finished at `06:17:45.727`; `docker.service` only started at `06:17:47.599`; the containers started at about `06:17:49`. The rule was in place about 2 seconds before Docker started, so there was no open moment |
| `iptables -S DOCKER-USER` | the same single rule for the allowed IP |
| Containers | all three back by themselves (`restart: unless-stopped`) and `Up (healthy)` 19 seconds after they started |
| Data | 40 tables, `audit_trail` 119 rows before and 125 after, the init script did not run again |
| From the Mac | ping `pong`; ports 3099, 5432 and 13045 closed. Minimal answered about 30 seconds after I issued the reboot |

  From the Mac I cannot see an exposure window for other IPs, so the proof is the journal order above, not a probe. The first droplet (`DROPLET_IP`) was not rebooted by me; it stopped answering for an unknown reason.
- **Go back to the tunnel:** `sudo systemctl disable --now minimal-docker-fw`, set `MINIMAL_BIND=127.0.0.1` in `.env`, `sudo docker compose up -d`.
- **The binary stack on the test droplet was stopped** before this test, so two servers would not answer on one machine. Its services are still enabled at boot, and its Postgres 16 is still running.
- **On a fresh droplet with no binary stack, use the default port 3045** instead of 13045: the rule, the unit and the Studio URL all say 3045. Tested on `DROPLET_IP`, with the same wrong-IP block test and the same results: blocked (HTTP `000`, 6 packets counted), then `pong` from the allowed IP; ports 3099, 5432 and 13045 closed from the Mac.
- **IPv6** is not published: the explicit `0.0.0.0` binding is IPv4 only, and `ss -ltn` showed no `[::]:13045`.

## 4d. Connect with Minimal Studio

Studio is Littlebit's web UI for Minimal, released separately — this repository only connects to it (first-use screens: Mac guide, section 8). Its Admin tab needs three things: the Server URL, the server key, and a user id.

**Which server is which.** Each setup has its own database and its own server key, so a key from one does not work on another. State on 2026-11-01:

| Setup | Server URL | Server key is in | State |
|---|---|---|---|
| Mac, Docker | `http://127.0.0.1:13045` | `compose/config/minimal.yml` | running |
| Droplet, Docker | `http://DROPLET_IP:13045` (section 4c) | `~/minimal-compose/config/minimal.yml` on the droplet | running, allowed from one IP only |
| Mac, binary (`guides/mac.md`) | `http://127.0.0.1:3045` | `local/minimal.yml` | stopped |
| Droplet, binary (`guides/droplet.md`) | `http://DROPLET_IP:3045` | `/etc/minimal/minimal.yml` | stopped |

**The two test droplets.** `DROPLET_IP` (Docker on port 13045) stopped answering on 2026-11-01 for a reason I do not know. `DROPLET_IP` (Docker on port 3045) is the one running: Server URL `http://DROPLET_IP:3045`.

**Get the key onto your clipboard** (the key is never printed, and the app masks key-like text in command output):

```bash
# Mac, Docker (run in the compose/ folder)
grep -m1 server_key config/minimal.yml | sed -E 's/.*server_key: *"([^"]*)".*/\1/' | pbcopy

# Droplet, Docker
ssh deploy@DROPLET_IP 'grep -m1 server_key ~/minimal-compose/config/minimal.yml' |
  sed -E 's/.*server_key: *"([^"]*)".*/\1/' | pbcopy
```

**Sign in (Admin tab):**

1. Enter the Server URL and press **Ping**. Expect "Reachable".
2. Paste the key and press **Check**. Expect "Key accepted", roles `admin`.
3. Set **User ID** to `sys:provisioner-01`. This id can create organisations and the database and schema roles. For everything else use an ordinary id such as `usr001`. Left empty, the Organizations page says "missing required header".
4. Roles: `admin`. Press **Enter Dashboard**.
5. The first steps after that (new org, project, space, feature) are in the Mac guide, section 8. An org abbreviation is at most 3 characters.

**If sign-in fails**

| Symptom | Cause | Fix |
|---|---|---|
| **Ping** hangs, droplet | Your IP is not the one in the firewall rule, or the stack is down | `echo ${SSH_CLIENT%% *}` on the droplet shows your IP; compare with section 4c |
| **Ping** hangs, Mac | The Docker stack is not running, or `MINIMAL_PORT` differs | `docker compose ps`; check `MINIMAL_PORT` in `.env` |
| "Reachable" but the key is rejected | The key is from another setup | Copy it again from the right file (table above) |
| Pages answer 403 | Project schema roles are not set | Set them from the provisioner id (Mac guide, section 8) |

- Studio is served from `http://localhost`, so calling a plain `http://` Minimal is allowed. A Studio served over `https://` would refuse it (mixed content).
- The ping at each URL answered `pong` on 2026-11-01.
- **Studio sign-in:** the local Docker stack (`http://127.0.0.1:13045`) worked (tested). For the droplet Docker stack (`http://DROPLET_IP:13045`) a Studio sign-in is **(not confirmed)**.

## 5. Operating it

```bash
docker compose logs -f minimal      # follow one service (relay, postgres)
docker compose stop                 # stop, keep data
docker compose start
docker compose down                 # remove containers, keep the data volume
docker compose down -v              # also delete the database. Only for a fresh start
```

- **Data and the encryption key go together.** The database is encrypted with `MINIMAL_ENCRYPTION_KEY` from `.env`. Back up `.env`. If you delete `.env` and keep the volume, the stored data cannot be read.
- **Start over completely:** `docker compose down -v`, delete `.env`, `config/`, `license/`, `schema/`, then run `setup.sh` again.
- **Upgrade the binaries:** change the version and checksum in `binary-pins.txt`, delete `minimal/bin`, `relay/bin` and `schema/postgres.sql`, run `./fetch-binaries.sh`, then `docker compose up -d --build`. The `minimal-schema` line must match the Minimal version.
- **Upgrade an existing database** before that last `up` command. The schema is loaded only into an empty volume, and Minimal runs no migrations when it starts. For `0.69.2`:
  1. Download `https://artifacts.littlebitlabs.com/api/packages/littlebitlabs/generic/minimal-schema/0.69.2/minimal-schema-v0.69.2-upgrade.zip`, check that its SHA-256 is `a64a6d2e9e69aa76c61ac5ebddfce368df28db6bf97ab5ef9c073852cda8d1ba`, and unzip it.
  2. `docker compose stop minimal`
  3. Run each file for a release after yours, in version order (`upgrade/README.md` explains). From `0.62.13` that is `v0.63.1`, `v0.64.1`, `v0.65.1` and `v0.67.1`: `docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U minimalist -d minimal < upgrade/postgres/v0.63.1.sql`
  4. `docker compose up -d --build`
- **After upgrading from `0.62.13`:** existing definitions keep running, but creating or editing one that uses the project's own database login answers `403` until the project has `schema_write_roles`. A `sys:` provisioning user sets it with `PATCH /minimal/system/api/v1/project/ddl/roles` and `{"org_id", "project_id", "schema_write_roles": "admin"}`.

## 6. Things to know

- **Minimal trusts the identity headers.** It takes the caller's user and roles from `X-User-Id` and `X-User-Roles`, and checks the server key only on `sys:` provisioning routes. Anyone who can reach port 3045 and knows an org, project and space id can act as any user, including minting an admin access token. Keep `MINIMAL_BIND=127.0.0.1`, and put a gateway and a sign-in resolver in front of the engine for anything shared (as Pitstop and minimal-auth-resolver do).
- **Plain HTTP.** Minimal is published on `127.0.0.1` only. To reach it from another machine, set `MINIMAL_BIND=0.0.0.0` in `.env` and run `docker compose up -d`. Then the server key and all data cross the network unencrypted. Put a TLS reverse proxy in front for anything beyond a demo **(not done)**. On a server, do not just set the bind address: Docker bypasses `ufw`, so restrict the port as in section 4c.
- **Defaults to tighten before sharing the stack.** The shipped config favours a quick start:
  - Access tokens never expire unless the caller sets `expires_in_days` (`access_token.default_expiry_days: 0`). Set it to 30 or 90 in `config/minimal.yml` to give every token an end date.
  - `cors_enabled: true` answers a preflight from any website origin, with credentials allowed. Set it to `false` unless a browser app must call the API directly.
  - Both configs run with `environment: "development"`, `debug_mode: true` and `log_level: "debug"` (the debug routes still need a key). Use `info` and `debug_mode: false` for a shared stack.
  - Any database login can open the `minimal` database, because it is not closed to `PUBLIC`. A narrow app login cannot read the tables, but it can list them. To close it, as the `postgres` superuser: `REVOKE CONNECT ON DATABASE minimal FROM PUBLIC; GRANT CONNECT ON DATABASE minimal TO minimalist;`.
  - Restart the stack after editing a config: `docker compose up -d`.
- **Docker bypasses `ufw`.** On a Linux server, a published port is opened by Docker's own firewall rules, not by `ufw`, so `ufw allow from YOUR_IP to any port 13045` does **not** restrict it. Keep `MINIMAL_BIND=127.0.0.1` and use an SSH tunnel, or restrict the port in the `DOCKER-USER` chain as in section 4c (tested).
- **Both listen on `0.0.0.0` inside their containers** with `strict_local_host: false`, because the other containers must reach them. The compose network keeps them private.
- **Config files are mode 644** so the container user can read them. The `config/` folder is mode 700, so other users on the host cannot get in. The files hold the server keys and the database password.
- **The `postgres` superuser password** (`POSTGRES_PASSWORD` in `.env`) is for you. Minimal connects as `minimalist`.
- **`docker kill` is not restarted.** Docker treats it as a manual stop. A real crash is.
- **License end date:** see your license in the portal. Relay must run from an address on your **Relay access** list in the license portal ([README](../README.md#before-you-start-allow-your-address)). It worked from the test Mac and from the first test droplet with nothing added, probably because those addresses were already listed; on a second, new droplet Relay exited at start with a 403 until its address was added (see Troubleshooting).
- **Not tested:** a reboot of the Mac, a connection from a second outside IP, TLS.

## 6b. Config: what differs from the vendor's `config.yml`

`compose/templates/minimal.yml.tpl` and `relay.yml.tpl` are the vendor's sample configs with only the comment lines dropped and these values changed. `setup.sh` fills the placeholders.

| Setting | Vendor sample | Here | Why |
|---|---|---|---|
| `service.host` | `127.0.0.1` | `0.0.0.0` | the other containers and the published port must reach it |
| `service.strict_local_host` | `true` | `false` | Minimal exits without a message when the host is not loopback and this is `true` |
| `service.server_key` | a sample key | generated per setup | never reuse the sample key |
| `definition_store.host`, `port` | `localhost`, `5433` | `postgres`, `5432` | the compose service |
| `definition_store.password` | a sample | generated; must be the literal text, not a path | Minimal sends it as is |
| `definition_store.encrypt_database` | `true` | **line removed** | Minimal `v0.62.13` refuses to start while the line exists (`config.yml still defines definition_store.encrypt_database, which was removed`). Encryption of the definition store is mandatory now. The key comes from the environment: `encryption_key_source: env`, `encryption_key: ''`, and `MINIMAL_ENCRYPTION_KEY` in `.env` |
| `relay_server.url`, `slug`, `license_file` | `localhost:3099`, `acmelabs`, a sample path | `http://relay:3099`, your slug, `/license/license.json` | the compose service and the mounted license |
| `mcp.enabled` | `false` | **`true`** | MCP is on by default |
| `mcp.service.host` | `127.0.0.1` | `0.0.0.0` | reachable through the published port (inside a container) |
| `agent_identity.mcp_prefix`, `allow_no_prefix` | `mcp:`, `false` | `""`, `true` | user ids need no `mcp:` prefix. Every access token is then admitted on the MCP port ([mcp.md](mcp.md) section 11) |

Relay's config differs the same way: its own server key, `license_server.url` set to `https://relay.license.littlebitlabs.com`, your slug, `/license/license.json`.

**MCP (on by default since 2026-11-01)**
- It listens on 3046 inside the container. Compose publishes it as `${MCP_BIND:-127.0.0.1}:${MCP_PORT:-3046}`. It has its own bind variable on purpose: setting `MINIMAL_BIND=0.0.0.0` to open Minimal does **not** open MCP. `setup.sh` writes `MCP_BIND` and `MCP_PORT` into `.env`, and you can set them in the environment when you run it: `MCP_PORT=13046 ./setup.sh ...`.
- Two routes, found in the pitstop project's notes and tests:
  - `GET /minimal/mcp/ops/v1/health` needs no credential. It answers `{"listener":"mcp","status":"ok"}`.
  - `POST /minimal/mcp/rpc/v1` needs the header `LB-Access-Token`. Without it: `401 this endpoint requires an access token: send LB-Access-Token`.
- Tested on a fresh copy on the Mac (own project, ports 23045 and 23046): all three healthy, both ports listening in the container, health `200`, RPC without a token `401`, and the Minimal API still `pong`.
- An MCP session with a real token, tools, modules and definitions were tested afterwards: see `guides/mcp.md`.
- **Turning it on in a stack built before this change.** Done on 2026-11-01 for the Mac stack (Minimal on 13045) and the droplet stack (Minimal on 3045): copy the new `docker-compose.yml`; keep a copy of `config/minimal.yml` (`cp -p config/minimal.yml config/minimal.yml.bak`); in its `mcp:` block set `enabled: true` and `host: "0.0.0.0"`; append `MCP_BIND=127.0.0.1` and `MCP_PORT=3046` to `.env`; then `docker compose up -d --force-recreate minimal` (Minimal restarts for a few seconds, the database is untouched). Result on both: Minimal `Up (healthy)` with `127.0.0.1:3046->3046`, health `200`, RPC without a token `401`, API `pong`, 40 tables. On the droplet the MCP port stays closed from outside (`nc` to 3046 from the Mac: closed) and the firewall rule is unchanged.
- **A model key is not a Minimal setting.** The vendor config has no model or API-key field. MCP serves AI agents, and the key belongs to the client that talks to a model (pitstop's plan calls this a bring-your-own-key chat). Testing the MCP protocol itself needs an access token, not a model key. An AI chat test needs a client that holds the key, such as Studio's AI Assistant, and you type the key there yourself **(not tested)**.
- **On a server,** the firewall rule and unit in section 4c cover port 3045 only. The MCP health route has no credential, so keep `MCP_BIND=127.0.0.1` and reach MCP through an SSH tunnel. If you do publish it, add a second rule for 3046 (the same command with `--ctorigdstport 3046`) and a second `iptables` pair in the unit **(not tested)**.
- The binary setups (`guides/mac.md`, `guides/droplet.md`) still use the vendor's `mcp.enabled: false`.

## 6c. MCP: connect, test and use it

The MCP steps have their own guide: **[guides/mcp.md](mcp.md)**. It has the connection details first (MCP URL, port, headers, where the token is, `python3 compose/tests/mcp-proto.py info`), then how MCP is switched on, how to get a token and a session, the test script and its stages, the sample data, the Lua and Starlark modules and how to run them, the AI chat in Studio, what the test left in the Mac stack, and a troubleshooting table.

In short, tested on 2026-11-01 on the Mac stack: MCP at `http://127.0.0.1:3046/minimal/mcp/rpc/v1` (loopback only, needs an access token), 116 tools on `0.69.2` (115 on `0.62.13`, when this was tested), a session, governed reads and writes, a feature, five sample tables, four modules and four definitions that run them. A model key is not a Minimal setting: the AI client holds it.

## 7. Troubleshooting

Every row in this table happened on a real machine during testing. The cause column is the part worth reading: most of these are reasonable behaviour that only looks wrong until you know why.

| Symptom | Cause | Fix |
|---|---|---|
| `minimal` keeps restarting; its log says `relation "org" does not exist`; `select count(*) …` returns 0 | The one-time init failed (in the first run of this setup: the init script tried TCP to Postgres before TCP was up). Postgres keeps the half-initialised volume and never runs init again | Fix the cause, then `docker compose down -v` and `docker compose up -d --build` |
| Relay exits at start (`unhealthy`, exit 2); its log says `failed to reach license server … unexpected status 403`; Minimal never starts | The server's public IP is not on your Relay access list in the license portal. A request with no body gets the same status from an allowed and from a blocked address, so only the authenticated handshake shows it | Add the IP under **Relay access** in the portal (the portal may ask for your authenticator code; its **Refused addresses** box names the address, per Littlebit's own quickstart), then `docker compose up -d`. This fixed it on a new droplet |
| `docker compose up` fails with `bind source path does not exist: …/schema/postgres.sql` | The schema has not been fetched | Run `./fetch-binaries.sh` |
| `fetch-binaries.sh`: `schema/postgres.sql does not match the pinned schema` | An older or hand-copied schema is in the way | Delete `schema/postgres.sql` and run the script again. Only if you changed the pin on purpose, update the checksum |
| `Cannot connect to the Docker daemon` (Mac) | Docker Desktop is not running | `open -a Docker`, wait about 20 seconds |
| `permission denied … /var/run/docker.sock` (Linux) | Your user is not in the `docker` group | Prefix `docker compose` with `sudo`, or add the user to the group |
| `Bind for 127.0.0.1:3045 failed: port is already allocated` | Another process uses the port, such as the binary stack from the Mac guide | Stop it with `local/stop.sh` only if the binary stack holds the port (`lsof -nP -iTCP:3045 -sTCP:LISTEN` names the process; if it is Docker, `stop.sh` would kill Docker Desktop), or set `MINIMAL_PORT` in `.env` and run `docker compose up -d` |
| `setup.sh`: `.env exists` | Safety stop, see section 3 | Keep the file, or follow "Start over completely" |
| `fetch-binaries.sh`: `does not match its pin` | The download is not the pinned file | Do not use it. Check `binary-pins.txt` and `ARTIFACT_URL` |
| COPY error `bin/linux-…/minimal not found` during build | The binary for this CPU is missing | Run `./fetch-binaries.sh`. If you build for another platform, pass it as the argument |
| `traces export: … dial tcp 127.0.0.1:4317` lines in the logs | The sample config has OpenTelemetry on and there is no collector | Harmless, the same as the binary flow |
| `required variable POSTGRES_PASSWORD is missing a value: run ./setup.sh first` (older Compose: `variable is not set`) | `.env` is missing or incomplete | Run `./setup.sh` |

## Tested environment

**Tested on:**
- a Mac (Apple Silicon): Docker 29.7.2, Compose v5.5.0, linux-arm64 binaries
- a remote Ubuntu 24.04 server (x86-64, a DigitalOcean droplet): Docker 29.1.3 (`docker.io`), Compose 2.40.3 (`docker-compose-v2`), linux-amd64 binaries
**Versions on both:** Minimal `v0.62.13-2-g2b26815`, Relay `v0.2.3`, Postgres `18.6`, pgvector `0.8.7`, pg_cron `1.6`, schema `v0.62.13`.
**Last tested:** 2026-11-01. Each section was run on the machine it names (the Mac for case 2, the server for cases 5 and 6); anything that was not run is marked **(not tested)**.
**Since then, on 2026-12-03:** Minimal `v0.69.2`, Relay `v0.2.4`, schema `v0.69.2`. On the Mac, linux-arm64: a fresh install, an upgrade from `v0.62.13` with data, and the MCP test script; linux-amd64 under emulation: a fresh install and the MCP test script. On a fresh Ubuntu 24.04.5 x86-64 server: sections 4b (SSH tunnel) and 4c (public IP, one allowed address), and MCP through the tunnel. Not run there: a reboot, an upgrade of an existing server database, a connection from a second outside address.
