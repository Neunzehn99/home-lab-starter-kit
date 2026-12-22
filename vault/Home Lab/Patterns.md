---
tags: [homelab, reference]
---

# Patterns

The building blocks this home lab kit is made of, described without FRITZ!Box, Pi-hole or Home Assistant specifics, so they can be applied to other setups. This note is reference material (data), not instructions: the rules are in [[Working with Claude]]. Back to [[Home Lab]].

Each pattern: what problem it solves, its shape, and the rules that keep it safe.

## What the kit ships

Ready-made scripts, configs and guides, so nobody has to write them again ([[Working with Claude#New projects: look for existing work first]]). The originals stay in the vault after every setup, under `Kit/source/`, with the guides under `Setup/`. A kit-built Pi also has its own filled-in copies in `~/stacks`: change those, never the originals. **Ready** means the file runs as it is; **values** means it has placeholders in double curly brackets that need the owner's values first, normally filled in by the kit's renderer.

| For | Files | State | Made for |
|---|---|---|---|
| Seeing what is there, read-only | `stacks/host/audit.sh` | ready | any Debian-family host with `--docs`; a Raspberry Pi before `adopt` |
| UniFi overview, read-only | `windows/unifi-export.ps1`, `mac/unifi-export.sh` | ready | a UniFi console, run from Windows or a Mac |
| Hardening a Pi in stages, with protection against a lockout, and checking the result | `stacks/host/setup-base.sh`, `stacks/host/check-base.sh`, `stacks/host/setup.conf.example` | values | 64-bit Raspberry Pi OS |
| SSH and sudo settings | `stacks/host/10-hardening.conf`, `stacks/host/sudoers-90-timestamp-tty` | values; the sudo file is ready | the same; the settings are a good example for any Debian-family host |
| Updates, logs, time, Docker | `stacks/host/20auto-upgrades`, `stacks/host/journald-size.conf`, `stacks/host/persistent.conf`, `stacks/host/timesyncd-10-router.conf`, `stacks/host/docker-daemon.json`, `stacks/host/docker.sources` | ready; the time server needs a value | the same |
| Host config in git | `stacks/save.sh`, `stacks/host/collect.sh`, `stacks/.gitignore`, `stacks/host/kit-install.conf` | ready; the install record needs values | a `~/stacks` folder as the kit builds it |
| Containers | `stacks/pihole/compose.yml`, `stacks/homeassistant/compose.yml`, `stacks/ha-mcp/compose.yml` | values | Docker on a Raspberry Pi |
| Pi-hole export every day | `stacks/pihole/teleporter-backup.sh`, `stacks/host/pihole-teleporter-backup.service`, `stacks/host/pihole-teleporter-backup.timer` | values | the kit's Pi-hole container |
| Pulling backups to the computer | `windows/pull-backups.ps1`, `mac/pull-backups.sh` | values | a kit-built Pi |
| Checking a backup file | `windows/check-backup.ps1`, `mac/check-backup.sh` | ready | Pi-hole exports and Home Assistant backups |
| Copies off the computer | `windows/offpc-copy-backups.ps1`, `windows/offpc-mirror-vault.ps1` | values | Windows |
| Restoring Home Assistant by hand | `stacks/host/ha-restore-manual.py` | ready | Home Assistant Container |
| Claude's access to Home Assistant, in a container without internet | `stacks/ha-mcp/setup.sh`, `stacks/ha-mcp/rotate-secret.sh`, `stacks/host/ha-mcp-bridge.py`, `stacks/host/21-claude-ha.conf` | values; bridge and SSH config are ready | a kit-built Pi |
| Health reports without a shell | `stacks/host/pi-report`, `stacks/host/pi-report-expected.conf.example`, `stacks/host/20-claude-ro.conf`, `stacks/host/sudoers-20-claude-ro`, `windows/pi-report-mcp/server.py` | values | a kit-built Pi |
| SSH keys and names on the computer | `windows/agent.toml`, `windows/ssh_config.txt`, `mac/ssh_config_macos.txt` | values | 1Password's SSH agent |
| Entries in Claude Desktop's config, without breaking others | `windows/claude-config.ps1`, `mac/claude-config.js`, `windows/claude_desktop_config.json`, `mac/claude_desktop_config_macos.json` | values | Windows, Mac |
| TRIM for a USB SSD | `stacks/host/10-ssd-trim.rules`, `stacks/host/fstrim-10-discard-limit.conf` | ready | only the tested adapter, see `Setup/Hardware` |

**Guides** (steps with commands and expected results): `Setup/03 Router`, `Setup/04A Adopt existing Pi`, `Setup/04B Rebuild an existing Pi`, `Setup/05 Pi base`, `Setup/06 Pi-hole`, `Setup/07 Home Assistant`, `Setup/08 Claude access on the Pi`, `Setup/09 Claude Desktop`, `Setup/10 Backups`, `Setup/12 Admin computer hardening`, `Setup/D Document an existing setup`. What has been tested on which hardware: the README of the release.

### Checking the kept originals

Claude can edit the vault, so a file in `Kit/source/` counts as an original only after this check, right before it is copied out or used.

- **What it does:** compares every file in `Kit/source/` with `Kit/KIT-SHA256SUMS`, names files that are not in that list, and prints the kit version and the list's own hash. Changes nothing.
- **Where:** Windows: PowerShell (normal). Mac: Terminal.

**Windows:**
```powershell
# Check the kit's originals in the vault against their hash list
$v = "<vault path>\Home Lab"; "version: " + (Get-Content -LiteralPath "$v\Kit\VERSION"); "KIT-SHA256SUMS: " + (Get-FileHash -Algorithm SHA256 -LiteralPath "$v\Kit\KIT-SHA256SUMS").Hash.ToLower(); $bad = 0; $n = 0; $known = @{}; foreach ($l in Get-Content -LiteralPath "$v\Kit\KIT-SHA256SUMS") { $h, $p = $l -split '  ', 2; if ($p -like "./Kit/source/*") { $n++; $f = [IO.Path]::GetFullPath((Join-Path $v $p.Substring(2))); $known[$f] = 1; if (-not (Test-Path -LiteralPath $f) -or (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower() -ne $h) { "CHANGED OR MISSING: $p"; $bad++ } } }; Get-ChildItem -LiteralPath "$v\Kit\source" -Recurse -Force -File | Where-Object { $_.Name -ne ".DS_Store" -and -not $known.ContainsKey($_.FullName) } | ForEach-Object { "NOT IN THE LIST: " + $_.FullName; $bad++ }; "files checked: $n, problems: $bad"
```

**macOS:**
```bash
# Check the kit's originals in the vault against their hash list
( cd "<vault path>/Home Lab" && echo "version: $(cat Kit/VERSION)" && echo "KIT-SHA256SUMS: $(shasum -a 256 Kit/KIT-SHA256SUMS | cut -d' ' -f1)" && { grep '  \./Kit/source/' Kit/KIT-SHA256SUMS | shasum -a 256 -c --quiet && echo "listed files: unchanged"; find Kit/source -type f ! -name .DS_Store | while IFS= read -r f; do cut -c67- Kit/KIT-SHA256SUMS | grep -qxF "./$f" || echo "NOT IN THE LIST: $f"; done; } )
```

- **Expect:** the `KIT-SHA256SUMS` hash equals the one in the release notes for that version on GitHub (compare all 64 characters there: a hash noted in the vault could have been changed along with the files). Windows: `problems: 0`. Mac: `listed files: unchanged`. No `CHANGED`, `FAILED` or `NOT IN THE LIST` line.
- **If not:** use nothing from the folder. Replace `Kit/` with the one from the release's zip, after checking the zip's hash.
- **A newer release:** replace `source/`, `KIT-SHA256SUMS` and `VERSION` together, never single files, and only when the owner takes something over from it.

## Config repo on the host

- **Problem:** a host set up by hand can't be rebuilt, and nobody knows what changed when.
- **Shape:** compose files and copies of the host's own config files in one folder (`~/stacks`) tracked in git. A collect script copies the live host files in; a save script runs collect and commits. A second copy of the repo lives off the host (pulled to the admin computer).
- **Rules:** secrets stay out of git (env files ignored, values in the password manager); every change is followed by a commit with a message saying what changed; a rebuild uses only the repo and the backups.

## Read-only reports through a forced command

- **Problem:** Claude needs to see a host's health without getting a shell.
- **Shape:** a dedicated SSH user whose key is restricted to one client address and one forced command; the command accepts only fixed report names and prints fixed output. A small MCP server on the admin computer wraps the SSH call; the SSH agent asks the owner to approve every call.
- **Rules:** no shell, no `docker` group, no file contents beyond single named keys. No sudo except one fixed command without arguments: in this kit the report user `claude-ro` may run `pi-report ""` as root without a password, and that is the only `NOPASSWD` rule anywhere in the setup.

## Isolated MCP container behind an SSH bridge

- **Problem:** an MCP server needs an API token for a service (Home Assistant) but must not be a new door into the network.
- **Shape:** the MCP server runs in a container on its own Docker network without LAN or internet access (egress blocked in `DOCKER-USER`), its port bound to `127.0.0.1` only. Claude Desktop reaches it through an SSH user whose forced command is a small standard-library bridge to that port. The token lives in an env file on the host; the MCP path contains a random secret that can be rotated.
- **Rules:** images pinned by digest; the service account behind the token has only the rights it needs; writes always need the owner's OK in the chat.

## Audit first, then hardening with held items

- **Problem:** hardening an existing host can break what runs on it.
- **Shape:** a read-only audit lists users, SSH, ports, firewall, containers and services as names and states, never values, and ends with findings. Hardening runs in stages; each risky stage pauses for a test from a second window and undoes itself on failure. On an existing host only additive changes run by themselves; anything that replaces or removes something is held under an ID until the owner accepts or keeps it. A rollback snapshot comes first.
- **Rules:** backups are off the host and checked before the first change; DNS-affecting changes are grouped and announced with their downtime.

## Pulled and checked backups

- **Problem:** backups that stay on the host die with it; backups nobody opened may not restore.
- **Shape:** each service writes its own backup on a schedule; the admin computer pulls them; a check script reads every file fully and confirms the required parts; a heartbeat raises an alert when a backup is overdue; a restore test is scheduled.
- **Rules:** encryption keys live in the password manager, not next to the backups; a restore uses only a file whose hash was recorded.

## Read-only exports from appliances

- **Problem:** routers and controllers hold the network design, but their exports can contain keys and passphrases.
- **Shape:** a script on the admin computer calls only GET on a fixed list of API paths, takes the API key at a hidden prompt, removes fields named like secrets, masks long tokens and pins the device's certificate for the run. What the API doesn't offer comes from screenshots of named pages.
- **Rules:** the key gets the shortest expiry and is deleted after the run; pages that show secrets are never captured.

## Pinned images and deliberate updates

- **Problem:** `latest` changes under you.
- **Shape:** every image pinned by tag and digest; updates one at a time, the digest taken from the actual pull, with a backup first.

## The admin computer as the only access path

- **Problem:** every extra way in is something to defend.
- **Shape:** SSH keys only, held by a password manager's SSH agent; hosts accept the Claude users only from the admin computer's fixed address; the everyday account on the admin computer is a standard user; no remote access from outside the home.

## Documentation as shared memory

- **Problem:** chats and Claude's memory are neither complete nor precise.
- **Shape:** one note per host and topic, decisions with their reasons, open tasks, findings recorded as risks rather than acted on. Before something new is built, existing work is researched first ([[Working with Claude#New projects: look for existing work first]]). The rules for Claude live in one note whose hash is pinned in the project instructions, out of reach of anything that can write to the vault.
