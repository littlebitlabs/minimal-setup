---
description: Install and verify Minimal with its license Relay and Postgres, as three Docker Compose containers, from the minimal-setup repository. Use when asked to set up Minimal on a Mac, on a remote server reached by an SSH tunnel, or to connect Minimal's MCP server.
---
<!-- generated from minimal-setup-SKILL.md v0.3.3 at release build; edit that file, not this one -->

# Minimal setup: agent skill

> **For the human holding this file:** hand it to your agent and keep the chat open. The agent will ask you for three things — your license file, its secret file, and your slug — and, once, to add this machine's public address under **Relay access** in the [license portal](https://license.littlebitlabs.com). It is instructed never to print your license secret, server key or MCP token, and to stop and ask before anything destructive. At the end you get a report: where Minimal runs, each check with its real output, and the few things only you can do. Everything below this line is addressed to the agent.

You are installing three containers from the `minimal-setup` repository: Postgres 18, Relay (the license relay) and Minimal. Your job is to prepare, start, verify and report. The repository's guides hold the detail; this file is the short path through them and the rules you must not break.

Repository: https://github.com/littlebitlabs/minimal-setup (guides: `README.md`, `guides/compose.md`, `guides/mcp.md`). Once you have cloned it, the guides are on disk: read the section a step names before you improvise.

## What this covers

- **Case 2:** Docker Compose on a Mac, reached on localhost. Steps below.
- **Case 5:** Docker Compose on a remote Ubuntu 24.04 server, reached by an SSH tunnel. Section "Remote server".
- **Case 6:** the same server reached by its public IP, restricted to one address. Not in this file: it changes the server's firewall. Follow `guides/compose.md` section 4c, and only after the human confirms.
- **Case 7:** the MCP server. Section "MCP".
- **Not covered:** the setups without Docker (`guides/mac.md`, `guides/droplet.md`). Say so and point the human to them.

## Inputs to collect before any command (stop and ask if one is missing)

1. The license file path: `minimal-license-<slug>.json`, from https://license.littlebitlabs.com (self-service: the human signs in with Google or GitHub; **Downloads** page).
2. The license secret file path: `minimal-license-secret-<slug>.json`. Never ask for its contents in chat and never print it. `setup.sh` reads it.
3. The slug: the `<slug>` in those two file names. Both files must carry the same slug.
4. Where it runs: this Mac, or a remote server (then: host, ssh user, and that the user can `sudo`).
5. Host ports, only if 3045 (Minimal) or 3046 (MCP) is taken: choose them before `setup.sh`.
6. Whether MCP is wanted (section "MCP"). It creates test objects, so ask.

## Prerequisites: verify first, stop and report the one that fails

- `docker version` shows a running engine, and `docker compose version` is v2 or later. On a Mac, if the daemon is not running: `open -a Docker`, wait about 20 seconds.
- `python3` and `openssl` exist (`setup.sh` uses them).
- **The machine's public address is on the Relay access list.** Find it with `curl -4 -s https://checkip.amazonaws.com`. The human adds it in the license portal under **Relay access**. For a remote server it is the server's address, not the human's laptop. Without it Relay exits with `unexpected status 403` and Minimal never starts.
- Outbound HTTPS (443) to `relay.license.littlebitlabs.com` and `artifacts.littlebitlabs.com`.
- On macOS, an agent is often not allowed to read `~/Documents`, `~/Desktop` or `~/Downloads`. Clone somewhere else, for example `~/minimal-setup`.

## Procedure: Mac (case 2)

Run all of this in the `compose/` folder.

```bash
git clone https://github.com/littlebitlabs/minimal-setup.git
cd minimal-setup/compose
./setup.sh <slug> <license.json> <license-secret.json>
./fetch-binaries.sh
docker compose up -d --build
docker compose ps
```

- `setup.sh` writes `.env`, `config/` and `license/`. It generates fresh passwords and keys. It refuses to run again while `.env` exists. For other ports: `MINIMAL_PORT=13045 MCP_PORT=13046 ./setup.sh ...`.
- `fetch-binaries.sh` downloads the Minimal and Relay binaries and the database schema, and checks each against `binary-pins.txt`. A `does not match its pin` stop is final: do not use the file.
- After about 30 seconds all three containers show `Up (healthy)`.

## Verification: named checks, report each with its output

- `docker compose ps`: postgres, relay and minimal are `Up (healthy)`.
- `curl http://127.0.0.1:3045/minimal/proof/v1/ping` answers `{"code":200,"status":"OK","message":"pong"}`. Use your `MINIMAL_PORT`.
- `docker compose logs postgres | grep "init:"` shows `init: schema loaded, 40 tables`.
- `docker compose exec postgres psql -U postgres -d minimal -c "select count(*) from pg_tables where schemaname='public'"` returns 40.
- `docker compose logs minimal | grep "license file opened"` finds a line.

## Hand-off to the human

- Studio's Admin tab needs the Server URL (`http://127.0.0.1:3045`), the server key, user id `sys:provisioner-01` and role `admin` (`guides/compose.md` section 4d).
- **Never print the server key.** It is in `config/minimal.yml`. On a Mac put it on the clipboard and say so:
  `grep -m1 server_key config/minimal.yml | sed -E 's/.*server_key: *"([^"]*)".*/\1/' | pbcopy`
- Tell the human to back up `.env`: the database is encrypted with the key in it.

## Remote server (case 5)

Tested on Ubuntu 24.04. Section 4b of `guides/compose.md` has the full commands. The shape:

1. On a new server, install Docker: `sudo apt-get update && sudo apt-get install -y docker.io docker-compose-v2 rsync`. Docker then needs `sudo`.
2. From the clone, copy the tracked files, and the two license files into a private `inputs/` folder.
3. On the server, in `~/minimal-compose`: `./setup.sh <slug> inputs/<license.json> inputs/<license-secret.json>`, then `shred -u` the secret file (it is now in `.env`, mode 600).
4. `./fetch-binaries.sh && sudo docker compose up -d --build`.
5. Reach it through a tunnel the human keeps open: `ssh -N -L 23045:127.0.0.1:3045 <user>@<server>`, then ping `http://127.0.0.1:23045`.

- Keep `MINIMAL_BIND=127.0.0.1` (the default). **Docker bypasses `ufw`**, so setting `0.0.0.0` opens the port to the internet whatever `ufw` says. Never do it without the firewall rule of section 4c, added first, and the human's confirmation.
- Minimal trusts the user and role headers of anyone who reaches port 3045, so never expose that port beyond trusted callers.
- A second copy on the same machine needs its own project name (`docker compose -p <name>`), or it replaces the first copy's containers and database.
- Verify on the server (`sudo docker compose ps`, ping on `127.0.0.1`) and through the tunnel.

## MCP

- It is on by default and listens on `127.0.0.1:3046` only. Health needs no credential: `curl http://127.0.0.1:3046/minimal/mcp/ops/v1/health` answers `{"listener":"mcp","status":"ok"}`. The RPC route without a token answers `401 this endpoint requires an access token: send LB-Access-Token`.
- A token does not exist until `compose/tests/mcp-proto.py` has run. Ask the human first: it creates and **keeps** an org, a project, a space, a sample database `mcpsampledb`, a 7-day admin token and a session. There is no cleanup.
- Run it from the repo root, not `compose/` (`cd ..`): `python3 compose/tests/mcp-proto.py`. It ends with `done. Everything created was kept.` and five `PASS` lines.
- **Never read or print the token.** It is in `compose/.mcp-proto-state.json` (mode 600, git-ignored). An admin token reaches 116 tools, so it is as powerful as the server key. Tell the human to copy it themselves: `python3 -c 'import json;print(json.load(open("compose/.mcp-proto-state.json"))["token"])' | pbcopy`.
- **Tell the human what is open:** every access token is admitted on the MCP port, a person's ordinary token included (empty `mcp_prefix`). The space's MCP switch is the one control. `guides/mcp.md` section 11 shows how to admit only `mcp:` ids.
- On a server where `docker` needs `sudo`, run the script as `sudo python3 tests/mcp-proto.py` from the folder that holds `docker-compose.yml`. The token file then belongs to root.
- On a server keep MCP on loopback and use an SSH tunnel. `guides/mcp.md` has the connection details and the troubleshooting table.

## Failures: symptom first, then the one cause to check

| Symptom | Cause and action |
|---|---|
| Relay `unhealthy`, log says `unexpected status 403`, Minimal never starts | The machine's public IP is not on the Relay access list. Human fix: add it in the portal, then `docker compose up -d`. Stop and report |
| `Cannot connect to the Docker daemon` (Mac) | Docker Desktop is not running: `open -a Docker`, wait, retry |
| `permission denied ... /var/run/docker.sock` (Linux) | The user is not in the `docker` group: prefix `docker compose` with `sudo` |
| `bind source path does not exist: .../schema/postgres.sql` | The schema is not fetched: run `./fetch-binaries.sh` |
| `schema/postgres.sql does not match the pinned schema` | A stale file is in the way: delete it, run `./fetch-binaries.sh` again |
| `does not match its pin` | The download is not the pinned file. Do not use it. Stop and report |
| `Bind for 127.0.0.1:3045 failed: port is already allocated` | Another process holds the port. Set `MINIMAL_PORT` in `.env`, then `docker compose up -d`. The printed URLs and the ping use the new port |
| `setup.sh`: `.env exists` | Safety stop. Keep the file. Only the human decides to start over |
| `variable is not set. run ./setup.sh first` | `.env` is missing or incomplete: run `./setup.sh` |
| COPY error `bin/linux-.../minimal not found` | The binaries for this CPU are missing: run `./fetch-binaries.sh` |
| `minimal` restarts forever, log says `relation "org" does not exist` | The one-time schema load failed and the volume is half-initialised. Reset needs `docker compose down -v`: ask the human first |
| `traces export: ... dial tcp 127.0.0.1:4317` | Harmless: tracing is on and there is no collector |
| `FileNotFoundError ... .mcp-proto-state.json` | The token was never created, or you are in `compose/`: run the script from the repo root |

## Retrying safely

- Fix the cause, then `docker compose up -d` again. It recreates only what changed and keeps the data. `docker compose down` without `-v` is also safe: it removes containers, not the database.
- The only reset is `docker compose down -v`, then deleting `.env`, `config/`, `license/` and `schema/`, then `setup.sh` again. It destroys the database.

## Discipline (non-negotiable)

- Secrets: the license secret file, `.env`, the server key and the MCP token are never echoed, never put on a command line you show, never in your report, never committed. Report paths, not values.
- Never run `docker compose down -v` or delete `.env` without the human's explicit confirmation in their own words. Deleting `.env` while keeping the volume makes the stored data unreadable.
- Change ports and the bind address through `.env`. Do not edit `docker-compose.yml`.
- Stop and report, do not retry, for the Relay access list, a license or slug mismatch, and a checksum failure. Say exactly what you saw (the log line) and wait.
- Mark anything you did not run as not tested.

## Done report: the shape to hand back

1. Where it runs, the Minimal URL and port, and the MCP URL if you set it up.
2. Each verification check above with its actual output line.
3. What the human still owns: the Relay access entry, the server key (on the clipboard or in `config/minimal.yml`), a backup of `.env`, the SSH tunnel (remote), and copying the MCP token themselves.
