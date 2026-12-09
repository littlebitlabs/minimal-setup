# MCP on the compose stack: connect, test and use it

One script and two headers stand between your running stack and an AI agent that can list your tables, read exactly the rows its role allows, and build APIs: **116 tools**, governed like any other caller, every call recorded. This guide creates the access token, proves the connection with two `curl` commands, and then walks what the tools can do — data, governance, sample code modules, and the Custom API definitions that run them. This is **case 7 of 7** in the [setup table](../README.md#choose-your-setup); it needs a running Docker setup (case 2, 5 or 6).

MCP (Model Context Protocol) lets an AI agent use Minimal's tools: read and write tables, build Custom APIs, manage modules. It needs an access token. It needs no model key: the key belongs to the AI client.

![One AI agent call: token, space switch, role check, Postgres, with the refusals](../docs/architecture/minimal-setup-mcp-call.png)

## 1. Connection details

**First, create the token (once).** It does not exist until the test script has run. The script creates an org, a project, a space and a 7-day MCP token, and saves them in `compose/.mcp-proto-state.json`. That file is git-ignored, so a fresh clone does not have it. Run it from the repo root with the stack up (the quick start leaves you in `compose/`: `cd ..` first):

```bash
python3 compose/tests/mcp-proto.py
```

Without it the commands below fail: `FileNotFoundError` on the state file, and `401` on every MCP call. What the script keeps is in section 4.

Then run this and it prints everything below for your stack, without ever printing the token:

```bash
python3 compose/tests/mcp-proto.py info
```

| What | Value on the test Mac stack |
|---|---|
| **MCP URL** | `http://127.0.0.1:3046/minimal/mcp/rpc/v1` (POST, JSON-RPC, protocol revision `2026-07-28`) |
| **Health URL** | `http://127.0.0.1:3046/minimal/mcp/ops/v1/health` (GET, needs no credential) |
| **Port** | host port `3046` (`MCP_PORT` in `compose/.env`); inside the container it is always 3046 |
| **Reachable from** | `127.0.0.1` only (`MCP_BIND=127.0.0.1`), so only programs on this Mac |
| **Minimal API (Studio's Server URL)** | `http://127.0.0.1:3045` (`MINIMAL_PORT` in `compose/.env`; the test Mac stack used `13045`) |
| **Header on every MCP call** | `LB-Access-Token: <token>` |
| **Optional header** | `X-Session-Id: <session id>`, from `start_ai_session`. Without it a call runs under your standing session (section 3) |
| **Token** | an MCP access token, 7 days. Test token: id `<token-id>`, expires 2026-11-08 |
| **Identity and roles** | `mcp:mcp-proto-test`, role `admin` |
| **Workspace** | org `<org-id>` (MCP Test Org), project `<project-id>` (MCP Test Project), space `<space-id>` (dev) |
| **Test session** | `<session-id>` |

**Where the secret is.** The token is in `compose/.mcp-proto-state.json` (mode 600, git-ignored). Copy it to the clipboard without printing it (run from the repo root):

```bash
python3 -c 'import json;print(json.load(open("compose/.mcp-proto-state.json"))["token"])' |
  pbcopy
```

**Try it:**

```bash
curl http://127.0.0.1:3046/minimal/mcp/ops/v1/health

curl -X POST http://127.0.0.1:3046/minimal/mcp/rpc/v1 \
  -H "LB-Access-Token: $(python3 -c \
       'import json;print(json.load(open("compose/.mcp-proto-state.json"))["token"])')" \
  -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

- The first answers `{"listener":"mcp","status":"ok"}`. The second lists **116 tools** (Minimal `0.69.2`).
- There are no `#` comments in these blocks on purpose: interactive zsh does not treat `#` as a comment, so a pasted comment becomes curl arguments and fails with `URL rejected`.

- **Another MCP client** takes the same URL and the token header; the session header is optional. `claude mcp add --transport http minimal-local http://127.0.0.1:3046/minimal/mcp/rpc/v1 --header "LB-Access-Token: <token>" --header "X-Session-Id: <session id>"` is the form the pitstop project prints **(not tested: adding a server changes that client's configuration)**.
- **On a server** (the droplet) the MCP port is loopback only. Open a tunnel and use the local end: `ssh -N -L 13046:127.0.0.1:3046 deploy@DROPLET_IP`, then `http://127.0.0.1:13046/minimal/mcp/rpc/v1`. Tested through the tunnel on 2026-12-03.
- **Studio's AI Assistant:** on 2026-11-01 a Studio session named `Minimal Studio` was opened with this token, so Studio had been given it. The Studio settings screen was not observed, so which fields it has is not documented here (section 9).

## 2. How MCP is switched on

- **In the config** (`compose/templates/minimal.yml.tpl`): `mcp.enabled: true`, `mcp.service.host: "0.0.0.0"` (inside the container), `port: "3046"`. The vendor sample has `enabled: false`.
- **In compose:** `${MCP_BIND:-127.0.0.1}:${MCP_PORT:-3046}:3046`. It has its own bind variable, so setting `MINIMAL_BIND=0.0.0.0` to open Minimal does **not** open MCP. `setup.sh` writes both into `.env`, and prints the MCP URL when it finishes. Choose other values with `MCP_PORT=13046 ./setup.sh ...`.
- **Per space:** MCP must also be switched on for each space: `PATCH /minimal/system/api/v1/space/mcp` with `{"space_id", "org_id", "project_id", "enabled": true}`. The test script does this.
- **An older stack** (built before 2026-11-01): copy the new `docker-compose.yml`; `cp -p config/minimal.yml config/minimal.yml.bak`; set `enabled: true` and `host: "0.0.0.0"` in the `mcp:` block; append `MCP_BIND=127.0.0.1` and `MCP_PORT=3046` to `.env`; then `docker compose up -d --force-recreate minimal` (Minimal restarts for a few seconds, the database is untouched). Done on the Mac stack and the droplet stack.
- **Check:** the health URL answers `200`, and the MCP URL without a token answers `401 this endpoint requires an access token: send LB-Access-Token`.

## 3. Get a token and a session

The test script does these calls. Admin calls go to the Minimal API (`3045`, or your `MINIMAL_PORT`) with `X-Server-Key: <server key>`, `X-User-Id`, `X-User-Roles: admin`, and the `X-Org-Id`, `X-Project-Id`, `X-Space-Id` that apply:

| Step | Call | Who | Result |
|---|---|---|---|
| Org | `POST /minimal/system/api/v1/org` | `sys:provisioner-01` | 201 |
| Project (with a database) | `POST .../project`, a `database` entry for `postgres:5432/mcpsampledb` | `usr001` | 201. Indexing starts by itself; asking again returns `409 already in progress` |
| Space | `POST .../space` (a JSON array) | `usr001` | 201 |
| MCP switch | `PATCH .../space/mcp` | `sys:provisioner-01` | 200 |
| Token | `POST .../access/token` with `token_type: "mcp"`, `expires_in_days: 7` | `mcp:mcp-proto-test` | 201, the token is in `access_token` |

Then on the MCP URL:

| Step | Call | Result |
|---|---|---|
| Handshake | `initialize` | 200, the server's instructions |
| Tools | `tools/list` | 200, **116 tools** |
| Session | `tools/call` `start_ai_session` with `{name, context}` | 200, a `session_id` |

On `0.69.2` a tool call without `X-Session-Id` still runs, under your **standing session**: your most recently updated active session in the project, or a new one named `standing session`. The result names it in `_meta`, as `io.littlebit/session_id`. `start_ai_session` and `help` never join one. (`0.62.13` refused such a call.)

## 4. Run the test script

From the repo root, with the stack up and MCP on. The script works with the Docker setup only. On a server where `docker` needs `sudo`, run it with `sudo` from the folder that holds `docker-compose.yml` (`sudo python3 tests/mcp-proto.py`). The state file then belongs to root, so read it with `sudo`.

```bash
python3 compose/tests/mcp-proto.py                 # the whole sequence
python3 compose/tests/mcp-proto.py info            # print the connection details (section 1)
python3 compose/tests/mcp-proto.py more            # only the extra sample tables (section 7)
python3 compose/tests/mcp-proto.py modules        # Lua and Starlark modules only (section 8)
python3 compose/tests/mcp-proto.py definitions    # the definitions that run them (section 8)
```

- **It keeps everything it creates. There is no cleanup, on purpose.** Re-running reuses what exists. A full run adds one more test person to `employees`.
- **A full run ends with** `done. Everything created was kept.` and five `PASS` lines. It was run end to end on 2026-11-01: exit code 0.
- It reads the server key from `config/minimal.yml` and uses it only to call the API. It never prints the key, the token or the sample database password. They are in the state file.
- It is for a local stack: it creates the sample database with `docker compose exec`.

## 5. What the tools did (test run)

| Step | Tool | Result |
|---|---|---|
| Read | `ping`, `meta_list_databases` (`pg` / `mcpsampledb`), `meta_list_tables`, `meta_describe_table`, `get_index_progress` | all 200 |
| Governance | `create_permission_template`, `assign_table_permission`, `set_table_lock_mask` | 200 |
| Read rows | `auto_read_rows`, all rows, then `query: {"department": "eq.Sales"}` | 5 rows; 2 rows for Sales |
| Write | `auto_insert_rows` | `rows_affected: 1`, confirmed with `psql` |
| Feature | `create_features` with `{name, description, email}` | 200, feature `<feature-id>`; `list_all_features` and the `feature` table show it |
| Sessions | `list_ai_sessions` | the session, `active`, token counts 0 (no model involved) |

## 6. Rules the server enforces (found from its own errors)

- **A new table is locked.** `auto_read_rows` answers `403 insufficient permissions for this operation on this table, got [admin]` even after a permission template is assigned. `get_table_lock_status` shows `mcp_locked_ops: create,read,update,delete` and table-level locks on create, update and delete. `set_table_lock_mask` (one table) or `bulk_set_table_lock_mask` (many) unlocks verbs one at a time. The script unlocks MCP read, create and update, plus table-level create. **Delete stays locked.**
- `auto_read_rows` needs `page_size` and `page_number`.
- `auto_insert_rows` needs the `id`, even for a `serial` column.
- `db_type` is `postgres` for the governance tools and `type` is `pg` for the read tools.
- The server accepted the ULID-style ids the script generates for the org, project and space.

## 7. Sample data

`compose/tests/sample-data.sql` adds five related tables to `mcpsampledb` (all values made up). `python3 compose/tests/mcp-proto.py more` loads it, indexes the tables (`index_project_tables`, polled with `get_index_progress`), assigns the `mcp-admin-crud` template (`bulk_assign_table_permission`) and unlocks them like `employees` (`bulk_set_table_lock_mask`). Safe to run again.

| Table | Rows | Holds |
|---|---|---|
| `employees` | 6 | name, department, salary (made by the first run; each re-run of the test script adds one) |
| `departments` | 4 | Engineering, Sales, Support, Finance, with a city |
| `customers` | 8 | name, email, city, country, tier (`bronze`, `silver`, `gold`), signup date |
| `products` | 8 | SKU, name, category, price, stock |
| `orders` | 10 | customer, date, status (`placed`, `shipped`, `delivered`, `cancelled`), total (computed from the items) |
| `order_items` | 16 | order, product, quantity, unit price |

Reference answers from the database, for checking an AI chat: gold customers are Acme Retail and Delta Logistics; orders by status are cancelled 1, delivered 4, placed 3, shipped 2; delivered orders total 1667.60; the product sold most is the Wireless mouse (18 units); the biggest order is order 5 by Delta Logistics at 1494.00.

## 8. Lua and Starlark modules, and running them

**Modules** are reusable code that a Custom API definition's logic step calls. They live in the space. `python3 compose/tests/mcp-proto.py modules` creates the four files in `compose/tests/modules/` with `create_lua_module` and `create_lark_module` (Starlark is called `lark` in the tool names):

| Module | Language | Does |
|---|---|---|
| `order_pricing` | Lua | tier discount (gold 10%, silver 5%), line total rounded to cents, order subtotal, discount and total |
| `text_utils` | Lua | `slugify`, `title_case`, `truncate` |
| `order_stats` | Starlark | orders by status, revenue for chosen statuses, top customers by spend |
| `customer_tiers` | Starlark | the tier a spend earns (gold from 1000, silver from 250), a label, whether an upgrade is due |

- All four creates answered 200; `get_lua_module` and `get_lark_module` return the source byte for byte (`module_code`); the lists show two of each.
- The checker refuses broken code: `function (` as Lua and `def broken(:` as Starlark were refused with `406` and the parser's message, and a `get` afterwards answered `404`: a refused module creates nothing.
- Re-running keeps a module whose file did not change, and replaces one whose file changed with `update_*_module`. The old version stays readable in `get_*_module_history`.

**Running them.** `python3 compose/tests/mcp-proto.py definitions` creates four Custom API definitions from `compose/tests/definitions/` with `create_definition` (or `update_definition` when one exists) and calls them with `call_api`. All five calls passed against answers worked out by hand:

| Definition (POST, version `1.0`) | Step | Uses | Answer for the test input |
|---|---|---|---|
| `mcp-test/order-total` | Lua | `require("order_pricing")` | gold, 2 x 249 + 2 x 89: subtotal 676, discount 67.6, total 608.4 |
| `mcp-test/label` | Lua | `require("text_utils")` | slug `noise-cancelling-headset-for-blue-harbor-co`, title case, short `noise-can...` |
| `mcp-test/tier` | Starlark | `load("customer_tiers", ...)` | Acme Retail 1494 is gold, no upgrade; Blue Harbor Co 300 is silver, upgrade due |
| `mcp-test/stats` | Starlark | `load("order_stats", ...)` on the 10 orders read through MCP | by status 1/4/3/2; revenue 3819.6; top customers 4 (2239), 1 (795), 6 (658) |

**The format rules**
- **Both a Lua and a Starlark step must define `min_main()`**, which takes no arguments and returns a table (Lua) or dict (Starlark). `input` is a global. Writing `result = {...}`, as the older Studio template and prompt say, fails at the first call with `424 script step defines no min_main function`. The definition is still created, so the mistake shows only at call time.
- `require("<module>")` (Lua) and `load("<module>", "function", ...)` (Starlark) read from the module store.
- The YAML needs `identifiers` (the credential's own org, project, feature, space and user id), `permission: [ admin ]`, `database` (mandatory; it carries the password, so the session turns holding it are sealed), `http` (`uri`, `method`, `version`, `input_type: json`), `logic`, `config`, and an `mcp` block (`enabled: true`, `mcp_roles`, `requires_approval: false`) so that agents may call it.
- **The stored path gets a prefix** (`mcp/mpr/` here: the org abbreviation, then the project abbreviation). `call_api` needs that `final_url`; without it you get `417 definition not found`.
- JSON numbers reach Starlark as floats, and a returned tuple comes back as a string (`"(4.0, 2239.0)"`). Return dicts and `int()` the ids.

## 9. The AI chat in Studio (needs a model key)

A model key is not a Minimal setting: the vendor config has no model or API-key field, and Minimal's own AI routes only keep sessions, turns and personas. The AI client holds the key and talks to the model. **Type the key into the client yourself. Never put it in chat, in a file in this repo, or in `.env`.**

1. Sign in to Studio (Admin tab): Server URL `http://127.0.0.1:3045` (your `MINIMAL_PORT`), the server key, User ID `sys:provisioner-01`, roles `admin`. Without a user id the Organizations page says `missing required header`.
2. Pick the org, project and space from section 1 (type each id, press Go).
3. Open the AI Assistant, enter your model key, and give it the MCP URL and token from section 1 where its settings ask for them.
4. Ask something the sample data can answer, and compare with the reference answers in section 7.

**What happened on 2026-11-01 (a chat run in Studio, then the stack checked):** the AI tables grew from the baseline taken before the chat: sessions 1 to 5, conversation turns 78 to 339, audit rows 3322 to 4234. One new session was opened by the MCP token (`Minimal Studio`) and three by `sys:provisioner-01`. The chat created six Custom API definitions. Each was called read-only: `employees/dept-roster` and `employees/summary` work; **four fail** (`customers/order-profile`, `customers/top-spenders`, `orders/fulfillment-report`, `products/revenue-rank`) with `424 script step defines no min_main function`, because the assistant followed Studio's older "assign `result`" rule. Studio's Starlark template and system prompt (`formDefaults.ts`, `systemPrompt.ts` in the forge repo) need the `min_main()` form. Those definitions were left as they are.

## 10. What is in the Mac stack now (nothing was deleted)

Sign in to Studio as `sys:provisioner-01` and these appear under Organizations:
- org `MCP Test Org` (abbreviation `mcp`), project `MCP Test Project` (`mpr`), space `dev`, MCP on for the space
- permission template `mcp-admin-crud`; feature `MCP Test Feature`
- Lua modules `order_pricing`, `text_utils`; Starlark modules `order_stats`, `customer_tiers`
- definitions `mcp-test/order-total` (`<definition-id>`), `mcp-test/label` (`<definition-id>`), `mcp-test/tier` (`<definition-id>`), `mcp-test/stats` (`<definition-id>`), plus the six the AI chat made
- the MCP token `mcp-proto-test` (expires 2026-11-08) and the AI sessions
- the sample database `mcpsampledb` (role `mcpsample`) with the six tables above

## 11. Things to know

- **The MCP port is loopback only by default.** Its health route needs no credential, so do not publish it to the internet. If you must, set `MCP_BIND` and add a firewall rule for 3046 like the one for 3045 in `guides/compose.md` section 4c: Docker bypasses `ufw` **(not tested for 3046)**.
- **A user id needs no `mcp:` prefix.** `setup.sh` writes `mcp_prefix: ""` and `allow_no_prefix: true` under `agent_identity`; both are needed, because Minimal does not start with an empty prefix alone. **Know what this opens:** every access token gets into the MCP port, a person's ordinary token included, and the space's MCP switch is the one control over who uses it. To admit only `mcp:` ids, set `mcp_prefix: "mcp:"` and `allow_no_prefix: false` in `config/minimal.yml`, then `docker compose up -d --force-recreate minimal`. A stack set up earlier keeps its old `config/minimal.yml`: edit it there to drop the prefix. Tested on 2026-12-03 with Minimal `0.69.2`.
- **The token is a password.** It lasts 7 days. Anyone who has it and can reach the port can use the tools the role allows. Mint a short one for a client and keep the state file private.
- **Plain HTTP.** Fine on loopback; across a network, tunnel it.
- **A model key never goes into Minimal.** See section 9.
- **Delete is locked** on the sample tables, and the test script has no cleanup.

## 12. Troubleshooting

These are the server's own rules, discovered by breaking them; the error texts are quoted exactly as the server answers.

| Symptom | Cause | Fix |
|---|---|---|
| The health URL does not answer | MCP is off in the config, or 3046 is not published | Check `mcp.enabled: true` in `config/minimal.yml` and `docker compose ps` for `127.0.0.1:3046->3046` (section 2) |
| `401 this endpoint requires an access token: send LB-Access-Token` | No token, or it expired | Send the header; mint a new token (the script does when the state file has none) |
| `FileNotFoundError: ... .mcp-proto-state.json` | The token was never created (the file is git-ignored, a fresh clone has none), or you are in `compose/` and the path doubles up | From the repo root: `python3 compose/tests/mcp-proto.py` (section 1) |
| `403 this access token's owner is not an MCP identity` | `config/minimal.yml` still has `mcp_prefix: "mcp:"`, and the token's user id lacks it | See section 11 |
| Every call is refused with a recording failure naming `404` | The `X-Session-Id` you configured is a deleted session, or not yours | Remove the header |
| `403 insufficient permissions … got [admin]` on a table | A new table is locked | Section 6: assign a template and unlock the verbs |
| `missing properties: ["page_size"]` | `auto_read_rows` needs both paging fields | Add `page_size` |
| `417 missing required fields: [id]` | The Auto API wants the key even for a `serial` column | Send `id` |
| `409 project indexing is already in progress` | Indexing starts by itself after a project is created | Wait; `get_index_progress` says when it is done |
| Studio Organizations says `missing required header` | Signed in without a user id | Sign in again with `sys:provisioner-01` |
| `417 definition not found` from `call_api` | The path has no project prefix | Use the `final_url` from `create_definition` (`mcp/mpr/...`) |
| `424 script step defines no min_main function` | A Lua or Starlark step has no `min_main()` | Section 8: define it and return a table or dict; `update_definition` |
| `406 … syntax error` when creating a module | The checker parsed or compiled the source and refused it | Fix the source; nothing was stored |
| A Starlark answer shows `"(4.0, 2239.0)"` | Tuples come back as strings, JSON numbers are floats | Return dicts, use `int()` for ids |
| Connection refused from another machine | MCP is bound to loopback | Tunnel it (section 1), or set `MCP_BIND` with a firewall rule |

## 13. Not tested

- Adding this server to another MCP client's configuration (`claude mcp add ...`), and Studio's exact MCP settings screen (you entered them yourself).
- Publishing the MCP port beyond loopback.
- Deleting anything.

## Tested environment

**Tested on:** the Docker setup on a Mac (case 2 of [guides/compose.md](compose.md); Minimal on port 13045, MCP on 3046).
**Versions:** Minimal `v0.62.13-2-g2b26815`, Relay `v0.2.3`, Postgres 18.
**Last tested:** 2026-11-01. Every command below was run on that Mac; anything that was not run is marked **(not tested)**.
**Since then, on 2026-12-03:** the test script and the token prefix settings were run with Minimal `v0.69.2` and Relay `v0.2.4`, which offer 116 tools. On a fresh Ubuntu 24.04.5 x86-64 server the test script passed, and MCP through an SSH tunnel did `initialize`, tools, a session, a read, an insert and `call_api`.
