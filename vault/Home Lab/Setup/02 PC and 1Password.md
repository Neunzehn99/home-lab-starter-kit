---
tags: [homelab, setup]
phase: 2
---

# 02 PC and 1Password

Install the programs while the everyday account is still an administrator, and do all of 1Password in one sitting: every item, every SSH key, the agent settings, one restart. About 45 minutes. Rules: [[Start here]]. Next: [[Setup/03 Router]].

**Module · Needs:** `admin`, needs `vault`.

Values for this home: [[Home Lab]] and [[Setup/Progress]].

## 2.1 Check Kit\pc

- **Where:** Windows: PowerShell (normal). Mac: Terminal. Changes nothing.

**Windows:**
```powershell
# Check the rendered PC files against their list, and print the list's hash
$ErrorActionPreference = "Stop"; $d = "{{VAULT_PATH}}\Home Lab\Kit\pc"; $bad = 0; foreach ($l in Get-Content "$d\SHA256SUMS") { $h, $p = $l -split '  ', 2; if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $d $p.Substring(2))).Hash.ToLower() -ne $h) { "CHANGED: $p"; $bad++ } }; "changed: $bad"; "pc/SHA256SUMS: " + (Get-FileHash -Algorithm SHA256 "$d\SHA256SUMS").Hash.ToLower()
```

**macOS:**
```bash
# Check the rendered files for this computer against their list (only problems are listed), and print the list's hash
V="{{VAULT_PATH}}/Home Lab"; ( cd "$V/Kit/pc" && { n="$(shasum -a 256 -c SHA256SUMS 2>/dev/null | grep -vc ': OK$')"; shasum -a 256 -c --quiet SHA256SUMS; echo "changed: $n"; echo "pc/SHA256SUMS: $(shasum -a 256 SHA256SUMS | cut -d' ' -f1)"; } )
```

- **Expect:** `changed: 0`, and the hash equals `Kit/pc/SHA256SUMS` in [[Setup/Progress]]. Any other number comes with one line per changed or missing file above it. The Mac box runs in brackets (a subshell), so the Terminal window stays in the folder it was in.
- **If not:** stop; something changed the kit after rendering. Find out what before continuing.

## 2.2 Programs

**Windows** (PowerShell, normal):

- **Where:** PowerShell (normal). Installers may show a Windows prompt ("Do you want to allow this app to make changes"): the everyday account is still an admin, so click Yes.
- **What it does:** installs 1Password, Raspberry Pi Imager and uv (runs the optional report server later) with winget, which checks each installer's hash. Programs already installed are reported and skipped.

```powershell
# Install 1Password, Raspberry Pi Imager and uv (skips what is already installed)
foreach ($id in "AgileBits.1Password", "RaspberryPiFoundation.RaspberryPiImager", "astral-sh.uv") { winget install -e --id $id --accept-source-agreements --accept-package-agreements; "== $id exit $LASTEXITCODE" }
```

- **Expect:** each ends with "Successfully installed" or "Found an existing package already installed". `uv` works only in a **new** PowerShell window from now on.
- Obsidian and Claude Desktop are already installed (Phase 1).

**macOS:** Homebrew first, from its installer package (no script from the internet run in Terminal). It supports Apple Silicon only and installs to `/opt/homebrew`.
1. In the browser: github.com/Homebrew/brew/releases/latest → under Assets download **Homebrew.pkg** (or the versioned `Homebrew-<version>.pkg`).
2. Open it, follow the installer (asks for the Mac's password; the account is still an administrator). It may ask to install Apple's command line tools: allow it.

Then, in Terminal:

```bash
# Put Homebrew on the PATH for new Terminal windows (once), turn its analytics off, install uv, 1Password and Raspberry Pi Imager, each only if missing
grep -q 'brew shellenv' ~/.zprofile 2>/dev/null || echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile; eval "$(/opt/homebrew/bin/brew shellenv)"; brew analytics off; command -v uv >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install uv; [ -d /Applications/1Password.app ] || brew install --cask 1password; [ -d "/Applications/Raspberry Pi Imager.app" ] || brew install --cask raspberry-pi-imager; brew --version | head -1; command -v uv
```

- **Expect:** a Homebrew version and the path of `uv` (`/opt/homebrew/bin/uv` when this box installed it). A `uv` that is already on the computer is kept exactly as it is, never upgraded: another setup on this computer may depend on its version (`brew install` would upgrade an outdated one). Installing an app may ask for the Mac's password.

## 2.3 1Password settings

1Password desktop app → Settings (user name top left → Settings):

| Page | Setting |
|---|---|
| Security | Unlock using Windows Hello (Windows) or Touch ID (Mac): on. Auto-lock: when the computer locks, and after a few minutes idle |
| Developer | **Use the SSH Agent**: on. "Ask approval for each new application": on. "Remember key approval": until 1Password locks |
| Developer | Display key names when authorizing connections: on |

Turning on the SSH agent makes 1Password create its own `agent.toml` on Windows (changed in 2.7). On the Mac, 1Password offers to edit the SSH config for you: skip that, 2.9 adds the agent per host.

## 2.4 Items and SSH keys

Create every item now, in the 1Password vault from `OP_VAULT` ([[Setup/Progress]]), with **generated** passwords (1Password's generator, 20+ characters). Later steps only copy from them. Names must match exactly: `agent.toml` finds the keys by name, so never rename a key item later.

| Item name | Type | Used for |
|---|---|---|
| `PC admin` | Password | Admin account `pcadmin` (Windows) or `macadmin` (Mac), Phase 12 |
| `Router` | Login | The router's admin login ({{ROUTER_NAME}}). If it already exists under another name or in another vault, keep that one copy and record its name in [[Setup/Progress]] instead of making a second. With `ROUTER_CHANGES=no` the login belongs to the router's owner: no item |
| `{{PI_HOST}} admin password` | Password | The Pi user `{{PI_USER}}` (Imager, sudo) |
| `{{PI_HOST}} admin` | SSH Key, **Ed25519** (New Item → SSH Key → Add Private Key → Generate New Key) | SSH as `{{PI_USER}}` |
| `{{PI_HOST}} claude-ha` | SSH Key, Ed25519 | Claude to Home Assistant |
| `{{PI_HOST}} claude-ro` | SSH Key, Ed25519 | Claude read-only reports (optional later, create it anyway) |
| `Pi-hole web` | Password | Pi-hole web UI |
| `HA owner` | Login | Home Assistant owner account; the backup emergency kit is attached here in Phase 7 |
| `HA claude-mcp` | Login, username `claude-mcp` | Home Assistant user for Claude |
| `HA MCP token` | Password, empty for now | Filled in Phase 7 |

**Check before 2.5** (ask the user to look, or for a screenshot of the vault's item list with no item opened; a wrong name shows only in 2.8 otherwise):

- The 1Password vault is called exactly `{{OP_VAULT}}`.
- The three SSH key items have exactly the names in the table: no prefix, no suffix, same spaces.
- No home lab item of this setup sits in another vault (for example Personal, or the vault of another home lab), and no test items are mixed in.
- An item kept under another name (the `Router` row) is recorded in [[Setup/Progress]] under Deviations as "item-name mapping".

**Modules:** the items `HA owner`, `HA claude-mcp` and `HA MCP token` are needed only with the module `ha` (the last two only with `claude-ha`), `Pi-hole web` only with `pihole`; leave out what this setup does not have. The three SSH key items are always created, whatever the modules: 2.6, 2.7 and 2.9 handle all three.

**Adopt** (`MODE: adopt`): `{{PI_HOST}} admin password`, `Pi-hole web` and `HA owner` get the **existing** passwords and login of the old Pi instead of generated ones; the user types them into 1Password, never into the chat. With `user.pi` (a new admin user, [[Setup/04A Adopt existing Pi]] A.3) the admin password is generated as usual, and the old account gets an item of its own, `{{PI_HOST}} pi password (old)`, with the password `pi` has today: A.3 needs it for `sudo`, and the item is deleted when `pi` is locked ([[Open Tasks]]). A password the user doesn't know any more: the Pi's own (sudo) is set new in 04A; the Pi-hole web password is not needed for the export (R.1, way A) and is set in Phase 6; Home Assistant's in Phase 7.

## 2.5 Windows ssh-agent service off

**Windows only** (Mac: skip, nothing to do).

- **Where:** **PowerShell as administrator** (Start → type "PowerShell" → right-click → Run as administrator; confirm the prompt).
- **Why:** Windows' own agent competes with 1Password for the same connection point.

```powershell
# Stop and disable the Windows OpenSSH agent service so the 1Password agent is used
Get-Service ssh-agent | Stop-Service; Set-Service ssh-agent -StartupType Disabled; Get-Service ssh-agent | Select-Object Status, StartType
```

- **Expect:** `Stopped  Disabled`. Close this admin window.

## 2.6 Public key files

The private keys never leave 1Password; ssh needs only the public halves as files. The "Download" button for public keys may produce no file, so the box reads them from the clipboard.

- **Where:** Windows: PowerShell (normal). Mac: Terminal.
- **How:** paste and run the box; it waits. For each key it names: open that item in 1Password, click **Copy** next to the **public key**, return to the window, press Enter. It refuses anything that isn't an ed25519 public key (for example the private key).

**Windows:**
```powershell
# Write the three public keys from the clipboard into .ssh, one after the other
$ErrorActionPreference = "Stop"; $ssh = "$env:USERPROFILE\.ssh"; New-Item -ItemType Directory -Force $ssh | Out-Null; foreach ($k in @(@("{{PI_HOST}}-admin", "{{PI_HOST}} admin"), @("{{PI_HOST}}-claude-ha", "{{PI_HOST}} claude-ha"), @("{{PI_HOST}}-claude-ro", "{{PI_HOST}} claude-ro"))) { Read-Host "In 1Password, copy the PUBLIC key of '$($k[1])', then press Enter here" | Out-Null; $v = (Get-Clipboard -Raw).Trim(); if ($v -notmatch '^ssh-ed25519 [A-Za-z0-9+/=]+( .*)?$') { throw "Clipboard holds no ed25519 public key for $($k[1])" }; $f = "$ssh\$($k[0]).pub"; if (Test-Path $f) { if ((Get-Content -Raw $f).Trim() -ceq $v) { "$($k[0]).pub unchanged (same key): $(ssh-keygen -lf $f)"; continue }; $b = "$f.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"; Move-Item $f $b; "old $($k[0]).pub kept as $(Split-Path -Leaf $b)" }; Set-Content -Encoding Ascii -Path $f -Value $v; "$($k[0]).pub written: $(ssh-keygen -lf $f)" }
```

**macOS:**
```bash
# Write the three public keys from the clipboard into ~/.ssh, one after the other
mkdir -p ~/.ssh && chmod 700 ~/.ssh && for k in "{{PI_HOST}}-admin|{{PI_HOST}} admin" "{{PI_HOST}}-claude-ha|{{PI_HOST}} claude-ha" "{{PI_HOST}}-claude-ro|{{PI_HOST}} claude-ro"; do f="${k%%|*}"; item="${k#*|}"; printf "In 1Password, copy the PUBLIC key of '%s', then press Enter here " "$item"; read -r _; v="$(pbpaste | head -n 1 | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"; if ! printf '%s' "$v" | grep -Eq '^ssh-ed25519 [A-Za-z0-9+/=]+( .*)?$'; then echo "Clipboard holds no ed25519 public key for $item"; break; fi; if [ -f ~/.ssh/"$f".pub ]; then if [ "$(tr -d '\r' < ~/.ssh/"$f".pub | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')" = "$v" ]; then echo "$f.pub unchanged (same key): $(ssh-keygen -lf ~/.ssh/"$f".pub)"; continue; fi; b=~/.ssh/"$f".pub.bak-$(date +%Y%m%d-%H%M%S); mv ~/.ssh/"$f".pub "$b" && echo "old $f.pub kept as ${b##*/}"; fi; printf '%s\n' "$v" > ~/.ssh/"$f".pub; echo "$f.pub written: $(ssh-keygen -lf ~/.ssh/"$f".pub)"; done
```

- **Expect:** three lines `... .pub written: 256 SHA256:<fingerprint> <comment> (ED25519)` (`<comment>` reads `no comment` for a key generated in 1Password, which copies the public key without one; that is not a cut-off copy). Compare each `SHA256:...` value with the **fingerprint** field of that item in 1Password: every one must match its own item, and the three must differ from each other. (The first characters of a key prove nothing: every ed25519 public key starts the same.) When run again: `unchanged (same key)` with the same fingerprint. A line `old ... .pub kept as ....bak-<date>` means a file of that name existed with another key (an earlier attempt, or another home lab with the same host name): tell the user; nothing was deleted.
- **If not:** an error names the key; run the box again. `... is not a public key file` instead of a fingerprint: the clipboard held something that starts like a key but is not a whole one; copy the public key again and run the box again (it replaces the file and keeps the broken one as `.bak-<date>`).

## 2.7 agent.toml

1Password offers only the keys listed in its `agent.toml`, and by default only from the Personal vault. Boxes A and B back up the file 1Password created and replace its content with one block per key. Use **A** normally; use **B** if the user needs other SSH keys from the Personal vault (asked in 1.5). Use **C** when this computer already runs a home lab (1.3): it keeps every existing block and adds this home lab's three.

- **Where:** Windows: PowerShell (normal). Mac: Terminal. The live file is `%LOCALAPPDATA%\1Password\config\ssh\agent.toml` on Windows (1Password creates it) and `~/.config/1Password/ssh/agent.toml` on the Mac, where it may not exist yet; the box creates it. The kit's `Kit/pc/agent.toml` is one file for both systems; its comment at the top names both paths.

**A, Windows** (only the home lab keys):
```powershell
# Back up 1Password's agent.toml and replace it with one block per home lab key
$ErrorActionPreference = "Stop"; $t = "$env:LOCALAPPDATA\1Password\config\ssh\agent.toml"; if (-not (Test-Path $t)) { throw "agent.toml not found: turn on the SSH agent in 1Password first (2.3)" }; Copy-Item $t "$t.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"; Copy-Item "{{VAULT_PATH}}\Home Lab\Kit\pc\agent.toml" $t -Force; Get-Content $t
```

**B, Windows** (home lab keys plus all keys in Personal):
```powershell
# Same as A, plus a block that keeps offering every key from the Personal vault
$ErrorActionPreference = "Stop"; $t = "$env:LOCALAPPDATA\1Password\config\ssh\agent.toml"; if (-not (Test-Path $t)) { throw "agent.toml not found: turn on the SSH agent in 1Password first (2.3)" }; Copy-Item $t "$t.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"; Copy-Item "{{VAULT_PATH}}\Home Lab\Kit\pc\agent.toml" $t -Force; Add-Content -Path $t -Value "`n[[ssh-keys]]`nvault = `"Personal`""; Get-Content $t
```

**A, macOS:**
```bash
# Back up agent.toml if it exists and replace it with one block per home lab key
V="{{VAULT_PATH}}/Home Lab"; T=~/.config/1Password/ssh/agent.toml; mkdir -p ~/.config/1Password/ssh && { [ ! -f "$T" ] || cp "$T" "$T.bak-$(date +%Y%m%d-%H%M%S)"; } && cp "$V/Kit/pc/agent.toml" "$T" && cat "$T"
```

**B, macOS:**
```bash
# Same as A, plus a block that keeps offering every key from the Personal vault
V="{{VAULT_PATH}}/Home Lab"; T=~/.config/1Password/ssh/agent.toml; mkdir -p ~/.config/1Password/ssh && { [ ! -f "$T" ] || cp "$T" "$T.bak-$(date +%Y%m%d-%H%M%S)"; } && cp "$V/Kit/pc/agent.toml" "$T" && printf '\n[[ssh-keys]]\nvault = "Personal"\n' >> "$T" && cat "$T"
```

**C, Windows** (existing home lab: keep every block, add this home lab's three):
```powershell
# Back up agent.toml, then add the three home lab key blocks after the existing ones (stops if one is listed already)
$ErrorActionPreference = "Stop"; $t = "$env:LOCALAPPDATA\1Password\config\ssh\agent.toml"; if (-not (Test-Path $t)) { throw "agent.toml not found: turn on the SSH agent in 1Password first (2.3)" }; $cur = [IO.File]::ReadAllText($t); foreach ($n in @("{{PI_HOST}} admin", "{{PI_HOST}} claude-ha", "{{PI_HOST}} claude-ro")) { if ($cur -match ('(?m)^\s*item\s*=\s*"' + [regex]::Escape($n) + '"')) { throw "agent.toml already lists '$n': stop and ask" } }; $k = [IO.File]::ReadAllText("{{VAULT_PATH}}\Home Lab\Kit\pc\agent.toml"); $k = $k.Substring($k.IndexOf("[[ssh-keys]]")); Copy-Item $t "$t.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"; $sep = "`n"; if ($cur.Length -gt 0 -and -not $cur.EndsWith("`n")) { $sep = "`n`n" }; [IO.File]::AppendAllText($t, $sep + $k, (New-Object System.Text.UTF8Encoding($false))); Get-Content $t
```

**C, macOS:**
```bash
# Back up agent.toml, then add the three home lab key blocks after the existing ones (stops if one is listed already)
V="{{VAULT_PATH}}/Home Lab"; T=~/.config/1Password/ssh/agent.toml; mkdir -p ~/.config/1Password/ssh && touch "$T" && if grep -qE '^[[:space:]]*item[[:space:]]*=[[:space:]]*"{{PI_HOST}} (admin|claude-ha|claude-ro)"' "$T"; then echo "agent.toml already lists a {{PI_HOST}} key: stop and ask"; else cp "$T" "$T.bak-$(date +%Y%m%d-%H%M%S)" && { [ ! -s "$T" ] || [ -z "$(tail -c1 "$T")" ] || echo >> "$T"; } && echo >> "$T" && sed -n '/^\[\[ssh-keys\]\]/,$p' "$V/Kit/pc/agent.toml" >> "$T" && cat "$T"; fi
```

- **Expect:** the file content with three `[[ssh-keys]]` blocks (B: four; C: the existing blocks unchanged, then the three new ones), item names `{{PI_HOST}} admin`, `{{PI_HOST}} claude-ha`, `{{PI_HOST}} claude-ro`, vault `{{OP_VAULT}}`. C prints `already lists`: a block for one of these items exists (an earlier attempt or the same host name in another home lab): stop and decide with the user; the file was not changed.

## 2.8 Restart 1Password and check the agent

Quit 1Password completely: Windows: tray icon (bottom right, maybe under ^) → right-click → **Quit 1Password**; Mac: 1Password menu → **Quit 1Password** (Cmd+Q). Start it again and unlock it. Then:

**Windows** (PowerShell, normal):
```powershell
# List the keys the 1Password agent offers
ssh-add -l
```

**macOS** (Terminal): a plain `ssh-add -l` asks macOS' own agent, so point it at 1Password's:
```bash
# List the keys the 1Password agent offers
SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock ssh-add -l
```

- **Expect:** three lines with `(ED25519)` and the key names. On a computer whose `agent.toml` already offers other keys (box C of 2.7, an existing home lab), the three new keys appear among the existing ones. The agent prints each key's fingerprint next to its item name, so this list also proves that the `.pub` files of 2.6 belong to their 1Password items.
- **If not:**
  - "The agent has no identities": a name or the vault in `agent.toml` doesn't match 1Password exactly. Compare letter by letter, fix the item name in 1Password (not the file), restart 1Password again.
  - "Error connecting to agent": SSH agent off in 1Password (2.3), or on Windows the Windows service still running (2.5).

## 2.9 SSH config

- **What it does:** adds the three host entries (`{{PI_HOST}}`, `{{PI_HOST}}-mcp`, `{{PI_HOST}}-report`) to the end of the SSH config, once, starting on a new line; existing entries stay as they are. The Mac version also points each entry at the 1Password agent (`IdentityAgent`).

**Windows** (PowerShell, normal):
```powershell
# Add the Pi's host entries to the SSH config (only if not there yet) and show the file
$ErrorActionPreference = "Stop"; $c = "$env:USERPROFILE\.ssh\config"; if ((Test-Path $c) -and (Select-String -Path $c -Pattern '^Host {{PI_HOST}}$' -Quiet)) { "already present" } else { if ((Test-Path $c) -and (Get-Item $c).Length -gt 0) { $b = [IO.File]::ReadAllBytes($c); if ($b[-1] -ne 10) { Add-Content -Encoding Ascii $c -Value "" } }; Get-Content "{{VAULT_PATH}}\Home Lab\Kit\pc\ssh_config.txt" | Add-Content -Encoding Ascii $c; "added" }; Get-Content $c
```

**macOS** (Terminal):
```bash
# Add the Pi's host entries to the SSH config (only if not there yet) and show the file
V="{{VAULT_PATH}}/Home Lab"; C=~/.ssh/config; touch "$C" && chmod 600 "$C" && if grep -q '^Host {{PI_HOST}}$' "$C"; then echo "already present"; else { [ ! -s "$C" ] || [ -z "$(tail -c1 "$C")" ] || echo >> "$C"; } && cat "$V/Kit/pc/ssh_config_macos.txt" >> "$C" && echo added; fi; cat "$C"
```

- **Expect:** `added` and the three `Host` blocks, each with one `IdentityFile` and `IdentitiesOnly yes` (Mac: plus `IdentityAgent`). The connection test comes in Phase 4. On a computer with an existing SSH config, look once at what stands above the new blocks: ssh takes the first value it finds for each option, so a `Host *` or `Match` block further up can override a setting of the new blocks without any message. Name what such a block sets (option names only) and whether it touches `IdentityFile`, `IdentitiesOnly`, `IdentityAgent`, `User` or `Port`; if it does, decide with the user before Phase 4.
