---
tags: [homelab, setup]
phase: 11
---

# 11 Final check and handover

Reboot test, a last look at everything, remove the filled-in kit copies from the vault, review the notes, hand over to the household. About 25 minutes. Rules: [[Start here]]. Next, the same day: [[Setup/12 Admin computer hardening]].

**Module · Needs:** `vault` and `pi-base`, every step; the checks in 11.2 and 11.3 cover only the chosen modules.

## 11.1 Reboot test

Tell the household first: names stop resolving for 1 to 3 minutes. The Pi takes longer to go down than in 5.9, because the containers stop first (Home Assistant may use its two minutes), and after the Pi is back Pi-hole needs a little longer until it answers.

- **Where:** Pi session.

```bash
# Restart the Pi to prove everything comes back by itself (DNS is gone for 1 to 3 minutes)
sudo reboot
```

- **Run once:** every run takes the household's DNS down again. If the connection is already gone, the reboot is under way: wait, don't send it again.
- **Optional:** the timing box from 5.9, pasted into a window of the admin computer right after `sudo reboot`. Measured in the kit's test run (Raspberry Pi 3, SD card): 35 s until the Pi stopped answering, 47 s offline, 82 s until SSH answered.

Wait 2 to 3 minutes, reconnect (`ssh {{PI_HOST}}`).

## 11.2 Health check

- **Where:** Pi session.

```bash
# Base checks again, then the containers, the last export and anything pending
sudo bash ~/stacks/host/check-base.sh; docker ps --format '{{.Names}}: {{.Status}}'; sudo iptables -S DOCKER-USER | grep -- '-j DROP'; ls ~/backups/pihole-teleporter | tail -2; ls /var/run/reboot-required 2>/dev/null && echo "REBOOT NEEDED"; vcgencmd measure_temp
```

- **Expect:** `0 FAIL` (now with 2 or more boots in the journal); for the chosen modules only: `pihole: Up ... (healthy)` and the newest Teleporter zip (`pihole`), `homeassistant: Up` (`ha`), `ha-mcp: Up` and the `DOCKER-USER ... -j DROP` rule that survived the reboot (`claude-ha`). Lines for modules that were not chosen print nothing or "No such file"; that is fine. Always: no "REBOOT NEEDED", temperature well below 80 °C (also check once while the Pi is busy; passive cases get warm).
- **Recorded waivers:** a `FAIL` that matches a waiver or deviation recorded in [[Setup/Progress]] (for example a board or power stop the owner waived, with `throttled` not `0x0`) is expected: name the record. Any other `FAIL` is a stop (rule 5 in [[Start here]]).

## 11.3 From the admin computer

For the chosen modules:
1. `pihole`: the box from 6.5 gives the same results.
2. `claude-ha`: Claude reads one Home Assistant state; the push test from 9.7 still works (optional).
3. `reports`: `pi_report` with `health` and `selftest` (`0 WARN`; a timer shows `last: not since this boot` until its first run after the restart of 11.1).

A `WARN` that matches a waiver or deviation recorded in [[Setup/Progress]] is expected, as in 11.2; any other is a stop.

## 11.4 Remove the filled-in copies from the vault

Everything that runs now lives on the Pi (`~/stacks`, in git) and in `%USERPROFILE%\mcp`. The copies in the vault that were filled with this home lab's values (`Kit/pi`, `Kit/pi.tgz`, `Kit/pc`) are no longer needed and would only go out of date. The originals in `Kit/source/` stay, with their hash list and version: Claude reuses them later instead of writing new scripts ([[Patterns#What the kit ships]]).

- **What it does:** moves `Kit/pi`, `Kit/pi.tgz` and `Kit/pc` to the Recycle Bin or Trash (restorable from there), lists what is left in `Kit`, and lists the vault folder itself with any zip file in it.
- **Where:** a **new** PowerShell or Terminal window. An older window may still sit inside the kit folder from an earlier step, and a shell whose folder has been moved to the Trash acts on the Trash afterwards.

**Windows** (PowerShell, normal, new window):
```powershell
# Move the kit's filled-in copies from the vault to the Recycle Bin, show what is left in Kit, and list the vault folder with any zip in it
$ErrorActionPreference = "Stop"; $v = "{{VAULT_PATH}}"; $k = "$v\Home Lab\Kit"; $m = 0; Add-Type -AssemblyName Microsoft.VisualBasic; foreach ($n in @("pi", "pc")) { if (Test-Path -LiteralPath "$k\$n") { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory("$k\$n", "OnlyErrorDialogs", "SendToRecycleBin"); "moved: Kit/$n"; $m++ } }; if (Test-Path -LiteralPath "$k\pi.tgz") { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile("$k\pi.tgz", "OnlyErrorDialogs", "SendToRecycleBin"); "moved: Kit/pi.tgz"; $m++ }; if ($m -eq 0) { "nothing to move (already done)" }; Get-ChildItem -LiteralPath $k | Select-Object Name; "vault folder:"; Get-ChildItem -LiteralPath $v | Select-Object Name; Get-ChildItem -LiteralPath $v, "$v\Home Lab" -Filter *.zip | ForEach-Object { "ZIP: " + $_.FullName }
```

**macOS** (Terminal, new window):
```bash
# Move the kit's filled-in copies from the vault to the Trash, show what is left in Kit, and list the vault folder with any zip in it
V="{{VAULT_PATH}}"; K="$V/Home Lab/Kit"; T="$HOME/.Trash/Kit-$(date +%Y%m%d-%H%M%S)"; m=0; for n in pi pc pi.tgz; do [ -e "$K/$n" ] && mkdir -p "$T" && mv "$K/$n" "$T/$n" && echo "moved: Kit/$n" && m=1; done; [ "$m" = 1 ] || echo "nothing to move (already done)"; ls "$K"; echo "vault folder:"; ls "$V"; find "$V" "$V/Home Lab" -maxdepth 1 -name '*.zip' -print | sed 's/^/ZIP: /'
```

- **Expect:** three `moved:` lines (`Kit/pi`, `Kit/pc`, `Kit/pi.tgz`), then `KIT-SHA256SUMS`, `VERSION` and `source` as what is left in `Kit` (Windows also lists `.vault-rendered`, the renderer's note that the vault notes are filled in; it stays), then the vault folder's content. When run again: `nothing to move (already done)`. An error instead of a `moved:` line: a file is still open in another program; close it and run the box again.
- **A `ZIP:` line:** a zip in the vault folder or in `Home Lab`, usually the kit zip the start left there. It is a second copy of what `Kit/source/` already holds, without a check of its own: ask the user whether it is the kit zip and, if so, to move it to the Recycle Bin or Trash in Explorer or Finder. The kit zip in Downloads holds no secrets; the user may delete it too.
- `Transfer\site.conf` stays as a record of the values. Adopt or rebuild: delete `Transfer/audit-before.txt` and `audit-after.txt` in Explorer or Finder (they list names, addresses and ports); their findings are recorded in [[Setup/Progress]].

## 11.5 Review the notes

Go through the notes with the user and fill every `TODO` (hardware details, router model, Windows version, integrations added). Notes for modules that were not chosen get `Not set up.` as their first line after the frontmatter (rule 14 in [[Start here]]). Move everything that went differently from the phase notes into the matching note now, while it's fresh; [[Setup/Progress]] (Deviations) is the list. Check [[Open Tasks]] together. Adjust the custom instructions in Claude's settings if something about the user's background or language should change.

**The notes describe the kit's default, not this setup.** The renderer fills in values; it does not know which options were chosen. A sentence without a `TODO` can still be wrong here. Go through this checklist against [[Setup/Progress]] (Values, Hardware profile, Decisions on site, Deviations, Agreed for this setup) and rewrite every line that claims something that was not done. Notes stay whole: correct the sentence or the row, don't delete sections for later use.

| Check | Where it shows | What to do |
|---|---|---|
| `router` module not chosen, or single router steps skipped | [[Network]] (router checklist, "checked on setup day", time server, guest Wi-Fi), [[Decisions]] rows about router settings | Mark the router checklist as not checked, with the reason; remove claims about settings nobody looked at |
| 6.6 skipped, or the admin computer on a hand-set DNS server | [[Pi-hole]] (DHCP row, clients), [[Network]], [[If the internet doesn't work]] | Say which devices use Pi-hole and how (11.6 covers the printed page) |
| Phase 12 not done yet, or waived | [[Admin computer]] (the table states the hardened target: standard user, firewall, sharing) | Until Phase 12 has passed, mark those rows as "planned (Phase 12)"; after it, they stand |
| `PC_OS` | [[Pi-hole]] (Checks), [[Admin computer]], [[Backups and Recovery]], [[Runbooks]] | Keep the part for this system; the other system's boxes and paths may go (11.6 does it for [[Admin computer]]) |
| Storage type (`STORAGE` in `setup.conf`) | [[Pi]] (SMART, TRIM, adapter, UAS quirk), [[Runbooks]] (monthly SSD health row), [[Decisions]] (SSD and adapter rows) | With `sd` or `nvme`: rewrite what assumes a USB-SATA SSD; an SD card has no SMART and no TRIM rule |
| Changed copies (Deviations with a SHA-256) | The note that quotes the file, for example [[Pi]] (the `AllowUsers` line, `10-hardening.conf`) | Make the note say what is installed, and name the deviation |
| `ADMIN_IPS`, `CLIENT_IP_HELD`, `ROUTER_CHANGES` | [[Pi]], [[Network]] | Rendered from `site.conf`; check them once against what was really set up |
| Modules `ha`, `claude-ha` or `reports` not chosen | [[Network]] (firewall table: 8123, 5353, the ha-mcp row), [[Pi]] (the `AllowUsers` line is rendered by module and is right; the text around it may still name both Claude users) | Remove the rows for ports that have no rule (compare with `sudo ufw status`); name only the Claude users this setup has |
| `MODE: adopt` with an adopted Pi-hole container | [[Pi-hole]] (web address with port 8080, compose details), [[Network]] (firewall table, 8080) | Write the port the container really publishes (firewall stage: "publishes it on ..."; audit, Ports section) and that the container is the adopted one, not the kit's |
| `ROUTER_CHANGES=no`, or the router still hands out its own DNS server | [[Network]] (the DNS flow section shows the router handing out the Pi as DNS server), [[Pi-hole]] | Rewrite the DNS flow to what is true here: the router hands out its own DNS server, and only devices set by hand use Pi-hole |
| Kept wide firewall rules (`fw.rule.<code>` in `KEEP=`) | [[Network]] (firewall table says everything is LAN only) | Add a row per kept rule with its source and the accepted-risk line in [[Decisions]] |
| Item-name mappings (1Password items kept under another name or vault) | Every note that names an item (`Router`, `HA owner`, ...) | Use the real item name, as recorded under Deviations |
| Options not chosen (time server, guest Wi-Fi, off-PC copies, Bluetooth, Companion app deferred) | [[Decisions]] (`TODO` rows), [[Backups and Recovery]], [[Home Assistant]], [[Open Tasks]] | Fill the row with the decision ("not chosen", with the reason) or move a deferred item to [[Open Tasks]] |
| Modules not chosen | The module's note | `Not set up.` as the first line (rule 14) |

**Home Assistant's integrations** (module `claude-ha`): list the config entries through ha-mcp (read-only, for example `ha_get_integration`) and write them into [[Home Assistant]] under integrations, each with how it got there: added by the user, by onboarding (7.2), or by discovery (Cast, Thread). Without `claude-ha`: the user reads them from Settings → Devices & services. Ask about any entry the user doesn't recognise before the note calls it wanted.

## 11.6 Handover to the household

- Print [[If the internet doesn't work]] and put it near the router. Walk the household through it once. With a router other than a FRITZ!Box, first replace the TODO in its step 2 with the menu path from [[Network]]. If 6.6 was skipped (`ROUTER_CHANGES=no`, or the router can't hand out a DNS server), the household is not on Pi-hole and step 2 of the page doesn't apply: rewrite it for the devices set by hand (set their DNS server back to automatic) and say so on the page.
- 1Password holds every item from 2.4, the backup emergency kit on `HA owner`, and the router login (`Router`, unless the router is not the owner's). Delete the part of [[Admin computer]] that doesn't apply (Windows or macOS). Print or store the **1Password Emergency Kit** safely: everything now depends on 1Password.
- Tell the owner:
  - Pi down = no DNS for the house; the fallback is on the printed page
  - Devices are found in the router's list. A network scan can crash smart plugs and cut power to what is behind them: Claude runs one only when asked, and keeps it narrow
  - The update calendar is in [[Runbooks]]; monthly: `pull-backups.ps1`, Pi updates, container updates one at a time
  - `rotate-secret.sh` whenever the ha-mcp secret path may have leaked
  - Restore test within the first weeks ([[Open Tasks]])
- **What you can do next.** The kit's files stay in the vault to be reused, on this Pi or on anything added later. Offer what fits this home, two or three lines at most, and say that nothing has to happen now: a backup pull that runs by itself every day, alerts for a missed backup or a new device, a further host or service set up the same careful way, the hardening goals that go beyond the setup ([[Hardening best practices]]). [[Patterns#What the kit ships]] has the list, and Claude adapts a copy ([[Working with Claude#New projects: look for existing work first]]).
- **Writing notes without asking ends here** (rule 21 in [[Start here]]): record **Note writes: ended** in [[Setup/Progress]] and tell the owner that from now on every note change is proposed first and written after their OK, as [[Working with Claude]] says.
- **Feedback, the one question.** Unless **Feedback** is `off`: ask now, once, whether the owner wants to post the drafts in `Kit Feedback Drafts/` and a tested setup report, and give the issue link only now ([[Working with Claude#Feedback for the kit]]). No draft was offered for posting before this point. A run that ends earlier on purpose asks the same question at its own end.
- **Phase 12 comes next, today.** The setup counts as complete only after it. If the user has put Phase 12 off (recorded under Agreed for this setup, rule 13 in [[Start here]]), say once more what stays open (the everyday account is still an administrator on the computer that holds every access path), check that the [[Open Tasks]] line exists, and leave the status at "incomplete".
