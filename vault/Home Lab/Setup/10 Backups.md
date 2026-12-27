---
tags: [homelab, setup]
phase: 10
---

# 10 Backups

Copy the Pi's backups to the PC, prove the config repo can be restored, and optionally keep a second copy off the PC. About 25 minutes. Rules: [[Start here]]. Details: [[Backups and Recovery]]. Next: [[Setup/11 Final check and handover]].

**Module · Needs:** `backups` (10.1 only with `ha`, 10.2, 10.4, 10.5), needs `pi-base` and `pihole` or `ha`; `pi-base` (10.3 restore check of the config repo, 10.6).

## 10.1 Fresh HA backup

The backup from 7.3 is older than Claude's user (7.4), its token (7.5) and the automations (9.7), so restoring it would not bring back the state the setup has reached. Make a fresh one now: Settings → System → Backups → **Backup now**, with the automatic backup settings, and wait until it is listed. The page directly:

```text
http://{{PI_IP}}:8123/config/backup/overview
```

- **Expect:** a new entry with today's date and the current time on **This system**, type **Automatic**. The older entries from 7.3 stay (the setting keeps 3).

## 10.2 Pull to the PC

1Password asks to approve the `{{PI_HOST}} admin` key.

**Windows** (PowerShell, normal):
```powershell
# Copy the config repo bundle, the Pi-hole exports and the HA backups from the Pi to this PC
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\mcp\pull-backups.ps1"
```

**macOS** (Terminal; writes straight to iCloud Drive, folder `Home Lab Backups/{{PI_HOST}}`):
```bash
# Copy the config repo bundle, the Pi-hole exports and the HA backups from the Pi to iCloud Drive
bash ~/mcp/pull-backups.sh
```

- **Expect:** `bundle ok`, the Teleporter zip and the HA `.tar` file(s) copied, `Done: ...` with the target folder. HA backup files are readable by the admin user, so they copy without a workaround.
- **Another target folder:** both scripts take the destination as their first argument, for a test run or a target outside the default: `bash ~/mcp/pull-backups.sh "<full path>"` on the Mac, `-Dest "<full path>"` added to the Windows line. If the user wants that, show the changed box as a deviation, record the folder under Deviations in [[Setup/Progress]], and use the same folder in 10.3 and 10.4.

## 10.3 Restore check on the Pi

Proves the bundle on the PC is a complete copy of the config repo, with the same tools a rebuild uses. Two boxes: send the newest bundle to the Pi, then check it there.

**Windows** (PowerShell, normal):
```powershell
# Send the newest config bundle to the Pi's /tmp for the restore check
$ErrorActionPreference = "Stop"; $b = Get-ChildItem "$env:USERPROFILE\Backups\{{PI_HOST}}\config-bundles\*.bundle" | Sort-Object LastWriteTime | Select-Object -Last 1; scp $b.FullName "{{PI_HOST}}:/tmp/restore-test.bundle"; if ($LASTEXITCODE -ne 0) { throw "scp failed" }; "sent $($b.Name)"
```

**macOS** (Terminal):
```bash
# Send the newest config bundle to the Pi's /tmp for the restore check
B="$(ls -1t "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/config-bundles/"*.bundle | head -n 1)" && scp "$B" {{PI_HOST}}:/tmp/restore-test.bundle && echo "sent $(basename "$B")"
```

- **Where:** Pi session.

```bash
# Clone the bundle into a temporary folder (removed by the box itself), check every object, compare with the live repo
if [ ! -f /tmp/restore-test.bundle ]; then echo "no bundle in /tmp: run the first box of this step again"; else ( d="$(mktemp -d)" && trap 'rm -rf "$d"' EXIT && git -c init.defaultBranch=main clone -q /tmp/restore-test.bundle "$d/repo" && git -C "$d/repo" fsck --full && echo "bundle: $(git -C "$d/repo" rev-parse HEAD)" && echo "live:   $(git -C ~/stacks rev-parse HEAD)" ); fi
```

- **Expect:** `fsck` prints its progress lines and no error, then the two hashes, which are equal. (`git bundle verify` needs a repository around it and fails in `/tmp`; cloning is the real test.) If the live hash is newer: a commit happened after the pull; pull again and repeat.
- The box can be run again as often as needed: the sent bundle stays in `/tmp` (the Pi clears `/tmp` by itself, at the latest at its next restart; nothing has to be deleted by hand). `no bundle in /tmp`: the first box has not run since the last restart.

## 10.4 The PC's own backup

The copies on the admin computer count only if it is backed up itself: the backups folder from 10.2 and the whole vault `{{VAULT_PATH}}`.

**Windows:** ask what the user has (File History to an external disk, OneDrive, another backup tool) and check together that it covers `%USERPROFILE%\Backups` and the whole vault. If the vault is not in a synced or backed-up folder, the off-PC copies in 10.5 are the way to get it off the computer. Two things to ask about any backup tool, neither tested by the kit on Windows: files that a sync client keeps only online (OneDrive's Files On-Demand) are not on the disk, so find out whether the backup holds them; and one file that has changed since the last backup is restored and compared, as the proof.

**Mac** (Terminal, read-only):

```bash
# Read-only: whether the vault and the backups folder sit in iCloud Drive, and which Time Machine destinations exist
for p in "{{VAULT_PATH}}" "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}"; do case "$p" in "$HOME/Library/Mobile Documents/"*) w="iCloud Drive";; "$HOME/Desktop/"*|"$HOME/Documents/"*) w="Desktop or Documents (in iCloud only if Desktop & Documents Folders is on)";; *) w="local folder (not in iCloud)";; esac; [ -e "$p" ] && echo "$p: $w" || echo "$p: not there"; done; tmutil destinationinfo 2>&1 | grep -E '^(Name|Kind)|No destinations'
```

- **Expect and ask:** one line for the vault, one for the backups folder (`not there` if 10.2 pulled into another folder: ask which, and whether it is in iCloud), then the Time Machine destinations or `No destinations configured`. For a vault under Desktop or Documents ask whether **Desktop & Documents Folders** is on (System Settings → your name → iCloud → iCloud Drive). Record in [[Backups and Recovery]] (Off-PC copies) where the vault and the backups live and the Time Machine target.
- **Encryption (suggest once, the user decides):** with the vault or the backups in iCloud, recommend Apple's **Advanced Data Protection** (System Settings → the user's name → iCloud): iCloud Drive is then encrypted end to end, so Apple can't read the notes or the Pi-hole exports. Say what it costs before the user turns it on: Apple can no longer help to get the data back, so a recovery contact or a recovery key is required (the key belongs in the password manager), every device on the account needs a current system version, iCloud.com access is off until the user turns it back on, and Apple doesn't offer it in every country. Check Apple's current support page for the requirements. Record the choice in [[Decisions]]; without it, as an accepted risk.
- **Rules:** something in iCloud is off the computer, but iCloud mirrors deletions, so **Time Machine** (to an external disk or a network drive) should run too, for older versions. A vault or backups folder that is neither in iCloud nor covered by Time Machine exists only on this Mac: suggest Time Machine or moving the vault into iCloud (Obsidian's iCloud folder; that changes `VAULT_PATH`: before any later box, update the Values table in [[Setup/Progress]] and the notes that name the old path).

**Mac, with any Time Machine setup** (Terminal, read-only). Time Machine's own schedule to an external disk or a network drive is the normal way and needs nothing from the kit. These checks apply to it too; offer them, the user decides:

```bash
# Read-only: count the files that iCloud Drive keeps only in the cloud (a size, but no blocks on this disk)
find ~/Library/Mobile\ Documents ~/Desktop ~/Documents -type f -size +0 -exec stat -f '%b %z' {} + 2>/dev/null | awk '$1==0 {n++; s+=$2} END {printf "%d files, %.2f GB not on disk\n", n+0, s/1e9}'
```

- **Expect:** `0 files, 0.00 GB not on disk`. macOS may ask whether Terminal may read these folders.
- **If not:** those files are in no backup of this Mac, because they are not on it. With **Optimise Mac Storage** off (System Settings → the user's name → iCloud) macOS downloads them again; the box says how much disk space that takes. The user decides; with it left on, record in [[Backups and Recovery]] that these files exist only in iCloud. Run the box again until it prints `0 files`.
- **One restore as the proof:** pick a file that has changed since the last backup, restore the older version with Time Machine to another folder and compare the two. A file that has not changed only proves a copy. "Keep Both" puts the restored file next to the original: remove it afterwards when the folder syncs. Record date, file and result in [[Backups and Recovery]].
- **A network drive as the destination:** if Time Machine does not list the share, mount it in Finder first (Go → Connect to Server), then add it. Time Machine warns about a share smaller than twice the Mac's internal disk, so settle a quota on the NAS before adding. If a pull on this Mac reads from the same NAS, both use one NAS user: [[Patterns#The Mac's own backup at a set time]].
- **A set time, or an alert when the backup is overdue:** only if the user wants one. The example `timemachine-after-pull.sh` is the starting point, in the same block of [[Patterns]]; it says where it has run.

If there is no such backup on either system, add an item to [[Open Tasks]].

## 10.5 Off-PC copies (Windows: recommended)

**Mac:** no copy scripts; 10.4 settled where the vault and the backups live. If they are in iCloud and off-PC copies were agreed, Claude still creates the **yearly cleanup reminder** below (old backups pile up in iCloud too), then continue with 10.6.

**Windows:** recommended, because the vault and the pulled backups otherwise exist only on this PC; skip it only if the user said no in Phase 1 (then 10.4's backup of the PC is the only copy: say so). Two scheduled tasks run at sign-in, in the user's own account (no admin needed, keeps working after Phase 12):
- **Vault:** the whole vault `{{VAULT}}` (all folders, not only `Home Lab`), one-way mirror into a synced folder (exact copy; deletions follow).
- **Backups:** add-only copy into a synced folder (new files only; nothing there is ever deleted or overwritten, so damage on the PC can't reach it).

Ask for the two target folders, for example `%USERPROFILE%\iCloudDrive\{{VAULT}} vault` and `%USERPROFILE%\iCloudDrive\Home Lab Backups`, or folders under `%USERPROFILE%\OneDrive`.

**Encryption (suggest once, the user decides).** The copies hold the notes (network layout, addresses, names) and the Pi-hole exports, which are not encrypted themselves; Home Assistant backups are. Explain the choices in plain words and record the answer in [[Decisions]]:
- **iCloud Drive with Advanced Data Protection** (for users with an Apple device, where it is turned on): end-to-end encryption, Apple can't read the files. Its cost: Apple can't help to get the data back, so a recovery contact or recovery key is required; see 10.4.
- **OneDrive:** encrypted on Microsoft's servers, but Microsoft holds the keys; Personal Vault adds a second sign-in step, not encryption only the user can open. To keep the content from the provider, the files must be encrypted on the PC before they are copied, with a tool the user installs (research current, maintained options with sources and say how each works with a scheduled copy: a tool that must be unlocked by hand makes the task fail while it is locked). This is more fragile than the other choices; say so.
- **Unencrypted copy:** works, recorded as an accepted risk (the provider, or someone with access to the account, can read the notes and exports).
- **No cloud copy:** then only the PC's own backup (10.4) protects the vault.

- **Where:** PowerShell (normal). Replace both `<...>` markers with the agreed full paths.

```powershell
# Register the two sign-in tasks for the off-PC copies, run them once and show their result
$ErrorActionPreference = "Stop"; $vaultTarget = "<vault target folder>"; $backupTarget = "<backup target folder>"; $u = "$env:USERDOMAIN\$env:USERNAME"; $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10); foreach ($t in @(@("Home Lab - mirror vault", "offpc-mirror-vault.ps1", $vaultTarget, "PT3M"), @("Home Lab - copy backups", "offpc-copy-backups.ps1", $backupTarget, "PT5M"))) { $trg = New-ScheduledTaskTrigger -AtLogOn -User $u; $trg.Delay = $t[3]; $act = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$env:USERPROFILE\mcp\$($t[1])`" -Target `"$($t[2])`""; Register-ScheduledTask -TaskName $t[0] -Trigger $trg -Action $act -Settings $set -Force | Out-Null; Start-ScheduledTask -TaskName $t[0] }; Start-Sleep -Seconds 30; Get-ScheduledTask -TaskName "Home Lab - *" | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult
```

- **Expect:** both tasks with today's `LastRunTime` and `LastTaskResult 0`; the target folders exist and fill. A result of `267009` means still running: run the last part again after a minute. Logs: `%USERPROFILE%\mcp\logs`.
- Then Claude creates the **yearly cleanup reminder** from [[Home Assistant#Automations]] (shows the YAML first, waits for the OK): add-only copies pile up, so once a year old HA backups and Teleporter zips are deleted by hand, on the PC and in the copy.
- **Instead of the reminder (offer it, the user decides):** the example `scheduled-pull.ps1` can do the copying of the backups. It adds only, checks each file and keeps a set number of each kind, so nothing has to be cleaned up by hand; backups made by hand stay. How to adapt it and where it has run: [[Patterns#Copies off the computer]]. Then the task "Home Lab - copy backups" and the reminder are not needed. The folder that `pull-backups.ps1` fills by hand keeps growing either way.
- Record the targets in [[Backups and Recovery]] and the choice in [[Decisions]].

## 10.6 Commit

- **Where:** Pi session.

```bash
# Record the state after the backup setup (the admin computer's scripts are already in ~/stacks/windows and ~/stacks/mac)
cd ~/stacks && ./save.sh "Backups: pull, restore check, off-PC copies"
```

- **Expect:** a commit, or `No changes.`; both are fine.
