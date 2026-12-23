---
tags: [homelab, setup]
phase: 4
---

# 04 Flash and first boot

Write Raspberry Pi OS to the SSD (a Raspberry Pi 3: the SD card), boot the Pi, give it its fixed address (router visit 2) and copy the rendered kit onto it. About 30 minutes. Rules: [[Start here]]. Next: [[Setup/05 Pi base]].

**Rebuild:** with **Rebuild: yes** in [[Setup/Progress]], [[Setup/04B Rebuild an existing Pi]] must be finished first, up to R.8 (rule 17).

**Adopt:** with `MODE: adopt`, [[Setup/04A Adopt existing Pi]] replaces this phase (it uses 4.6 from here).

**Module · Needs:** `pi-base`, needs `admin`.

## 4.1 Flash the SSD

Connect the SSD through its adapter to the admin computer (NVMe: through an NVMe USB adapter; SD card: in the computer's card reader or a USB reader). Start **Raspberry Pi Imager**. Settings (names differ slightly between Imager versions):

| Setting | Value |
|---|---|
| Device | The board from [[Setup/Progress]] (Raspberry Pi 5, 4 or 3) |
| Operating system | Raspberry Pi OS (other) → **Raspberry Pi OS Lite (64-bit)** |
| Storage | The SSD, or with `STORAGE=sd` the SD card. Check size and name carefully: Imager erases whatever is selected. An SD card in a Mac's built-in reader is listed as "Apple SDXC Reader Media" (or similar); in a USB reader under the reader's name |
| Hostname | `{{PI_HOST}}` |
| User name | `{{PI_USER}}` |
| Password | From 1Password `{{PI_HOST}} admin password` (sudo asks for it later) |
| Time zone | `{{TZ}}`; keyboard layout as the user likes |
| Wi-Fi | **None** (with Ethernet). Only for `NET=wifi`: the home Wi-Fi. Wireless LAN country: the user's country |
| SSH | Enable SSH, **public-key authentication only**, paste the public key (box below) |
| Raspberry Pi Connect | Off |
| Telemetry | As the user likes |

To get the public key for the SSH field:

**Windows** (PowerShell, normal):
```powershell
# Copy the admin public key to the clipboard and show it
Get-Content "$env:USERPROFILE\.ssh\{{PI_HOST}}-admin.pub" | Set-Clipboard; Get-Content "$env:USERPROFILE\.ssh\{{PI_HOST}}-admin.pub"
```

**macOS** (Terminal):
```bash
# Copy the admin public key to the clipboard and show it
pbcopy < ~/.ssh/{{PI_HOST}}-admin.pub; cat ~/.ssh/{{PI_HOST}}-admin.pub
```

Paste it into Imager's key field. Write and let Imager verify. Afterwards Windows offers to **format** the Linux partition: **Cancel, never Format** (Mac: "The disk you attached was not readable" → **Ignore** or **Eject**, never Initialize). Eject the SSD or card.

- **Never untick "Exclude System Drives"** in Imager's storage list. Imager hides the computer's own disks by default; with the filter off, the list also offers the disk the computer runs on.
- **The storage doesn't show up, or the user is unsure which entry it is:** don't guess. On a Mac, the built-in SD card reader counts as an internal disk, so a check that looks only at external disks misses it; the box below lists the reader and its card (read-only). On Windows, compare the size shown in Imager with the size printed on the SSD or card.

**macOS** (Terminal, read-only, only for an SD card in the Mac's built-in reader):
```bash
# Read-only: show the built-in card reader and the card in it
system_profiler SPCardReaderDataType
```

- **Expect:** Imager ends on a page that says **Write complete!** (the wording differs slightly between versions) and names the storage that was chosen. Imager's window always verifies what it wrote, so that page means a verified write. Any error or a cancelled verification: write again, don't boot from it.

## 4.2 First boot

SSD (with adapter) into a **blue USB 3 port** of the Pi (NVMe: already on the HAT; SD card: into the card slot), Ethernet cable, then the power supply. The first boot takes 1 to 2 minutes and resizes the file system (a Pi 3 or an old SD card: up to 5 minutes).

## 4.3 Router visit 2: the Pi's reservation

- **Goal:** the router always gives the Pi the address `{{PI_IP}}`. The Pi has no fixed address of its own: it keeps `{{PI_IP}}` only through this reservation.
- **Find the Pi** in the router's device list, by its name `{{PI_HOST}}` (it appears a minute or two after the first boot; note its current address). Never scan the network to find it.
- **FRITZ!Box:** Home Network → Network → Network Connections → the entry `{{PI_HOST}}` → edit (pencil) → "Always assign this network device the same IPv4 address" on, address `{{PI_IP}}` → OK. On some models (seen on a 6690 Pro with FRITZ!OS 8.51) the setting is in the device's details on the Home Network tab and is called "Assign permanent IPv4 address".
- **Other router:** the DHCP reservation (also called static lease, fixed or reserved address) for the Pi's entry ([[Setup/03 Router#Your router]]). A router without reservations has no prepared path, and that is not a stop (rule 15 in [[Start here]]). The way forward is a fixed address on the Pi itself, outside the DHCP pool: research the steps in Raspberry Pi's documentation for this OS version, show them as a deviation and record it under Deviations and in [[Kit Feedback]]. Say two things first: no new setup has run this way yet, and a wrong value takes the Pi off the network until someone sits at it with a screen and keyboard or flashes it again.
- **Check:** open the entry again (pencil); it still shows the setting with `{{PI_IP}}`. Close with Cancel.
- **With `ROUTER_CHANGES=no`:** this is the one router change the setup needs. The router's owner makes it or agrees to it first; record who and when in [[Setup/Progress]].

A new board means a new MAC address, so the reservation must be rebound.

## 4.4 Move the Pi to its address

Skip if the current address already is `{{PI_IP}}`. Otherwise restart the Pi so it takes the reserved address. Replace `<current IP>` with the address from 4.3.

- **Where:** Windows: PowerShell (normal). Mac: Terminal; macOS may first ask whether Terminal may find devices on the local network: **Allow**.
- First connection: answer `yes` to the host key question (a new device's fingerprint). Then 1Password asks to approve the `{{PI_HOST}} admin` key, then sudo asks for the Pi password (1Password `{{PI_HOST}} admin password`; nothing is shown while typing).

```powershell
# Restart the Pi once so it takes its reserved address (asks for the Pi password)
ssh -t -o IdentitiesOnly=yes -i "$env:USERPROFILE\.ssh\{{PI_HOST}}-admin.pub" {{PI_USER}}@<current IP> "sudo reboot"
```

**macOS:**
```bash
# Restart the Pi once so it takes its reserved address (asks for the Pi password)
ssh -t -o IdentitiesOnly=yes -o 'IdentityAgent="~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"' -i ~/.ssh/{{PI_HOST}}-admin.pub {{PI_USER}}@<current IP> "sudo reboot"
```

- **Run once:** the box restarts the Pi. After it, `<current IP>` is no longer the Pi's address: don't run it again, continue with 4.5.
- **Expect:** the connection closes after the password. Wait 2 minutes. A warning like `Load key ...pub: invalid format` is harmless: the public key file only tells ssh which 1Password key to use.

## 4.5 First check

- **Where:** Windows: PowerShell (normal). Mac: Terminal. The same command works in both.

```powershell
# Connect by name and show model, address, power state and the SSD adapter
ssh {{PI_HOST}} "hostname; hostname -I; tr -d '\0' < /proc/device-tree/model; echo; vcgencmd get_throttled; lsusb; lsusb -t"
```

- **Expect:** `{{PI_HOST}}`, `{{PI_IP}}` first in the address list (IPv6 addresses may follow: normal), the board model, `throttled=0x0`, and for a USB SSD the adapter line (tested adapter: `14b0:0206 ... StarTech`) and `Driver=uas` (changed in Phase 5).
- **If not:**
  - "REMOTE HOST IDENTIFICATION HAS CHANGED": the address was used by another device before. Run `ssh-keygen -R {{PI_IP}}` (and `ssh-keygen -R {{PI_HOST}}`) in the same window, then the box again. In a rebuild at the old Pi's address this is not an exception but certain: the new system has a new host key, so run the two lines before the first connection.
  - Permission denied: the agent check (2.8) and the `IdentityFile` lines in the SSH config (2.9).
  - `throttled` not `0x0`: the power supply or its cable is too weak; stop and fix that first. Reading the value: `0x50005` = under-voltage and throttling right now, and both have happened since boot; `0x50000` = both happened since boot but not at this moment (still a stop: it comes back under load). Any value with the last digit not `0` means it is happening now. Supplies: [[Setup/Hardware]] (Pi 5: 27W USB-C, Pi 4: 15W USB-C, Pi 3: 5.1V 2.5A micro-USB; a phone charger or a multi-port charger is usually the cause). Before swapping the supply, shut the Pi down cleanly, in the same window: `ssh {{PI_HOST}} "sudo poweroff"`, wait until the green light stops blinking, then unplug. After the swap run the box again: it must show `0x0`.
  - Adapter ID differs from what [[Setup/Progress]] expects: note it; detection in Phase 5 decides.

## 4.6 Copy the kit to the Pi

First the copy, from the admin computer:

**Windows** (PowerShell, normal):
```powershell
# Show the hash of the rendered Pi kit and copy it to the Pi's home folder
$ErrorActionPreference = "Stop"; $k = [IO.Path]::GetFullPath("{{VAULT_PATH}}\Home Lab\Kit\pi.tgz"); "pi.tgz: " + (Get-FileHash -Algorithm SHA256 $k).Hash.ToLower(); scp $k "{{PI_HOST}}:pi.tgz"; if ($LASTEXITCODE -ne 0) { throw "scp failed" }; "copied"
```

**macOS** (Terminal):
```bash
# Show the hash of the rendered Pi kit and copy it to the Pi's home folder
V="{{VAULT_PATH}}/Home Lab"; echo "pi.tgz: $(shasum -a 256 "$V/Kit/pi.tgz" | cut -d' ' -f1)" && scp "$V/Kit/pi.tgz" {{PI_HOST}}:pi.tgz && echo copied
```

- **Expect:** the hash equals `Kit/pi.tgz` in [[Setup/Progress]], then `copied`.

Then unpack and verify on the Pi. From here on, the Pi steps run in an **SSH session** in a window of its own. Open a **new** PowerShell or Terminal window and run this one line there; keep that window for all Pi boxes:

```powershell
# Open the Pi session (in a new PowerShell or Terminal window; the same command works in both)
ssh {{PI_HOST}}
```

- **Expect:** the prompt changes to `{{PI_USER}}@{{PI_HOST}}:~ $`. Every box marked "Pi session" goes into this window, never into the window of the admin computer.

- **Where:** Pi session.

```bash
# Unpack the kit into a temporary folder, check every file against its list, make the scripts executable and move it to ~/stacks
if [ -e ~/stacks ]; then echo "~/stacks exists already: nothing done"; else ( d="$(mktemp -d)" && trap 'rm -rf "$d"' EXIT && tar -xzf ~/pi.tgz -C "$d" && cd "$d" && sha256sum -c --quiet SHA256SUMS && sha256sum SHA256SUMS && chmod 0755 stacks/save.sh stacks/host/*.sh stacks/host/pi-report stacks/pihole/teleporter-backup.sh stacks/ha-mcp/*.sh && mv stacks ~/stacks && ls ~/stacks ~/stacks/host ); fi
```

- **Expect:** no output from the check (silence means every file matches), one line with the hash of `SHA256SUMS` that equals `Kit/pi/SHA256SUMS` in [[Setup/Progress]], then the folder listing (`ha-mcp  homeassistant  host  mac  pihole  save.sh  windows` and the host files). Warnings about "unknown extended header keyword" or timestamps from tar are harmless. The temporary folder is removed by the box itself, whatever happens.
- **If not:** a `FAILED` line from `sha256sum` means a changed file: stop. `~/stacks exists already: nothing done`: ask before touching it (a second run after a success prints this too).

Last, remove the copied archive; everything in it is in `~/stacks` now.

- **Where:** Pi session.
- **Separate yes:** this box deletes one file on the Pi, `~/pi.tgz`, the copy that the first box of this step sent. Give it only after the Expect line above has matched.

```bash
# Delete the copied archive from the Pi's home folder (one file) and show that it is gone
rm ~/pi.tgz; ls ~/pi.tgz 2>&1
```

- **Expect:** `No such file or directory`.
