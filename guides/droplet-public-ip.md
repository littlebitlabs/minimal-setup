# Reach Minimal on a droplet by its public IP (no SSH tunnel)

This guide opens an existing binary install ([guides/droplet.md](droplet.md)) to the internet on one port, for one address — yours — and proves the firewall drops everyone else. At the end, your client signs in at `http://DROPLET_IP:3045` with no tunnel. This is **case 3 of 7** in the [setup table](../README.md#choose-your-setup); for the Docker install the same move is [guides/compose.md](compose.md) section 4c (case 6).

## 1. The flow

```
client UI (your Mac)
   │  http://DROPLET_IP:3045   (plain HTTP)
   ▼
ufw firewall ── source is YOUR_IP? ── no ──► dropped
   │ yes
   ▼
Minimal :3045 (listens on all addresses)
   ├──► Relay :3099 (127.0.0.1 only) ──► license server  https://relay.license.littlebitlabs.com
   └──► Postgres :5432 (127.0.0.1 only)
```

- Only Minimal's port 3045 is reachable from outside, and only from your IP.
- Relay and Postgres never leave the droplet.
- SSH (22) stays open to everyone, as before.

## 2. Before you start

- Minimal, Relay and Postgres already run on the droplet, as built in `guides/droplet.md` sections 1 to 7. In that setup Minimal listens on `127.0.0.1` only, so it is reachable through a tunnel only.
- You can `ssh deploy@DROPLET_IP` (a sudo user). Replace `DROPLET_IP` below.
- You know the Minimal server key: `ssh deploy@DROPLET_IP 'sudo grep -m1 server_key /etc/minimal/minimal.yml'`.

## 3. Steps

**1. Find your IP as the droplet sees it.** This can differ from the address your Mac reports for itself (NAT, VPN).

```bash
ssh deploy@DROPLET_IP 'echo ${SSH_CLIENT%% *}'
```

**2. Turn on the firewall.** `ufw` was inactive. Allow SSH first, so you cannot lock yourself out. Then allow port 3045 from your IP only, then enable.

```bash
ssh deploy@DROPLET_IP 'sudo ufw allow 22/tcp &&
  sudo ufw allow from YOUR_IP to any port 3045 proto tcp comment "Minimal API" &&
  sudo ufw --force enable && sudo ufw status numbered'
ssh deploy@DROPLET_IP 'echo ssh still works'
```

- The second command is a fresh login. If it prints the line, SSH survived the firewall.
- Default `ufw` policy here is deny incoming, allow outgoing (checked with `ufw status verbose`). Relay's call to the license server is outgoing, so it keeps working.

**3. Let Minimal listen beyond localhost.** Two settings in `/etc/minimal/minimal.yml`. Both are required.

```bash
ssh deploy@DROPLET_IP 'sudo sed -i.bak \
  "0,/^  host: \"127.0.0.1\"/s//  host: \"0.0.0.0\"/" /etc/minimal/minimal.yml'
ssh deploy@DROPLET_IP 'sudo sed -i \
  "s#^  strict_local_host: true#  strict_local_host: false#" /etc/minimal/minimal.yml'
ssh deploy@DROPLET_IP 'sudo systemctl restart minimal; sleep 8
  systemctl is-active minimal; ss -ltn | grep -E ":(3045|3099) "'
```

- `service.host` goes from `127.0.0.1` to `0.0.0.0`. The first command also saves the original as `minimal.yml.bak`. The `0,/…/` form changes only the first match, which is Minimal's own listen address.
- `strict_local_host` goes from `true` to `false`. With `true`, Minimal accepts only a loopback address.
- The Relay config (`relay.yml`) is not touched. Relay stays on `127.0.0.1`.

**4. Check it from your Mac, with no tunnel running.**

```bash
curl http://DROPLET_IP:3045/minimal/proof/v1/ping
nc -z -G 4 DROPLET_IP 3099 || echo closed
nc -z -G 4 DROPLET_IP 5432 || echo closed
```

**5. Sign in from the client UI.** Same screens as the Mac guide, section 8, with the droplet address:

- **Admin** tab, Server URL `http://DROPLET_IP:3045`, press **Ping**. Expect "Reachable".
- Paste the server key, press **Check**. Expect "Key accepted", roles `admin`.
- Set **User ID** to `sys:provisioner-01` (this id can create organisations), then **Enter Dashboard**.

The screens are the same as in [section 8 of the Mac guide](mac.md#8-first-use-minimal-studio); only the Server URL differs.

## 4. Tested results

Checked 2026-11-01:

| Check | Result |
|---|---|
| `ufw status numbered` | active; `22/tcp` from anywhere; `3045/tcp` from my Mac's IP only |
| `ss -ltn` | `*:3045`, `127.0.0.1:3099`, `127.0.0.1:5432`, `0.0.0.0:22` |
| `curl http://DROPLET_IP:3045/minimal/proof/v1/ping` (no tunnel) | `{"code":200,"status":"OK","message":"pong"}` |
| `nc` to 3099 and 5432 from the Mac | both closed |
| `systemctl is-active minimal minimal-relay` | `active`, `active` |
| Client UI sign-in at `http://DROPLET_IP:3045` | worked |

## 5. Things to know

- **It is plain HTTP.** The server key and all data cross the internet unencrypted. The IP rule limits who can connect. It does not encrypt. For anything beyond a demo, put a TLS reverse proxy (for example Caddy, with a domain name) in front, and move Minimal back to `127.0.0.1` **(not done)**.
- **If your IP changes** (home internet, VPN, travel), access stops. Fix:

```bash
ssh deploy@DROPLET_IP 'sudo ufw status numbered'          # find the 3045 rule number N
ssh deploy@DROPLET_IP 'sudo ufw delete N'
ssh deploy@DROPLET_IP \
  'sudo ufw allow from NEW_IP to any port 3045 proto tcp comment "Minimal API"'
```

- **A browser UI served over `https://`** refuses to call a plain `http://` server (mixed content). A UI served over `http://` or from localhost is fine.
- **A DigitalOcean cloud firewall**, if you use one, is separate from `ufw` and must allow 3045 too. None was attached to this droplet **(not tested with one)**.
- **Not tested:** a connection from any other IP (it should time out), a droplet reboot (`systemctl is-enabled ufw` says `enabled`, and so are the Minimal units, so it should come back by itself), and an organisation created through the UI on the droplet.

## 6. Troubleshooting

A short list of real failures, all hit while opening the port for the first time.

| Symptom | Cause | Fix |
|---|---|---|
| After setting `service.host: "0.0.0.0"`, `minimal` restarts in a loop (`activating`, `status=2/INVALIDARGUMENT`); the journal shows only the startup banner | `strict_local_host: true` allows loopback only, and Minimal exits without an error message for any other address | Set `strict_local_host: false` too (step 3) |
| `curl` to `DROPLET_IP:3045` hangs and times out | `ufw` has no rule for your current IP, or a cloud firewall blocks 3045 | Run `ufw status numbered`, compare with `echo ${SSH_CLIENT%% *}`, fix the rule |
| `curl` says connection refused | Minimal is not listening on `*:3045` | `ss -ltn \| grep 3045`; check `systemctl status minimal` and step 3 |
| SSH no longer connects after enabling `ufw` | Rule for 22 missing | Use the DigitalOcean web console, then `sudo ufw allow 22/tcp` **(not tested)** |
| UI says "missing required header" on Organizations | User ID empty | Set User ID to `sys:provisioner-01` |

## 7. Go back to tunnel-only

```bash
ssh deploy@DROPLET_IP 'sudo ufw status numbered'      # find the 3045 rule number N
ssh deploy@DROPLET_IP 'sudo ufw delete N'
ssh deploy@DROPLET_IP 'sudo cp -p /etc/minimal/minimal.yml.bak /etc/minimal/minimal.yml &&
  sudo systemctl restart minimal'
```

- This restores `host: "127.0.0.1"` and `strict_local_host: true`. It overwrites any other change made to `minimal.yml` since step 3.
- Then use the SSH tunnel from `guides/droplet.md` section 6.

## Tested environment

**Tested on:** the server of [guides/droplet.md](droplet.md) (Ubuntu 24.04, x86-64, `ufw` 0.36.2).
**Versions:** Minimal `v0.62.13-2-g2b26815`, Relay `v0.2.3`, Postgres `16`.
**Last tested:** 2026-11-01 (first run 2026-10-31). Every command below was run; anything that was not is marked **(not tested)**. A client UI signed in at `http://DROPLET_IP:3045` with no tunnel and it worked.
**Since then, on 2026-12-03:** with Minimal `0.69.2` on a fresh server: a rule for the wrong address blocked the port, the right one answered `pong`, and the other ports stayed closed. No client UI sign-in was done.
