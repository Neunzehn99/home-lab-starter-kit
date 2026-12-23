---
tags: [homelab, runbook]
updated: {{TODAY}}
---

# Runbooks

Back to [[Home Lab]]. Commands for the Pi run inside `ssh {{PI_HOST}}` (bash); commands for the admin computer in PowerShell (Windows) or Terminal (Mac).

## Update calendar

| When | What | How |
|---|---|---|
| Automatic | Debian security and stable updates on the Pi | unattended-upgrades (no reboot) |
| Automatic | HA backup daily, Pi-hole export daily | [[Backups and Recovery]] |
| Weekly | HA Settings → Repairs and Updates; reboot needed? | HA UI, `ls /var/run/reboot-required` |
| Monthly | Pi `apt full-upgrade`, reboot if needed, bootloader check | [[#OS updates]] |
| Monthly | Pull backups to the admin computer | [[Backups and Recovery#Pull to the admin computer]] |
| Monthly | Pi-hole image update | [[#Update a container]] |
| Monthly (after the .1 or .2 release) | Home Assistant update, backup first | [[#Update a container]] |
| Monthly (with the HA update) | ha-mcp: new version on PyPI? | [[#Update ha-mcp]] |
| Monthly | Admin computer updates: Windows Update and `winget upgrade --all`, or macOS updates and `brew upgrade` | [[Admin computer]] |
| Monthly | SSD health: `sudo smartctl -d sat -H /dev/sda` (NVMe: `sudo smartctl -H /dev/nvme0`) → `PASSED` | |
| Quarterly | Restore check of the config bundle on the Pi; `check-backup` on the newest HA backup and Teleporter export | [[Backups and Recovery#Restore check]] |
| Quarterly | Router firmware ({{ROUTER_NAME}}) | Router web UI |
| Yearly | Review UFW rules, the router's device list, 1Password entries | |
| Yearly (15 January, with off-PC copies) | Delete HA backups and Teleporter zips older than 3 months, on the PC and in the copy | HA push reminder |

## Health check

```bash
sudo bash ~/stacks/host/check-base.sh        # all OK (starts one TRIM run, which checks the limit)
docker ps --format "{{.Names}}: {{.Status}}"   # pihole (healthy), homeassistant Up, ha-mcp Up
ls /var/run/reboot-required 2>/dev/null && echo "REBOOT NEEDED"
sudo smartctl -d sat -H /dev/sda               # PASSED (NVMe: sudo smartctl -H /dev/nvme0)
```
From the admin computer: `Resolve-DnsName example.com -Server {{PI_IP}}` (Windows) or `dig +short @{{PI_IP}} example.com` (Mac).

With reports, Claude can do the routine check: `pi_report health` plus `pi_report selftest` (two approvals). Every `WARN` needs either a fix or a deliberate update of `/etc/pi-report/expected.conf`.

## OS updates

Takes DNS down during the reboot: [[Pi-hole#DNS downtime]].
```bash
sudo apt update && sudo apt full-upgrade   # Docker package upgrades restart all containers: about 30 s without DNS
rpi-eeprom-update                          # check only, WITHOUT sudo (with sudo it asks [y/N] and flashes on y)
sudo reboot                                # after kernel or bootloader updates
```
A bootloader update: read its release notes first (github.com/raspberrypi/rpi-eeprom, `firmware-2712` for the Pi 5, `firmware-2711` for the Pi 4), then `sudo rpi-eeprom-update -a`; it is written at the next reboot. Not between 04:45 and 05:55 (HA backup, Pi-hole export). After the reboot: `sudo bash ~/stacks/host/check-base.sh`.

## Update a container

Images are pinned by **tag and digest**; nothing updates by itself. Never use `latest`.

1. HA only: create a backup in HA and wait until it finishes
2. Read the release notes of every version in between (breaking changes). Pi-hole: the daily export is the backup, nothing has to stop for it
3. Pull the new tag first, before any file changes, and read its digest. A tag that does not exist stops here, with nothing changed:
   ```bash
   docker pull <image>:<new tag> && docker image inspect --format '{{index .RepoDigests 0}}' <image>:<new tag>
   ```
4. Write tag and digest **together** into `compose.yml`, as `<image>:<new tag>@sha256:<digest>` (the digest from step 3). Never change only the tag: with `<tag>@sha256:<digest>` Docker follows the digest and ignores the tag, so a new tag next to the old digest keeps the old image running, with no error.
   ```bash
   cd ~/stacks/<stack> && nano compose.yml
   ```
5. Recreate the container and watch it start:
   ```bash
   cd ~/stacks/<stack> && docker compose up -d && docker compose logs --tail=50
   ```
6. Check the version that runs, not only that the container is up: Pi-hole `docker exec pihole pihole -v`, Home Assistant under Settings → About, and for any container that its image is the new digest:
   ```bash
   docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' <container>)"
   ```
   (An image pulled by tag **and** digest is stored without its tag, so `image inspect <image>:<tag>` fails with "No such image" afterwards; the line above reads the digest of what is running.)
7. Check that it works: HA Repairs, or the `Resolve-DnsName` test for Pi-hole
8. Commit: `cd ~/stacks && ./save.sh "<stack> <new version>"`

Rollback: old tag and digest back, `docker compose up -d`; restore the HA backup if the new version migrated data. Pi-hole: if the old version can't read its data any more, a fresh container and the import of the last export ([[Setup/06 Pi-hole]] 6.2a).

## Update ha-mcp

The container has no internet, so ha-mcp can't check for updates itself.

1. Check PyPI / the GitHub changelog of `homeassistant-ai/ha-mcp` for a newer version. Read the notes of every version in between: breaking changes, new write tools, new settings, minimum HA version
2. Check that the Docker/HTTP route is still supported (README, "Other install methods"). If it is marked deprecated or not recommended: add an [[Open Tasks]] item
3. Update as in [[#Update a container]]. Startup takes up to about 30 s
4. Test from the admin computer (prints the new version; on the Mac use the box from [[Setup/08 Claude access on the Pi]], 8.6):
   ```powershell
   '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}' | ssh -T {{PI_HOST}}-mcp
   ```
5. `save.sh`, update the version in [[Home Assistant#MCP access (Claude)]]

## Rotate the ha-mcp secret path

Whenever the path may have been seen (log in a chat, screenshot):
```bash
sudo bash ~/stacks/ha-mcp/rotate-secret.sh
```

## Change firewall rules safely

```bash
sudo systemd-run --on-active=5min --unit=ufw-rollback /usr/sbin/ufw disable
sudo ufw allow from {{LAN_CIDR}} to any port <port> proto <tcp|udp> comment '<why>'
# test from a NEW terminal (ssh, HA, DNS), then:
sudo systemctl stop ufw-rollback.timer
cd ~/stacks && ./save.sh "UFW: <change>"
```
If you get locked out: wait 5 minutes, UFW turns itself off.

## Rebuild from scratch

1. Flash and boot as in [[Setup/04 Flash and first boot]] (4.1 to 4.5; a new board needs the router reservation rebound)
2. Instead of the kit: `scp` the newest bundle from the backup folder (`config-bundles`, see [[Backups and Recovery#Pull to the admin computer]]) to the Pi and `git clone stacks-<date>.bundle ~/stacks`
3. [[Setup/05 Pi base]] from 5.1: the repo already holds `host/setup.conf`; check it against `--detect` (new hardware?), then the stages, reboot, `check-base.sh`
4. Pi-hole: `docker compose up -d`, web password, Teleporter import in the web UI, web password again (the archive can carry the old hash), DHCP off check, gravity, Teleporter timer: [[Setup/06 Pi-hole]] 6.1 to 6.4 with 6.2a. The command-line import skips the hosts file, so use the web UI
5. HA: newest backup into `~/stacks/homeassistant/config/backups` **before** the first start (the folder holds nothing else), `docker compose up -d`, onboarding → Restore from backup, key from the emergency kit in the 1Password item `HA owner`: [[Setup/07 Home Assistant]] 7.0, 7.1 and 7.2a. The pinned image must be the backup's Home Assistant version or newer. If the restore fails: [[#Restore Home Assistant by hand]]
6. ha-mcp: `ha-mcp.env` is not in git; `setup.sh --block-egress` asks for the token again and makes a new secret path (the repo's `host/authorized_keys-claude-ha` carries `restrict `: copy the key without it to `ha-mcp/claude-ha.pub`)
7. Optional `claude-ro` as in 8.7, then the checks of Phase 11

## Restore Home Assistant by hand

Fallback only, when the onboarding restore (7.2a) offers no restore, fails, or ends on the onboarding page again. Decrypts the backup with the official `securetar` library (backups since Home Assistant 2026.4 use SecureTar v3; scripts built on openssl only read the older v2) and extracts its configuration into an empty config folder before Home Assistant starts. Untested on a real Pi until the kit's Pi 3 rebuild test; the mock test passed.

1. Stop Home Assistant and move the failed config folder out of `~/stacks` (so `save.sh` never sees it), then create an empty one with the backup in it:
   ```bash
   cd ~/stacks/homeassistant && docker compose down && sudo mv config ~/ha-config-before-manual-restore && mkdir -p config/backups && cp ~/ha-config-before-manual-restore/backups/<backup file>.tar config/backups/ && ls -A config && sha256sum config/backups/*.tar
   ```
   Expect `backups` and the hash recorded in [[Setup/Progress]] (or in the pull folder for a backup of this Pi).
2. A throwaway Python environment with the pinned library (from PyPI, ready-made packages only; accepted risk: the version is pinned, the package hash is not; it lives in `/tmp` and is gone after a reboot):
   ```bash
   sudo apt-get install -y python3-venv && python3 -m venv /tmp/ha-restore && /tmp/ha-restore/bin/pip install --only-binary=:all: securetar==2026.10.0
   ```
3. Check the key (asks for it; the user pastes it from the emergency kit, nothing is shown):
   ```bash
   /tmp/ha-restore/bin/python ~/stacks/host/ha-restore-manual.py --check-key ~/stacks/homeassistant/config/backups/<backup file>.tar
   ```
   Expect `key: opens the backup`.
4. Restore into the empty folder (asks for the key again):
   ```bash
   /tmp/ha-restore/bin/python ~/stacks/host/ha-restore-manual.py ~/stacks/homeassistant/config/backups/<backup file>.tar ~/stacks/homeassistant/config
   ```
   Expect `restored: <n> files`, `.HA_VERSION` with the backup's version, and `configuration.yaml`, `.storage/core.config_entries`, `.storage/auth` present (`home-assistant_v2.db` too, unless the backup left out the database). An error leaves an incomplete folder: move it away as in 1 before trying again.
5. `docker compose up -d`; Home Assistant starts with the restored configuration (no onboarding). Log in with the old owner account, then the checks of 7.2a.
6. Once everything works: `sudo rm -rf ~/ha-config-before-manual-restore /tmp/ha-restore` (the old folder holds the failed attempt's data and is in no backup).
