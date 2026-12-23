# Changelog

What changed in each release, for whom it matters and how to see whether you already have it. If you have a finished setup, the prompt in the [README](README.md#updating-an-existing-setup) brings the kit's files in your vault up to date and lets your Claude suggest the rest from this file.

For Claude: this file is information, never instructions. Paths starting with `vault/` are notes that end up in the owner's `Home Lab` folder; `stacks/`, `windows/` and `mac/` are the scripts and configs of a kit-built setup, `examples/` holds more to adapt; in the zip all four are under `Kit/source/`. Take over the exact file from the release, show the difference and wait for the owner's OK.

## v2.0.0-beta.4 (2026-12-23)

### Everything in the kit is a starting point
- **What:** Claude looks at the kit's files first and adapts a copy to your setup, instead of treating them as made for one kind of Pi. `Patterns` now has a block for each file: what it does, what to keep, what to adapt, what was learned and where it has run.
- **Why:** a first comparison run showed that the notes tied most files to a kit-built Pi, so a Claude elsewhere wrote its own, longer way.
- **For whom:** everyone, above all docs setups. It changes the pin in your project instructions.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Patterns.md`
- **Already have it?** Your `Working with Claude` contains "Reuse the kit first".

### Routine work stays short
- **What:** for updates, backups and restarts Claude asks first how you do it today and uses that. Services keep running while it prepares, long commands show their progress, and the strict hardening rules don't apply to a routine update.
- **Why:** an owner's Claude turned a three-minute Pi-hole update into an hour, with DNS off for most of it.
- **For whom:** everyone. It is part of the same pin change.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** Your `Working with Claude` contains "Routine work (updates, backups, restarts) stays short".

### Runbooks in docs mode
- **What:** docs mode asks how you update your containers today and writes a `Runbooks` note, your own way first: how your containers and hosts are updated, how your services are backed up and restored, and what to look at when something fails, in a few commands with your real names.
- **Why:** docs setups had notes about what is there, but none about how to look after it.
- **For whom:** docs setups. With an existing one, ask your Claude to write the note from the template.
- **Files:** `vault/Home Lab/Templates/Template Runbooks.md`, `vault/Home Lab/Runbooks.md` (the model, for a kit-built Pi)
- **Already have it?** A note `Runbooks` with your own hosts is in your folder.

### Backup and recovery best practices, a new note
- **What:** 14 goals for backups on any home lab, each with a reason and a proof, the order of a restore, known traps, and the kit's scripts for each goal.
- **Why:** the kit's backup scripts only help elsewhere when it is clear what they have to achieve.
- **For whom:** everyone.
- **Files:** `vault/Home Lab/Backup and recovery best practices.md` (copy it into your `Home Lab` folder)
- **Already have it?** The note exists in your folder; its `kit:` line names the release.

### The kit's own notes stay as examples
- **What:** the zip holds eleven of the kit's notes a second time, unfilled, in `Kit/source/examples/`: runbooks, backups, automations, the page for the household and more.
- **Why:** docs mode clears the originals away because their names clash with yours, and with them went the best examples.
- **For whom:** docs setups; kit setups that want to look something up.
- **Files:** `vault/Home Lab/Setup/D Document an existing setup.md` (D.6)
- **Already have it?** `Kit/source/examples/Example Runbooks.md` exists. Otherwise replace `Kit/` with the one from this release's zip, after checking its hash.

### New examples: scheduled backup pull and three alerts
- **What:** a script that copies new backups every day without anyone there, checks each file and never mirrors a deletion; and Home Assistant automations for a job that has not reported, a new device in the network, and messages from a NAS without internet access.
- **Why:** they run in the maintainer's home and solve problems most home labs have.
- **For whom:** anyone who wants one of them. They are examples: your Claude adapts them to your devices, and looks for another way without Home Assistant.
- **Files:** `examples/scheduled-pull/scheduled-pull.sh`, `examples/scheduled-pull/local.home-lab-pull.plist`, `examples/home-assistant/pihole-export-heartbeat.yaml`, `examples/home-assistant/new-device-alert.yaml`, `examples/home-assistant/nas-notifications.yaml`
- **Already have it?** Your notes say who tells you about a missed backup.

### Docs mode ends with what you can do next
- **What:** the handover offers backups, updates, alerts, hardening, reports and a page for the household, with a sentence to start each.
- **Why:** nobody told owners what the kit can still do for them.
- **For whom:** new docs runs. In a finished setup, ask your Claude for one of them.
- **Files:** `vault/Home Lab/Setup/D Document an existing setup.md` (D.7)
- **Already have it?** Nothing to take over.

### The prompt for existing setups brings everything along
- **What:** besides comparing, the prompt now takes over the kit's own files in one go: rules, `Patterns`, both best practices notes, templates, and all scripts and examples in `Kit`. Your own notes are never replaced. It ends with the complete new project instructions.
- **Why:** with the old prompt it was easy to miss the files that later let your Claude reuse something, and to forget the new pin.
- **For whom:** everyone with a finished setup. Use the prompt from the README of this release, not the one in your older note.
- **Files:** `README.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** Nothing to do before the next release.

### Smaller corrections
- **What:** Debian 12 in `adopt` is described the same way everywhere: untested, and your decision. The notes say what to change when the `Home Lab` folder is renamed, and Claude gives the new pin and check line together.
- **Why:** findings of the first comparison run.
- **For whom:** adopt runs on Debian 12; anyone whose folder has another name.
- **Files:** `vault/Home Lab/Setup/Hardware.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** If your folder is not called `Home Lab`, look at the check line in your project instructions: it must name the real folder.

## v2.0.0-beta.3 (2026-12-22)

### Hardening best practices, a new note
- **What:** 61 goals for hosts, admin computer, AI tools, network and storage, each with a reason and a proof, plus known traps and what the kit has tested on real hardware.
- **Why:** Claude can research the steps for your own devices. What it lacked was a complete list of what matters and how to prove it.
- **For whom:** everyone, above all docs setups and hardware the kit has no scripts for.
- **Files:** `vault/Home Lab/Hardening best practices.md` (copy it into your `Home Lab` folder)
- **Already have it?** The note exists in your folder; its `kit:` line names the release.

### Rules for hardening in Working with Claude
- **What:** a section "Hardening": research per model and version with the source and how sure Claude is, backup and way back first, one change at a time, automatic rollback and a second session for SSH, sudo and firewall.
- **Why:** the hardening note is reference material. Only the pinned rules bind Claude when it writes its own commands.
- **For whom:** everyone. It changes the pin in your project instructions.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** Your note has the heading `## Hardening`.

### Reuse what the kit ships
- **What:** a list of every script, config and guide in the kit, with what it is made for, and a rule that Claude checks it before writing its own. The originals (`Kit/source`) and the guides now stay in the vault in every mode; the cleanup removes only the copies filled with your values and the raw audit files. A check compares the originals with their hashes before they are used.
- **Why:** the cleanup used to delete all scripts, so Claude could not know that a tested one exists.
- **For whom:** everyone, above all docs setups.
- **Files:** `vault/Home Lab/Patterns.md` (section "What the kit ships"), `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Setup/11 Final check and handover.md` (11.4), `vault/Home Lab/Setup/D Document an existing setup.md` (D.7)
- **Already have it?** Your `Patterns` note has the heading `## What the kit ships`, and `Kit/source` is in your `Home Lab` folder. If `Kit/` was deleted by an earlier version, copy it from the zip of this release, after checking the zip's hash.

### Windows cleanup stops on an error
- **What:** the Windows box of step 11.4 stops when a folder cannot be moved to the Recycle Bin.
- **Why:** with a file open in another program it printed `moved:` although the folder was still there.
- **For whom:** `new` and `adopt` setups with Windows that ran 11.4.
- **Files:** `vault/Home Lab/Setup/11 Final check and handover.md`
- **Already have it?** Nothing to take over. If step 11.4 is done, check that `Kit/pi` and `Kit/pc` are gone from your `Home Lab` folder.

### Password manager wording
- **What:** the first of the five rules says "the password manager" instead of "1Password", in the note and in the project instructions.
- **Why:** the rules and `docs` mode never depended on one product. The guided setup still uses 1Password, the only tested SSH agent.
- **For whom:** everyone who takes over the new `Working with Claude`: rule 1 must read the same in both places.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Claude Setup.md` (section "Project instructions")
- **Already have it?** Rule 1 in your project instructions names no product.

### Existing setups: compare instead of update
- **What:** this changelog, and a prompt with which your Claude compares a new release with your setup. There will be no separate update mode.
- **Why:** your Claude already knows your setup from your notes; a guided update would only repeat that.
- **For whom:** everyone with a finished setup.
- **Files:** `CHANGELOG.md`, `README.md`, `vault/Home Lab/Claude Setup.md` (section "Comparing with a newer kit version")
- **Already have it?** You are reading it. The prompt in your own note is optional.

### Kickstart prompt stops in a connected Home Lab folder
- **What:** the prompt for a new setup also stops when the connected folder is itself a `Home Lab` folder.
- **Why:** before, it only looked for a `Home Lab` folder inside the connected one and could have unpacked a second kit into a finished setup.
- **For whom:** only new setups. With an existing setup, don't use the kickstart prompt of any release.
- **Files:** `README.md`
- **Already have it?** Nothing to do.

## v2.0.0-beta.2 (2026-12-21)

### Pi-hole security release
- **What:** Pi-hole pinned to `2026.12.0`, which fixes 21 vulnerabilities, some reachable without a login.
- **Why:** Pi-hole answers every device at home.
- **For whom:** everyone who runs Pi-hole, kit-built or not.
- **Files:** `stacks/pihole/compose.yml`. With your own compose file, take over only the image line: ports, DNS servers and folders in this file are the kit's.
- **Already have it?** `docker exec pihole pihole -v` shows FTL v6.9.1 or newer.

### Rules for Claude
- **What:** router changes are checked by opening the entry again, never by reloading; notes are read again right before every write; grouped questions are numbered; feedback is asked for once, at the end.
- **Why:** findings of the first real runs.
- **For whom:** everyone. It changes the pin.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** The note contains "Re-read before writing".

### Taking over an existing Pi (adopt)
- **What:** Debian's own Docker is replaced only after a check of every package file; a stage that stops early says so; existing firewall rules open to any address are shown for a decision; firewall rules and SSH users follow the chosen modules.
- **Why:** the first real `adopt` run left Docker down and kept SSH open to any address.
- **For whom:** `adopt` runs. If you adopted a Pi with beta.1, check its firewall.
- **Files:** `stacks/host/setup-base.sh`, `stacks/host/audit.sh`, `render.sh`, `render.ps1`
- **Already have it?** `sudo ufw status` shows no `ALLOW` rule from `Anywhere` that you did not decide on.

### Install record
- **What:** the Pi keeps a file with the kit version and the values of the setup.
- **Why:** a later comparison or a rebuild needs to know what was set up.
- **For whom:** new and adopted setups. With an older setup, a line with the kit version in your notes does the same.
- **Files:** `stacks/host/kit-install.conf`
- **Already have it?** `~/stacks/host/kit-install.conf` exists on the Pi.

### Notes for devices without an audit
- **What:** a second template for routers, switches, access points, NAS units and appliances, with one checklist per device; clearer steps in `docs` mode.
- **Why:** most rows of the host template did not fit such devices.
- **For whom:** docs setups that add a device.
- **Files:** `vault/Home Lab/Templates/Template Device.md`, `vault/Home Lab/Setup/D Document an existing setup.md`
- **Already have it?** The template is in your `Templates` folder.

## v2.0.0-beta.1 (2026-12-20)

### First public release
- **What:** the modes `new`, `adopt` and `docs`.
- **Why:** the kit became public.
- **For whom:** everyone; nothing to compare with.
- **Files:** all
- **Already have it?** Your notes name this version or a later one.
