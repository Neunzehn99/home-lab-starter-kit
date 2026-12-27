---
tags: [homelab, decisions]
updated: {{TODAY}}
---

# Decisions

Why things are the way they are. Back to [[Home Lab]]. Taken over from a proven setup on setup day ({{TODAY}}); add new ones with date and reason.

| Date | Decision | Reason |
|---|---|---|
| {{TODAY}} | Setup mode `{{MODE}}`, modules: `{{MODULES}}` | Chosen with the owner in step 1.4. TODO: reasons for modules left out, in the owner's words |
| {{TODAY}} | Claude's project instructions are a short stub that pins the SHA-256 of [[Working with Claude]], which holds the durable rules | Nothing that can write to the vault can change Claude's rules unnoticed; the pin lives in the Claude account. Changing the note means a new pin and a line here |
| {{TODAY}} | Raspberry Pi OS **Lite** 64-bit | Headless server: no desktop RAM, updates or attack surface |
| {{TODAY}} | SATA SSD on a USB bridge instead of an SD card | SD cards wear out under the HA database |
| {{TODAY}} | UAS disabled for the tested adapter (`usb-storage.quirks`); unknown adapters keep UAS unless checked | The ASM1153E link can hang with UAS; the root file system then vanishes while DNS still answers. Hardware-specific settings are never guessed |
| {{TODAY}} | TRIM: one combined udev rule (mode first, then the limit) plus a check-only fstrim drop-in | Writing `provisioning_mode` resets the limit, so two separate rules lose it at boot. Check only: a wrong limit shows as a failed `fstrim.service` instead of a TRIM with the wrong size |
| {{TODAY}} | The Pi's admin user logs in over SSH only from the admin computer (`AllowUsers {{ADMIN_ALLOW}}`), like Claude's two users | A leaked admin key is of no use from another device in the home. Cost: no SSH as the admin user from a phone or a second laptop; a second admin computer is listed in `ADMIN_IPS` (`site.conf`), a replacement takes over `{{CLIENT_IP}}` |
| {{TODAY}} | Key-only SSH set in `10-hardening.conf` itself | Imager's `50-cloud-init.conf` isn't in the repo; a rebuild without Imager's key-only option would allow passwords |
| {{TODAY}} | Docker from Docker's apt repository, key fingerprint checked by the setup script; not the `get.docker.com` script | Every step visible, no unread script run as root; same packages |
| {{TODAY}} | Base setup with one staged script (`setup-base.sh`) that detects the hardware first and pauses for the lockout tests | Fewer copy-paste errors, safe to run again, same path for a rebuild; each risky change is tested before the next |
| {{TODAY}} | Docker Compose files in a git repo, no Portainer | Portainer needs `docker.sock` (effectively root); compose files in git are reproducible |
| {{TODAY}} | Pi-hole without DHCP | The router does DHCP; fewer ports and capabilities |
| {{TODAY}} | Quad9 filtered, **no ECS**, IPv4 upstreams only | Privacy (no client subnet). IPv4 upstreams are enough; the Pi does have IPv6, but incoming IPv6 is blocked and the router doesn't announce an IPv6 DNS server |
| {{TODAY}} | The Pi itself uses Quad9 directly | The DNS server must not depend on itself (Docker pulls at boot) |
| {{TODAY}} | HA without `privileged`, no Bluetooth | No USB devices used; less exposure |
| {{TODAY}} | UFW LAN-only, Wi-Fi and Bluetooth off, avahi masked | Smaller attack surface |
| {{TODAY}} | No remote access (no port forwarding, VPN or cloud connector) | Nothing needs to be reachable from outside |
| {{TODAY}} | unattended-upgrades without automatic reboot | Patches arrive automatically, but no surprise DNS outages |
| {{TODAY}} | No network scans unless I ask for one | Scans have crashed smart plugs elsewhere and cut power to everything behind them; a scan I ask for is kept narrow |
| {{TODAY}} | Images pinned by tag and digest | Nothing changes unnoticed; an update is a deliberate, reversible step |
| {{TODAY}} | sudo with password, `timestamp_type=tty` | An unlock should not cover every session of the user |
| {{TODAY}} | Claude reaches HA through ha-mcp in its own container on the Pi, via SSH user `claude-ha` and a small standard-library bridge; not the in-HA integration, not a cloud connector | A cloud connector needs HA reachable from the internet. The in-HA variant runs third-party code inside HA with access to all stored credentials. In its own container ha-mcp sees neither HA's credentials nor the PC |
| {{TODAY}} | ha-mcp container without LAN, internet or outside DNS (egress block plus `dns: 192.0.2.1`) | A compromised image cannot send the HA token anywhere, not even through DNS lookups. Cost: no automatic update check |
| {{TODAY}} | ha-mcp's strict best-practices mode off (`ENABLE_STRICT_MANDATORY_BPS=false` in `compose.yml`); the guide attached to writes and its warnings stay on | Strict mode makes Claude copy a key out of ha-mcp's text before each write, which the rules forbid (instructions from tool output); writes already need the owner's OK. Revisit with a later ha-mcp release |
| {{TODAY}} | `claude-ha` uid must not be 999 | 999 is `mcpuser` inside the ha-mcp image; the host would see the container's processes as `claude-ha` |
| {{TODAY}} | Dedicated HA user `claude-mcp` (admin, local network only) for Claude | Its token can be revoked without touching the owner account |
| {{TODAY}} | Claude gets read-only reports (`claude-ro`, forced command), never a shell on the Pi | Content Claude reads (logs, device names, domains) could contain instructions; a shell would turn that into code execution. Changes stay manual |
| {{TODAY}} | Scripts that run on the admin computer stay outside the vault; copies in `~/stacks/windows` and `~/stacks/mac` | Claude can edit the vault; anything there could later run with my SSH keys. The copies in the repo survive a lost PC |
| {{TODAY}} | During the setup the kit lived in the vault (`Kit/`), checked against hashes sent separately, and the copies filled with values were removed afterwards; the originals in `Kit/source/` stay | One folder for Claude made the guided setup possible; the originals let Claude reuse tested files, and the hashes catch any change before a file runs |
| {{TODAY}} | Everyday account on the admin computer is a standard user, admin only via `pcadmin` (Windows) or `macadmin` (Mac) | Malware or a wrong click in the everyday account can't change the system without the admin password |
| {{TODAY}} | Hardening of the admin computer as the last setup phase, the same day (accepted risk: the everyday account stays admin until then) | Its admin prompts would interrupt every install. TODO: date it was done |
| {{TODAY}} | Windows only: network profile Public | Stricter than Private; nothing on this PC needs to be discoverable |
| {{TODAY}} | Backups on the Pi plus a manual pull to the PC | No NAS; the PC copy is the off-Pi copy |
| {{TODAY}} | Backup overdue push via HA, monthly pull reminder | A backup nobody monitors doesn't count |
| {{TODAY}} | HA backup at a fixed time (`{{HA_BACKUP_TIME}}`), set after the time zone | Before the Pi-hole export at 05:50; a time chosen while HA was on UTC runs an hour off |
| {{TODAY}} | TODO, optional: off-PC copies (vault mirrored, backups add-only) to a synced folder, yearly cleanup reminder | A second copy outside the PC; add-only so damage on the PC can't reach it |
| {{TODAY}} | Vault at `{{VAULT_PATH}}`, chosen by the owner; how it is backed up decided in step 10.4. TODO, Mac only: iCloud and Time Machine as decided there; Homebrew from its `.pkg` | The kit works wherever the vault is; the backup of the admin computer depends on its location. iCloud mirrors deletions, Time Machine covers that. The `.pkg` avoids running an install script from the internet |
| {{TODAY}} | TODO, optional: the Pi takes its time from the router first | Works without internet; Debian's pool stays the fallback |
| {{TODAY}} | Docker log rotation (10M × 3) | Unrotated logs fill the SSD over time; ha-mcp's access log contains the secret path |
| {{TODAY}} | Router ({{ROUTER_NAME}}): no port forwarding, no UPnP/PCP, no remote UI, WPS off | The router is the only device facing the internet |
| {{TODAY}} | TODO, only if the router can't stop announcing itself as IPv6 DNS server (6.6): IPv6 off in the home network, or the bypass accepted (which) | Otherwise devices use the router's IPv6 DNS server and bypass Pi-hole unnoticed |
| {{TODAY}} | TODO, only with `ROUTER_CHANGES=no`: the router is not ours to change; only the Pi's reservation was made (agreed with whom), Pi-hole serves the devices set to it by hand (which) | The router belongs to someone else; changing its DNS or DHCP settings would affect people who didn't ask for it |
| {{TODAY}} | TODO, rebuild only: the old system (kind) was rebuilt instead of adopted; Pi-hole and HA restored from backups checked on the admin computer; add-ons and other services decided one by one (list) | Native or v5 Pi-hole, HA OS, Supervised, Core or a 32-bit system can't be taken over in place; a from-scratch system restored from proven backups ends in the tested setup |
