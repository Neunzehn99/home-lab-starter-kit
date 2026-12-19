---
tags: [homelab, todo]
updated: {{TODAY}}
---

# Open Tasks

Back to [[Home Lab]].

- [ ] Admin computer hardening ([[Setup/12 Admin computer hardening]]) done the same day as the setup; until then the everyday account is an administrator
- [ ] Fill the `TODO` spots in the notes (hardware details, router model, Windows version, integrations)
- [ ] Check the temperature under load once: `vcgencmd measure_temp` well below 80°C, `vcgencmd get_throttled` = `0x0`
- [ ] After the first automatic HA backup: run `pull-backups` and confirm the HA backup arrived on the admin computer
- [ ] Make sure the admin computer's own backup covers the backup folder and the vault (Windows: File History or similar; Mac: Time Machine)
- [ ] Memory cgroup: confirm `memory` in `/sys/fs/cgroup/cgroup.controllers` after kernel updates (`check-base.sh`; some Pi 5 kernels had regressions)
- [ ] Docker stops after 90 s at a system shutdown (systemd default), shorter than Home Assistant's `stop_grace_period: 2m`. Possible fix: a `docker.service` drop-in with `TimeoutStopSec=150`; not tested yet, so not part of the kit
- [ ] Windows: disk encryption (Device Encryption if the PC supports it), recovery key into 1Password (Mac: FileVault is part of Phase 12)
- [ ] In a few weeks: look at Pi-hole's top blocked domains and clients for retry loops (rate limit)
- [ ] Restore test within the first weeks: Pi-hole Teleporter import on a fresh container, or HA restore check (backup opens with the emergency kit attached to the 1Password item `HA owner`)
- [ ] 1Password Emergency Kit printed or stored safely
- [ ] TODO, rebuild only: wipe or reuse the old system's medium, and delete the `pre-rebuild` folder and its second copy, once 10.2 has pulled the new setup's own backups and the household has used it for a week ([[Setup/04B Rebuild an existing Pi]], R.8)
- [ ] Later: keep the Pi and the router off switchable smart plugs; consider a small UPS
- [ ] Later: IoT devices that only need the cloud on the router's guest network
