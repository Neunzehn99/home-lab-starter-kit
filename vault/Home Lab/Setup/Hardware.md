---
tags: [homelab, setup, hardware]
---

# Hardware

What this kit has been run on, and how Claude handles anything else. Used in [[Setup/01 Start]] (questions) and [[Setup/05 Pi base]] (detection). Back to [[Start here]].

## Tested

| Part | Tested with | Notes |
|---|---|---|
| Board | Raspberry Pi 5 4GB (Rev 1.1); Raspberry Pi 4 4GB | Pi 5: serial console `ttyAMA10`, plain `dtoverlay=disable-wifi` / `disable-bt` work. Pi 4: `ttyAMA0` |
| Power | Official 27W USB-C PSU (Pi 5); official 15W PSU (Pi 4) | With a weaker PSU the Pi 5 limits USB current and a USB SSD may not boot. `vcgencmd get_throttled` must be `0x0` (step 4.5 decodes other values). Raspberry Pi 3: the official 5.1V 2.5A micro-USB supply; a phone charger or a multi-port USB charger gave `0x50005` (under-voltage and throttling) in the kit's test run |
| Boot disk | 2.5" SATA SSD (Crucial BX500) | DRAM-less is fine for this load |
| SSD adapter | StarTech `USB3S2SAT3CB`, ASMedia ASM1153E, USB ID `14b0:0206` | Needs the UAS quirk (the UAS link hung twice on another Pi: root file system gone, DNS still answering). TRIM via udev rule: adapter limit `0x3fffc0` blocks × 512 = `2147450880` bytes; the kernel falls back to `4294966784` without the rule |
| Case | BerryBase Full Armor (passive aluminium) | Pi 5: idle 34 to 39 °C, 5 minutes full load max 47 °C, no throttling |
| OS | Raspberry Pi OS Lite 64-bit, Debian 13 Trixie, kernel 6.18 | Memory cgroup works with `cgroup_enable=memory` in `cmdline.txt` |
| Router | FRITZ!Box 7690 (FRITZ!OS 8.51), all router steps; FRITZ!Box 6690 Pro (FRITZ!OS 8.51), the reservation of 4.3 only | Menu names and labels differ between models and FRITZ!OS versions; provider-managed routers (TR-069) may lock settings. A page address opened directly leads back to the login page (6690 Pro, 8.51), so the notes give menu paths, not links |
| Admin computer | Windows 11 Home and Pro, 1Password 8, Claude Desktop (Microsoft Store install) | Windows boxes in PowerShell |
| Admin computer, Mac | Apple Silicon Mac with current macOS, Homebrew from its `.pkg`, 1Password 8, Claude Desktop | macOS boxes in Terminal. Written from a working Mac admin setup; the full setup from a fresh Mac has not run yet |

## Supported through detection, not tested

`setup-base.sh --detect` reads the facts; Claude and the user decide the profile in `setup.conf`. Tell the user before Phase 4 that this is a first run and Phase 5 takes longer, and record it under Deviations in [[Setup/Progress]].

| Part | What changes |
|---|---|
| NVMe SSD on a Pi 5 (M.2 HAT) | `STORAGE=nvme`, `TRIM=native`: no UAS quirk, no udev rule, no limit check. Imager writes to the NVMe drive (needs an adapter on the PC); the Pi 5 boot order already tries NVMe after SD |
| Other USB-SATA adapter | Default: `UAS_QUIRK=no`, `TRIM=none`, so nothing hardware-specific is set. The script reports what the adapter says (unmap support, maximum unmap LBA count). Enabling the quirk or TRIM needs `CONFIRMED_UNTESTED=yes` after checking the values together; then check the boot log closely after the reboot (`uas_eh_abort`, resets, I/O errors) |
| Wi-Fi instead of Ethernet | `NET=wifi`: Wi-Fi stays on. The whole house's DNS then depends on Wi-Fi; a cable is strongly preferred |
| Bluetooth devices for Home Assistant | `BLUETOOTH=keep`: the radio stays on. Giving HA access to it (D-Bus, privileges) is not part of this kit: plan it separately |
| Other router (`ROUTER_KIND=other`) | No run yet. Every router step states its goal; Claude researches the menu paths in the manufacturer's documentation and works the way the user chooses ([[Setup/03 Router#Your router]]). Needed from the router: DHCP reservations and a setting for the DNS server it hands out. Without the second, Pi-hole serves only devices set by hand (Pi-hole as the DHCP server is not built yet) |
| Router that is not the user's to change (`ROUTER_CHANGES=no`) | No `router` module; the only change is the Pi's reservation, with its owner's agreement; Pi-hole serves only devices set by hand |
| More RAM, other case or cooling | No change; check the temperature under load in Phase 11 |
| Raspberry Pi 3 Model B (1GB, 64-bit OS) as a new setup (`MODE=new`) | Recommended only as a **Pi-hole host**: `MODULES` without `ha` and `claude-ha`. Claude advises against them in 1.4d and 1.7 with the measurements below; an owner who still wants Home Assistant there can waive that, recorded under Agreed for this setup, as in adopt (the renderer does not know the board). Boot medium: an **A1 or A2 SD card**, `STORAGE=sd`, `TRIM=none` (the Pi 3 boots from USB only after a permanent setting, which the kit does not make). Power: the official 5.1V 2.5A micro-USB supply, and `get_throttled` = `0x0` in 4.5 before Phase 5 starts; no waiver for that. No bootloader EEPROM (check-base shows INFO), smartd off (no SMART on SD cards). Base stages, Pi-hole, reports and backups ran on this board in the kit's test run, together with Home Assistant; the Pi-hole-only module set has not run end to end yet |
| Adopt only: Raspberry Pi 3 (64-bit capable) or a Pi that boots from an SD card | The board and disk stay as they are; recommend an SSD (SD cards wear out under the Home Assistant database) and, with 1GB RAM, Pi-hole alone rather than Pi-hole plus Home Assistant. A Pi 3 has no bootloader EEPROM (check-base shows INFO) and can't boot from USB without a permanent setting: not part of adopt. Power in adopt: the board runs on the supply it has; a `get_throttled` value other than `0x0` is told to the user with what it means and recorded as their decision (an owner's waiver is possible here, unlike for a Pi 3 as a new setup) |

## No prepared path: decide with the owner

None of these lines is a refusal. Each names a place where the kit has no tested steps: say so clearly, explain what it means, and agree with the owner how to go on (rule 15 in [[Start here]]). Where a script stops by itself, the line says so.

- An Intel Mac or a Linux computer as the admin computer. Docs mode goes on: on an Intel Mac its macOS boxes use tools every Mac has, on Linux each box is adapted to that system's tools as a deviation (for example `sha256sum` in place of `shasum -a 256`). For a new or adopt setup the admin computer steps are written for Windows 10/11 and Apple Silicon Macs (Homebrew's installer package supports only Apple Silicon); the Pi side would work unchanged. Either Claude adapts each admin computer box as a recorded deviation and says that nobody has run that path, or the owner uses another computer for the setup
- Board other than Raspberry Pi 4 or 5 (also allowed: a Raspberry Pi 3 in adopt, and in a new setup as a Pi-hole host only, see the table above), or a 32-bit OS (adopt: a rebuild, step 1.4c). A new or adopt setup does not run there: `setup-base.sh` checks for Raspberry Pi OS on arm64 and stops before it changes anything. Docs mode works on any host, and single parts of the kit can be adapted to it afterwards ([[Patterns#How to adapt them]])
- A Raspberry Pi 3 as a new setup (`MODE=new`) with Home Assistant (`ha` or `claude-ha` in `MODULES`): 1GB is tight, see the measurements below: the board lives on compressed swap from the first day. The advice is a Pi 4 or 5. The owner can waive it knowingly, as in adopt, where Home Assistant is already there: record the waiver under Agreed for this setup
- OS other than Raspberry Pi OS Lite 64-bit (Debian 13 or newer). In adopt, Raspberry Pi OS on Debian 12 is untested but not a stop: the user decides in step 1.4c to go on knowingly or to rebuild
- A new Pi (`MODE=new`) booting from an SD card as the permanent setup (possible with `STORAGE=sd`, but SD cards wear out under the Home Assistant database: recommend an SSD instead). Not a stop: the Raspberry Pi 3 as a Pi-hole host, where the SD card is the supported boot medium and the write load is small
- Detection can't classify the boot disk, or (`MODE=new`) an existing `usb-storage.quirks` entry, `docker.list` or NOPASSWD file with more than one line is found (the script stops and says so; in adopt these are held items, [[Setup/04A Adopt existing Pi]])

## Measured: 1GB of memory

From the kit's test run on a Raspberry Pi 3 Model B (1GB, Raspberry Pi OS Lite 64-bit trixie, December 2026), with Pi-hole, Home Assistant and ha-mcp on an empty install. It ran with a weak power supply and an old SD card, so times were pessimistic; the memory figures are what count.

| What | Measured |
|---|---|
| Home Assistant, right after onboarding | about 0.5 GB (485 MiB), half of the board's memory |
| ha-mcp | about 125 MiB (its limit is 512 MiB, more than half of a 1GB board) |
| Pi-hole | under 10 MiB as `docker stats` reports it |
| Memory available with all three running | 235 to 313 MiB, and only because the system's compressed swap (zram, a default of Raspberry Pi OS trixie) held 200 to 340 MiB |
| After 14 hours | no out-of-memory kill, no container restart |

Reading: Pi-hole alone is comfortable on 1GB; with Home Assistant the board lives on compressed swap from the first day, before a single integration is added. That is why a new setup on a Pi 3 is a Pi-hole host only.

The Raspberry Pi kernel has no memory-pressure files (`/proc/pressure` is missing: PSI is off). The kit's checks and reports therefore read `free` and the swap use, never PSI; a check written later for this board must do the same.
