---
tags: [homelab, setup]
phase: 5
---

# 05 Pi base

The Pi's base setup with one script, `~/stacks/host/setup-base.sh`, in stages: detection (read-only), base, sshd, sudo, firewall, then one reboot and a check script. About 1 hour on tested hardware. Rules: [[Start here]]. Next: [[Setup/06 Pi-hole]].

**Module · Needs:** `pi-base`, needs `admin`.

**Adopt:** with `MODE: adopt` in [[Setup/Progress]], [[Setup/04A Adopt existing Pi]] covers this phase; it uses 5.1, 5.2, 5.5, 5.9 and 5.10 from here. Tick the other steps as `- [-] x.y skipped (adopt, see 04A)`.

**Before the first box:** read `Kit/source/stacks/host/setup-base.sh` and `check-base.sh` and explain to the user in a few sentences what each stage does (the comments at the top and the step titles). Every stage is idempotent: running it again after an error or a lost connection is safe; finished parts say `ok` or `unchanged`. Every stage ends with a summary (changed, skipped, warnings). The stages sshd, sudo and ufw **pause** and ask the user to test something in a second window, then to type `ok` or `fail`; on `fail` they undo their own change.

All boxes run in the **Pi session** (`ssh {{PI_HOST}}`). The first `sudo` asks for the Pi password (1Password `{{PI_HOST}} admin password`); after that, sudo stays unlocked in this window for 15 minutes.

No DNS impact for the household yet: Pi-hole doesn't run until Phase 6.

**Optional, once, before 5.1: `cls` on the Pi.** Offer it and give the box only on the user's yes. It adds one line to the admin user's `~/.bashrc` (a small change on the Pi, the user's own choice), so `cls` empties the window on the Pi as it does on the admin computer. Without it, the hint next to each Pi box says `clear`. Record the answer in [[Setup/Progress]] (Decisions on site).

```bash
# Add a cls command to this account's shell (like cls on Windows), unless one exists, load it and show it
grep -q "^alias cls=" ~/.bashrc 2>/dev/null || printf '%s\n' "alias cls='clear'" >> ~/.bashrc; source ~/.bashrc; type cls
```

- **Expect:** `cls is aliased to `clear'`. A second run adds nothing.

## 5.1 Detection

- **What it does:** installs the SCSI tools needed to read the SSD adapter's facts, then runs the read-only detection. The detection changes nothing.

```bash
# Install the SCSI tools, then report the hardware facts and suggest a profile (changes nothing else)
sudo apt-get update -q && sudo apt-get install -y -q sg3-utils && sudo bash ~/stacks/host/setup-base.sh --detect
```

- **Expect:** sections Board and OS, Boot disk, Network and radios, Serial console, Firmware and boot, sudo and ssh. For the tested adapter: `KNOWN adapter (tested): STORAGE=usb-sata USB_ID=14b0:0206 UAS_QUIRK=yes TRIM=rule TRIM_LIMIT=2147450880`, `unmap supported (LBPU): 1`, `maximum unmap LBA count: 0x3fffc0`. `NOPASSWD rules:` is usually empty on current images.
- Compare everything with the answers from Phase 1 and with [[Setup/Hardware]]. Clear up every contradiction before 5.2. Record the facts in [[Setup/Progress]] (Hardware profile).

## 5.2 setup.conf

Write the profile together, from `Kit/source/stacks/host/setup.conf.example` (read it): `STORAGE`, `USB_ID`, `UAS_QUIRK`, `TRIM`, `TRIM_LIMIT`, `NET`, `BLUETOOTH`, `NTP_SERVER` (`{{ROUTER_IP}}` if the router was made a time server in 3.6, else empty), `CONFIRMED_UNTESTED`.

- Tested hardware: the values the detection printed as KNOWN.
- Unknown USB adapter: `UAS_QUIRK=no`, `TRIM=none` unless the user and Claude decide otherwise after looking at the detected values together; then `CONFIRMED_UNTESTED=yes` and a line under Deviations in [[Setup/Progress]] (adapter, values, reason). For `TRIM=rule`, `TRIM_LIMIT` = maximum unmap LBA count × logical block size (both from the detection; it prints the product as "adapter TRIM limit").
- NVMe: `STORAGE=nvme`, `TRIM=native`, `UAS_QUIRK=no`.

Then give the box that writes the file: the complete content of `setup.conf.example` with the agreed values, comments kept, inside this frame:

```bash
# Write the hardware profile for setup-base.sh and show it
cat > ~/stacks/host/setup.conf <<'EOF'
<content of setup.conf with the agreed values>
EOF
cat ~/stacks/host/setup.conf; sha256sum ~/stacks/host/setup.conf
```

- **Expect:** the file as agreed, then its SHA-256. A terminal can show a pasted block of many lines scrambled although the file is right (seen on macOS Terminal over SSH). The hash decides: with a shell of your own, compute the SHA-256 of the agreed content (with a final newline) and compare all 64 characters; without one, go through the `cat` output line by line with the user.

## 5.3 Dry run

```bash
# Show everything the base stage would do, with diffs, without changing anything
sudo bash ~/stacks/host/setup-base.sh --stage base --dry-run
```

- **Expect:** first line `setup.conf: ...` with the profile, `DRY RUN: nothing will be changed.`, then per step what it would do (`[dry-run] would ...`, file contents and diffs). A `would run:` line shows every argument the way the shell would need it typed: an argument with spaces has backslashes (`Wired\ connection\ 1` is one argument). An `ERROR:` about setup.conf names the wrong value: fix the file (5.2) and repeat. `ok: smartmontools.service already disabled` in a dry run on a fresh system only means the package is not installed yet; the real run installs it and then decides about the service.
- Walk through it with the user in plain words before 5.4.

## 5.4 Stage base

Takes 10 to 20 minutes (system update, Docker, image downloads); on a Raspberry Pi 3 or an SD card 20 to 30 minutes.

```bash
# Run the base stage: host DNS, updates and packages, services, journal, TRIM, time, Docker, boot settings, bootloader check, image downloads
sudo bash ~/stacks/host/setup-base.sh --stage base
```

- **Expect:** sections in this order: Host DNS (the session may freeze for a few seconds), Updates and packages, Automatic security updates, Unused services (Raspberry Pi Connect purged if it was installed, with the list of packages; with a USB-SATA adapter or an SD card also `smartmontools.service disabled`, because smartd finds no disk there), Journal, TRIM ("The limit is checked after the reboot"), Time server, Docker (`Docker key fingerprint 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 matches`, then the Docker version), Boot settings (old and new `cmdline.txt` line), Bootloader, Pull the pinned container images. Summary with no unexplained warnings. Last line: `Next: ... --stage sshd`. One line from the package installation is harmless on a system without a SMART disk (an SD card, most USB adapters): `Could not execute systemctl:  at /usr/bin/deb-systemd-invoke`, printed while smartmontools is installed and its service cannot start.
- **If a block `== STAGE FAILED at: <step>` appears** (in this or any later stage): the stage stopped in that step and nothing after it ran, whatever the summary below the block says. Stop, read the command output right above the block with the user and find the cause before running the box again.
- **If the SSH connection drops** (usually during Host DNS or a large update): reconnect (`ssh {{PI_HOST}}`) and run the same box again.
- **If the Docker key fingerprint doesn't match:** the script stops before installing Docker. Don't work around it; stop and ask for help.
- Warnings to explain: "bootloader update available" (5.5); "containers already exist" (shouldn't happen on a fresh install).

## 5.5 Bootloader update (only if offered)

Skip unless 5.4 warned "bootloader update available". The script only checks; flashing is a separate decision.

1. Read the release notes together: github.com/raspberrypi/rpi-eeprom → `firmware-2712/release-notes.md` (Pi 5) or `firmware-2711/release-notes.md` (Pi 4), entries newer than the current version.
2. If the user agrees:

```bash
# Stage the bootloader update; it is written at the next reboot (5.9)
sudo rpi-eeprom-update -a
```

- **Expect:** a line that the update is staged or "UPDATE SUCCESSFUL". The reboot in 5.9 then takes up to 3 minutes. Never run `sudo rpi-eeprom-update` without `-a` to "check": as root it asks `[y/N]` and flashes on `y`. To check, run it without sudo.

## 5.6 Stage sshd

Two windows: keep this Pi session open, the test runs in a **new** PowerShell or Terminal window.

From this stage on, `{{PI_USER}}` may log in over SSH only from the admin computer (`{{CLIENT_IP}}`; further addresses from `ADMIN_IPS`: {{ADMIN_IPS}}), like Claude's two users. So the box first looks at where this session comes from and starts the stage only if that address is on the list.

```bash
# Check that this session comes from an allowed address, then install the SSH hardening drop-in and pause for a login test from a new window
from="${SSH_CONNECTION%% *}"; case " {{CLIENT_IP}} {{ADMIN_IPS}} " in *" $from "*) sudo bash ~/stacks/host/setup-base.sh --stage sshd ;; *) echo "STOP: this session comes from ${from:-an unknown address}, not from {{CLIENT_IP}}. Nothing was changed." ;; esac
```

- **Expect:** the diff of `10-hardening.conf`, then the effective settings: `permitrootlogin no`, `passwordauthentication no`, `kbdinteractiveauthentication no`, `maxauthtries 3`, `x11forwarding no`, `allowagentforwarding no`, and one `allowusers` line per entry: `allowusers {{PI_USER}}@{{CLIENT_IP}}` (one more `allowusers {{PI_USER}}@<address>` for each address in `ADMIN_IPS`), `allowusers claude-ro@{{CLIENT_IP}}` only with the module `reports`, `allowusers claude-ha@{{CLIENT_IP}}` only with the module `claude-ha` (a Claude user whose module was not chosen has no entry). Then the pause: the user runs `ssh {{PI_HOST}} true` in a new PowerShell or Terminal window; no output = works → type `ok`.
- **`STOP: this session comes from ...`:** the admin computer is not on `{{CLIENT_IP}}` right now (the reservation of 3.4 is not in effect yet, the computer is on Wi-Fi and cable with two addresses, or `CLIENT_IP` in `site.conf` is wrong). Nothing was changed. Fix the address first (3.4; renew the lease or reconnect, then open a new Pi session); don't widen the list to make the box pass.
- **On `fail`:** the script restores the previous config and reloads sshd. Find out why with the user before trying again.
- Imager's `50-cloud-init.conf` stays; the hardening file sorts first and wins anyway.

## 5.7 Stage sudo

```bash
# Make sudo ask for the password per terminal; pauses for tests
sudo bash ~/stacks/host/setup-base.sh --stage sudo
```

- **Expect (usual):** `no NOPASSWD rule for {{PI_USER}}`, the new file `90-timestamp-tty`, then the pause: in a new PowerShell or Terminal window `ssh {{PI_HOST}}`, then `sudo -k; sudo true` must ask for the password → `ok`.
- **If the image had a NOPASSWD rule:** the script shows it and first asks the user to open a root shell in a second window (`ssh {{PI_HOST}}`, then `sudo -s`) and leave it open as a safety net. It moves the rule to `/var/backups/home-lab-kit`, then the test as above. Close the root shell afterwards (`exit`).
- **On `fail`:** use the open root shell; the old rule is in `/var/backups/home-lab-kit`. Get help before changing anything else.

## 5.8 Stage ufw

```bash
# Turn on the firewall (LAN only) with a 5-minute automatic rollback, pauses for a login test
sudo bash ~/stacks/host/setup-base.sh --stage ufw
```

- **Expect:** `IPv6 filtered too (IPV6=yes)`, rules added, "Safety net: UFW switches itself off again in 5 minutes", `UFW enabled`, then the pause: in a new PowerShell or Terminal window `ssh {{PI_HOST}} true` → `ok` → `rollback timer stopped` and the rule list, all from `{{LAN_CIDR}}`: 22 always, 53 and 8080 with the module `pihole`, 8123 and 5353 only with the module `ha`. A port whose module was not chosen has no rule.
- **If the connection hangs:** wait 5 minutes; UFW turns itself off, then reconnect and find the cause with help.
- Docker-published ports (Pi-hole 53 and 8080) bypass UFW; their rules are for documentation. Home Assistant uses the host network, so UFW does filter 8123.

## 5.9 Reboot

```bash
# Restart the Pi so the boot settings take effect (takes 1 to 3 minutes)
sudo reboot
```

- **Run once:** every run restarts the Pi. If the connection is already gone, the reboot is under way: wait, don't send it again.

Wait, then reconnect: `ssh {{PI_HOST}}` in the Pi session window.

**Optional: time the reboot** (read-only, from the admin computer). Paste the box into a window of the admin computer right after `sudo reboot`; it stops by itself. It uses the Pi's address, not its name: `{{PI_HOST}}` is only a name in the SSH config, which `ping` doesn't know. The numbers are worth a row in [[Kit Feedback]] (board and boot medium with them): they improve the kit's time estimates.

**Windows** (PowerShell, normal):
```powershell
# Read-only: time the Pi's reboot (seconds until it stops answering, time offline, time until SSH answers)
$ip = "{{PI_IP}}"; $s = Get-Date; $n = 0; while ((Test-Connection $ip -Count 1 -Quiet) -and $n -lt 120) { Start-Sleep -Seconds 1; $n++ }; $d = Get-Date; "stopped answering after $([int]($d - $s).TotalSeconds) s"; $n = 0; while (-not (Test-Connection $ip -Count 1 -Quiet) -and $n -lt 300) { Start-Sleep -Seconds 1; $n++ }; "offline for $([int]((Get-Date) - $d).TotalSeconds) s"; $n = 0; while (-not (Test-NetConnection $ip -Port 22 -WarningAction SilentlyContinue).TcpTestSucceeded -and $n -lt 60) { Start-Sleep -Seconds 1; $n++ }; "SSH port answers $([int]((Get-Date) - $s).TotalSeconds) s after the start"
```

**macOS** (Terminal):
```bash
# Read-only: time the Pi's reboot (seconds until it stops answering, time offline, time until SSH answers)
ip={{PI_IP}}; s=$(date +%s); n=0; while ping -c 1 -t 1 "$ip" >/dev/null 2>&1 && [ "$n" -lt 120 ]; do sleep 1; n=$((n+1)); done; d=$(date +%s); echo "stopped answering after $((d-s)) s"; n=0; until ping -c 1 -t 1 "$ip" >/dev/null 2>&1 || [ "$n" -ge 300 ]; do sleep 1; n=$((n+1)); done; echo "offline for $(( $(date +%s)-d )) s"; n=0; until nc -z -G 2 "$ip" 22 >/dev/null 2>&1 || [ "$n" -ge 300 ]; do sleep 1; n=$((n+1)); done; echo "SSH port answers $(( $(date +%s)-s )) s after the start"
```

- **Expect:** three lines. Measured in the kit's test run on a Pi 3 with an SD card: 4 s until it stopped answering, 47 s offline, about 55 s until SSH answered. A first line of about 120 s means the box started before the reboot did, or the Pi never went down: ignore the numbers.

## 5.10 Check

```bash
# Read-only checks after the reboot (starts one TRIM run); every line OK, FAIL or INFO
sudo bash ~/stacks/host/check-base.sh
```

- **Expect:** only `OK` and `INFO` lines, last line `... OK, 0 FAIL`. For the tested adapter: `UAS quirk active`, `driver usb-storage`, `discard_max_bytes after boot: 2147450880`, `provisioning_mode: unmap`, `fstrim.service (runs the limit check): success`, `memory cgroup on`, `throttled=0x0`, `wlan interfaces: 0`, `bluetooth adapters: 0`, `host DNS: Quad9 only`, `sshd passwordauthentication: no`, `UFW active`, `docker log driver: json-file`, `Docker memory limits supported`.
- **FAIL lines:**
  - `discard_max_bytes` wrong or `fstrim.service` failed: the TRIM rule didn't apply at boot. Don't trim manually; get help (the check drop-in prevents trimming with a wrong limit).
  - `memory cgroup off`: check `cat /boot/firmware/cmdline.txt` ends with `cgroup_enable=memory`; some kernels had regressions. Note it in [[Open Tasks]]; ha-mcp then runs without its memory limit.
  - `wlan interfaces` not 0 on a Pi 5: the overlays need the `-pi5` variants; get help.
  - `failed units`: show `systemctl --failed` and `journalctl -u <unit> -n 30` with the user.
- "boots in the journal: 1" is normal now; the earlier boot shows only from the next reboot on. On an adopted system the number can be higher: Debian kept its journal on disk before the kit's setting, so earlier boots are there already.

## 5.11 First commit

```bash
# Create the config repo and make the first commit (collect.sh asks for the sudo password if needed)
cd ~/stacks && git init -q -b main && git config --global user.name "{{PI_USER}}" && git config --global user.email "{{PI_USER}}@{{PI_HOST}}.local" && ./save.sh "Base setup: profile, sshd, sudo, UFW, journal, TRIM, Docker, boot settings" && git log --oneline
```

- **Expect:** `collect: ... not present, skipped` lines for files of later phases, then one commit in `git log`. The commit includes `host/kit-install.conf`, the record of the kit version and the site values (see [[Pi]]).
- From now on, every change under `~/stacks` ends with `cd ~/stacks && ./save.sh "<what changed>"`: double quotes, no single quotes and no `!` in the message.
