# Changelog

Keep a Changelog format (https://keepachangelog.com).

## [0.3.3] - 2026-12-09
### Fixed
- `compose/fetch-binaries.sh` kept an old `minimal` or `relay` binary after a pin change, so a Minimal older than the pin could stay and refuse the new config. Each binary now records its pin in a `.pin` file, and a change re-fetches it. A `schema/postgres.sql` from an older release still stops the script: delete it to fetch the pinned one.
- `compose/setup.sh` failed with "not found" when the licence paths were relative and the script ran from another folder. It now resolves them first.
- `local/start.sh` started Relay and Minimal with an empty `LICENSE_SECRET` when the secret file could not be read. It now stops.
### Changed
- The guides warn that Minimal trusts the user and role headers of any caller that reaches port 3045, and that two copies of the kit on one Docker engine need their own project name (`docker compose -p <name>`).
- The guides list the defaults to tighten before sharing a stack (token expiry, CORS, debug settings, who can open the `minimal` database) and warn that `local/stop.sh` stops whatever holds ports 3045 and 3099, which with Docker is Docker Desktop.
- Smaller guide fixes: the Minimal API port in the MCP guide, the Compose error text, the `employees` row count, the tool count, the droplet guide link in the Mac guide, and the licence end date (see your licence in the portal).

## [0.3.2] - 2026-12-07
### Added
- Three architecture diagrams: the whole picture, the install in five steps and one AI agent call. They are in the README, `guides/compose.md` and `guides/mcp.md`.
### Changed
- The guides without Docker (`guides/mac.md`, `guides/droplet.md`) and `local/*.sh` use Minimal `0.69.2`, Relay `0.2.4` and the `0.69.2` schema, downloaded from the artifacts registry into `downloads/`. On a Mac, sections 3 and 5 to 7 of the Mac guide were run as written; of the server guide, section 3 was run and its server commands were not.
- The README and the setup skill say that every access token is admitted on the MCP port.
- The MCP guide and the setup skill say how to run the test script on a server where Docker needs `sudo`.
- "Tested" notes now include the Ubuntu 24.04 server runs and MCP through an SSH tunnel.
### Fixed
- **`guides/compose.md` section 4b copied all of root's `authorized_keys` to the `deploy` user.** It now sends only your own public key. If you followed the old step, check `/home/deploy/.ssh/authorized_keys` on your server and remove keys that should not be there.
- `guides/mcp.md` and the test script said a tool call without `X-Session-Id` is refused. On `0.69.2` it runs under your standing session.
- The database check block in `guides/mac.md` section 5 failed in zsh, the default Mac shell.
- `local/stop.sh` stopped Relay at the same time as Minimal, so Minimal could not report its usage. It now waits for Minimal to exit first.

## [0.3.0] - 2026-12-03
### Added
- "Demo" section in the README: a clickable video thumbnail linking to https://youtu.be/IcEju2D_gfY.
- The Littlebit Labs logo at the top of the README.
### Changed
- `compose/binary-pins.txt` pins Minimal `0.69.2`, Relay `0.2.4` and the `0.69.2` schema (were `0.62.13-2-g2b26815`, `0.2.3` and `0.62.13`).
- **User ids no longer need the `mcp:` prefix.** The config template sets `agent_identity.mcp_prefix: ""` and `allow_no_prefix: true`. Every access token is now admitted on the MCP port, a person's ordinary token included, and the space's MCP switch is the control. Existing installs keep their own config.
- `compose/tests/mcp-proto.py` gives its test project `schema_write_roles`, which `0.69.2` needs for the definitions stage.
- The README, the MCP guide and the setup skill say 116 tools.
- **Existing installs need more than the new pins.** Minimal runs no migrations at start, so the database needs the upgrade SQL for `v0.63.1`, `v0.64.1`, `v0.65.1` and `v0.67.1`, in `minimal-schema-v0.69.2-upgrade.zip` (registry package `minimal-schema` `0.69.2`). The compose guide, section 5, has the steps. Creating or editing a definition that uses the project's database login now also needs the project's `schema_write_roles`.
- Tested on a Mac: linux-arm64 (fresh install, upgrade with data, MCP test script) and linux-amd64 under emulation (fresh install, MCP test script). Not run on a Linux server.
### Fixed
- The compose guide's upgrade step also deletes `schema/postgres.sql`, without which `fetch-binaries.sh` stops.

## [0.2.2] - 2026-11-03
### Changed
- The repository no longer carries an open-source license. Use is governed by your Minimal license agreement with Littlebit Labs, the Terms of Service, the Privacy Policy and the Consent Notice, as for Pitstop. The README's License section and `NOTICE.md` say so, and `NOTICE.md` lists the third-party software. Releases 0.1.0 to 0.2.1 were published with the MIT License text; this release removes it.
### Removed
- The `LICENSE` file.

## [0.2.1] - 2026-11-03
Published on GitHub and the artifacts registry.
### Added
- `agent-skills/`: the setup skill in the instruction-file format of 13 coding agents (the README in that folder lists them), one visible file each, with a README that says where each file goes in your project and a `SHA256SUMS`. The files are generated from `minimal-setup-SKILL.md` and are not tested against the agents.

## [0.2.0] - 2026-11-03
Published on GitHub and the artifacts registry.
### Changed
- The five guides moved into `guides/` and lost their `GUIDE-` prefix: `GUIDE-compose.md` is now `guides/compose.md`, and likewise `mac`, `mcp`, `droplet` and `droplet-public-ip`. The agent skill moved from `docs/` to the repository root as `minimal-setup-SKILL.md`. Update any link you saved to the old paths.
- The README has a "What is in this repo" table that says what each top-level path is for.
### Removed
- The twelve screenshots of Minimal Studio, and the images that showed them in the README and the guides. Studio is released separately and its interface is still changing. The first-use steps in `guides/mac.md` name the buttons and fields instead.

## [0.1.4] - 2026-11-03
Published on GitHub and the artifacts registry.
### Changed
- The README opens with what Minimal is and why you would want it, then the quick start; the case table moved below it as "Choose your setup", and a "What just happened" section, a "Give an AI agent the keys" (MCP) section and "Known limitations" were added. "Let an AI agent set it up" now sits beside the MCP section and is also linked right under the quick start.
- Each guide opens with its outcome and which case it is; the tested-on, versions and last-tested lines moved, unchanged, into a "Tested environment" section at the end; each troubleshooting table has a one-line introduction.
- The license is described as self-service: sign in to the license portal with Google or GitHub and download both files. Minimal Studio is described as released separately.
- Every command in a code block now fits in 96 characters, wrapped at shell-safe points, so nothing scrolls sideways on GitHub. Commands and tested results are unchanged.
- `docs/minimal-setup-SKILL.md` gained a short preface for the person handing it to an agent.

## [0.1.3] - 2026-11-01
Published on GitHub only.
### Added
- `docs/minimal-setup-SKILL.md` and a README section "Let an AI agent set it up": a skill file an AI agent can follow to install the Docker setup on a Mac or on a remote server reached by an SSH tunnel, and to create the MCP token. It lists what the agent asks for, the checks it runs, a failures table and the rules for secrets. No agent has followed it end to end yet.
### Fixed
- The MCP token step was missing from the README and from the start of `GUIDE-mcp.md`: on a fresh clone the token file does not exist until `python3 compose/tests/mcp-proto.py` has run once from the repo root. Both now say so, and the guide has a troubleshooting row for the `FileNotFoundError`.
- The "Try it" commands in `GUIDE-mcp.md` no longer carry trailing `#` comments, which interactive zsh passes to curl as arguments.

## [0.1.2] - 2026-11-01
Published on GitHub only.
### Added
- "Before you start: allow your address" in the README: the machine that runs the Relay must be on your **Relay access** list in the license portal, with the command that shows the address and the `403` symptom. The quick start and the "What you need" list of each guide point to it.
### Changed
- The guides' notes on the Relay access list no longer say it "worked with nothing added": that held only for addresses that were already listed.

## [0.1.1] - 2026-11-01
Published on GitHub only; the artifacts registry goes from 0.1.0 to 0.2.2.
### Added
- "Choose your setup" table in the README: seven cases (Mac or remote server, programs or Docker, localhost, SSH tunnel or public IP, and MCP), each with the guide and section to read. Every guide says which case it is.
- "Download the release" section in the README.
### Changed
- The guides state what they were tested on, the versions and the last test date in one consistent block, and name the remote-server sections `4b` (SSH tunnel) and `4c` (public IP) of `GUIDE-compose.md` as cases 5 and 6.
- A `.gitattributes` file so GitHub's language bar reads the config templates as YAML and does not count the tests and samples.
### Removed
- Notes about one test server's state from the two binary server guides.

## [0.1.0] - 2026-11-01
### Added
- Docker Compose setup for Minimal, Relay and Postgres 18 (pgvector, pg_cron), with `setup.sh`, `fetch-binaries.sh` and pinned checksums.
- Guides for a Mac, a server reached through an SSH tunnel, and a server reached by its public IP with an IP allow-list.
- MCP guide and test script: connection details, token, tools, governed reads and writes, sample data, Lua and Starlark modules and Custom API definitions that run them.
- Scripts for running the three programs without Docker on a Mac and on a server.
