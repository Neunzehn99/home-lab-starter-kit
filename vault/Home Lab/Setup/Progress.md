---
tags: [homelab, setup]
updated:
---

# Progress

State of the setup. Claude updates this note after each step, the way the owner chose in step 1.0 (**Note writes** below), and writes a handover at the end of each phase and before a chat ends. If a kickstart prompt and this note disagree, this note counts. Rules: [[Start here]].

## Status

**Setup: incomplete.** Becomes "complete" only when the last check of [[Setup/12 Admin computer hardening]] has passed. Docs mode: "complete (docs)" when D.7 is ticked; Phase 12 is offered there, not required. Single parts: "complete (parts)" when the wanted parts run; Phase 12 is offered then.

| Item | Value |
|---|---|
| Owner | |
| Helper | |
| Language | |
| Started | |
| Last handover | |
| Level (`beginner`, `experienced`, `expert`), step 1.0 | |
| Note writes (`auto`, `ask`; `ended` at the handover), step 1.0 | |
| Feedback (`on, auto`, `on, ask`, `off`), step 1.0 | |

## Agreed for this setup

Every rule or deviation agreed with the owner in a chat that is not in the notes, one line each, with where the detail is recorded (for example a waived stop, a changed way of working, a preferred tone). Rewritten at every handover; the kickstart prompt for the next chat repeats it ([[Start here]], rule 12).

-

## Timing

Start and end of each phase and every pause longer than 15 minutes, in local time, or in UTC with the label `UTC` on every time when the time zone is not known yet or the source gives UTC ([[Start here]], rule 12). Every time has a source (command output, a time tool, the owner); without one the cell says `not timed`. Active time = span minus the pause rows; when nobody was asked about pauses, the cell says `pauses not recorded`, never "no pause".

| Phase or pause | Start | End | Active time | Source, notes |
|---|---|---|---|---|
| | | | | |

## Values (copied from `Transfer/site.conf` after rendering)

| Key | Value | Key | Value |
|---|---|---|---|
| PI_HOST | | ROUTER_IP | |
| ROUTER_NAME | | ROUTER_KIND | |
| ROUTER_CHANGES | | CLIENT_IP_HELD | |
| DHCP_POOL | | ADMIN_IPS | |
| PI_USER | | MCP_SUBNET | |
| PI_IP | | CLAUDE_HA_UID | |
| CLIENT_IP | | TZ | |
| LAN_CIDR | | PC_OS | |
| PC_USER | | VAULT | |
| OWNER | | OP_VAULT | |
| HA_BACKUP_TIME | | MODE | |
| MODULES | | PIHOLE_CONTAINER | |
| HA_CONTAINER | | HA_CONFIG | |

## Hashes

| What | SHA-256 | Source |
|---|---|---|
| The kit zip (published) | | kickstart prompt; checked before unpacking |
| `Kit/KIT-SHA256SUMS` (published) | | kickstart prompt (also in the release notes and the message sent separately) |
| `Working with Claude.md` (pin in the project instructions) | | its line in the checked `Kit/KIT-SHA256SUMS`, step 1.3 |
| `Kit/pi.tgz` | | printed by render, step 1.8 |
| `Kit/pi/SHA256SUMS` | | printed by render, step 1.8 |
| `Kit/pc/SHA256SUMS` | | printed by render, step 1.8 |

## Hardware profile

Board, boot disk, adapter (USB ID), network (Ethernet or Wi-Fi), Bluetooth needed, router model and firmware version, admin computer (Windows edition or Mac model and macOS version), phone. Tested or first run (see [[Setup/Hardware]]):

-

## Existing Pi (adopt or rebuild)

Only if step 1.4 found an existing Pi; otherwise `Path: new Pi` and the rest of this table stays empty. File hashes are what rules 17 and 18 check before anything changes, before anything is wiped and before a restore.

| Item | Value |
|---|---|
| Path (adopt, container swap, rebuild) and date | |
| Rebuild (yes or no) | |
| Adopt notice (yes, date) | |
| Audit (version, time, counts line), `Transfer/audit-before.txt` | |
| Old system (board, OS, address, admin user) | |
| Pi-hole on it (native or container name, version, DHCP server); adopted, swapped or rebuilt | |
| Home Assistant on it (kind, container name, config folder, version) | |
| Add-ons: each rebuilt as a container later, or dropped | |
| Other services: each kept outside the kit (adopt), rebuilt outside the kit, or dropped | |
| Pi-hole export (file, type, SHA-256), R.3 / A.1 | |
| HA backup (file, HA version, encryption, SHA-256), R.3 / A.1 | |
| Key check, R.4 / A.1 | |
| HA version vs the kit's image, R.6 (rebuild) | |
| Old medium (kept where, or reused), rebuild | |
| Snapshot commits `kit-templates` and `pre-adopt`, A.8 | |
| Held items: each ID accepted or kept (stage, reason) | |
| `KEEP=` line | |
| `LAN_PORTS=` line | |
| DNS group (code, items, time, household DNS moved to the router or not) | |
| Swapped container (old name, stopped, removal date in Open Tasks) | |
| Second audit, `Transfer/audit-after.txt`: what changed, findings left | |

## Single parts

Only with `Path: parts` in step 1.4a ([[Setup/01 Start#Single parts: the short way in]]); otherwise this section stays empty.

| Item | Value |
|---|---|
| Path: parts (which), date | |
| Kit notes moved out (D.6 step 1), date | |
| Docs run offered (taken, later, or no) | |

One row per part, written when it runs.

| Part | Started from (kit file) | The copy lives at | Tested (date, how) | Written down in |
|---|---|---|---|---|
| | | | | |

## Docs mode (notes only)

Only with `Path: docs` in step 1.4a; otherwise this section stays empty.

| Item | Value |
|---|---|
| Path: docs, date | |
| Kit notes moved out (D.6), date | |
| Raw files deleted (D.7), date | |
| Phase 12 (done, or Open Tasks entry) | |

Hosts and devices (D.1), one row each. How documented: `audit`, `UniFi export`, `screenshots`, `interview`.

| Host or device | Role | Address | Kind (OS, model) | How documented | Audit (version, time, counts line) or source | Note written |
|---|---|---|---|---|---|---|
| | | | | | | |

Device checklists (D.1): for each device without an audit, one block here with the numbered rows of `Templates/Template Device.md` and the answers, kept until D.6 has written its note.

## Checklist

Steps of modules that were not chosen in 1.4 are ticked as `- [-] x.y skipped (module <name> not chosen)` ([[Start here]], rule 14).

### 01 Start
- [ ] 1.0 Overview, where things stand (Obsidian, vault, project, connected folder), the three choices recorded above
- [ ] 1.1 Who is here, language
- [ ] 1.2 Kit hash check
- [ ] 1.3 PC facts (read-only), pin recorded, filled stub pasted
- [ ] 1.4a Starting point (adopt: notice given, answer recorded; docs: continue with D; single parts: the parts follow, then status `complete (parts)`)
- [ ] 1.4b Audit of the existing Pi (existing Pi only)
- [ ] 1.4c Path decided (existing Pi only)
- [ ] 1.4d Modules
- [ ] 1.5 Design conversation
- [ ] 1.6 `Transfer/site.conf` written and confirmed
- [ ] 1.7 Hardware check against [[Setup/Hardware]]
- [ ] 1.8 Kit rendered, hashes recorded, values copied above

### D Document an existing setup (docs mode only)
- [ ] D.1 Hosts and devices listed
- [ ] D.2 Audit of each Linux host, files in Transfer
- [ ] D.3 UniFi export, port forwards, key deleted (UniFi only)
- [ ] D.4 Router screenshots (FRITZ!Box or other router)
- [ ] D.5 Interview
- [ ] D.6 Kit notes moved out, notes written from the templates
- [ ] D.7 Handover: checks, raw files removed, Phase 12 offered

### 02 PC and 1Password
- [ ] 2.1 Kit/pc check
- [ ] 2.2 Programs installed
- [ ] 2.3 1Password settings
- [ ] 2.4 1Password items and SSH keys
- [ ] 2.5 Windows ssh-agent service off (Windows only)
- [ ] 2.6 Public key files
- [ ] 2.7 agent.toml
- [ ] 2.8 1Password restarted, `ssh-add -l` shows the keys
- [ ] 2.9 SSH config

### 03 Router
- [ ] 3.1 Model and version noted
- [ ] 3.2 Updates
- [ ] 3.3 Address plan and DHCP pool (rebuild: DHCP moved from Pi-hole, if it was the DHCP server)
- [ ] 3.4 Admin computer's fixed address (reservation or static)
- [ ] 3.5 Hardening
- [ ] 3.6 Optional extras

### 04B Rebuild an existing Pi (only with Rebuild: yes)
- [ ] R.1 Pi-hole export
- [ ] R.2 Home Assistant backup
- [ ] R.3 Files checked on the admin computer, hashes recorded
- [ ] R.4 Key check
- [ ] R.5 Second copy (recommended)
- [ ] R.6 HA version against the kit
- [ ] R.7 Household DNS on the router
- [ ] R.8 Old system shut down, medium recorded

### 04A Adopt existing Pi (only with MODE: adopt; replaces 04 and 05)
- [ ] A.1 Backups off the Pi (R.1 to R.5), hashes and key check recorded
- [ ] A.2 Reservation for the existing address
- [ ] A.3 New admin user (only with user.pi)
- [ ] A.4 Kit key on the Pi, check by name
- [ ] A.5 Foreign ~/stacks renamed (only with stacks.foreign)
- [ ] A.6 Kit copied and verified (4.6)
- [ ] A.7 Detection and setup.conf (5.1, 5.2)
- [ ] A.8 Rollback point, commits recorded
- [ ] A.9 Stage base, held items decided, held: 0
- [ ] A.10 Stage sshd, held: 0
- [ ] A.11 Stage sudo, held: 0
- [ ] A.12 Stage ufw, LAN_PORTS decided
- [ ] A.13 Bootloader (only if offered), reboot, check-base
- [ ] A.14 Commit
- [ ] A.15 Second audit compared
- [ ] A.16 Container swap (only for a Pi-hole v5 container)

### 04 Flash and first boot
- [ ] 4.1 Imager settings, flashed
- [ ] 4.2 First boot
- [ ] 4.3 Pi reservation
- [ ] 4.4 Pi on its address
- [ ] 4.5 First check
- [ ] 4.6 Kit copied and verified on the Pi, copied archive removed

### 05 Pi base
- [ ] 5.1 Detection
- [ ] 5.2 setup.conf
- [ ] 5.3 Dry run
- [ ] 5.4 Stage base
- [ ] 5.5 Bootloader (only if offered)
- [ ] 5.6 Stage sshd
- [ ] 5.7 Stage sudo
- [ ] 5.8 Stage ufw
- [ ] 5.9 Reboot
- [ ] 5.10 check-base.sh all OK
- [ ] 5.11 First commit

### 06 Pi-hole
- [ ] 6.1 Started, digest checked (adopted: state and version checked)
- [ ] 6.2 Web password (adopted: 1Password item logs in)
- [ ] 6.2a Teleporter import, password again, DHCP off, lists decided (rebuild only)
- [ ] 6.3 Blocklists, gravity
- [ ] 6.4 Teleporter timer
- [ ] 6.5 DNS tests from the PC
- [ ] 6.6 Router: DNS server handed out, IPv6 DNS announcement (setting or recorded choice), security check
- [ ] 6.7 PC uses Pi-hole
- [ ] 6.8 Commit

### 07 Home Assistant
- [ ] 7.0 Backup in place, hash checked (rebuild only)
- [ ] 7.1 Started, digest and stop timeout checked (adopted: state, network and version checked)
- [ ] 7.2 Onboarding, time zone (adopted: skipped, owner login checked)
- [ ] 7.2a Restore instead of onboarding, checks (rebuild only)
- [ ] 7.3 Automatic backups, emergency kit
- [ ] 7.4 User claude-mcp
- [ ] 7.5 Token
- [ ] 7.6 Companion app
- [ ] 7.7 Commit

### 08 Claude access on the Pi
- [ ] 8.1 Scripts in `mcp` in the user folder
- [ ] 8.2 claude-ha key on the Pi
- [ ] 8.3 setup.sh
- [ ] 8.4 ha-mcp started
- [ ] 8.5 Egress block tested
- [ ] 8.6 Bridge test from the PC
- [ ] 8.7 claude-ro and expected.conf, copied key file removed (reports)
- [ ] 8.8 Report test (reports)
- [ ] 8.9 Commit

### 09 Claude Desktop
- [ ] 9.1 uv and Python ready
- [ ] 9.2 Config file found
- [ ] 9.3 Kit/pc checked, config structure shown
- [ ] 9.4 Dry run, entries added (backup made), Claude restarted
- [ ] 9.5 Entries checked after the restart
- [ ] 9.6 Read test (HA, pi_report)
- [ ] 9.7 Automations created, push test

### 10 Backups
- [ ] 10.1 Fresh HA backup after Phase 9
- [ ] 10.2 Pull to the PC
- [ ] 10.3 Restore check on the Pi
- [ ] 10.4 The admin computer's own backup covers vault and backups
- [ ] 10.5 Off-PC copies (Windows: recommended; encryption choice recorded) / cleanup reminder
- [ ] 10.6 Commit

### 11 Final check and handover
- [ ] 11.1 Reboot test
- [ ] 11.2 Health check
- [ ] 11.3 Checks from the PC
- [ ] 11.4 Filled-in copies removed from the vault (`Kit/source` stays), vault folder checked for a kit zip
- [ ] 11.5 Notes reviewed against Progress (checklist), TODOs filled
- [ ] 11.6 Handover to the household

### 12 Admin computer hardening (Windows or macOS part)
- [ ] 12.1 Admin account
- [ ] 12.2 Admin sign-in tested
- [ ] 12.3 Everyday account demoted
- [ ] 12.4 Windows: UAC, Remote Assistance / Mac: FileVault
- [ ] 12.5 Windows: Windows Security / Mac: firewall
- [ ] 12.6 Windows: network profile / Mac: sharing, AirDrop, Gatekeeper, lock screen
- [ ] 12.7 Updates
- [ ] 12.8 Check
- [ ] 12.9 Everything still works as a standard user

## Decisions on site

Answers from the design conversation and later choices (what, why):

-

## Deviations

Anything that went differently from the phase notes, changed copies from `Transfer/` (reason, SHA-256), hardware first runs:

-

## Handover

Last finished step, open questions, what comes next (rules and deviations agreed in chat go under Agreed for this setup):

-
