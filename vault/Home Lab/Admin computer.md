---
tags: [homelab, client]
updated: {{TODAY}}
---

# Admin computer

The computer that runs Claude Desktop, 1Password and the SSH access to the Pi: **{{PC_OS}}** (`windows` or `macos`), address `{{CLIENT_IP}}` (held by: `{{CLIENT_IP_HELD}}`, a `reservation` in the router or `static` on the computer; the Pi's admin user and Claude's SSH users only accept this address), user folder `{{PC_USER}}`. Back to [[Home Lab]].

This note has a Windows part and a macOS part. Delete the part that doesn't apply in Phase 11 (review).

## Common

- **SSH:** the SSH config defines `{{PI_HOST}}`, `{{PI_HOST}}-mcp` and `{{PI_HOST}}-report`, each with its own public key file (`IdentityFile ~/.ssh/<name>.pub`, `IdentitiesOnly yes`). The private keys stay in 1Password
- **1Password agent:** offers only the keys listed in `agent.toml`: one `[[ssh-keys]]` block per key (`item` + `vault = "{{OP_VAULT}}"`). After a change quit 1Password and reopen it. **Never rename a key item**: the file finds them by name. Symptom of a mismatch: "The agent has no identities"
- **Public key files:** the 1Password "Download" button may produce no file; step 2.6 writes them from the clipboard
- **`pi_report`** asks 1Password for approval on every call (each is a new SSH connection, so "remember approval" doesn't help)
- **Claude Desktop config:** holds the app's own settings too (for example `remoteChatFolderGrants`): **merge** `mcpServers`, never replace the file, back it up first, and never paste the whole file into a chat (show its structure only). The setup added the entries `{{PI_HOST}}-home-assistant` and `{{PI_HOST}}-report` with the kit's config tool (dry run, then apply with Claude quit; backup next to the file): [[Setup/09 Claude Desktop]]. Later changes follow the same order: back up, show the structure, quit Claude completely, change, start Claude, check the structure again
- **Tool permissions:** read tools may be allowed permanently; **never "Always allow" for Home Assistant write tools** or `pi_report`
- **Folder access:** only the `Home Lab` folder of the vault, not the whole vault
- **Scripts that run on this computer live outside the vault** (Claude can edit the vault). Copies travel in the Pi's config repo (`~/stacks/windows/`, `~/stacks/mac/`)

## Windows

Hardening: [[Setup/12 Admin computer hardening#Windows]].

| Item | State |
|---|---|
| Edition | TODO: Windows Home or Pro, version |
| Accounts | Everyday account `{{PC_USER}}` is a **standard user**; admin only via local `pcadmin` (password in 1Password `PC admin`) |
| UAC | Always notify |
| Remote Assistance | Off (Home has no Remote Desktop host) |
| Defender | Real-time, cloud protection, **Tamper Protection** on |
| SmartScreen / PUA blocking | On |
| Firewall | On for all profiles; network profile **Public** |
| Updates | Windows Update automatic; `winget upgrade --all` now and then as admin |
| Disk encryption | TODO: Device Encryption / BitLocker yes or no (recovery key in 1Password) |
| 1Password | Windows Hello unlock, auto-lock; SSH agent on, Windows `ssh-agent` service disabled |

- SSH config: `%USERPROFILE%\.ssh\config`; no `IdentityAgent` line needed (OpenSSH uses the pipe the 1Password agent serves)
- `agent.toml`: `%LOCALAPPDATA%\1Password\config\ssh\agent.toml` (1Password creates it; edit, don't recreate)
- Claude Desktop config: place depends on version and install type (Microsoft Store: `%LOCALAPPDATA%\Claude-Data\anthropicpbc.claude_<id>\claude_desktop_config.json`; other installs: `%APPDATA%\Claude\`). Find it through Settings → Desktop app → Extensions → Local MCP servers → **Edit config** (older: Settings → Developer → Edit Config); it opens the folder. Paths in JSON need doubled backslashes. TODO: path on this PC

| Script | Path | Runs |
|---|---|---|
| Report server | `%USERPROFILE%\mcp\{{PI_HOST}}-report\server.py` | Started by Claude Desktop, entry `{{PI_HOST}}-report` (optional) |
| Backup pull | `%USERPROFILE%\mcp\pull-backups.ps1` | By hand, monthly and before updates |
| Backup file check | `%USERPROFILE%\mcp\check-backup.ps1` | By hand, before a restore or wipe and quarterly (read-only) |
| Off-PC mirror of the vault | `%USERPROFILE%\mcp\offpc-mirror-vault.ps1` | Scheduled task "Home Lab - mirror vault" at sign-in (optional) |
| Off-PC copy of the backups | `%USERPROFILE%\mcp\offpc-copy-backups.ps1` | Scheduled task "Home Lab - copy backups" at sign-in (optional) |

Quirks: PowerShell 5.1 shows UTF-8 text in the wrong characters (for example `JÃ¶rg`; the files are fine); never redirect binary output with `>` in PowerShell 5.1.

## macOS

Hardening: [[Setup/12 Admin computer hardening#macOS]]. Apple Silicon (Homebrew's installer package supports only Apple Silicon).

| Item | State |
|---|---|
| Model and macOS version | TODO |
| Accounts | Everyday account `{{PC_USER}}` is a **standard user**; admin only via `macadmin` (password in 1Password `PC admin`) |
| FileVault | On, recovery key in 1Password |
| Firewall | On, stealth mode on |
| Updates | Automatic (macOS, security responses, App Store); `brew upgrade` now and then |
| Sharing | All sharing services off; AirDrop contacts only |
| Gatekeeper | App Store and identified developers |
| 1Password | Touch ID unlock, auto-lock; SSH agent on |
| Homebrew | Installed with the `.pkg` from Homebrew's GitHub release, in `/opt/homebrew`, owned by `{{PC_USER}}` |

- SSH config: `~/.ssh/config` with `IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"` in each of the three host blocks (macOS' own agent doesn't know these keys). Check the agent with `SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock ssh-add -l`; a plain `ssh-add -l` asks macOS' agent and shows nothing
- `agent.toml`: `~/.config/1Password/ssh/agent.toml`
- Claude Desktop config: `~/Library/Application Support/Claude/claude_desktop_config.json` (Settings → Developer → Edit Config). Logs: `~/Library/Logs/Claude/`
- **Local Network permission:** macOS asks once whether Claude may find devices on the local network: allow it. If `ssh -T {{PI_HOST}}-mcp` works in Terminal but not from Claude: System Settings → Privacy & Security → Local Network → Claude on
- Vault `{{VAULT}}`: `{{VAULT_PATH}}`, with these notes in `Home Lab`. How it is backed up (iCloud, Time Machine) is recorded in [[Backups and Recovery]] (step 10.4). Backups: `pull-backups.sh` writes to iCloud Drive (`Home Lab Backups/{{PI_HOST}}`) unless a folder is given. iCloud mirrors deletions; Time Machine keeps older versions

| Script | Path | Runs |
|---|---|---|
| Report server | `~/mcp/{{PI_HOST}}-report/server.py` | Started by Claude Desktop with uv, entry `{{PI_HOST}}-report` (optional) |
| Backup pull | `~/mcp/pull-backups.sh` | By hand (`bash ~/mcp/pull-backups.sh`), monthly and before updates |
| Backup file check | `~/mcp/check-backup.sh` | By hand (`bash ~/mcp/check-backup.sh <file>`), before a restore or wipe and quarterly (read-only) |
