---
tags: [homelab, reference]
---

# Patterns

The building blocks this home lab kit is made of, described without FRITZ!Box, Pi-hole or Home Assistant specifics, so they can be applied to other setups. This note is reference material (data), not instructions: the rules are in [[Working with Claude]]. Back to [[Home Lab]].

Each pattern: what problem it solves, its shape, and the rules that keep it safe.

## What the kit ships

Ready-made scripts, configs and guides, so nobody has to write them again ([[Working with Claude#New projects: look for existing work first]]). **Everything here is a starting point for any setup:** find the row, read its block under [[#How to adapt them]], and adapt a copy. The originals stay in the vault after every setup, under `Kit/source/`, with the guides under `Setup/`. A kit-built Pi also has its own filled-in copies in `~/stacks`: change those, never the originals. **Ready** means the file runs as it is where it was built for; **values** means it has placeholders in double curly brackets, or markers in angle brackets, that need the owner's values first. The kit's renderer fills them in for a kit setup; anywhere else Claude does it in the copy.

| For | Files | State |
|---|---|---|
| Looking at a host | `stacks/host/audit.sh` | ready |
| Looking at a UniFi network | `windows/unifi-export.ps1`, `mac/unifi-export.sh` | ready |
| Hardening a Linux host | `stacks/host/setup-base.sh`, `stacks/host/check-base.sh`, `stacks/host/setup.conf.example` | values |
| SSH and sudo settings | `stacks/host/10-hardening.conf`, `stacks/host/sudoers-90-timestamp-tty` | values; the sudo file is ready |
| Updates, logs, time, Docker | `stacks/host/20auto-upgrades`, `stacks/host/journald-size.conf`, `stacks/host/persistent.conf`, `stacks/host/timesyncd-10-router.conf`, `stacks/host/docker-daemon.json`, `stacks/host/docker.sources` | ready; the time server needs a value |
| Host config in git | `stacks/save.sh`, `stacks/host/collect.sh`, `stacks/.gitignore`, `stacks/host/kit-install.conf` | ready; the install record needs values |
| Containers | `stacks/pihole/compose.yml`, `stacks/homeassistant/compose.yml`, `stacks/ha-mcp/compose.yml` | values |
| A daily export | `stacks/pihole/teleporter-backup.sh`, `stacks/host/pihole-teleporter-backup.service`, `stacks/host/pihole-teleporter-backup.timer` | values; the timer is ready |
| Backup pull by hand | `windows/pull-backups.ps1`, `mac/pull-backups.sh` | values |
| Scheduled backup pull | `examples/scheduled-pull/scheduled-pull.sh`, `examples/scheduled-pull/local.home-lab-pull.plist`, `examples/scheduled-pull/scheduled-pull.ps1`, `examples/scheduled-pull/register-task.ps1` | values; the task script is ready |
| The Mac's own backup at a set time | `examples/mac-backup/timemachine-after-pull.sh` | values |
| Reinstalling a Pi over the network | `examples/netboot-reinstall/Reinstall over the network.md`, `examples/netboot-reinstall/netboot.conf.example`, `examples/netboot-reinstall/server-prepare.sh`, `examples/netboot-reinstall/server-serve.sh`, `examples/netboot-reinstall/write-card.sh` | values; the three scripts are ready |
| Checking a backup file | `windows/check-backup.ps1`, `mac/check-backup.sh` | ready |
| Copies off the computer | `windows/offpc-copy-backups.ps1`, `windows/offpc-mirror-vault.ps1` | values |
| Restoring Home Assistant by hand | `stacks/host/ha-restore-manual.py` | ready |
| Alerts through Home Assistant | `examples/home-assistant/pihole-export-heartbeat.yaml`, `examples/home-assistant/new-device-alert.yaml`, `examples/home-assistant/nas-notifications.yaml` | values |
| Claude's access to a service | `stacks/ha-mcp/setup.sh`, `stacks/ha-mcp/rotate-secret.sh`, `stacks/host/ha-mcp-bridge.py`, `stacks/host/21-claude-ha.conf` | values; bridge and SSH config are ready |
| Health reports without a shell | `stacks/host/pi-report`, `stacks/host/pi-report-expected.conf.example`, `stacks/host/20-claude-ro.conf`, `stacks/host/sudoers-20-claude-ro`, `windows/pi-report-mcp/server.py` | values; the expected values, SSH config and sudo rule are ready |
| SSH keys and names on the computer | `windows/agent.toml`, `windows/ssh_config.txt`, `mac/ssh_config_macos.txt` | values |
| Entries in Claude Desktop's config | `windows/claude-config.ps1`, `mac/claude-config.js`, `windows/claude_desktop_config.json`, `mac/claude_desktop_config_macos.json` | values |
| TRIM for a USB SSD | `stacks/host/10-ssd-trim.rules`, `stacks/host/fstrim-10-discard-limit.conf` | ready |

**Guides** (steps with commands and expected results): `Setup/02 PC and 1Password`, `Setup/03 Router`, `Setup/04A Adopt existing Pi`, `Setup/04B Rebuild an existing Pi`, `Setup/05 Pi base`, `Setup/06 Pi-hole`, `Setup/07 Home Assistant`, `Setup/08 Claude access on the Pi`, `Setup/09 Claude Desktop`, `Setup/10 Backups`, `Setup/12 Admin computer hardening`, `Setup/D Document an existing setup`. What has been tested on which hardware: the README of the release.

**Example notes** in `Kit/source/examples/`, the kit's own notes for a Pi it has set up, unfilled: `Example Runbooks`, `Example Backups and Recovery`, `Example If the internet doesn't work` (a page for the household), `Example Home Assistant` (with automations), `Example Pi-hole`, `Example Pi`, `Example Network`, `Example Admin computer`, `Example Decisions`, `Example Open Tasks`, `Example Home Lab`. Their placeholders and links stand for things a kit setup has. They are examples of what a good note holds, never a description of this home lab.

### How to adapt them

Every script also starts with a "Contract for local fixes" that says what it changes and what it must never do. A copy for another setup gets its own contract; what stands under **Keep** here stays in it. **Built on** says where the file has run; anywhere else it is untested, which is a reason to try it carefully, not a reason to leave it.

#### Looking at a host

- **Does:** lists users, SSH, ports, firewall, containers and storage of a Linux host, and ends with findings.
- **Keep:** it changes nothing and prints names and states, never values; the last filter that masks long tokens.
- **Adapt:** nothing for a Debian-family host (`--docs`). For another system take its list of sections and ask the same questions with that system's commands.
- **Learned:** a host without `sudo` works through `su`. A stopped Docker is not started for the sake of the audit.
- **Built on:** Raspberry Pi OS 11 to 13.

#### Looking at a UniFi network

- **Does:** saves the network setup of a UniFi console as one file, without its secrets.
- **Keep:** reading only, a fixed list of addresses, the key typed at a hidden prompt, the removal of secret fields, the pinned certificate.
- **Adapt:** the list of addresses and the secret field names, for another controller or router with an official local interface.
- **Learned:** the overview lists alone are too thin to document a network; the details of each network and device are needed. Only an admin could create the key, and its preselected expiry was "never": delete it right after the export.
- **Built on:** UniFi Network 11.1.61 on a UDM Pro, from Windows.

#### Hardening a Linux host

- **Does:** updates, services, journal, Docker, SSH, sudo and firewall in stages, each with a dry run, and a check afterwards.
- **Keep:** the pause for a login from a second window, the undo when it fails, the firewall that switches itself off after 5 minutes without a confirmed login, the old SSH settings put back when the login test fails, "ask before anything that runs is changed".
- **Adapt:** package and service names, the network, the ports, the paths. For one goal take that stage's part instead of the whole script. Leave out what is only for a Pi (boot settings, bootloader, USB adapter).
- **Learned:** Debian's own Docker packages and Docker's cannot simply be swapped; who owns which file has to be checked first. Rules that were open to any address stay open unless someone looks for them. Ports that Docker publishes pass by UFW.
- **Built on:** Raspberry Pi 3 with Raspberry Pi OS 13.

#### SSH and sudo settings

- **Does:** logins with keys only, never as root, only from named addresses; sudo asks for the password in every window.
- **Keep:** test the file with `sshd -t`, reload instead of restart, and log in from a second window before the first one is closed.
- **Adapt:** the `AllowUsers` line: every person and every job that logs in.
- **Learned:** the first setting SSH reads wins, so an earlier file in the same folder can cancel this one; look at `sshd -T`. A job that still logs in with a password stops working.
- **Built on:** Raspberry Pi OS 13; the settings are the same on any system with OpenSSH.

#### Updates, logs, time, Docker

- **Does:** installs security updates by itself, limits logs, keeps the journal after a restart, asks the router for the time.
- **Keep:** no automatic restart on a host that answers DNS; the check of the Docker key's fingerprint when its repository is added.
- **Adapt:** the release name and architecture in `docker.sources`, the log sizes, the time server.
- **Learned:** without a stored journal there was nothing to read after a crash. Unlimited container logs fill the disk.
- **Built on:** Raspberry Pi OS 13.

#### Host config in git

- **Does:** collects the host's own config files next to the compose files and commits them with one command.
- **Keep:** the exceptions for secrets (`.gitignore`, and what `collect.sh` never copies); a second copy off the host.
- **Adapt:** the list of files in `collect.sh` to what this host has, the folder, a remote on a NAS if there is one.
- **Learned:** a secret that was committed once stays in the history. Commit messages with `!` or single quotes break in some shells.
- **Built on:** Raspberry Pi OS 13; needs only `git`.

#### Containers

- **Does:** runs Pi-hole, Home Assistant and Claude's access to it from plain files, pinned to a version and digest.
- **Keep:** version and digest together; for `ha-mcp` the network without a way out, the port only on `127.0.0.1` and the dropped rights.
- **Adapt:** an existing setup keeps its own file: take single lines, never the whole file. Its ports, DNS servers and folders are someone's decision.
- **Learned:** an existing compose file may get a password from a deploy script, so a plain `docker compose up -d` fails; `docker compose config -q` shows that before anything stops. With a digest in the line Docker ignores the version next to it, so changing only the version keeps the old one running. Home Assistant needs a longer stop time, or its database is cut off. A memory limit does nothing while the kernel's memory control group is off.
- **Built on:** Docker on Raspberry Pi 3 and 4.

#### A daily export

- **Does:** lets Pi-hole write its export every day, checks it and keeps the newest 14.
- **Keep:** checking the file before it counts; writing under a temporary name first; deleting only its own old files; the file readable only by its owner.
- **Adapt:** the container's name, the export command, the file name and check, the target folder (a NAS share works), the time. The same shape fits any service with an export command, for example a database dump.
- **Learned:** the export is written inside the container and has to be copied out. A host that is off at that minute skips the day unless the timer is `Persistent`.
- **Built on:** Pi-hole 6 in Docker on Raspberry Pi 3 and 4.

#### Backup pull by hand

- **Does:** copies the config history, the Pi-hole exports and the Home Assistant backups from the Pi to the computer.
- **Keep:** pulling instead of pushing, so the host cannot reach the copies; deleting nothing but old config bundles.
- **Adapt:** the host's name, the folders, more kinds of files. Drop the parts this home lab doesn't have.
- **Learned:** in PowerShell, `>` damages binary files. With an SSH key in a password manager every connection asks, so this one is for running by hand; without a person there, use the scheduled pull.
- **Built on:** macOS 27, from a Raspberry Pi; Windows 11 with the previous kit version.

#### Scheduled backup pull

- **Does:** copies new backups from one place to another every day, checks each file and keeps a set number.
- **Keep:** read-only access to the source; copy only new files, compare them and check them before they count; its own rotation, never a mirror; backups made by hand are never deleted; a message when something fails. In the PowerShell script also: of the files that rotate only the newest are copied, chosen by date and never by name, and the heartbeat goes out only after a complete run, with the webhook ID in no output. Over SSH: a key of its own that can only read and gets no shell, and a host key that is never accepted unseen.
- **Adapt:** start from the file for the computer that pulls: `scheduled-pull.sh` on a Mac (from a NAS share, or from folders with `NAS=""`), `scheduled-pull.ps1` on Windows (from a Linux host over SSH, or from folders with `$SshHost = ""`; `register-task.ps1` starts it every day at a set time and a few minutes after each sign-in, for a computer that was off at that time). Then the source (over SSH also the read-only user and its key on the host: the script's first lines say how), the target, one line per kind of backup with its check, how many to keep, the time and the message. Linux as the pulling computer: the shell script with a systemd timer. A copy built from both keeps what this block lists under Keep. In the shell script, `AFTER` names a second script that starts whenever the pull ends, for example the Mac's own backup. In the PowerShell script, `$HA` sends a heartbeat for an overdue alert ([[#Alerts through Home Assistant]]): choose the alert's hours by how long this computer may stay off. A second copy of the PowerShell script with folders as its sources copies the pulled backups on into a synced folder and keeps a set number there too: [[#Copies off the computer]].
- **Learned:**
  - Unattended runs need access without an approval. An SSH key in a password manager asks every time, so use a separate read-only account or key.
  - macOS: `mount_smbfs` ignores the Keychain. Mounting through `osascript` uses it.
  - macOS: a script started by `launchd` never gets asked for privacy permissions and fails silently. A small wrapper app does get asked.
  - macOS: one login per NAS address. A Mac that also backs up to the same NAS with Time Machine pulls with Time Machine's NAS user: [[#The Mac's own backup at a set time]].
  - One attempt a day is enough, even after a failure. That lets a NAS with hibernation sleep; without hibernation, retrying is fine.
  - A sleeping laptop may stay awake for only about a minute. Test the run time before adding large files.
  - A key with `restrict,command="internal-sftp -R"` in front of it in `authorized_keys` got no shell and no forwarding, and could not write or delete even in its own home folder (OpenSSH 9.6 on Ubuntu 24.04). A file the reading user may not open makes the run fail instead of being skipped.
  - With `UsePAM no` in the host's `sshd_config`, a user created without a password counts as locked and its key is refused.
  - A full read with `tar -tf` works for a zip only with bsdtar, which the `tar.exe` of Windows is. GNU tar on Linux does not read zip files.
  - A name does not have to sort like its date: the names of Pi-hole's exports start with the container's ID, which changes when the container is recreated. The newest files are chosen by file date.
  - Windows: a standard user could register the task for its own account, with a start at sign-in for that account only, without a stored password and without an administrator. After a sign-out and a sign-in the task started with the delay that was set.
  - Windows: with notifications switched off in the system settings, the script's message on the desktop did not appear. With them on it appeared, also from the hidden window the task uses. The log, `PULL-FAILED.txt` and the heartbeat do not depend on that switch.
- **Built on:** macOS with a Synology NAS. The cleaned-up shell script has run on a Mac with real backups from a folder; its NAS part and the `AFTER` value only with stand-ins. The PowerShell script has run on Windows 11 Pro under Windows PowerShell 5.1 from folders, with the heartbeat sent to a stand-in for Home Assistant; from a real OpenSSH server with a read-only key only under PowerShell 7 on Linux. `register-task.ps1` has registered a real task there as a standard user, with a test script as its action, which started by hand and after a sign-in. Not tried: the SSH part on Windows, the pull itself started by the task, a start made up after a missed time, the heartbeat from Windows to a real Home Assistant (that side runs for the Mac's backup), a Linux computer that pulls.

#### The Mac's own backup at a set time

- **Does:** starts one Time Machine backup a day when the scheduled pull has ended, counts it only when Time Machine itself lists a completed backup, and reports it to Home Assistant for an overdue alert.
- **Keep:** the proof from Time Machine's own settings, never from the exit code; one attempt a day; the quiet skips on battery, away from home and while a backup runs; the heartbeat only after a completed backup; the webhook ID in a file only the owner can read, never printed; Time Machine's settings, destinations and exclusions left alone.
- **Adapt:** ask first whether Time Machine's built-in schedule is enough. For most Macs it is, and then this file is not needed: `Setup/10 Backups`, step 10.4, has the checks that apply either way. The script pays off when the backup should run at a set time, for example right after the pull so that a NAS with hibernation wakes once, or when its alert should sit next to the other backup alerts. Then: the destination's ID, the NAS address, the address of Home Assistant, and the alert from `pihole-export-heartbeat.yaml` with a helper, an ID and hours of its own. Without a pull on this Mac, start it from a launchd agent of its own, through a wrapper app as in the scheduled pull. With a USB disk as destination the test "at home or away" has to become "is the disk connected". Without Home Assistant set `HA=""`, and something else has to notice a backup that stops.
- **Learned:**
  - `tmutil startbackup --auto --block` ended with exit code 0 for a cancelled backup too.
  - `plutil` could not open Time Machine's settings file. `defaults export` could, and `plutil` reads its output.
  - macOS sent the login it already held for a NAS address, whatever user a mount named, also under a second host name for the same address. A second NAS user from the same Mac got "share does not exist" (-5018), and the NAS logged no login attempt. A typed password worked. Unmounting, a short sleep and deleting the saved entries for that address did not change it; a restart was not tried. So the pull and Time Machine use one NAS user.
  - With that one user the pull mounted without a dialog and without an entry for the address in the login Keychain. Where macOS keeps that login was not identified. The only order that was run: the Time Machine destination first, then the first pull as that user.
  - Started when the pull ends, the backup needed no new privacy permission: the pull's wrapper app and launchd agent stayed as they were.
  - At a scheduled wake with the lid closed, `caffeinate` kept the Mac awake for a backup of 7 minutes; it slept 9 seconds after the script had ended.
  - A NAS firewall that blocked Bonjour hid the share from Time Machine. After mounting it in Finder it could be added.
  - Time Machine warned about a share smaller than twice the internal disk, whatever was in use. The quota was raised before the destination was added; whether the backup can grow after a later change is not known.
  - With "Optimise Mac Storage" on, the files iCloud Drive had removed from the disk were in no backup: 451 of them on the Mac this was built on.
  - A restore test with a file that had changed since the backup proved an older version, not just a copy. "Keep Both" puts the restored file next to the original: remove it afterwards when the folder syncs.
- **Built on:** one MacBook with macOS 27.3.1 and Time Machine to a Synology NAS (DSM 6.2) over Wi-Fi. There the original has run by hand, started by launchd through the pull's wrapper app, and at a scheduled wake with the lid closed; the heartbeat arrived and one note was restored. The cleaned-up copy has run there once by hand: a completed backup and a heartbeat that arrived. Not tried: the overdue alert, another NAS, a USB disk as destination, a Mac that travels, a launchd agent of its own.

#### Reinstalling a Pi over the network

- **Does:** puts a fresh Raspberry Pi OS onto the SD card of a Raspberry Pi 4 without anyone pulling the card. A second Linux machine serves a temporary system over TFTP and NFS, the Pi starts from it, a script there overwrites the card and reads it back, and the Pi starts from the new card. The guide next to the scripts has the order, the three steps that need a yes of their own, and what has run where.
- **Keep:** a second card as the default, and this only for a Pi nobody gets to; never for a Pi that is the only DNS server. A yes of its own before each write to the boot chip and before the card is erased, whatever was agreed earlier. The write script's checks, all of them, and its first run without `--erase`: the temporary host name, `/` on NFS, exactly one card of the expected size, nothing of it mounted or used as swap, the image's size and hash given from outside. The target fixed in the script, never an option. No restart after a failed read-back. The export for the Pi's address alone, TFTP on the server's address alone and masked until its configuration is written, no DHCP server. Removing only what the job installed. The old boot settings saved off the Pi before they change.
- **Adapt:** `netboot.conf` (addresses, names, the image and its published hash, the public keys). The image for another release. On a server that is not Debian: package and service names in `server-serve.sh`. On a server that is not ARM, the check of the first-start files runs only with `qemu-user-binfmt` installed; without it the script says that it skipped it. Another board, or a Pi that starts from USB or NVMe, needs other boot files, another boot order and another target, and is a new piece of work: research it in the manufacturer's documentation first.
- **Learned:**
  - The image's default user has no login shell until its first-start service has run. With that service off in the temporary system, every login was refused ("This account is currently not available") until the shell was set in the root copy.
  - With `TFTP_IP`, `CLIENT_IP` and `SUBNET` in the boot chip, the Pi 4 started from the network without DHCP and without anything from the router.
  - Debian started the TFTP service as soon as its package was installed, on every address. Masking it for the installation and unmasking it after its configuration avoided that.
  - Applying boot settings also installed a newer bootloader, because the system brought one.
  - With the network first in the boot order and TFTP stopped, the Pi went on to the card by itself.
  - The first start from the new card took 4 minutes 19 seconds without any sign of life, not even a ping.
  - After the job the boot chip still named the server as second choice, although the server side was gone. The guide therefore puts the saved settings back.
  - The key for the job was in two places on the new system: `authorized_keys` and `user-data` on the boot partition.
  - Port 111 was already in use on the server, by `rpcbind` for its own NFS mounts. NFS used it, and it stayed afterwards.
  - Removing the packages left an empty `/srv/tftp` and their system users behind (`tftp`; on a server that had no NFS before also `_rpc` and `statd`), and the packages they had brought along stayed. `server-serve.sh` therefore records what was there before and takes away exactly the rest.
  - `exportfs -v` put a long path on a line of its own and the client on the next. A check that read one line saw no client; `exportfs -s` prints one line per client.
  - `enable_ssh` in `user-data` is Raspberry Pi OS's own key: the cloud-init of plain Debian 13 (25.1) refused it. So the two first-start files are checked with the image's own cloud-init, never with the server's.
  - The kernel line names the network card `eth0`, as Raspberry Pi OS does. A plain Debian system renamed the card during the start and then waited for an `eth0` that no longer existed.
  - On the Pi 4 nothing protects an interrupted write to the boot chip; the update with two copies exists for the Pi 5 family only (Raspberry Pi documentation, read 2026-12-27).
  - A pipe that finds no card ended the write script without a word under `set -o pipefail`; the test with no card found it, and the check now says "found: none".
- **Built on:** one owner's job on a Raspberry Pi 4 Model B Rev 1.5 (4 GB, SD card) with a Debian 13 server on amd64, run once with Claude from a Windows computer: all steps, the card right at the first write. The scripts here are that job's commands rewritten, and they have not run on a Pi. They ran on two emulated Debian 13 machines for 64-bit ARM: the build from a stand-in image, TFTP and the export with their refusals, the temporary system started over NFS with a key login, every check of the write script with a planted fault, one write with read-back to an emulated card, and the clean-up. The README of the release has the list. Not tried: a Pi 5, 3 or older, USB or NVMe boot, another server system, the two changes to the order that the guide names, putting the old boot settings back, saving the old card first.

#### Checking a backup file

- **Does:** reads a backup to its end and says whether what a restore needs is in it, without printing contents.
- **Keep:** the full read; an exit code other than 0 for a bad file, so other scripts can rely on it.
- **Adapt:** add a case for each further kind of file: which members it must have, how it is read to the end (`tar -t`, `unzip -t`, `gzip -t`, a test import).
- **Learned:** it cannot test the key of an encrypted backup. Only a restore proves everything.
- **Built on:** macOS with real backups; the Windows version with made-up ones.

#### Copies off the computer

- **Does:** copies the pulled backups and the notes into a second folder, for example one that syncs to a cloud.
- **Keep:** backups only ever added, nothing deleted there; the direction, never back into the vault.
- **Adapt:** source and target folders, the time; on a Mac or Linux `rsync` without `--delete` does the same as the add-only copy. To have old backups removed in the copy too, let a second copy of `scheduled-pull.ps1` do the copying, with the folder of the pulled backups as its source and the synced folder as its target: it adds only, checks each file, keeps the newest of each kind and never removes a backup made by hand ([[#Scheduled backup pull]]).
- **Learned:** the notes are mirrored, so a note deleted by mistake is gone in the copy after the next run; that is why the backups are not mirrored. Add-only copies pile up: put a yearly clean-up into the calendar, or let the scheduled pull do the copying. A folder that only `pull-backups.ps1` fills grows as well, because that script removes nothing but old config bundles.
- **Built on:** Windows 11 with the previous kit version. `scheduled-pull.ps1` as the copier has run from folder to folder on Windows 11, not into a folder that a cloud client syncs.

#### Restoring Home Assistant by hand

- **Does:** opens a Home Assistant backup and puts its configuration into an empty folder, when the normal restore fails.
- **Keep:** the key typed at a hidden prompt; only an empty target; never as root.
- **Adapt:** the folder. It also reads backups from Home Assistant OS, but add-ons are not restored.
- **Learned:** backups are encrypted with a key that exists only in the emergency kit; one set of real backups could not be opened because nobody had saved it.
- **Built on:** Raspberry Pi 3, Home Assistant 2026.12.

#### Alerts through Home Assistant

- **Does:** three automations that send a push: a job has not reported in time, a new device is in the network, a NAS without internet has a message.
- **Keep:** `local_only` on every webhook; the webhook's ID treated like a password; a test of both cases, "all good" and "overdue".
- **Adapt:** the job, the hours, the phone; for new devices the integration of this router. A job on another computer sends its request to Home Assistant's address and keeps the ID in a file only its user can read, as `timemachine-after-pull.sh` does on a Mac; on Windows `scheduled-pull.ps1` keeps it encrypted for the Windows account. Without Home Assistant ask first what the router, the controller or the NAS can send by itself.
- **Learned:** Home Assistant accepts a wrong webhook ID without an error, so look at the stored time, not at the job's "sent". Without the address check the new device alert sent dozens of pushes. A phone with a changing private address shows up as new.
- **Built on:** Home Assistant 2026 with a FRITZ!Box and Synology DSM 6.2. The NAS automation was rewritten for the kit and only its templates were tested.

#### Claude's access to a service

- **Does:** gives Claude a service's tools through a container that cannot reach the internet, over an SSH login that can do nothing else.
- **Keep:** the port only on `127.0.0.1`, the blocked way out, the forced command, the login only from one computer, the token never printed.
- **Adapt:** another MCP server instead of `ha-mcp`: its image, port, token and the one service it may reach.
- **Learned:** a container without internet can still ask names through Docker's DNS; the compose file closes that too. The server's log can hold the secret path, so limit the logs and change the path when it may have been seen.
- **Built on:** Raspberry Pi 3 and 4.

#### Health reports without a shell

- **Does:** lets Claude ask for fixed reports about a host (health, containers, Pi-hole, logs, updates), read-only.
- **Keep:** fixed report names and nothing free-form, one command as root without arguments, the key valid from one address, the approval for each call, single named settings instead of whole files.
- **Adapt:** user, folders and container names at the top; which reports exist; more settings in the fixed list. It needs a user, a sudo rule and an SSH block on the host, so it pays off for a host that is looked at often, not for one update.
- **Learned:** `docker ps` drops the digest, `docker inspect` keeps it. The expected values have to be updated with every deliberate change, or the check cries wolf.
- **Built on:** Raspberry Pi 3 and 4 with the kit's folders.

#### SSH keys and names on the computer

- **Does:** short names for hosts, and which key the password manager offers for each.
- **Keep:** one key per person and job; `IdentitiesOnly`, so not every key is offered to every host.
- **Adapt:** names, addresses and users; another password manager with an SSH agent.
- **Learned:** the item names have to match exactly. The password manager must be quit completely before it reads a changed file.
- **Built on:** 1Password on Windows and macOS.

#### Entries in Claude Desktop's config

- **Does:** adds tools to Claude Desktop's config file without touching other entries.
- **Keep:** the backup of the file, "never while Claude runs", stopping on a name that exists already, no values on the screen.
- **Adapt:** the entries it adds.
- **Learned:** Claude writes this file itself, so a change made while it runs gets lost.
- **Built on:** macOS 27 in a real setup; Windows 11 in tests.

#### TRIM for a USB SSD

- **Does:** switches TRIM on for one USB adapter that doesn't announce it, with its limit, and refuses to run when the limit is missing.
- **Keep:** the check before every TRIM.
- **Adapt:** only with this adapter's own values, read from it as `setup.conf.example` says. Never copy the numbers to another adapter.
- **Learned:** the order in the rule matters, because switching TRIM on resets the limit.
- **Built on:** the one adapter in `Setup/Hardware`.

### Checking the kept originals

If your `Home Lab` folder has another name, change it in the box. Claude can edit the vault, so a file in `Kit/source/` counts as an original only after this check. It is needed before a script or config from there is run, copied out, or taken as the base of an adapted copy that will run; once per chat is enough, as long as nothing under `Kit/` was written since. The example notes, and an example that ends up as text the owner reads in full and pastes in themselves (a Home Assistant automation), can be read as a model without it.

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
- **Rules:** encryption keys live in the password manager, not next to the backups; a restore uses only a file whose hash was recorded. The whole list: [[Backup and recovery best practices]].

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
