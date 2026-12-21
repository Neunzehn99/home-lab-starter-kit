---
tags: [homelab, setup]
phase: 4B
---

# 04B Rebuild an existing Pi

Only when [[Setup/Progress]] says **Rebuild: yes** (decided in step 1.4 after the audit); steps R.1 to R.5 also serve as A.1 of [[Setup/04A Adopt existing Pi]]. Takes Pi-hole's and Home Assistant's settings off the old system, proves on the admin computer that the copies are complete and readable, moves the household's DNS to the router, then shuts the old system down. [[Setup/04 Flash and first boot]] then builds the new system from scratch, and steps 6.2a, 7.0 and 7.2a restore the settings. About 45 minutes; a Home Assistant backup with a long history takes longer to download. Rules: [[Start here]] (rule 17). Next: [[Setup/04 Flash and first boot]].

**Module · Needs:** `pi-base`, needs `admin`. R.1 only if Pi-hole runs on the old system and `pihole` is chosen; R.2 and R.4 only if Home Assistant runs there and `ha` is chosen; R.6 only with `ha`.

**What comes back:** Pi-hole's settings, lists, groups, clients, local DNS records and CNAMEs; Home Assistant's settings, users, integrations, automations, dashboards and history. **What doesn't:** Pi-hole's query history, add-ons (called apps in current Home Assistant) and their data, other services of the old system, Home Assistant backup locations on network storage. What happens to each add-on and service was decided in step 1.5 ([[Setup/Progress]], Existing Pi). If Pi-hole was the home's DHCP server, step 3.3 has already moved DHCP to the router.

**Before R.1:** the backup folder on the admin computer gets a `pre-rebuild` folder for the files of this note. Windows: `%USERPROFILE%\Backups\{{PI_HOST}}\pre-rebuild`. Mac: iCloud Drive → `Home Lab Backups/{{PI_HOST}}/pre-rebuild`. Nothing in it goes into the chat, git or a note. An owner who keeps backups somewhere else (no iCloud Drive, a folder off the cloud) says so now: record the folder under Agreed for this setup in [[Setup/Progress]], and use it in place of the path in the boxes of this note; that is the one change to these boxes that needs no further OK. R.5 then follows that choice.

**Windows** (PowerShell, normal):
```powershell
# Create the pre-rebuild folder for this note's files and show its path
$p = "$env:USERPROFILE\Backups\{{PI_HOST}}\pre-rebuild"; New-Item -ItemType Directory -Force $p | Out-Null; (Get-Item $p).FullName
```

**macOS** (Terminal):
```bash
# Create the pre-rebuild folder for this note's files and show its path
p="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/pre-rebuild"; mkdir -p "$p" && ls -d "$p"
```

- **Expect:** the folder's path.

## R.1 Pi-hole export

The export holds the web password hash and the client list. Two ways; the command line is the first choice for a Pi-hole v6 in a container (the audit's Pi-hole section shows version and container name), because it needs no browser and no web password.

**A. Pi-hole v6 in a container, on the command line.** Three boxes: export on the Pi, copy to the admin computer, remove the copy on the Pi. Pi-hole itself is not changed.

- **Where:** an SSH session on the old Pi, as the user the audit ran as. `<container>` is the container's name from the audit.

```bash
# Export the Pi-hole settings into ~/pihole-export.zip (Pi-hole is not changed) and show the file's size and hash
sudo docker exec <container> sh -c 'd=$(mktemp -d) && trap "rm -rf $d" EXIT && cd "$d" && pihole-FTL --teleporter >/dev/null && cat ./*.zip' > ~/pihole-export.zip && chmod 600 ~/pihole-export.zip && ls -l ~/pihole-export.zip && sha256sum ~/pihole-export.zip
```

- **Expect:** one line for a file of some tens of kilobytes or more, then its SHA-256. The export is made in a temporary folder inside the container, which the same command removes again.
- **If not:** a file of 0 bytes, or an error from `pihole-FTL`: the export failed (an older v6 build, or the container is not v6). Remove the empty file with the deletion box below and use way B.

Then, on the admin computer (`<login>` is the old Pi's user and address as used in step 1.4b, for example `pi@192.168.1.5`):

**Windows** (PowerShell, normal):
```powershell
# Copy the export into pre-rebuild under a name with the Pi's name, and show its hash
$t = "$env:USERPROFILE\Backups\{{PI_HOST}}\pre-rebuild\pi-hole_{{PI_HOST}}_teleporter.zip"; scp "<login>:pihole-export.zip" $t; if ($LASTEXITCODE -eq 0) { (Get-FileHash -Algorithm SHA256 -LiteralPath $t).Hash.ToLower() }
```

**macOS** (Terminal):
```bash
# Copy the export into pre-rebuild under a name with the Pi's name, and show its hash
t="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/pre-rebuild/pi-hole_{{PI_HOST}}_teleporter.zip"; scp "<login>:pihole-export.zip" "$t" && shasum -a 256 "$t"
```

- **Expect:** the same hash as on the Pi, all 64 characters.

Then remove the copy on the Pi (it holds the password hash and the client list).

- **Where:** the SSH session on the old Pi.
- **Separate yes:** this box deletes one file on the Pi, `~/pihole-export.zip`, which the first box of this step wrote. Give it only after the hashes matched.

```bash
# Delete the export from the Pi's home folder (one file) and show that it is gone
rm ~/pihole-export.zip; ls ~/pihole-export.zip 2>&1
```

- **Expect:** `No such file or directory`.

**B. In the browser** (Pi-hole v5, a native Pi-hole, or when way A fails).

- **Where:** browser on the admin computer, the old Pi-hole's web interface (address and password as the user knows them, usually `http://<old Pi address>/admin`).
- **Pi-hole v6:** Settings → Teleporter → **Export**. The browser saves `pi-hole_<name>_teleporter_<date>.zip`.
- **Pi-hole v5:** Settings → Teleporter → **Backup**. The browser saves `pi-hole-<name>-teleporter_<date>.tar.gz`.
- For a Pi-hole in a container, `<name>` is the container's ID (twelve characters), not the Pi's name. If Downloads holds exports of other Pi-holes, take the one with the time of this export.
- Move the file from Downloads into `pre-rebuild` and put the Pi's name into the file name (for example `pi-hole_{{PI_HOST}}_<date>.zip`), so it cannot be mixed up later.
- **Web password not known** (a 1Password item that does not log in, or none): never guess and never reset it here, because nothing on the Pi changes before the backups are proven. Use way A. If the audit shows `pihole.envpassword.<name>`, the password is the value of that key in the container's compose file: the owner reads it there and saves it in 1Password; Claude never prints the file or the value.

## R.2 Home Assistant backup

- **Where:** browser on the admin computer, the old Home Assistant (`http://<old address>:8123`), logged in as the owner.
- Settings → System → Backups → **Backup now**. On HA OS or Supervised choose the full backup if asked; only its Home Assistant part comes back, but the add-on list in it helps in R.3. Keep encryption on if the dialog offers it. Wait until the backup appears in the list with today's date and time.
- Open the backup in the list → **Download** (or ⋮ → Download). Move the `.tar` file into `pre-rebuild`.

## R.3 Check the files on the admin computer

Copies the read-only backup checker from `Kit/pc` (checked against its hashes first) into `mcp` in the user folder and runs it on every file in `pre-rebuild`. It reads each archive to the end, lists the parts a restore needs and, for Home Assistant, the date, version, encryption and add-ons from the backup's description. It prints no file contents.

**Windows** (PowerShell, normal):
```powershell
# Check Kit\pc, copy the backup checker to %USERPROFILE%\mcp, then check every file in pre-rebuild
$ErrorActionPreference = "Stop"; $d = "{{VAULT_PATH}}\Home Lab\Kit\pc"; $bad = 0; foreach ($l in Get-Content "$d\SHA256SUMS") { $h, $p = $l -split '  ', 2; if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $d $p.Substring(2))).Hash.ToLower() -ne $h) { "CHANGED: $p"; $bad++ } }; if ($bad) { throw "Kit\pc changed: stop" }; $m = "$env:USERPROFILE\mcp"; New-Item -ItemType Directory -Force $m | Out-Null; $t = "$m\check-backup.ps1"; if ((Test-Path -LiteralPath $t) -and ((Get-FileHash -Algorithm SHA256 -LiteralPath $t).Hash -ne (Get-FileHash -Algorithm SHA256 -LiteralPath "$d\check-backup.ps1").Hash)) { throw "STOP: $t exists and differs from the kit's copy: nothing was copied" }; Copy-Item "$d\check-backup.ps1" $m -Force; $f = @(Get-ChildItem -File "$env:USERPROFILE\Backups\{{PI_HOST}}\pre-rebuild" | ForEach-Object { $_.FullName }); if (-not $f.Count) { throw "pre-rebuild is empty" }; powershell -ExecutionPolicy Bypass -File "$m\check-backup.ps1" $f
```

**macOS** (Terminal):
```bash
# Check Kit/pc, copy the backup checker to ~/mcp, then check every file in pre-rebuild
V="{{VAULT_PATH}}/Home Lab"; D="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/pre-rebuild"; cd "$V/Kit/pc" && shasum -a 256 -c --quiet SHA256SUMS && mkdir -p ~/mcp && { [ ! -e ~/mcp/check-backup.sh ] || cmp -s check-backup.sh ~/mcp/check-backup.sh || { echo "STOP: ~/mcp/check-backup.sh exists and differs from the kit's copy: nothing was copied"; false; }; } && cp check-backup.sh ~/mcp/ && { [ -n "$(ls -A "$D" 2>/dev/null)" ] || { echo "pre-rebuild is empty or missing"; false; }; } && bash ~/mcp/check-backup.sh "$D"/*
```

- **Expect:** one block per file, each ending in `RESULT: OK`. Pi-hole: `type: pihole-v6` or `pihole-v5`, `content: every member decompresses`. Home Assistant: `type: ha-backup`, today's `date`, `home assistant version`, `encrypted: yes` with `SecureTar v2` or `v3`, `database included: yes`, and the add-ons decided on in step 1.5.
- **Record in [[Setup/Progress]] (Existing Pi):** per file its name, type and `sha256`, and for Home Assistant the version and encryption. A restore later uses only a file with exactly this hash (rule 17).
- **If not:** `STOP: ... check-backup ... exists and differs`: this computer already has a checker in `mcp` from another home lab or an earlier kit version, and the box did not overwrite it. Compare the two with the user (which version, changed on purpose?) before deciding which one stays. `pre-rebuild is empty`: R.1 and R.2 first. `RESULT: FAIL` or a missing file means the download is broken or incomplete: delete it, repeat R.1 or R.2, check again. An add-on in the list that step 1.5 didn't decide on: decide it now. Never go on to R.8 with a FAIL.
- Mac: iCloud may keep only a placeholder of a file; the check downloads it first, which can take a moment.

## R.4 Key check (encrypted Home Assistant backup)

Without the right key an encrypted backup can't be restored, and after R.8 the old system is gone. The key is never typed into the chat.

1. Old Home Assistant: Settings → System → Backups → encryption key → **Show my encryption key**.
2. The user compares it, every character, with the emergency kit attached to the 1Password item `HA owner`, and answers yes or no.
3. **No kit in 1Password, or no:** on the same page **Download emergency kit**, attach the file to `HA owner` (Edit → add file), delete the download, then repeat R.2 and R.3 so the backup is newer than the kit. Delete the older backup from `pre-rebuild`, so only the checked one is left.
4. The restore brings back the old accounts: `HA owner` must hold the old owner's username and password. If it holds new ones from Phase 2, update it now.

- `encrypted: no` in R.3: no key needed, but the file holds every token in plain text; it stays only in `pre-rebuild` and is deleted as in R.8. Backups made before Home Assistant 2025.1 may use a password instead of the key: then that password must be in 1Password.
- **Record:** key check yes (or not encrypted) in [[Setup/Progress]].

## R.5 Second copy (recommended)

**Mac:** `pre-rebuild` is in iCloud Drive, already off the computer; wait until Finder shows no upload icon on the files. **Windows:** copy the `pre-rebuild` folder to a USB stick or a synced folder (OneDrive), then check that the copies open (sizes equal). Not required: the check in R.3 is what matters before R.8.

## R.6 Home Assistant version against the kit

Compare `home assistant version` from R.3 with the tag in the `image:` line of `Kit/pi/stacks/homeassistant/compose.yml` (for example `2026.12.2`).

- **Backup the same or older:** nothing to do. Home Assistant migrates the configuration at its first start after the restore.
- **Backup newer:** Home Assistant in a container can't switch its own image, so a restore into an older image would leave a configuration newer than the program. Update the kit's image first, as in [[Runbooks#Update a container]] (read the release notes, pull, take the digest from the pull): the changed `compose.yml` goes through `Transfer/` as in rule 7, and the user decides. Record it under Deviations.

## R.7 Household DNS to the router (router visit R)

- **Goal:** the router hands out itself as DNS server again, so the household keeps resolving names while the old Pi is gone. From now until step 6.6 the internet works and ad blocking is off. Tell the household.
- **FRITZ!Box:** Home Network → Network → Network Settings → IPv4 settings → **Local DNS server**: `{{ROUTER_IP}}` → OK.
- **Other router:** the DNS server its DHCP server hands to devices, set back to the router's own address or to automatic ([[Setup/03 Router#Your router]]).
- **With `ROUTER_CHANGES=no`:** the router was never changed, so there is nothing to set here. Devices with the old Pi's address typed in as DNS server go back to automatic, on each device.

Open the same page again from the menu and read the value back. The IPv6 DNS options stay as they are. Devices with the old Pi's address typed in by hand as their DNS server (rare: some smart TVs, game consoles) lose name lookups until Phase 6; change them to automatic.

**Windows** (PowerShell, normal):
```powershell
# Renew the PC's address and show which DNS servers it now uses
ipconfig /renew | Out-Null; Get-DnsClientServerAddress | Where-Object { $_.ServerAddresses } | Select-Object InterfaceAlias, AddressFamily, ServerAddresses
```

**macOS:** first renew the lease: System Settings → Network → Ethernet or Wi-Fi → Details → TCP/IP → **Renew DHCP Lease**. Then in Terminal:
```bash
# Which DNS servers the Mac now uses
scutil --dns | awk '/nameserver\[/{print $3}' | sort -u
```

- **Expect:** `{{ROUTER_IP}}` for the network adapter (Windows may also list its `fec0:0:0:ffff::` placeholders). Then open any website to confirm.

## R.8 Shut the old system down

Only when [[Setup/Progress]] shows every file of R.3 with `RESULT: OK` and its hash, and R.4 as yes or not encrypted (rule 17).

- **Raspberry Pi OS:** in an SSH session on the old Pi:
```bash
# Shut the old system down; unplug it when the green light has stopped blinking
sudo poweroff
```
- **Run once:** the box switches the old system off; after it the session is gone and there is nothing to run again.
- **HA OS:** Settings → System → ⋮ (top right) → **Shut down system**, then unplug when the light has stopped.

**The medium:** a new SD card or SSD for the rebuild is the recommended way back: the old one goes into a labelled bag, and putting it back in (plus the router's DNS back to the old address) restores the old state. Reusing the old medium is fine; [[Setup/04 Flash and first boot]] overwrites it in 4.1. Record the choice in [[Setup/Progress]]. The rebuild item in [[Open Tasks]] keeps the rest: wipe or reuse the old medium, and delete the `pre-rebuild` folder (and its second copy) once the new setup's own backups have been pulled in 10.2 and the household has used the new setup for a week.

The same board keeps its Ethernet address, so a reservation for the old address carries over; step 4.3 sets the reservation for `{{PI_IP}}` either way.

Next: [[Setup/04 Flash and first boot]].
