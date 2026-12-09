#!/usr/bin/env python3
"""MCP protocol test for a local compose stack (needs no model key).

  python3 compose/tests/mcp-proto.py            run from the repo root; the stack must be up with MCP on
  python3 compose/tests/mcp-proto.py more       only load compose/tests/sample-data.sql and open its tables to MCP
  python3 compose/tests/mcp-proto.py modules    only create the Lua and Starlark modules in compose/tests/modules
  python3 compose/tests/mcp-proto.py definitions  only run the modules through Custom API definitions (compose/tests/definitions)
  python3 compose/tests/mcp-proto.py info       print the MCP URL, port, headers and ids (never the token)

It creates test objects and KEEPS them (there is no cleanup on purpose): a sample database `mcpsampledb`
with a role and a table, an org, a project, a space, an MCP token, an AI session and a permission template.
It then talks to the MCP listener the way an AI agent would: initialize, tools/list, start_ai_session,
read, filter, insert. Secrets (the server key is read from config/minimal.yml, the token and the sample
database password) never go to the screen; they live in compose/.mcp-proto-state.json, mode 600.
Re-running it reuses what it created. Local stack only: it uses `docker compose exec` for the sample database.
"""
import json, os, re, secrets, subprocess, sys, time, urllib.error, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
COMPOSE = os.path.dirname(HERE)
STATE = os.environ.get("MCP_PROTO_STATE", os.path.join(COMPOSE, ".mcp-proto-state.json"))
B32 = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
SCHEMA = {"type": "pg", "schema": "mcpsampledb", "table": "employees"}


def env_port(name, default):
    try:
        m = re.search(rf"^{name}=(\d+)\s*$", open(os.path.join(COMPOSE, ".env")).read(), re.M)
        return m.group(1) if m else default
    except OSError:
        return default


API = f"http://127.0.0.1:{env_port('MINIMAL_PORT', '3045')}"
MCP = f"http://127.0.0.1:{env_port('MCP_PORT', '3046')}"


def ulid():
    return "01" + "".join(secrets.choice(B32) for _ in range(24))


def load():
    return json.load(open(STATE)) if os.path.exists(STATE) else {}


def save(st):
    fd = os.open(STATE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(st, f, indent=1)


def server_key():
    return re.search(r'server_key:\s*"([^"]+)"', open(os.path.join(COMPOSE, "config/minimal.yml")).read()).group(1)


def http(method, url, headers, body=None):
    req = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(), method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def core(method, path, body, user, ctx=None, roles="admin"):
    h = {"Content-Type": "application/json", "X-Server-Key": server_key(), "X-User-Id": user, "X-User-Roles": roles, **(ctx or {})}
    return http(method, API + path, h, body)


def rpc(st, method, params=None, rid=1, session=True):
    h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream", "LB-Access-Token": st["token"]}
    if session and st.get("session_id"):
        h["X-Session-Id"] = st["session_id"]
    body = {"jsonrpc": "2.0", "id": rid, "method": method, **({} if params is None else {"params": params})}
    return http("POST", MCP + "/minimal/mcp/rpc/v1", h, body)


def tool(st, name, args):
    return rpc(st, "tools/call", {"name": name, "arguments": args}, 2)


def text_of(text):
    try:
        r = json.loads(text)["result"]
        return ("ERROR " if r.get("isError") else "") + r["content"][0]["text"]
    except Exception:
        return text


def say(label, code, text, n=300):
    print(f"{label}: HTTP {code}  {text[:n].replace(chr(10), ' ')}")


def ok(code):
    return code // 100 == 2


def sample_db(st):
    if st.get("sample_db_pw"):
        return
    pw = secrets.token_hex(12)
    psql = lambda db, sql: subprocess.run(
        ["docker", "compose", "exec", "-T", "postgres", "psql", "-v", "ON_ERROR_STOP=1", "-q", "-U", "postgres", "-d", db],
        input=sql, text=True, cwd=COMPOSE, capture_output=True)
    r = psql("postgres", f"CREATE ROLE mcpsample LOGIN PASSWORD '{pw}'; CREATE DATABASE mcpsampledb OWNER mcpsample;")
    assert r.returncode == 0, r.stderr
    r = psql("mcpsampledb", """
CREATE TABLE public.employees (id serial PRIMARY KEY, name text NOT NULL, department text NOT NULL, salary integer NOT NULL);
INSERT INTO public.employees (name, department, salary) VALUES
 ('Asha Rao','Engineering',120000),('Ben Carter','Engineering',110000),('Chen Li','Sales',90000),
 ('Dina Park','Sales',95000),('Eli Moss','Support',70000);
ALTER TABLE public.employees OWNER TO mcpsample;""")
    assert r.returncode == 0, r.stderr
    st["sample_db_pw"] = pw
    save(st)
    print("sample database: role mcpsample, database mcpsampledb, table employees (5 rows)")


def provision(st):
    sample_db(st)
    for k in ("org_id", "project_id", "space_id"):
        st.setdefault(k, ulid())
    save(st)
    O, P, S = st["org_id"], st["project_id"], st["space_id"]
    steps = [
        ("org", "POST", "/minimal/system/api/v1/org", {
            "org_id": O, "name": "MCP Test Org", "abbreviation": "mcp", "admin_email": "mcp-test@example.com", "admin_name": "MCP Test Admin",
            "address": "1 Test Way", "state": "KA", "country": "IN", "pin_code": "560001",
            "org_read_roles": "power,ops", "org_write_roles": "power", "project_create_roles": "power"}, "sys:provisioner-01", {}),
        ("project", "POST", "/minimal/system/api/v1/project", {
            "project_id": P, "name": "MCP Test Project", "abbreviation": "mpr", "description": "MCP protocol test (kept on purpose)",
            "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "mcpsample", "password": st["sample_db_pw"],
                          "db_name": "mcpsampledb", "db_type": "postgres", "ssl_mode": "disable"}],
            "project_read_roles": "power,ops", "project_write_roles": "admin", "project_delete_roles": "power"}, "usr001", {"X-Org-Id": O}),
        # definitions that use the project's registered database login need a role in schema_write_roles
        ("ddl_roles", "PATCH", "/minimal/system/api/v1/project/ddl/roles", {"org_id": O, "project_id": P, "schema_write_roles": "admin"},
            "sys:provisioner-01", {"X-Org-Id": O, "X-Project-Id": P}),
        ("space", "POST", "/minimal/system/api/v1/space", [{
            "space_id": S, "org_id": O, "project_id": P, "name": "dev", "description": "MCP test space", "email": "mcp-test@example.com"}],
            "usr001", {"X-Org-Id": O, "X-Project-Id": P}),
    ]
    for name, method, path, body, user, ctx in steps:
        if st.get(name + "_done"):
            continue
        code, text = core(method, path, body, user, ctx)
        say(name, code, text)
        if not ok(code):
            sys.exit(f"{name} failed")
        st[name + "_done"] = True
        save(st)
    ctx = {"X-Org-Id": O, "X-Project-Id": P, "X-Space-Id": S}
    code, text = core("PATCH", "/minimal/system/api/v1/space/mcp", {"space_id": S, "org_id": O, "project_id": P, "enabled": True}, "sys:provisioner-01", ctx)
    say("space mcp switch", code, text)


def mint(st):
    if st.get("token"):
        return
    ctx = {"X-Org-Id": st["org_id"], "X-Project-Id": st["project_id"], "X-Space-Id": st["space_id"]}
    code, text = core("POST", "/minimal/system/api/v1/access/token", {
        "name": "mcp-proto-test", "description": "MCP protocol test token (kept on purpose)", "roles": "admin",
        "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}, "mcp:mcp-proto-test", ctx)
    j = json.loads(text) if ok(code) else {}
    print(f"mint token: HTTP {code}  token_id={j.get('token_id')} expires_at={j.get('expires_at')}")
    if not j.get("access_token"):
        sys.exit("no token")
    st.update(token=j["access_token"], token_id=j["token_id"], expires_at=j.get("expires_at"))
    save(st)


def handshake(st):
    code, text = rpc(st, "initialize", {"protocolVersion": "2026-07-28", "capabilities": {}, "clientInfo": {"name": "mcp-proto", "version": "1"}}, 1, False)
    say("initialize", code, text, 120)
    code, text = rpc(st, "tools/list", None, 2, False)
    names = [t["name"] for t in json.loads(text)["result"]["tools"]]
    print(f"tools/list: HTTP {code}  {len(names)} tools, e.g. {', '.join(names[:6])}")
    if not st.get("session_id"):
        code, text = tool(st, "start_ai_session", {"name": "mcp-proto test", "context": "protocol test of the compose stack"})
        st["session_id"] = json.loads(text_of(text))["session_id"]
        save(st)
    print("session:", st["session_id"])
    say("ping", *tool(st, "ping", {"note": "hello"}))


def read_path(st):
    say("meta_list_databases", *tool(st, "meta_list_databases", {}), 200)
    say("meta_list_tables", *tool(st, "meta_list_tables", {"type": "pg", "schema": "mcpsampledb"}), 200)
    code, text = tool(st, "auto_read_rows", {**SCHEMA, "page_size": 10, "page_number": 0})
    print(f"read before governance: {text_of(text)[:140]}   (a new table is locked by default, so a first run is refused here; a re-run is already unlocked)")
    if not st.get("template_id"):
        code, text = tool(st, "create_permission_template", {
            "name": "mcp-admin-crud", "description": "admin may read and write over MCP and the Auto API (MCP test, kept on purpose)",
            **{f"{c}_{v}_roles": "admin" for c in ("mcp", "auto_api") for v in ("read", "create", "update", "delete")}})
        st["template_id"] = json.loads(text_of(text))["template_id"]
        save(st)
    engine = {"db_type": "postgres", "schema": "mcpsampledb", "table": "employees"}
    say("assign_table_permission", *tool(st, "assign_table_permission", {**engine, "template_id": st["template_id"]}), 160)
    # a new table is locked for MCP and, at table level, for create, update and delete. Unlock MCP read, create, update; table-level create. Delete stays locked.
    say("unlock", *tool(st, "set_table_lock_mask", {**engine, "mcp_read_locked": False, "mcp_create_locked": False, "mcp_update_locked": False, "table_create_locked": False}), 120)
    page = {**SCHEMA, "page_size": 10, "page_number": 0}
    say("read all", *tool(st, "auto_read_rows", page), 400)
    say("read department eq.Sales", *tool(st, "auto_read_rows", {**page, "query": {"department": "eq.Sales"}}), 300)


def write_path(st):
    code, text = tool(st, "auto_read_rows", {**SCHEMA, "page_size": 100, "page_number": 0})
    nxt = max(r["id"] for r in json.loads(text_of(text))) + 1
    say(f"insert id {nxt}", *tool(st, "auto_insert_rows", {**SCHEMA, "rows": [{"id": nxt, "name": f"Test Person {nxt}", "department": "Support", "salary": 71000}]}), 200)
    say("read department eq.Support", *tool(st, "auto_read_rows", {**SCHEMA, "page_size": 10, "page_number": 0, "query": {"department": "eq.Support"}}), 400)
    say("list_ai_sessions", *tool(st, "list_ai_sessions", {"page_size": 5, "page_number": 0}), 200)


NEW_TABLES = ["departments", "customers", "products", "orders", "order_items"]


def more_data(st):
    """Load compose/tests/sample-data.sql, then index the new tables and open them for MCP, all through MCP tools."""
    sql = open(os.path.join(HERE, "sample-data.sql")).read()
    r = subprocess.run(["docker", "compose", "exec", "-T", "postgres", "psql", "-v", "ON_ERROR_STOP=1", "-q", "-U", "postgres", "-d", "mcpsampledb"],
                       input=sql, text=True, cwd=COMPOSE, capture_output=True)
    if r.returncode != 0:
        sys.exit("sample-data.sql failed: " + r.stderr[:300])
    print("sample data loaded:", ", ".join(NEW_TABLES))
    say("index_project_tables", *tool(st, "index_project_tables", {}), 160)
    for _ in range(30):
        code, text = tool(st, "get_index_progress", {})
        if "no indexing is in progress" in text_of(text):
            break
        time.sleep(2)
    print("indexing:", text_of(text)[:80])
    engine = {"db_type": "postgres", "schema": "mcpsampledb", "mode": "include", "tables": NEW_TABLES}
    say("bulk_assign_table_permission", *tool(st, "bulk_assign_table_permission", {**engine, "template_id": st["template_id"]}), 200)
    # same unlocks as the employees table: MCP read, create, update and table-level create. Delete stays locked.
    say("bulk_set_table_lock_mask", *tool(st, "bulk_set_table_lock_mask", {**engine, "mcp_read_locked": False, "mcp_create_locked": False,
                                                                           "mcp_update_locked": False, "table_create_locked": False}), 240)
    code, text = tool(st, "meta_list_tables", {"type": "pg", "schema": "mcpsampledb"})
    print("tables the project sees:", text_of(text))
    for t in NEW_TABLES:
        code, text = tool(st, "auto_read_rows", {"type": "pg", "schema": "mcpsampledb", "table": t, "page_size": 100, "page_number": 0})
        out = text_of(text)
        try:
            print(f"  {t}: {len(json.loads(out))} rows")
        except Exception:
            print(f"  {t}: {out[:160]}")


MODULE_TYPES = {".lua": ("Lua", "create_lua_module", "get_lua_module", "list_lua_modules"),
                ".star": ("Starlark", "create_lark_module", "get_lark_module", "list_lark_modules")}


def modules(st):
    """Create the Lua and Starlark modules in compose/tests/modules through MCP and read them back. A name that exists is kept as it is."""
    mdir = os.path.join(HERE, "modules")
    for fn in sorted(os.listdir(mdir)):
        stem, ext = os.path.splitext(fn)
        if ext not in MODULE_TYPES:
            continue
        lang, create, get, _ = MODULE_TYPES[ext]
        code = open(os.path.join(mdir, fn)).read()
        if text_of(tool(st, get, {"module": stem, "format": "json"})[1]).startswith("ERROR"):
            code_, text = tool(st, create, {"module": stem, "code": code})
            say(f"create {lang} module {stem}", code_, text_of(text), 160)
        else:
            have = json.loads(text_of(tool(st, get, {"module": stem, "format": "json"})[1])).get("module_code")
            if have == code:
                print(f"{lang} module {stem}: already exists, source unchanged (kept)")
            else:   # the file changed: replace the source. The old version is archived and stays readable through get_*_module_history
                code_, text = tool(st, create.replace("create_", "update_"), {"module": stem, "code": code})
                say(f"update {lang} module {stem} (the file changed)", code_, text_of(text), 160)
        out = text_of(tool(st, get, {"module": stem, "format": "json"})[1])
        try:
            rec = json.loads(out)
            same = [k for k, v in rec.items() if v == code]
            print(f"  read back: fields {sorted(rec)}; source identical in field {same or 'NONE'}")
        except Exception:
            print("  read back:", out[:160])
    # a module the checker rejects is refused and creates nothing
    for ext, bad in ((".lua", "function (\n"), (".star", "def broken(:\n  return\n")):
        lang, create, get, _ = MODULE_TYPES[ext]
        name = "bad_" + lang.lower() + "_syntax"
        out = text_of(tool(st, create, {"module": name, "code": bad})[1])
        gone = text_of(tool(st, get, {"module": name})[1])
        print(f"refused {lang}: {out[:130]}")
        print(f"  and nothing was created: get says {gone[:60]!r}")
    for ext in (".lua", ".star"):
        lang, _, _, lst = MODULE_TYPES[ext]
        out = text_of(tool(st, lst, {"format": "json"})[1])
        try:
            items = json.loads(out)
            names = [m.get("module_name") for m in items]
        except Exception:
            names = out[:200]
        print(f"{lang} modules in the space: {names}")


def definition_yaml(st, uri, kind, name, code):
    body = "\n".join(("      " + l) if l.strip() else "" for l in code.strip("\n").split("\n"))
    return f"""identifiers:
  org_id: {st['org_id']}
  project_id: {st['project_id']}
  feature_id: {st['feature_id']}
  space_id: {st['space_id']}
  user_id: "mcp:mcp-proto-test"

permission: [ admin ]

database:
  type: postgres
  machine:
    - host: "postgres"
      port: "5432"
  username: mcpsample
  password: '{st['sample_db_pw']}'
  name: "mcpsampledb"
  timeout_secs: 30
  idle_timeout_secs: 300
  max_open_connections: 5
  max_idle_connections: 2

http:
  uri: /{uri}
  method: post
  version: "1.0"
  input_type: json

logic:
  - {kind}: {name}
    code: |
{body}
    omit: false

config:
  coalesce: false
  rollback_version: null
  cache_result: false

mcp:
  enabled: true
  mcp_roles: [ admin ]
  requires_approval: false
"""


def definitions(st):
    """Run the four modules from Custom API definitions: each definition has one Lua or Starlark step that requires or loads a stored module,
    is opened to MCP, and is called through call_api. A definition that exists is replaced with update_definition."""
    if not st.get("feature_id"):
        code, text = tool(st, "create_features", {"features": [{"name": "MCP Test Feature", "description": "Created through MCP (kept on purpose)", "email": "mcp-test@example.com"}]})
        st["feature_id"] = json.loads(text_of(text))[0]["feature_id"]
        save(st)
    code, text = tool(st, "auto_read_rows", {**SCHEMA, "table": "orders", "page_size": 100, "page_number": 0})
    orders = json.loads(text_of(text))
    gold = {"tier": "gold", "items": [{"quantity": 2, "unit_price": 249.0}, {"quantity": 2, "unit_price": 89.0}]}
    cases = [  # uri, step kind, step name, file, [(request body, expected answer)]
        ("mcp-test/order-total", "lua", "price", "order_total.lua", [(gold, {"tier": "gold", "subtotal": 676, "discount": 67.6, "total": 608.4})]),
        ("mcp-test/label", "lua", "label", "label.lua", [({"name": "noise-cancelling HEADSET for Blue Harbor Co"},
            {"slug": "noise-cancelling-headset-for-blue-harbor-co", "title": "Noise-Cancelling Headset For Blue Harbor Co", "short": "noise-can..."})]),
        ("mcp-test/tier", "lark", "tier", "tier.star", [
            ({"name": "Acme Retail", "spend": 1494.0, "current_tier": "gold"}, {"name": "Acme Retail", "tier": "gold", "label": "Acme Retail (gold)", "upgrade_needed": False}),
            ({"name": "Blue Harbor Co", "spend": 300, "current_tier": "bronze"}, {"name": "Blue Harbor Co", "tier": "silver", "label": "Blue Harbor Co (silver)", "upgrade_needed": True})]),
        ("mcp-test/stats", "lark", "stats", "stats.star", [({"orders": orders}, {"by_status": {"cancelled": 1, "delivered": 4, "placed": 3, "shipped": 2}, "revenue": 3819.6,
            "top_customers": [{"customer_id": 4, "spend": 2239.0}, {"customer_id": 1, "spend": 795.0}, {"customer_id": 6, "spend": 658.0}]})]),
    ]
    for uri, kind, name, fn, calls in cases:
        doc = definition_yaml(st, uri, kind, name, open(os.path.join(HERE, "definitions", fn)).read())
        code, text = tool(st, "create_definition", {"document": doc})
        out = text_of(text)
        verb = "created"
        if out.startswith("ERROR"):
            code, text = tool(st, "update_definition", {"document": doc})
            out, verb = text_of(text), "updated"
            if out.startswith("ERROR"):
                sys.exit(f"{uri}: {out[:300]}")
        print(f"definition {uri} ({kind} step '{name}'): {verb}")
        for body, want in calls:
            code, text = tool(st, "call_api", {"uri": f"mcp/mpr/{uri}", "method": "post", "version": "1.0", "body": body})
            out = text_of(text)
            try:
                got = json.loads(out)
            except Exception:
                got = None
            print(f"  call_api -> {'PASS' if got == want else 'FAIL'}  {out[:200] if got != want else json.dumps(got)[:200]}")


def info(st):
    """Print what a person needs to connect an MCP client. The token itself is never printed: the copy command puts it on the clipboard."""
    if not st.get("token"):
        sys.exit("no token yet: run  python3 compose/tests/mcp-proto.py  first (it creates the org, project, space and token)")
    rpc_url = MCP + "/minimal/mcp/rpc/v1"
    copy = f"python3 -c 'import json;print(json.load(open(\"{STATE}\"))[\"token\"])' | pbcopy"
    print(f"""MCP connection details (this stack)
  MCP URL        {rpc_url}      (POST, JSON-RPC; protocol revision 2026-07-28)
  Health URL     {MCP}/minimal/mcp/ops/v1/health      (GET, no credential)
  MCP port       {MCP.rsplit(':', 1)[1]} on the host  (published on {env_bind('MCP_BIND')} only; inside the container 3046)
  Minimal API    {API}   (the Studio Server URL)

  Header         LB-Access-Token: <the token>        required on every MCP call
  Header         X-Session-Id: {st.get('session_id')}   optional: without it a call runs under your standing session
  Token          id {st.get('token_id')}, expires {st.get('expires_at') or 'see the token list'}; copy it to the clipboard with:
                 {copy}
  Workspace      org {st['org_id']}  project {st['project_id']}  space {st['space_id']}  (names: MCP Test Org / MCP Test Project / dev)
  Identity       mcp:mcp-proto-test, roles admin

  Try it         curl {MCP}/minimal/mcp/ops/v1/health
                 curl -X POST {rpc_url} -H "LB-Access-Token: $(python3 -c 'import json;print(json.load(open("{STATE}"))["token"])')" \\
                   -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d '{{"jsonrpc":"2.0","id":1,"method":"tools/list"}}'
  Another client claude mcp add --transport http minimal-local {rpc_url} --header "LB-Access-Token: $(python3 -c 'import json;print(json.load(open("{STATE}"))["token"])')" --header "X-Session-Id: {st.get('session_id')}"
                 (the claude command is the form pitstop prints; not run here)
  On a server    the MCP port is loopback only. Tunnel it:  ssh -N -L 13046:127.0.0.1:3046 deploy@DROPLET_IP   then use http://127.0.0.1:13046/minimal/mcp/rpc/v1""")


def env_bind(name):
    try:
        m = re.search(rf"^{name}=(\S+)\s*$", open(os.path.join(COMPOSE, ".env")).read(), re.M)
        return m.group(1) if m else "127.0.0.1"
    except OSError:
        return "127.0.0.1"


if __name__ == "__main__":
    state = load()
    health = http("GET", MCP + "/minimal/mcp/ops/v1/health", {})
    if health[0] != 200:
        sys.exit(f"MCP listener not answering at {MCP} (is mcp.enabled true and the port published?)")
    if len(sys.argv) > 1 and sys.argv[1] in ("more", "modules", "definitions", "info"):     # one stage only, for a stack this script already set up
        {"more": more_data, "modules": modules, "definitions": definitions, "info": info}[sys.argv[1]](state)
        sys.exit(0)
    provision(state)
    mint(state)
    handshake(state)
    read_path(state)
    write_path(state)
    more_data(state)
    modules(state)
    definitions(state)
    print("done. Everything created was kept. State (token, ids): " + STATE)
