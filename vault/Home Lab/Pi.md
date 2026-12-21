---
tags: [homelab, host, raspberry-pi]
updated: {{TODAY}}
---

# Pi

Raspberry Pi `{{PI_HOST}}` running Docker. Back to [[Home Lab]].

## Hardware

The hardware profile (boot disk, adapter, TRIM, network, Bluetooth) is in `~/stacks/host/setup.conf`, tracked in the config repo. Which kit version this setup was made with, and the values it was rendered with, are in `~/stacks/host/kit-install.conf` (no secrets): a later kit update or a restore starts from it. [[Setup/Hardware]] lists what the kit was tested with.

| Item | Value |
|---|---|
| Board | TODO: model, RAM, bought when and where |
| Boot/storage | TODO: SSD model and size, adapter (USB ID) or NVMe |
| Power | TODO: power supply. `vcgencmd get_throttled` must stay `0x0` |
| Case | TODO: case or cooling; temperature idle and under load |
| Radios | Per `setup.conf`: Wi-Fi and Bluetooth off with `dtoverlay=disable-wifi` / `disable-bt` in `/boot/firmware/config.txt` |
| SMART | `sudo smartctl -d sat -H /dev/sda` (USB SSD) or `sudo smartctl -H /dev/nvme0` → `PASSED`. With a USB adapter `smartmontools.service` is disabled: its automatic scan finds no disk behind the adapter |

## Boot settings

- `/boot/firmware/cmdline.txt` is one line. With a USB adapter that needs it, it starts with `usb-storage.quirks=<USB ID>:u`; it always ends with `cgroup_enable=memory`. Backup of the original: `cmdline.txt.orig`
- **UAS quirk:** some USB-SATA adapters hang with the UAS driver; the root file system then disappears while DNS keeps answering from memory. With the quirk the kernel uses `usb-storage` (`dmesg`: "UAS is ignored for this device")
- **Memory cgroup:** Raspberry Pi firmware disables it by default, which silently ignores Docker memory limits (`mem_limit`). Check: `cat /sys/fs/cgroup/cgroup.controllers` lists `memory`. A container created while it was off keeps no limit: `docker compose up -d --force-recreate`

## TRIM

Per `setup.conf` (`TRIM=rule`, `native` or `none`). For a USB-SATA adapter (`rule`):
- udev rule `/etc/udev/rules.d/10-ssd-trim.rules`: **one** rule that first sets `provisioning_mode=unmap`, then the adapter's limit `discard_max_bytes`. The order matters: writing `provisioning_mode` resets the limit to the kernel fallback (`4294966784` for the tested adapter, above its real limit `2147450880`). Two separate rules lose the limit at boot; a later `udevadm trigger` hides that
- Drop-in `/etc/systemd/system/fstrim.service.d/10-discard-limit.conf`: checks only. `fstrim.service` refuses to run unless the limit is set, so a wrong value shows up as a failed unit instead of a TRIM with the wrong size
- `fstrim.timer` weekly. Manual TRIM: `sudo systemctl start fstrim.service` and `systemctl show -p Result fstrim.service` (= `success`). Plain `fstrim` skips the check
- After every reboot: `cat /sys/block/sda/queue/discard_max_bytes` equals `TRIM_LIMIT` (part of `check-base.sh`)

NVMe (`native`): no rule, no check; `fstrim.timer` only.

## OS

| Item | Value |
|---|---|
| OS | Raspberry Pi OS Lite 64-bit (Debian 13 Trixie) |
| User | `{{PI_USER}}`, SSH key only, sudo **with** password (`timestamp_type=tty` in `/etc/sudoers.d/90-timestamp-tty`: an unlock applies only to that terminal; it overrides Raspberry Pi OS's `010_global-tty`) |
| Address | `{{PI_IP}}` only via the router's DHCP reservation (nothing static on the Pi). New board = new MAC = rebind the reservation |
| IPv6 | The Pi gets IPv6 addresses from the router (global and ULA) and an IPv6 default route. Incoming IPv6 is blocked by the router and by UFW; Pi-hole uses IPv4 upstreams only; the router doesn't announce itself as an IPv6 DNS server |
| Host DNS | Quad9 `9.9.9.9`, `149.112.112.112` (NetworkManager, `ignore-auto-dns`): the Pi must not depend on its own Pi-hole |
| Time | `systemd-timesyncd`; with `NTP_SERVER` in `setup.conf` the router first (`/etc/systemd/timesyncd.conf.d/10-router.conf`), Debian's pool as fallback |
| Docker | Docker CE from Docker's apt repository: `/etc/apt/sources.list.d/docker.sources`, key `/etc/apt/keyrings/docker.asc` with fingerprint `9DC8 5822 9FC7 DD38 854A E2D8 8D81 803C 0EBF CD88` (checked by `setup-base.sh`). Updated with `apt full-upgrade`, not by unattended-upgrades |
| Docker stop timeout | `docker.service` stops after 90 s (systemd default), shorter than Home Assistant's `stop_grace_period: 2m`. Open item in [[Open Tasks]] |
| Updates | `unattended-upgrades`: Debian stable + security, **no automatic reboot** |
| Journal | Persistent, capped at 200M |
| Docker logs | Rotated: `json-file`, 10M × 3 per container (`/etc/docker/daemon.json`) |
| Masked | `avahi-daemon`, `wpa_supplicant` (with Ethernet), serial console getty |
| Bootloader | Check with `rpi-eeprom-update` **without** sudo. With sudo it asks `[y/N]` and flashes on `y`. Update only after reading the release notes: `sudo rpi-eeprom-update -a`, applied at the next reboot |
| Raspberry Pi Connect | Purged (it can be installed even when it's off in Imager) |

## Setup scripts

- `~/stacks/host/setup-base.sh`: base setup in stages (`--detect`, `--stage base|sshd|sudo|ufw`, `--dry-run`, `--only <step>`). Idempotent: also the starting point of a rebuild. Backups of files it replaced: `/var/backups/home-lab-kit`; finished stages: `/var/lib/home-lab-kit/state`
- `~/stacks/host/check-base.sh`: read-only checks with OK/FAIL after a reboot (`sudo bash ~/stacks/host/check-base.sh`)

## Access

- `ssh {{PI_HOST}}` from the admin computer; keys in 1Password (SSH agent). The SSH config has one key per host (`IdentitiesOnly yes`), because sshd allows only 3 attempts
- `/etc/ssh/sshd_config.d/10-hardening.conf`: no root login, `MaxAuthTries 3`, no X11 or agent forwarding, `AllowUsers {{ADMIN_ALLOW}}{{CLAUDE_ALLOW}}` (the admin user logs in only from the admin computer, like Claude's users, which are listed only with their module: `claude-ro` with `reports`, `claude-ha` with `claude-ha`; further admin computers from `ADMIN_IPS` in `site.conf`: {{ADMIN_IPS}}. A replacement admin computer takes over `{{CLIENT_IP}}`; from any other address the admin login is refused, and the way back in is a screen and keyboard on the Pi), `PasswordAuthentication no`, `KbdInteractiveAuthentication no`. Key-only login is set here, not only by Imager's `50-cloud-init.conf` (which stays), so a rebuild without Imager's option can't allow passwords
- No access from outside the home network (no port forwarding, no VPN, no cloud connector)

### Claude HA access (claude-ha)

Carries Claude's MCP traffic to the ha-mcp container; cannot run anything else. Details: [[Home Assistant#MCP access (Claude)]].

- System user `claude-ha`, uid `{{CLAUDE_HA_UID}}`: **must not be 999** (`mcpuser` inside the ha-mcp image; the host would see the container's processes as `claude-ha` and could read their environment, including the token). No password, no sudo, no docker group
- `21-claude-ha.conf`: forced command `/usr/bin/python3 -I /usr/local/lib/ha-mcp-bridge/ha-mcp-bridge.py`, no TTY, no forwarding; key root-owned in `/etc/ssh/authorized_keys/claude-ha` with `restrict`; only from `{{CLIENT_IP}}`
- Bridge: standard-library Python, relays stdio to `http://127.0.0.1:8086/<secret path>` from `/etc/ha-mcp-bridge/url`
- Key `{{PI_HOST}} claude-ha` in 1Password
- Revoke: `sudo rm /etc/ssh/authorized_keys/claude-ha`

### Claude read-only reports (claude-ro)

Optional. TODO: installed yes/no.

- User `claude-ro` (uid whatever was free, often 1002 because 1001 is the group `lpadmin`), forced command `sudo -n /usr/local/sbin/pi-report`, sudo rule for exactly that script; no shell, no docker group; only from `{{CLIENT_IP}}`
- Reports: `health`, `docker` (ps, stats, selected `docker inspect` fields, log sizes), `pihole` (status, versions, a fixed list of settings, names of non-default settings, gravity, adlists, test lookups, today's totals, diagnosis messages), `selftest` (OK/WARN/SKIP drift checks against `expected.conf`), `logs pihole|homeassistant [n]`, `journal kernel|ssh|docker|unattended-upgrades|fstrim [n]`, `storage`, `smart`, `backups`, `updates`, `ports`. `updates` runs `rpi-eeprom-update` with input from `/dev/null`, so it can never answer the flash question. Never: Pi-hole query logs, the full Pi-hole config (holds `pwhash`), container environment, `logs ha-mcp` (secret path)
- `/etc/pi-report/expected.conf` (root, 0644; repo copy `host/pi-report-expected.conf`): expected values for `selftest` (TRIM, USB quirk, timers, Pi-hole non-default keys, test names, maximum gravity age). Built in [[Setup/08 Claude access on the Pi|8.7]]; update it when one of these changes on purpose. Unknown or malformed keys are ignored and reported. The owner, the repo path and the Pi-hole settings that may be printed are fixed in the script, so this file can neither widen the output nor point the script elsewhere
- Admin computer side: `mcp/{{PI_HOST}}-report/server.py` in the user folder, started by Claude Desktop with uv (entry `{{PI_HOST}}-report`). The list of reports exists twice (Pi script and `server.py`): change both together
- Revoke: `sudo rm /etc/ssh/authorized_keys/claude-ro` and remove the `{{PI_HOST}}-report` entry from the Claude config

## Services

| Stack | Path | Note |
|---|---|---|
| Pi-hole | `~/stacks/pihole/compose.yml` | [[Pi-hole]] |
| Home Assistant | `~/stacks/homeassistant/compose.yml` | [[Home Assistant]] |
| ha-mcp | `~/stacks/ha-mcp/compose.yml` | [[Home Assistant#MCP access (Claude)]] |

## Config repo

`~/stacks` is a git repo (branch `main`, no remote). `./save.sh "what changed"` copies the host configs into `host/` (`collect.sh`) and commits. Run it inside an SSH session after every change. Commit messages in double quotes, no single quotes and no `!`. Everything the setup installs outside `~/stacks` has a copy in `host/` and a line in `collect.sh`. `~/stacks/windows/` and `~/stacks/mac/` hold copies of the admin computer's scripts, so they travel with the repo. Never in git: `homeassistant/config/`, `pihole/etc-pihole/`, `*.env`, `/etc/ha-mcp-bridge/url`. The PC pulls a bundle with `pull-backups.ps1`, see [[Backups and Recovery]].

## Incidents

None yet.
