<a href="https://littlebitlabs.com"><img src="assets/littlebit-logo.png" alt="Littlebit Labs" width="120"></a>

# Minimal setup

Your data already lives in a database. [Minimal](https://littlebitlabs.com) turns it into a governed API platform: point it at your tables and you get REST endpoints you didn't have to write, permissions per table and per verb, an audit trail of every call — and an MCP server, so AI agents can work with the same data under the same rules. This repository is the shortest tested path to running it yourself: three containers, five commands, about ten minutes. Every command in it was run before it was written down; the few that weren't are marked **(not tested)**.

## Demo

[![Minimal setup demo](https://img.youtube.com/vi/IcEju2D_gfY/maxresdefault.jpg)](https://youtu.be/IcEju2D_gfY)

Click the image to watch on YouTube.

## Quick start

This is Docker Compose on your own machine — case 2 of the [setup table](#choose-your-setup) below, and the path to start with. You need Docker with Compose v2, `python3` and `openssl`, and a Minimal license. The license is self-service: sign in to the [license portal](https://license.littlebitlabs.com) with Google or GitHub and download your two files from **Downloads** — the license file `minimal-license-<slug>.json` and the secret file `minimal-license-secret-<slug>.json`; the `<slug>` in the names is yours.

![The install in five steps: license, setup.sh, fetch-binaries.sh, docker compose up, ping](docs/architecture/minimal-setup-install-journey.png)

### Before you start: allow your address

The Relay phones the Littlebit license server every time it starts, and the license server answers only addresses on your **Relay access** list. Until yours is listed, the Relay exits with `license server returned unexpected status 403` and nothing becomes ready. So, first:

```bash
curl -4 -s https://checkip.amazonaws.com
```

Add that address in the [license portal](https://license.littlebitlabs.com) under **Relay access**. The machine that runs the Relay is the one that counts — for a remote server, the server's address, not your laptop's. A home connection whose address changes needs this again when it does; a server's fixed address is listed once. The only outbound access the license needs is `relay.license.littlebitlabs.com` on port 443, and the portal's **Refused addresses** box names the address a refused Relay called from.

### The five commands

```bash
git clone https://github.com/littlebitlabs/minimal-setup.git
cd minimal-setup/compose

./setup.sh <slug> /path/to/minimal-license-<slug>.json \
  /path/to/minimal-license-secret-<slug>.json
./fetch-binaries.sh      # Minimal, Relay, schema: each checked against a pinned SHA-256
docker compose up -d --build

curl http://127.0.0.1:3045/minimal/proof/v1/ping      # expect: "message":"pong"
```

That pong is Minimal, running on your machine with a 40-table schema loaded and nothing exposed beyond `127.0.0.1`. To sign in with Minimal Studio — Littlebit's web UI for Minimal, released separately — the server key is:

```bash
grep -m1 server_key config/minimal.yml
```

Rather not type any of this yourself? The whole quick start can be handed to an AI agent: [Let an AI agent set it up](#let-an-ai-agent-set-it-up).

## What just happened

![Minimal setup architecture: three containers on your machine, only Minimal reachable](docs/architecture/minimal-setup-architecture.png)

- **`minimal`** answers the API and the MCP server. It is the only container with published ports, both on loopback.
- **`postgres`** (18, with pgvector and pg_cron) holds the definition store; the first start loads the schema into the empty database, and only into an empty one.
- **`relay`** opens your sealed license and keeps one connection to the license server. Nothing else leaves your machine.
- `setup.sh` generated every password and key fresh, into files git ignores; `fetch-binaries.sh` refuses any download that does not match the SHA-256 pinned in `compose/binary-pins.txt`.

The long form — ports, the server recipes, Studio, troubleshooting — is [guides/compose.md](guides/compose.md).

## Give an AI agent the keys

Minimal's MCP server offers an agent **116 tools** — read and write tables, govern them, build APIs — under exactly the permissions its token carries, with every call recorded. The token does not exist until you create one. From the repo root (the quick start left you in `compose/`):

```bash
cd ..
python3 compose/tests/mcp-proto.py
```

It provisions a sample org and database, mints a 7-day token into `compose/.mcp-proto-state.json` (git-ignored, so a fresh clone does not have it), and proves every tool family against the running stack. Connection details, headers and what the tools can do: [guides/mcp.md](guides/mcp.md).

![One AI agent call: token, space switch, role check, Postgres, with the refusals](docs/architecture/minimal-setup-mcp-call.png)

**Know what is open:** every access token is admitted on the MCP port, a person's ordinary token included, because this setup uses an empty `mcp_prefix`. The space's MCP switch is the one control over who uses it. Keep the port on loopback, or admit only `mcp:` ids ([guides/mcp.md](guides/mcp.md), section 11).

## Let an AI agent set it up

That was an agent *using* your data; the *installing* can be delegated too. Give your agent [minimal-setup-SKILL.md](minimal-setup-SKILL.md): it covers the quick start above, the remote server reached by an SSH tunnel, and the MCP token — what the agent asks you for, what it checks, and what it reports back. It is told never to print your license secret, server key or MCP token, and to stop and ask before anything destructive. **(Not tested: no agent has followed it end to end yet.)**

The skill is also written out in the instruction-file format of 13 coding agents, with a table of where each file goes in your project: [agent-skills/](agent-skills/README.md).

## Choose your setup

The quick start above is case 2. Six other tested ways to run the same stack:

| # | Where it runs | How it runs | How you reach it | Read | Tested |
|---|---|---|---|---|---|
| 1 | Your Mac | Programs, no Docker | localhost | [guides/mac.md](guides/mac.md) | yes |
| 2 | Your Mac | Docker Compose | localhost | [guides/compose.md](guides/compose.md), sections 1 to 5 | yes |
| 3 | A remote server | Programs, no Docker | Public IP, one allowed address | [guides/droplet.md](guides/droplet.md), then [guides/droplet-public-ip.md](guides/droplet-public-ip.md) | yes |
| 4 | A remote server | Programs, no Docker | SSH tunnel | [guides/droplet.md](guides/droplet.md) | yes |
| 5 | A remote server | Docker Compose | SSH tunnel | [guides/compose.md](guides/compose.md), section 4b | yes |
| 6 | A remote server | Docker Compose | Public IP, one allowed address | [guides/compose.md](guides/compose.md), sections 4b and 4c | yes |
| 7 | The Docker setup (2, 5 or 6) | Minimal's MCP server | localhost; on a server, an SSH tunnel | [guides/mcp.md](guides/mcp.md) | yes: on a Mac, and on a server through a tunnel |

A "remote server" is a Linux server you can SSH into. The guides were tested on Ubuntu 24.04 at DigitalOcean, whose servers are called droplets, so they say "droplet". Another Ubuntu 24.04 server should work but was not tested.

## Download the release instead of cloning

Each release is also published as a checksummed tarball on the Littlebit Labs artifacts registry. Set `V` to the version you want; the newest one is listed on the [package page](https://artifacts.littlebitlabs.com/littlebitlabs/-/packages/generic/minimal-setup/latest).

```bash
V=0.3.3
R=https://artifacts.littlebitlabs.com/api/packages/littlebitlabs/generic/minimal-setup/$V
curl -fsSLO $R/minimal-setup-v$V.tar.gz && curl -fsSLO $R/SHA256SUMS
shasum -a 256 -c SHA256SUMS && tar xzf minimal-setup-v$V.tar.gz && cd minimal-setup/compose
```

Then continue with the quick start above from `./setup.sh`. On Linux use `sha256sum -c SHA256SUMS`.

## Known limitations

- Everything speaks plain HTTP. Behind loopback on one machine that is fine; across a network, use the SSH tunnel — and before opening a port to the world, read [guides/compose.md](guides/compose.md) section 4c: Docker publishes ports through its own firewall rules, so `ufw` alone does not restrict them.
- Two copies of this kit on one Docker engine share a project name and database volume: start the second with `docker compose -p <name>` ([guides/compose.md](guides/compose.md) section 1).
- Minimal trusts the user and role headers of any caller that reaches port 3045, so never expose that port beyond trusted callers ([guides/compose.md](guides/compose.md) section 6).
- A trial license from the portal is for evaluation, not for serving production traffic.
- Tested with Minimal `v0.69.2` and Relay `v0.2.4` on a Mac (Apple Silicon) and on Ubuntu 24.04 (x86-64), with Docker and without. Each guide's "Tested environment" section says exactly what was run. Other versions and platforms may differ.
- **(Not tested):** a server reboot, upgrading an existing database on a server, a connection from a second outside address, and the agent setup skill end to end.
- Something broken or unclear? Open a GitHub issue; for security problems, follow [SECURITY.md](SECURITY.md).

## What is in this repo

| Path | What it is |
|---|---|
| `compose/` | The Docker setup: `setup.sh`, `fetch-binaries.sh`, `docker-compose.yml`, the config templates, and `tests/` with the MCP test script and its samples |
| `guides/` | The five guides, one per way of running the stack; [Choose your setup](#choose-your-setup) says which to read |
| `minimal-setup-SKILL.md` | Instructions for an AI agent that sets it up for you |
| `agent-skills/` | The same skill in the file format of 13 coding agents, with a README saying where each file goes. Generated from the skill: do not edit by hand |
| `local/` | Scripts for the Mac setup without Docker ([guides/mac.md](guides/mac.md)) |
| `droplet/` | Scripts and service files for the server setup without Docker ([guides/droplet.md](guides/droplet.md)) |
| `assets/` | The Littlebit Labs logo shown at the top of this page. It is a trademark: [NOTICE.md](NOTICE.md) says this repo gives no rights to it |
| `CHANGELOG.md` | What changed in each release |
| `NOTICE.md`, `SECURITY.md` | The terms that apply and what this repo does not license; how to report a security problem |

## What is not in this repo

- The Minimal and Relay binaries and the database schema. `compose/fetch-binaries.sh` downloads them from the public Littlebit artifacts registry and refuses anything that does not match `compose/binary-pins.txt`. The non-Docker guides use the portal downloads.
- Your license files. Keep the secret file out of git. `.gitignore` already ignores the generated configs, `.env` and state files.

## From our blog

- [Run Minimal yourself: three containers, five commands](https://littlebitlabs.github.io/agents-vs-databases/posts/minimal-setup-quick-start/)
- [Deploy Minimal, add sign-in, build a backend](https://littlebitlabs.github.io/agents-vs-databases/posts/deploy-minimal-add-sign-in-build-a-backend/)
- [All posts: Agents vs Databases](https://littlebitlabs.github.io/agents-vs-databases/)

## License

There is no open-source license in this repository. Your use of Minimal, the license relay and the files here is governed by your Minimal license agreement with Littlebit Labs, the [Terms of Service](https://littlebitlabs.com/company/terms), the [Privacy Policy](https://littlebitlabs.com/company/privacy) and the [Consent Notice](https://littlebitlabs.com/company/consent-notice). You get your license files from the [license portal](https://license.littlebitlabs.com). [NOTICE.md](NOTICE.md) lists what this repo does not license and the third-party software it pulls in.
