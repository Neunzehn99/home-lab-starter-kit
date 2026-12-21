---
tags: [homelab, setup]
phase: 8
---

# 08 Claude access on the Pi

Put the scripts for the admin computer in place, then set up ha-mcp with its SSH bridge (`claude-ha`) and the optional read-only reports (`claude-ro`). About 35 minutes. Rules: [[Start here]]. Details: [[Home Assistant#MCP access (Claude)]], [[Pi#Claude HA access (claude-ha)]]. Next: [[Setup/09 Claude Desktop]].

**Module · Needs:** `claude-ha` (8.2 to 8.6), needs `ha` and `admin`; `reports` (8.7, 8.8), needs `pi-base` and `admin`. 8.1 and 8.9 run if either is chosen; in 8.1 the report server is copied only with `reports`, the backup scripts only with `backups`.

How it fits together: Claude Desktop on the admin computer starts `ssh -T {{PI_HOST}}-mcp` → SSH user `claude-ha` on the Pi, whose only allowed command is a small bridge → `http://127.0.0.1:8086/<secret path>` → the ha-mcp container (own network `{{MCP_SUBNET}}`, no LAN, no internet) → Home Assistant with the `claude-mcp` token.

## 8.1 Scripts to `~/mcp`

Scripts that run on the admin computer live outside the vault (`%USERPROFILE%\mcp` on Windows, `~/mcp` on the Mac), because Claude can edit the vault.

**Windows** (PowerShell, normal):
```powershell
# Check Kit\pc again, then copy the report server and the backup scripts to %USERPROFILE%\mcp (stops if one of them exists)
$ErrorActionPreference = "Stop"; $d = "{{VAULT_PATH}}\Home Lab\Kit\pc"; $bad = 0; foreach ($l in Get-Content "$d\SHA256SUMS") { $h, $p = $l -split '  ', 2; if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $d $p.Substring(2))).Hash.ToLower() -ne $h) { "CHANGED: $p"; $bad++ } }; if ($bad) { throw "Kit\pc changed: stop" }; "pc/SHA256SUMS: " + (Get-FileHash -Algorithm SHA256 "$d\SHA256SUMS").Hash.ToLower(); $m = "$env:USERPROFILE\mcp"; $exist = @("{{PI_HOST}}-report", "pull-backups.ps1", "offpc-mirror-vault.ps1", "offpc-copy-backups.ps1", "check-backup.ps1") | Where-Object { Test-Path (Join-Path $m $_) }; if ($exist) { throw "already in ${m}: $($exist -join ', '): stop and ask (nothing copied)" }; New-Item -ItemType Directory -Force "$m\{{PI_HOST}}-report" | Out-Null; Copy-Item "$d\pi-report-mcp\server.py" "$m\{{PI_HOST}}-report\server.py"; Copy-Item "$d\pull-backups.ps1", "$d\offpc-mirror-vault.ps1", "$d\offpc-copy-backups.ps1", "$d\check-backup.ps1" $m; Get-ChildItem -Recurse -File $m | Select-Object FullName, Length
```

**macOS** (Terminal):
```bash
# Check Kit/pc again (only problems are listed), then copy the report server and the backup scripts to ~/mcp (stops if one of them exists)
V="{{VAULT_PATH}}/Home Lab"; ( cd "$V/Kit/pc" && shasum -a 256 -c --quiet SHA256SUMS && echo "pc/SHA256SUMS: $(shasum -a 256 SHA256SUMS | cut -d' ' -f1)" && { e=""; for x in {{PI_HOST}}-report pull-backups.sh check-backup.sh; do [ ! -e ~/mcp/"$x" ] || e="$e $x"; done; if [ -n "$e" ]; then echo "already in ~/mcp:$e: stop and ask (nothing copied)"; else mkdir -p ~/mcp/{{PI_HOST}}-report && cp pi-report-mcp/server.py ~/mcp/{{PI_HOST}}-report/ && cp pull-backups.sh check-backup.sh ~/mcp/ && chmod 755 ~/mcp/pull-backups.sh && ls -lR ~/mcp; fi; } )
```

- **Expect:** the hash equals `Kit/pc/SHA256SUMS` in [[Setup/Progress]], then the files listed (Windows five, Mac three; other folders in `mcp` from an existing home lab are listed too and stay as they are).
- **If not:** `already in ...`: a file of that name exists, from an earlier attempt or another home lab. Nothing was copied. Compare with the user: the same kit version from an earlier attempt of this setup can be moved to the Trash or Recycle Bin by the user and the box run again; a file from another home lab stays, and the user decides (for example the backup scripts in a subfolder; then 10.2's paths change, recorded in Progress).

## 8.2 claude-ha key onto the Pi

**Windows** (PowerShell, normal):
```powershell
# Copy the public half of the claude-ha key to the Pi
scp "$env:USERPROFILE\.ssh\{{PI_HOST}}-claude-ha.pub" "{{PI_HOST}}:stacks/ha-mcp/claude-ha.pub"; if ($LASTEXITCODE -eq 0) { "copied" }
```

**macOS** (Terminal):
```bash
# Copy the public half of the claude-ha key to the Pi
scp ~/.ssh/{{PI_HOST}}-claude-ha.pub {{PI_HOST}}:stacks/ha-mcp/claude-ha.pub && echo copied
```

## 8.3 Setup script

- **Where:** Pi session. Interactive at the end: it asks for the token; paste it from 1Password `HA MCP token` (input hidden), then Enter.
- **What it does:** creates the system user `claude-ha` (uid `{{CLAUDE_HA_UID}}`), installs the bridge, generates the secret path (never shown), writes `ha-mcp.env` (mode 0600), installs the sshd files, allows ha-mcp to reach HA through UFW and blocks everything else the container sends (`--block-egress`). The sshd files include `10-hardening.conf`, installed **again** from `~/stacks/host`: a change that was made only to the live file in `/etc/ssh/sshd_config.d` is replaced (the old file is kept under `/root`), and the script says so. A changed copy from Phase 5 therefore has to be in `~/stacks/host` as well, which the Phase 5 way of working ensures (rule 7).

```bash
# Set up Claude's HA access: user, bridge, secret path, token file, sshd, firewall (asks for the token last)
sudo bash ~/stacks/ha-mcp/setup.sh --block-egress
```

- **Expect:** sections `User claude-ha` (uid `{{CLAUDE_HA_UID}}`), `Bridge`, `Secret path` ("generated (not shown)"), `Token file` ("ha-mcp.env written (0600)"), `sshd` ("sshd reloaded", then `AllowUsers now:` with one line per entry, the same entries as in 5.6: `{{PI_USER}}@{{CLIENT_IP}}`, any `ADMIN_IPS` entries, `claude-ro@{{CLIENT_IP}}` with the module `reports`, `claude-ha@{{CLIENT_IP}}`), `UFW: HA reachable from the ha-mcp network`, `UFW: block ha-mcp egress` ending with `-A DOCKER-USER -s {{MCP_SUBNET}} -j DROP`, `Done`.
- A line `NOTE: the live 10-hardening.conf differed ...` means the file in `/etc` was not the one in `~/stacks/host`: compare the `AllowUsers now:` lines with what 5.6 showed and with any changed copy recorded under Deviations before going on.
- It stops with a clear error if anything is missing, and restores the previous sshd config if the test fails. The secret path lives only in `ha-mcp.env` and `/etc/ha-mcp-bridge/url`: never in git, 1Password or a chat.
- **A wrong or renewed token** (8.4 reports that ha-mcp cannot log in to Home Assistant, or the token was created again in 7.5): the script keeps an existing `ha-mcp.env` and does not ask again. Remove that one file with the box below, then run the box of this step again: it asks for the token and writes the file new, with the secret path it already has (that one lives in `/etc/ha-mcp-bridge/url` and is kept); 8.4 then starts the container with the new file.
- **Separate yes:** this box deletes one file on the Pi, `~/stacks/ha-mcp/ha-mcp.env` (the token and a copy of the secret path; the next run of the setup box writes it again).

```bash
# Delete the token file so the setup script asks for the token again (one file) and show that it is gone
rm ~/stacks/ha-mcp/ha-mcp.env; ls ~/stacks/ha-mcp/ha-mcp.env 2>&1
```

- **Expect:** `No such file or directory`.

## 8.4 Start ha-mcp

- **Where:** Pi session.

```bash
# Start ha-mcp, wait until its log says it is running (up to 2 minutes), show the last log lines with the secret path masked, its memory limit, image digest and strict-mode setting
cd ~/stacks/ha-mcp && docker compose up -d && { n=0; until docker logs ha-mcp 2>&1 | grep -q 'Uvicorn running' || [ "$n" -ge 24 ]; do sleep 5; n=$((n+1)); done; echo "waited $((n*5)) s"; } && docker logs ha-mcp 2>&1 | sed -E "s#/private_[A-Za-z0-9_-]+#/<secret>#g" | tail -15 && docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' ha-mcp && docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' ha-mcp)" && docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' ha-mcp | grep '^ENABLE_STRICT_MANDATORY_BPS='
```

- **Expect:** `waited N s` (usually under 40; about 80 on a Raspberry Pi 3 with an SD card), then `Uvicorn running` in the log, no unmasked `/private_...` anywhere; memory `... / 512MiB`; digest `ghcr.io/homeassistant-ai/ha-mcp@sha256:ac52bdc9...` (as in `compose.yml`); last line `ENABLE_STRICT_MANDATORY_BPS=false` (strict best-practices mode off, see [[Home Assistant]]; the first write in 9.7 proves it works).
- `waited 120 s` and no `Uvicorn running`: ha-mcp did not come up in two minutes. Run the box again once (it only waits and shows); if the line is still missing, read the masked log with the user before going on. Until ha-mcp runs, the bridge answers `ConnectionResetError`.
- **Always read ha-mcp's log through that `sed`**: it prints the secret path. If the path ever reaches a chat or a screenshot: `sudo bash ~/stacks/ha-mcp/rotate-secret.sh`.
- Memory shows the full RAM instead of 512MiB: the memory cgroup was off when the container was created (see 5.10); after fixing it: `docker compose up -d --force-recreate`.

## 8.5 Egress block test

- **Where:** Pi session.
- **What it does:** from inside the container: HA must be reachable; the internet (over TCP and over UDP), the router and name lookups must not work.

```bash
# From inside ha-mcp: HA reachable; internet over TCP, the router, internet over UDP and name lookups blocked
docker exec ha-mcp python3 -c "import socket; socket.create_connection(('{{PI_IP}}', 8123), 3); print('HA reachable')"; docker exec ha-mcp python3 -c "import socket; socket.create_connection(('9.9.9.9', 53), 3); print('INTERNET TCP OPEN: BAD')"; docker exec ha-mcp python3 -c "import socket; socket.create_connection(('{{ROUTER_IP}}', 80), 3); print('LAN OPEN: BAD')"; docker exec ha-mcp python3 -c "import socket; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(3); s.sendto(bytes.fromhex('123401000001000000000000076578616d706c6503636f6d0000010001'), ('9.9.9.9', 53)); s.recvfrom(512); print('INTERNET UDP OPEN: BAD')"; docker exec ha-mcp python3 -c "import socket; socket.getaddrinfo('example.com', 443); print('DNS OPEN: BAD')"
```

- **Expect:** `HA reachable`, then three `TimeoutError` tracebacks and one `socket.gaierror`. Any line with `BAD`: stop and get help.
- **Which line proves what:** the three timeouts are the egress block at work: a TCP connection to the internet, a TCP connection to the router and a UDP packet to a public DNS server (a real DNS question sent straight to `9.9.9.9`) all get no answer, so the `DROP` rule covers TCP and UDP. The `gaierror` proves less: the container has no usable DNS server at all (`compose.yml` points it at an address that doesn't exist), so that line would fail even without the block.

## 8.6 Bridge test from the admin computer

1Password asks to approve the `{{PI_HOST}} claude-ha` key.

**Windows** (PowerShell, normal):
```powershell
# Send one MCP "initialize" request through the SSH bridge
'{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}' | ssh -T {{PI_HOST}}-mcp
```

**macOS** (Terminal; keeps the input open for 5 seconds so the answer can arrive):
```bash
# Send one MCP "initialize" request through the SSH bridge
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}' | (cat; sleep 5) | ssh -T {{PI_HOST}}-mcp
```

- **Expect:** one JSON line containing `"serverInfo"` and `"version":"9.5.0"`.
- `Permission denied`: the admin computer isn't on `{{CLIENT_IP}}` (3.4), or the key/agent (2.8).

## 8.7 Read-only reports (module reports)

Gives Claude fixed, read-only reports about the Pi (`health`, `pihole`, `selftest`, `logs`, `storage`, `updates` ...) through the SSH user `claude-ro`: no shell, no docker group, only from `{{CLIENT_IP}}`. Skip without the module `reports` (then also 8.8 and the `pi-report` entry in Phase 9).

First the key, from the admin computer:

**Windows** (PowerShell, normal):
```powershell
# Copy the public half of the claude-ro key to the Pi
scp "$env:USERPROFILE\.ssh\{{PI_HOST}}-claude-ro.pub" "{{PI_HOST}}:claude-ro.pub"; if ($LASTEXITCODE -eq 0) { "copied" }
```

**macOS** (Terminal):
```bash
# Copy the public half of the claude-ro key to the Pi
scp ~/.ssh/{{PI_HOST}}-claude-ro.pub {{PI_HOST}}:claude-ro.pub && echo copied
```

Then on the Pi. The user gets whatever uid is free (often 1002, because Raspberry Pi OS uses 1001 for the group `lpadmin`); that's fine.

- **Where:** Pi session.

```bash
# Check the sudo rule file and the copied key first, then create claude-ro (if missing) and install its report script, sudo rule, key and sshd block
sudo visudo -cf ~/stacks/host/sudoers-20-claude-ro && test -s ~/claude-ro.pub && { id claude-ro >/dev/null 2>&1 || sudo adduser --disabled-password --comment "Claude read-only reports" claude-ro; } && (sudo gpasswd -d claude-ro users >/dev/null 2>&1 || true) && sudo install -o root -g root -m 0755 ~/stacks/host/pi-report /usr/local/sbin/pi-report && sudo install -o root -g root -m 0440 ~/stacks/host/sudoers-20-claude-ro /etc/sudoers.d/20-claude-ro && sudo visudo -c && sudo install -d -o root -g root -m 0755 /etc/ssh/authorized_keys && printf 'restrict %s\n' "$(tr -d '\r' < ~/claude-ro.pub)" | sudo tee /etc/ssh/authorized_keys/claude-ro >/dev/null && sudo chmod 0644 /etc/ssh/authorized_keys/claude-ro && sudo install -o root -g root -m 0644 ~/stacks/host/20-claude-ro.conf /etc/ssh/sshd_config.d/20-claude-ro.conf && sudo sshd -t && sudo systemctl reload ssh && id claude-ro && sudo sshd -T -C user=claude-ro,host=pc,addr={{CLIENT_IP}} | grep -iE '^(forcecommand|permittty|allowtcpforwarding|passwordauthentication) '
```

- **Expect:** `parsed OK` lines from visudo, `id` showing only its own group, then `forcecommand /usr/bin/sudo -n /usr/local/sbin/pi-report`, `permittty no`, `allowtcpforwarding no`, `passwordauthentication no`. The box can be run again: it creates the user only if it is missing and installs the same files again. No output after the first `parsed OK`: the key file `~/claude-ro.pub` is missing or empty; run the key box above again.
- The sudo rule this installs is the kit's one `NOPASSWD` rule (`pi-report` without arguments, nothing else): the exception named in [[Working with Claude]], not a reason to stop.

Then remove the copied key file; the key is installed under `/etc/ssh/authorized_keys` now.

- **Separate yes:** this box deletes one file on the Pi, `~/claude-ro.pub`, the copy that the key box of this step sent. Give it only after the Expect line above has matched.

```bash
# Delete the copied public key file from the Pi's home folder (one file) and show that it is gone
rm ~/claude-ro.pub; ls ~/claude-ro.pub 2>&1
```

- **Expect:** `No such file or directory`.

Then the expected values for the `selftest` report: the kit's defaults plus the hardware lines from `setup.conf` (TRIM, USB quirk) and the installed timers.

```bash
# Build /etc/pi-report/expected.conf from the kit defaults and the hardware profile (through a temporary file the box removes itself), then show it
( t="$(mktemp)" && trap 'rm -f "$t"' EXIT && { cat ~/stacks/host/pi-report-expected.conf.example; sudo bash ~/stacks/host/check-base.sh --print-expected; } > "$t" && sudo install -d -o root -g root -m 0755 /etc/pi-report && sudo install -o root -g root -m 0644 "$t" /etc/pi-report/expected.conf && grep -v '^#' /etc/pi-report/expected.conf | sed '/^$/d' )
```

- **Expect:** `throttled`, the three `pihole_...` lines (`pihole_changed`, `pihole_nxdomain`, `pihole_resolve`), `gravity_max_age_days`, `trim=` as in `setup.conf` (with `discard_max_bytes` for `rule`, `usb_quirk` with the UAS quirk), `timers=` with `fstrim.timer` (unless `TRIM=none`) and `pihole-teleporter-backup.timer`.
- Rerun this block after a hardware change (new SSD or adapter, changed `setup.conf`), then commit.

## 8.8 Report test (module reports)

- **Where:** Windows: PowerShell (normal). Mac: Terminal. The same command works in both. 1Password asks to approve the `{{PI_HOST}} claude-ro` key (it asks on every call: each call is a new connection).

```powershell
# Run the health and selftest reports as claude-ro, then check that a free command is refused
ssh {{PI_HOST}}-report health; ssh {{PI_HOST}}-report selftest; ssh {{PI_HOST}}-report "cat /etc/shadow"
```

- **Expect:** the health report (uptime, containers, `throttled=0x0`, disk, memory, UFW, and `kernel warnings and errors`, which lists ordinary boot warnings too and an `Undervoltage detected!` line when the supply was too weak); then `selftest` with `OK` and `SKIP` lines ending in `selftest: N OK, 1 WARN`: the one `WARN` is `config repo: uncommitted changes` (typically with the line `?? ha-mcp/claude-ha.pub`), which is expected before the commit in 8.9. After 8.9 the selftest says `0 WARN`; 11.3 checks that. Then the list of allowed reports for the third command (no file content).
- A timer line with `last: not since this boot` is normal: the system forgets a timer's last run at every restart, and on setup day 6.4 ran the first export through the service, not the timer. The `next` time is what counts here; whether the export really ran shows in the newest file under `~/backups/pihole-teleporter` (11.2 lists it).
- Any other `WARN` in `selftest`: fix the cause, or, if the difference is intended, update `expected.conf` (8.7 block, or one line by hand with `sudoedit`) and record why in [[Decisions]]. A `WARN` that matches a waiver recorded in [[Setup/Progress]] is expected (rule 5 in [[Start here]]). `pihole non-default keys` lists the key names that differ; the kit's list is untested on a fresh install, so check each name with Claude before changing either side.

## 8.9 Commit

- **Where:** Pi session.

```bash
# Record Claude's access in the config repo
cd ~/stacks && ./save.sh "ha-mcp container, claude-ha bridge, egress block, claude-ro reports, selftest values"
```
