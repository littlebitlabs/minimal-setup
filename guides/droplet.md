# Minimal on a droplet: Minimal + Relay + one Postgres

This guide installs the three programs on a remote Ubuntu server as systemd services, reached through an SSH tunnel, so nothing but SSH is open to the internet. Choose it when the server cannot run Docker; otherwise [guides/compose.md](compose.md) section 4b does the same with less work. This is **case 4 of 7** in the [setup table](../README.md#choose-your-setup); section 7b and [guides/droplet-public-ip.md](droplet-public-ip.md) open the same install to your own IP instead (case 3). DigitalOcean calls its servers droplets, so this guide does too; another Ubuntu 24.04 server should work but was not tested. The droplet's address must be on the Relay access list first ([README](../README.md#before-you-start-allow-your-address)) — the droplet's address, not your Mac's.

This is the same stack as `guides/mac.md`. Read that guide for what each part does, the license files and the first-use screens. This one covers what is different on a server.

## 1. What runs where

```
your Mac ──ssh tunnel──► Minimal :3045 ──► Postgres :5432   (database "minimal")
                            │
                            └──► Relay :3099 ──► Littlebit license server
```

- As first installed, Minimal, Relay and Postgres all listen on `127.0.0.1` only, and the only port open to the internet is SSH (22). Section 7b is an optional step that also opens Minimal's port 3045 to one IP address. The tested droplet has it on.
- You reach Minimal from your Mac through an SSH tunnel (section 6). No public hostname, DNS record or TLS is needed, because Relay and Minimal are on the same machine.
- Services run as `systemd` units under a no-login user `minimal`, so they restart on failure and start at boot.

## 2. What you need

- A droplet with Ubuntu 24.04 (x86-64) and your SSH key on `root`.
- **The droplet's public address** on the **Relay access** list in the portal (see the [README](../README.md#before-you-start-allow-your-address)). The Relay runs on the droplet, so the droplet's address is the one that counts, not your Mac's.
- On your Mac, in the project folder (`testing-minimal/`):
  - `minimal/config.yml`: the sample config that comes with a Minimal release (the artifacts registry does not carry it; without the two samples use the [Docker setup](compose.md))
  - `minimal-license-<slug>.json` and `minimal-license-secret-<slug>.json` (from the portal, as in the Mac guide)
  - `Relay/build/sample/config.yml`: Relay's sample config
  - `droplet/`: the two scripts and two service files (`01-setup-db.sh`, `02-install.sh`, `minimal-relay.service`, `minimal.service`)
  - the **Linux** archives and the schema (section 3 downloads them)
- Do not use the Mac archives or the old `Relay/build` v0.0.3.

Commands run from the project folder on your Mac unless a section says "on the droplet":

```bash
cd minimal-setup
```

## 3. Get the files and check them (on your Mac)

Download Minimal `0.69.2`, Relay `0.2.4` (both Linux x86-64) and the schema into `downloads/`:

```bash
R=https://artifacts.littlebitlabs.com/api/packages/littlebitlabs/generic
mkdir -p downloads && cd downloads
curl -fsSLO $R/minimal/0.69.2/minimal-v0.69.2-linux-x64.tar.gz
curl -fsSLO $R/relay/0.2.4/relay-v0.2.4-linux-x64.tar.gz
curl -fsSLO $R/minimal-schema/0.69.2/minimal-schema-v0.69.2-postgres.sql
cd ..
```

Check them, then unpack:

```bash
(cd downloads && shasum -a 256 minimal-v0.69.2-linux-x64.tar.gz \
  relay-v0.2.4-linux-x64.tar.gz minimal-schema-v0.69.2-postgres.sql)
mkdir downloads/minimal-v0.69.2-linux downloads/relay-v0.2.4-linux &&
  tar -xzf downloads/minimal-v0.69.2-linux-x64.tar.gz -C downloads/minimal-v0.69.2-linux &&
  tar -xzf downloads/relay-v0.2.4-linux-x64.tar.gz -C downloads/relay-v0.2.4-linux
```

- Expected from the first command, in this order. Do not use a file whose line differs:
  - `a4121c38ae8b1a5131919b5aecf86936139e0eb19bb6981fbd97c800c7bbb66d`
  - `4f941b5119d5befb402977df12ba88d9dca1463552cf3661ca8fb39eec17141c`
  - `7a91c2dfcc70759a5867b08f8d9db8cfc33a897e3bde94aa7d1f8af1fe180a71`
- Each archive holds the program and its signature (`.asc`). Checking a signature needs the Littlebit public key in gpg **(not tested)**.
- No quarantine step: that macOS block only affects Mac downloads.

## 4. Create a sudo user (on the droplet, as root)

Running everything as root is avoided. This creates `deploy` with key-only login:

```bash
PUB="$(cat ~/.ssh/id_ed25519.pub)"     # your Mac's public key; use the key you log in with
ssh root@DROPLET_IP 'bash -s' <<EOF
set -e
adduser --disabled-password --gecos "" deploy
usermod -aG sudo deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
printf '%s\n' "$PUB" > /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys
echo 'deploy ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-deploy
chmod 440 /etc/sudoers.d/90-deploy
visudo -cf /etc/sudoers.d/90-deploy
EOF
ssh deploy@DROPLET_IP 'whoami; sudo -n true && echo sudo ok'
```

- Replace `DROPLET_IP`. The test droplet was `DROPLET_IP`.
- Only your own key is installed for `deploy`. Root's `authorized_keys` may hold other people's keys: do not copy them.
- Passwordless sudo is used because the account has no password. Tighten it if the account is shared.
- Root login and the SSH settings were left as they were.

All later steps use `deploy@DROPLET_IP`.

## 5. Install Postgres and the database

On the droplet (via ssh):

```bash
ssh deploy@DROPLET_IP 'sudo apt-get update -qq &&
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    postgresql-16 postgresql-16-cron postgresql-16-pgvector'
```

- Ubuntu's own packages: no extra repository. `pg_cron` and `pgvector` are separate packages and both are required.
- Postgres 16 starts on `127.0.0.1:5432`. (The Mac guide used Postgres 18. The schema header says 13 or newer.)

Copy the schema and the script, then run it:

```bash
scp droplet/01-setup-db.sh downloads/minimal-schema-v0.69.2-postgres.sql deploy@DROPLET_IP:~/
ssh deploy@DROPLET_IP './01-setup-db.sh ~/minimal-schema-v0.69.2-postgres.sql'
```

- What the script does:
  - turns on `pg_cron` (`/etc/postgresql/16/main/conf.d/minimal.conf`) and restarts Postgres
  - creates the role `minimalist` with a random password saved in `/etc/minimal/.minimalist.pw` (root only)
  - creates the database `minimal`, the extensions `pg_cron`, `pg_trgm`, `vector`, then loads `postgres.sql` as `minimalist`
- It ends with `ready: postgres 16 on 127.0.0.1:5432, database minimal, role minimalist`.
- Check (expect `tables: 40`, two cron jobs, three extensions):

```bash
ssh deploy@DROPLET_IP 'PGPASSWORD="$(sudo cat /etc/minimal/.minimalist.pw)" \
  psql -h 127.0.0.1 -U minimalist -d minimal -At' <<'EOF'
select count(*) from information_schema.tables where table_schema = 'public';
select jobname || ' ' || schedule from cron.job;
select extname || ' ' || extversion from pg_extension order by 1;
EOF
```

## 6. Install Relay and Minimal

Stage the files on the droplet. The license secret goes through the SSH pipe straight into a mode-600 file, and is never written to your project folder or shown:

```bash
D=deploy@DROPLET_IP
ssh $D 'rm -rf ~/stage && mkdir -m 700 ~/stage'
scp downloads/relay-v0.2.4-linux/relay minimal-license-<slug>.json \
    droplet/minimal-relay.service droplet/minimal.service $D:~/stage/
scp downloads/minimal-v0.69.2-linux/minimal $D:~/stage/minimal-linux-amd64
scp Relay/build/sample/config.yml $D:~/stage/relay-sample-config.yml
scp minimal/config.yml $D:~/stage/minimal-shipped-config.yml
scp droplet/02-install.sh $D:~/
python3 -c "import json
print(json.load(open('minimal-license-secret-<slug>.json'))['LICENSE_SECRET'])" \
  | ssh $D 'umask 077; cat > ~/stage/license-secret'
ssh $D 'chmod +x ~/02-install.sh && SLUG=<slug> ~/02-install.sh ~/stage'
ssh $D 'shred -u ~/stage/license-secret'
```

- `02-install.sh` ends with two lines `active`.
- What it sets up on the droplet:

| What | Where |
| --- | --- |
| Binaries | `/opt/minimal/relay`, `/opt/minimal/minimal` |
| Configs (root:minimal, mode 640) | `/etc/minimal/relay.yml`, `/etc/minimal/minimal.yml` |
| License file | `/etc/minimal/minimal-license-<slug>.json` |
| License secret | `/etc/minimal/license.env` (`LICENSE_SECRET`), read by both services |
| Encryption key | `/etc/minimal/minimal.env` (`MINIMAL_ENCRYPTION_KEY`, new random key), read by Minimal only |
| DB password | `/etc/minimal/.minimalist.pw` (root only) and inside `minimal.yml` |
| Services | `minimal-relay.service`, `minimal.service` (user `minimal`, no login, restart on failure, enabled at boot) |

- The configs get the same edits as on the Mac (license server `https://relay.license.littlebitlabs.com`, slug `<slug>`, fresh server keys, no `encrypt_database` line), plus the Postgres port `5432` and paths under `/etc/minimal`.
- Re-running the script keeps existing configs and env files, so it never changes the encryption key.
- **Back up `MINIMAL_ENCRYPTION_KEY`.** Print it in your own terminal and store it in a password manager. If it is lost or changed after data exists, that data cannot be read:

```bash
ssh deploy@DROPLET_IP 'sudo grep MINIMAL_ENCRYPTION_KEY /etc/minimal/minimal.env'
```

## 7. Check it works

On the droplet:

```bash
ssh deploy@DROPLET_IP 'systemctl is-active minimal-relay minimal
  systemctl is-enabled minimal-relay minimal'
ssh deploy@DROPLET_IP 'curl -s http://127.0.0.1:3045/minimal/proof/v1/ping; echo
  curl -s -o /dev/null -w "relay health %{http_code}\n" \
    http://127.0.0.1:3099/system/health'
ssh deploy@DROPLET_IP 'ss -ltn | grep -E ":(3045|3099|5432|22) "'
ssh deploy@DROPLET_IP 'sudo ss -tnp state established | grep -E "minimal|relay"'
```

- Expected:
  - `active` twice, `enabled` twice
  - `{"code":200,"status":"OK","message":"pong"}`, `relay health 200`
  - only `22` on `0.0.0.0`; `3045`, `3099`, `5432` on `127.0.0.1`
  - Relay holds a connection to the license server (`…:443`); Minimal holds one to `127.0.0.1:5432` and one to `127.0.0.1:3099`
- From your Mac, through a tunnel. The local port is `13045` so it does not clash with a Minimal running on your Mac:

```bash
ssh -N -L 13045:127.0.0.1:3045 deploy@DROPLET_IP        # leave it running
curl http://127.0.0.1:13045/minimal/proof/v1/ping
```

- Use `http://127.0.0.1:13045` as the Server URL in Minimal Studio (see the Mac guide, section 8: Admin tab, server key, user id, New Org). The server key is in `/etc/minimal/minimal.yml`:

```bash
ssh deploy@DROPLET_IP 'sudo grep -m1 server_key /etc/minimal/minimal.yml'
```

- On the test droplet: ping and health passed, services came back after `systemctl restart`, and the database `audit_trail` table gained rows. The user then signed in to the droplet's Minimal from their client UI through the tunnel and it worked. Creating an organisation there was **not tested**.

## 7b. Optional: reach Minimal on the droplet's public IP (no tunnel)

Only Minimal's port 3045 is opened, and only to your own IP. Relay and Postgres stay private. The full standalone version, with the flow, checks and rollback, is `guides/droplet-public-ip.md`.

1. Find your IP as the droplet sees it:

```bash
ssh deploy@DROPLET_IP 'echo ${SSH_CLIENT%% *}'
```

2. Firewall (`ufw` was inactive). Allow SSH first so you cannot lock yourself out, then port 3045 from your IP only, then turn it on:

```bash
ssh deploy@DROPLET_IP 'sudo ufw allow 22/tcp &&
  sudo ufw allow from YOUR_IP to any port 3045 proto tcp comment "Minimal API" &&
  sudo ufw --force enable && sudo ufw status numbered'
ssh deploy@DROPLET_IP 'echo ssh still works'        # a fresh login, to prove SSH survived
```

3. Make Minimal listen beyond localhost. Both changes are needed (Troubleshooting below). The first command keeps the old file as `minimal.yml.bak`:

```bash
ssh deploy@DROPLET_IP 'sudo sed -i.bak \
  "0,/^  host: \"127.0.0.1\"/s//  host: \"0.0.0.0\"/" /etc/minimal/minimal.yml'
ssh deploy@DROPLET_IP 'sudo sed -i \
  "s#^  strict_local_host: true#  strict_local_host: false#" /etc/minimal/minimal.yml'
ssh deploy@DROPLET_IP 'sudo systemctl restart minimal; sleep 8
  systemctl is-active minimal; ss -ltn | grep -E ":(3045|3099) "'
```

- Expected: `active`, and `*:3045` next to `127.0.0.1:3099`.

4. Check from your Mac, with no tunnel running:

```bash
curl http://DROPLET_IP:3045/minimal/proof/v1/ping          # expect: "message":"pong"
nc -z -G 4 DROPLET_IP 3099 || echo closed                  # also closed: 5432
```

5. In the client UI use Server URL `http://DROPLET_IP:3045`. The test droplet's IP is `DROPLET_IP`.

- **This is plain HTTP.** The server key and all data cross the internet unencrypted. The IP rule limits who can connect, it does not encrypt. For anything beyond a demo, put a TLS reverse proxy (for example Caddy, with a domain name) in front, and keep 3045 on `127.0.0.1` **(not done)**.
- **If your IP changes** (home internet, VPN), the rule stops matching. Run `sudo ufw status numbered`, `sudo ufw delete N` for the old 3045 rule, and add a new one.
- **To go back to tunnel-only:** delete the 3045 rule, restore `sudo cp -p /etc/minimal/minimal.yml.bak /etc/minimal/minimal.yml`, and `sudo systemctl restart minimal`.
- **A browser UI served over `https://`** will refuse to call a plain-`http://` Minimal (mixed content). A UI served over `http://` or from localhost is fine.
- Tested: a client UI signed in at `http://DROPLET_IP:3045` with no tunnel, and it worked.
- Not tested: a connection from any other IP (it should time out), and a DigitalOcean cloud firewall (none blocked 3045 on this droplet).

## 8. Day to day

```bash
ssh deploy@DROPLET_IP 'sudo systemctl status minimal-relay minimal --no-pager'
ssh deploy@DROPLET_IP 'sudo journalctl -u minimal -f'                 # Minimal's log
ssh deploy@DROPLET_IP 'sudo journalctl -u minimal-relay -f'           # Relay's log
ssh deploy@DROPLET_IP 'sudo systemctl restart minimal-relay minimal'
```

- Restart Relay first, then Minimal, as the commands above do.
- **Upgrade an existing install:** Minimal runs no migrations when it starts. Stop `minimal`, run the upgrade SQL listed in [compose.md section 5](compose.md) as `minimalist`, run section 6 again (it replaces the programs and keeps configs and keys), then restart both services with the command above **(not tested)**.
- Rebooting the droplet **(not tested)**: the units and Postgres are enabled, so everything should start by itself.

## 9. Things to know

- **Relay access list:** the portal says Relay must run from an address on your Relay access list. It connected from the first test droplet with nothing added, probably because its address was already listed.
- **Trial:** the portal shows your license's end date. A trial may connect production databases to evaluate, not serve production traffic. Requests count against your balance once Minimal starts.
- **Known issue, password in `ps`:** `01-setup-db.sh` passes the new database password on the `psql` command line (`create role … password '…'`), so another user on the droplet could see it in `ps` for a moment. Low risk on a one-admin droplet. A fix (not applied): send the SQL to `psql` on stdin instead.
- **Firewall:** `ufw` was inactive until section 7b. It is now active on the tested droplet: SSH open to anyone, port 3045 open to one IP. Relay (3099) and Postgres (5432) stay on `127.0.0.1` and closed from outside (checked from the Mac). A DigitalOcean cloud firewall, if you use one, is separate and must allow 3045 too.
- **Public Relay name:** `relay.littlebitlabs.com` is not used here. It would only matter for a Relay that other machines must reach.
- **Differences from the Mac:**

| | Mac | Droplet |
| --- | --- | --- |
| Postgres | 18 (new cluster, port 5433) | 16 (Ubuntu package, port 5432) |
| pgvector | 0.8.6 | 0.6.0 |
| Run as | your user, `start.sh` | `minimal` user, systemd |
| Secrets | `local/.env.local`, secret read by `start.sh` | `/etc/minimal/*.env` |
| Binaries | macOS arm64 archives | linux-x64 archives |
| Quarantine step | needed | not needed |

## 10. Troubleshooting

Each of these happened on a real droplet. Read the cause column: most failures here come down to one config line or one missing permission.

Problems that applied to the Mac (license errors, `encrypt_database`, Studio messages) are in the table in `guides/mac.md`, section 10. They are the same here, apart from the macOS-only ones. What came up on the droplet:

| What you see | Why | Fix |
| --- | --- | --- |
| `systemctl is-enabled` says `enabled-runtime` for `postgresql@16-main` | Ubuntu starts that cluster through `postgresql.service` | Nothing to do |
| No `psql` password prompt problems, but `psql` over the socket as `deploy` is refused | Only the `postgres` user and `minimalist` over TCP are set up | Use `sudo -u postgres psql`, or `psql -h 127.0.0.1 -U minimalist -d minimal` with the password |
| After setting `service.host: "0.0.0.0"`, `minimal` restarts in a loop (`activating`, `status=2/INVALIDARGUMENT`) and the journal shows only the startup banner | `strict_local_host: true` allows only loopback, and Minimal exits without a message when the address is anything else | Set `strict_local_host: false` too (section 7b, step 3) |

- **Relay refused:** if Relay logs `license server returned unexpected status 403` and exits, the droplet's public address is not on the **Relay access** list. Add it in the portal ([README](../README.md#before-you-start-allow-your-address)). This was seen on a new droplet in the Docker setup (`guides/compose.md`, section 4b).

## Tested environment

**Tested on:** a remote Ubuntu 24.04.5 server (x86-64, 2 vCPU, 4 GB RAM, 29 GB disk) at DigitalOcean.
**Versions:** Minimal `v0.62.13-2-g2b26815`, Relay `v0.2.3` (linux-x64), Postgres `16.15`, pg_cron `1.6`, pgvector `0.6.0`, schema `v0.62.13`.
**Last tested:** 2026-10-31. Every command below was run; anything that was not is marked **(not tested)**.
**Since then, on 2026-12-03:** Minimal `0.69.2`, Relay `0.2.4` and schema `0.69.2` on a fresh Ubuntu 24.04.5 x86-64 server (1 vCPU, 2 GB): the two scripts and service files, the SSH tunnel, MCP, a service restart that kept the data. Section 3 was run as written on a Mac. The programs on the server came from the same registry archives by another route: the copy commands of sections 5 and 6 as written here were not run.
