---
tags: [homelab, backup, recovery, reference]
kit: 2.0.0-beta.8
---

# Backup and recovery best practices

What good backups look like, as goals with a proof each, for any home lab. Claude compares this list with your setup and proposes what is worth doing. It is reference material, not instructions: the rules are in [[Working with Claude]]. The matching goals for hardening are H1, H2, H14, C1, N1, S1, S5 and S7 in [[Hardening best practices]].

## How to use it

- **Start with what you would miss most:** photos, documents, the password manager, then the settings of the services the household depends on. Not everything needs a backup; write down what is left out and why.
- **Start small.** One service with a working copy somewhere else beats a plan for all of them.
- **Reuse before building.** The last section names the kit's scripts for each goal and what to adapt.
- **Your results go into your own notes** ([[Backups and Recovery]], and the steps into [[Runbooks]]), never in here, so a newer version can replace this note.
- **Levels:** core (do it, or decide against it), recommended, optional.

## Goals

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| B1 | core | You know what must not be lost, and where it lives | What nobody listed is found missing after the loss | [[Backups and Recovery]] names every service with its data, and what is left out on purpose |
| B2 | core | Each service writes its own backup on a schedule, with its own export where it has one | The service knows which data belongs together | The newest backup is no older than the schedule says |
| B3 | core | A second copy is on another device, and what you cannot lose has one outside the home | Fire, theft, a power surge or malware takes everything in one place | The file opens on the other device |
| B4 | core | The copy is not a mirror: a deletion or damage at the source does not reach it | A mirror repeats the mistake within a day | A test file deleted at the source is still in the copy |
| B5 | core | Every file is checked after copying, read to its end | A cut-off file looks normal in a list | A shortened test file is refused |
| B6 | core | One restore of each kind has worked | Until then it is a hope, not a backup | Date and result are in your notes |
| B7 | core | The key of an encrypted backup is in the password manager, and you have tried it | Without the key the backup is lost | The key opens the newest backup |
| B8 | core | You hear about it when a backup is missing or old | Backups stop silently | A test alert has arrived |
| B9 | recommended | The account that copies can only read the source; the account that writes cannot reach the copies | One stolen password must not destroy both | Deleting a test file with the copying account is refused |
| B10 | recommended | How many old versions are kept is a decision, and backups made by hand are never removed automatically | Damage is often noticed weeks later | The oldest version is as old as you decided |
| B11 | recommended | Configuration is in files with a history (compose files, host settings), copied off the host | You see what changed and can go back one step | The copy can be cloned, and it matches the live version |
| B12 | recommended | There is a recent export before an update, made while the service runs | It is the way back when an update changes the data | The runbook names it, and it takes seconds, not a planned outage |
| B13 | recommended | The recovery steps are readable when the lab is down | The notes may sit on the device that failed | You have opened them with the host switched off |
| B14 | recommended | Backups that hold passwords or personal data are encrypted, or lie only where nobody else can read them | An export can hold password hashes and lists of devices | Another account cannot open the file |

## Restore, in this order

1. **Stop and look.** What exactly is lost, and since when? Take the newest backup from before that.
2. **Keep the broken state.** Move it aside instead of overwriting it.
3. **Check the backup and its key** before anything is wiped.
4. **Restore into an empty place,** with the same version of the service as the backup, or a newer one.
5. **Test like a user:** log in, look at recent data, use it from another device.
6. **Then update,** and write down what took long or was missing.

## Traps

- **A running database copied as a file** can be damaged in the copy. Use the service's own export, or stop the service for the copy.
- **An export written inside a container** is gone when the container is recreated, for example by the next update. Copy it out right away.
- **The old image alone may not be a way back:** an update can change the database so that the older version no longer reads it. A recent export covers that; a full copy with the service stopped is for data the export leaves out.
- **A new folder may be open to every account on the computer.** On Windows a folder directly under `C:\` usually is. Look at its rights before the first backup with passwords goes in.
- **RAID and sync are not backups.** Both repeat a deletion.
- **An empty source is a failure, not "nothing new".** A share that is mounted without permission can look empty. The job must complain.
- **Alerts that depend on the thing they watch stay silent with it.** Let the target or another device check the age of the newest file.
- **A message on the screen is not an alert.** With notifications switched off in Windows, a script's message never appears. Let something else notice a job that stops: a heartbeat, or the age of the newest file.
- **Unattended jobs need access without a prompt.** An SSH key in a password manager asks every time; use a separate account or key that can only read.
- **An exit code of 0 is not a finished backup.** `tmutil` ended with 0 for a Time Machine backup that had been cancelled. A job counts a run only when the backup tool itself lists a completed backup that is newer than the job's start.
- **Files a sync service keeps only online are in no backup of that computer.** iCloud Drive with "Optimise Mac Storage" removes files from the disk. Count them before relying on the backup: `Setup/10 Backups`, step 10.4.
- **macOS sends one login per NAS address.** Two NAS users from the same Mac did not work without a person there. A Mac that pulls from a NAS and backs up to it uses one user, read-only wherever it only reads.
- **PowerShell's `>` changes binary files.** Copy with `scp`, `robocopy` or `Copy-Item`.
- **`git bundle verify` needs a repository around it.** The real test is to clone the bundle and compare.
- **Backups inside the folder they protect** disappear with it. Before clearing a config folder, look for backups in it.
- **Pi-hole's command-line import skips the hosts file.** The import in the web interface restores it.

## Kit scripts that already cover a goal

What each does, what to keep and what to adapt: [[Patterns#How to adapt them]].

| Goals | In the kit |
|---|---|
| B2, B10 | The daily Pi-hole export (`teleporter-backup.sh` with its service and timer), a pattern for any service with an export command |
| B3, B4, B10 | `pull-backups` by hand, the example `scheduled-pull.sh` (Mac) or `scheduled-pull.ps1` (Windows) every day, `offpc-copy-backups` to a second folder |
| B5 | `check-backup` |
| B6, B7 | The restore steps in the example notes `Runbooks`, `Setup/04B Rebuild an existing Pi` and `Setup/07 Home Assistant`, `ha-restore-manual.py` |
| B8 | The example `pihole-export-heartbeat.yaml`; "Backup overdue warning" in the example note `Home Assistant`; from a Mac the example `timemachine-after-pull.sh` sends the same kind of heartbeat, from Windows the example `scheduled-pull.ps1` |
| B2, B6 on a Mac | `Setup/10 Backups`, step 10.4; for a backup at a set time the example `timemachine-after-pull.sh` |
| B11 | `save.sh` and `collect.sh` |

## What the kit has tested

Done on real hardware: Pi-hole exports and Home Assistant Container backups on a Raspberry Pi, their check, pulling them to a Mac by hand, a rebuild from them, a scheduled pull from a Synology NAS on a Mac, a scheduled pull from folders on Windows 11 with its task registered by a standard user, and a Time Machine backup of that Mac to the NAS, started by a script after the pull, with one note restored. Both scripts ran there as the originals; the copies cleaned up for the kit have run only in parts, as their blocks in [[Patterns]] say. Everything else is a good goal without a tested path: Claude says so before it starts.
