---
tags: [homelab, backup, recovery]
updated: {{TODAY}}
---

# Backups and Recovery

Back to [[Home Lab]].

## What is protected where

| What | How | Where | When |
|---|---|---|---|
| Home Assistant | HA automatic backup, encrypted, keep 3 | Pi + PC | Daily, pulled to the PC by hand |
| Pi-hole settings and lists | Teleporter timer 05:50, keep 14 | Pi `~/backups/pihole-teleporter` + PC | Daily, pulled by hand |
| Compose files, host configs | git repo `~/stacks` (`save.sh`) | Pi + bundle on the PC | After every change |
| These notes | Obsidian vault | PC (+ optional mirror in a synced folder) | Continuous |
| Optional off-PC copy | Scheduled tasks at sign-in: vault mirrored, backups add-only | TODO: target folders | At every sign-in |
| Secrets | 1Password | 1Password | n/a |

## Pull to the admin computer

Monthly and before every update. Windows, PowerShell:
```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\mcp\pull-backups.ps1"
```
Mac, Terminal:
```bash
bash ~/mcp/pull-backups.sh
```
Copies to `%USERPROFILE%\Backups\{{PI_HOST}}` (Windows) or iCloud Drive → `Home Lab Backups/{{PI_HOST}}` (Mac): config bundle (keeps 12), Teleporter zips, HA backups. Another target folder: the full path as the first argument on the Mac (`bash ~/mcp/pull-backups.sh "<full path>"`), `-Dest "<full path>"` on Windows. Never use `>` in PowerShell for binary data.

## Restore check

Quarterly, and after big changes: send the newest bundle to the Pi and clone it there (same tools as a rebuild, no Git needed on the PC). Boxes: [[Setup/10 Backups]] (10.3). Pass: `git fsck --full` without errors and the same `HEAD` as `~/stacks`. `git bundle verify` is not the test: it needs a repository around it and fails in `/tmp`.

Backup files on the admin computer: `check-backup` reads a Teleporter export or an HA backup to the end and shows what a restore needs (date, HA version, encryption, add-ons), without printing contents. Windows: `powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\mcp\check-backup.ps1" <file>`; Mac: `bash ~/mcp/check-backup.sh <file>`. Pass: `RESULT: OK`. It can't test the HA key; the key is checked against the emergency kit in 1Password (as in [[Setup/04B Rebuild an existing Pi]], R.4).

## Off-PC copies (Windows: recommended)

Mac: no copy scripts. TODO from step 10.4: where the vault `{{VAULT_PATH}}` lives (Obsidian's iCloud folder, iCloud Drive with Desktop & Documents, or local only), whether the backups folder is in iCloud Drive, and the Time Machine target (iCloud mirrors deletions, so Time Machine keeps older versions).

Windows:
- Vault: `offpc-mirror-vault.ps1`, one-way mirror of the whole vault `{{VAULT}}` (exact copy; deletions follow)
- Backups: `offpc-copy-backups.ps1`, add-only (new files only; nothing there is ever deleted or overwritten)
- Scheduled tasks "Home Lab - mirror vault" and "Home Lab - copy backups", at sign-in, in the everyday account (no admin). Logs: `%USERPROFILE%\mcp\logs`
- Add-only copies pile up: the yearly HA reminder (15 January) says to delete old HA backups and Teleporter zips by hand, on the PC and in the copy

## Gaps

- Without the optional off-PC copies, Pi backups exist only on the Pi and on this PC. The PC needs its own backup (File History, OneDrive or similar) covering `%USERPROFILE%\Backups` and the vault. TODO: what covers it
- The pull is manual: if it is not done, the PC copy gets old

## Restore scenarios

| Scenario | Procedure |
|---|---|
| SSD dead / rebuild | [[Runbooks#Rebuild from scratch]] |
| Old system can't be adopted (HA OS, Supervised, native or v5 Pi-hole, 32-bit) | Rebuild: [[Setup/04B Rebuild an existing Pi]], then 6.2a, 7.0 and 7.2a; the old system's files stay in `pre-rebuild` until the new setup's own backups exist |
| HA onboarding restore fails | [[Runbooks#Restore Home Assistant by hand]] |
| HA broken after an update | Old image tag and digest back, `docker compose up -d`; restore the last backup if the new version migrated data |
| Pi-hole config lost | Fresh container + Teleporter import in the web UI, then gravity |
| Config file changed by mistake | `git log`, `git diff`, `git checkout <file>` in `~/stacks` |

> [!warning] Never `rm -rf ~/stacks/homeassistant/config/*`
> The HA backups live inside that folder.
