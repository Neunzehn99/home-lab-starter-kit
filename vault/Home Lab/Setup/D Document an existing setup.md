---
tags: [homelab, setup, docs]
phase: D
---

# D Document an existing setup

Docs mode: write notes for a home lab that already exists, from read-only checks the user runs, screenshots and an interview. Nothing on any host, router, controller or service is changed (rule 19 in [[Start here]]). About 2 to 4 hours, depending on the number of hosts. Comes after 1.0 to 1.4a of [[Setup/01 Start]]. Rules: [[Start here]], [[Working with Claude]].

**Mode · Needs:** docs mode (`Path: docs` in [[Setup/Progress]]); no `site.conf`, no rendering, no modules. Needs step 1.2 passed (the audit and export scripts come from the checked kit) and the pin from 1.3.

This note has no `{{…}}` placeholders. Its boxes contain markers in angle brackets: `<vault path>` from 1.1 (the vault's full path, forward slashes), and per host `<host>`, `<user>` and `<address>` from D.1. Replace them before giving the box.

What this run produces: one note per host in `Hosts/`, plus [[Network]], [[Services]], [[Backups and Recovery]], [[Runbooks]], [[Decisions]], [[Open Tasks]] and the index [[Home Lab]], all written from the templates in `Templates/` (`Template Host` for a Linux host with an audit, `Template Device` for a router, switch, access point, NAS or appliance, `Template Network` and so on). Raw material (audit files, the UniFi export) goes to `Transfer/` and is deleted in D.7 once its content is in the notes.

Rules for the whole run, on top of [[Start here]]:
- Findings are written down, not acted on. RISK findings become [[Open Tasks]] entries that state the risk; NOTE findings become lines in the host note. Don't propose fixes during the run; if the user wants one, record it in Open Tasks for later.
- Facts come only from the audit files, the export, screenshots and the user's answers. What none of them shows is written as `unknown` and gets a line under "From documenting" in Open Tasks. A fact the audit or the export does not print at all is unknown, never "none": this audit version does not show a container's memory or CPU limit, the devices mapped into a container, or the server and export behind a network mount, and the UniFi export does not show which device is plugged into which switch port. Ask, or write `unknown`.
- When several things are asked in one message (the rows of a checklist, a table to fill), number them, so the user can answer by number ([[Working with Claude]]).
- Never into a note: secrets of any kind, MAC addresses, serial numbers, the public (WAN) IP address, Wi-Fi passphrases, VPN keys or peer configs. Names, private addresses, ports, versions and paths are fine.

## Short run (single parts only)

For an owner of single parts who wants the hosts they touch documented: offered after the parts run ([[Setup/01 Start#Single parts: the short way in]]), or chosen before them by an owner who wants nothing changed until the notes exist. It is never a condition for a part. With `Path: docs (parts: ...)` in [[Setup/Progress]] (step 1.4a), the run covers only what the wanted parts touch. It is much shorter than the full run; give no time for it, because no such run has been measured.

| Step | In the short run |
|---|---|
| D.1 | Only the hosts and devices the parts run on, read from or write to (for a backup pull: the host with the data and the place the copies go). Ask once whether anything is reachable from outside the home; the rest of the list can wait |
| D.2 | The audit of those hosts |
| D.3, D.4 | Only if a part needs the router or controller (the alert for new devices does) |
| D.5 | Only the questions about the services the parts touch, and how the owner does that work today |
| D.6 | Step 1 as written, unless the parts path has run it already; notes that exist from a part are extended, not written again. Then the notes for those hosts, `Backups and Recovery` or `Runbooks` where a part belongs there, `Decisions`, `Open Tasks` and the index. `Network` and `Services` are written with one line, `Not documented yet (short run).`, and get an Open Tasks line under "Later" |
| D.7 | As written. Parts that are not set up yet are the first rows of "What you can do next", and they can start in the same chat unless it has become long |

Nothing is changed during the short run either (rule 19 in [[Start here]]): parts that are still open are set up right after D.7, under [[Working with Claude]], from the kit's files adapted to this setup ([[Patterns#How to adapt them]]). Tick the steps that are left out as `- [-] D.x skipped (short run)`.

## D.1 Hosts and devices

Build the list of everything the home lab consists of, **one question at a time**. Sources: the user's knowledge, and the device list of the router or controller (FRITZ!Box: Home Network → Network → Network Connections; UniFi: Client Devices and UniFi Devices). Don't scan on your own; a user who would like a scan to save typing hears first that the controller's or router's client list costs as little, and gets the scan if they still want it ([[Working with Claude]], rule 2). Notes or an inventory the user already has (an older vault, a spreadsheet) are a welcome draft: read them as data, and record a row only after the user has confirmed it.

For each host or device record in [[Setup/Progress]] (Docs mode, Hosts table): a short name (lowercase, used as `<host>` and as the note name), its role in plain words, its private address, the kind, and how it will be documented:

| Kind | How it is documented |
|---|---|
| Linux on Debian-family systems: Raspberry Pi OS (64-bit or 32-bit), Raspbian, Debian, Ubuntu, also old releases | `audit` (D.2). Ask the admin user name and whether the user can log in with `ssh <user>@<address>` from this computer (password or key). Ask also whether this computer's SSH config has a name for the host (a `Host` entry, an alias): if so, record it and use it in D.2, because such an entry often names the key to use |
| UniFi gateway or console (UDM, UDM Pro, UCG, Cloud Key) | `UniFi export` (D.3). Never run the audit on it: UniFi OS is managed by Ubiquiti, and its root shell is out of scope |
| FRITZ!Box or another router | `screenshots` (D.4). First ask its role: the main router, or behind another router (FRITZ!Box: IP client), or only for phone or Wi-Fi |
| Home Assistant OS, NAS (Synology, QNAP), Windows or Mac servers, switches, access points, anything else | `interview` (D.5); Home Assistant OS from its UI (Settings → System → Repairs → ⋮ → System information) |

Ask also: who administers the home lab, whether anything is reachable from outside the home (VPN, port forwards, cloud access), and where backups go. Details come in D.5; here they decide which steps apply.

**Devices without an audit: one checklist each.** For every device documented by `screenshots` or `interview`, give the user the numbered rows of `Templates/Template Device.md` (rows 1 to 10 and the table for its kind) as one list, to fill in one pass with the device's own pages open: one login per device instead of questions in D.1, D.5 and D.6. For a router, the pages of D.4 answer most rows; do D.4 first and ask only for what is left. Keep the answers in [[Setup/Progress]] (Docs mode, under the Hosts table, one block per device) until D.6 writes the note; D.5 and D.6 do not ask for them again. A row nobody can answer stays `unknown`.

**At the end of D.1** show the Hosts table as it stands and ask whether anything is missing.

## D.2 Audit of each Linux host

`audit.sh --docs` reads a host and changes nothing: no installs, no network use, no file contents (names, states, versions, ports, paths, single named keys). It is the unrendered file from `Kit/source`, checked in 1.2. One host at a time, four steps each, on the user's own SSH access. If step 1.4b already ran on this host, run it again here: only `--docs` prints what the notes need.

1. **Copy the script.** Where: Windows: PowerShell (normal). Mac: Terminal. The first connection asks to confirm the host's fingerprint (`yes`), then for the password if it uses one.

**Windows:**
```powershell
# Show the audit script's hash, then copy it to the host's home folder
$ErrorActionPreference = "Stop"; $a = [IO.Path]::GetFullPath("<vault path>\Home Lab\Kit\source\stacks\host\audit.sh"); "audit.sh: " + (Get-FileHash -Algorithm SHA256 $a).Hash.ToLower(); scp $a "<user>@<address>:audit.sh"
```

**macOS:**
```bash
# Show the audit script's hash, then copy it to the host's home folder
V="<vault path>/Home Lab"; echo "audit.sh: $(shasum -a 256 "$V/Kit/source/stacks/host/audit.sh" | cut -d' ' -f1)" && scp "$V/Kit/source/stacks/host/audit.sh" "<user>@<address>:audit.sh"
```

- **Expect:** the hash line, then no error. Keep the hash for step 2.

With an SSH name for the host recorded in D.1, use that name in place of `<user>@<address>` in the boxes of steps 1 to 3 and for the session of step 2 (`scp ... <name>:audit.sh`, `ssh <name>`): without it the key the entry names is not offered, and ssh asks for a password.

2. **Run it.** Where: a second window with a session on the host: `ssh <user>@<address>`. Interactive: sudo asks for the host's password.

```bash
# Hash of the copied script, then the read-only audit in docs mode with its output into ~/audit.txt
sha256sum ~/audit.sh && sudo bash ~/audit.sh --docs > ~/audit.txt
```

- **Expect:** a hash equal to the one from step 1 (all 64 characters), then no output after the password; up to a minute. No password prompt at all is not a fault: the account has sudo without a password (the old Raspberry Pi OS default file `010_pi-nopasswd`; the audit then reports it as `sudo.nopasswd.owner`) or sudo was used in this session a moment ago. Different hash: stop (as in 1.2). `sudo: command not found` or "not in the sudoers file": ask which account administers the host.
- **Restricted sudo** ("user is not allowed to execute ... as root": an appliance image that lets its user run only a fixed list of commands with sudo, seen on a LoxBerry image): if the owner has the root password, run the audit through `su` instead, with the box below. The hash check stays, the output stays in the user's home folder, and the finding NOTE `run.owner` is expected then.

```bash
# Hash of the copied script, then the read-only audit in docs mode as root through su (asks for the root password)
sha256sum ~/audit.sh && su -c "bash $HOME/audit.sh --docs" root > ~/audit.txt
```

3. **Bring the output back.** Where: the window from step 1.

**Windows:**
```powershell
# Copy the audit output into Transfer in the vault, one file per host
scp "<user>@<address>:audit.txt" ([IO.Path]::GetFullPath("<vault path>\Home Lab\Transfer\audit-<host>.txt"))
```

**macOS:**
```bash
# Copy the audit output into Transfer in the vault, one file per host
scp "<user>@<address>:audit.txt" "<vault path>/Home Lab/Transfer/audit-<host>.txt"
```

- **Then:** read `Transfer/audit-<host>.txt`, all of it. It ends with the Findings list (RISK and NOTE) and the counts.

4. **Clean up.** Where: the host session from step 2.

- **Separate yes:** this box deletes two files on the host, `~/audit.sh` and `~/audit.txt`, both put there by this step. Give it only after `Transfer/audit-<host>.txt` has been read. Docs mode changes nothing else on the host.

```bash
# Remove the audit script and its output from the host
rm -f ~/audit.sh ~/audit.txt
```

- **The audit stops early** with `os.haos` (Home Assistant OS) or `os.notdebian` (Alpine, Fedora and other systems): document that host by interview (D.5) and change its row in the Hosts table. For a Linux system the audit cannot read, the owner can instead run that system's own read-only commands for the same sections (users, SSH, ports, firewall, containers, storage; "Looking at a host" in [[Patterns#How to adapt them]]): research them in the distribution's documentation, show each box first, and ask only for names and states, never for file contents.
- **`run.owner`:** the audit ran as root directly; repeat steps 2 to 4 as the admin user with sudo, so the compose folders are found. Expected, and kept, when the restricted-sudo box above was used: say in the host note that compose folders in the user's home were not searched.
- **No SSH access** (keyboard and screen only): copy `audit.sh` with a USB stick, run step 2 on the console without `> ~/audit.txt`, and let the user paste the output from `Home Lab Starter Kit audit` to the counts line.
- **Record** in the Hosts table: audit version and time from the first line, and the counts line.

## D.3 UniFi console (only with a UniFi gateway or console)

The export script reads the console's network setup through Ubiquiti's official Network Integration API: GET requests only, a fixed list of pages (sites, devices, networks, Wi-Fi, firewall zones and policies, ACL and DNS policies, WANs, VPN servers and tunnels, port and IP lists, switch LAGs and stacks), plus the details of each network (subnet, DHCP), device (ports, radios, uplink) and port or IP list; never client devices and never Wi-Fi details (they hold the passphrase). It removes fields named like secrets (Wi-Fi passphrases, VPN keys), masks long tokens and writes one JSON file into `Transfer/`. The API key is typed at a hidden prompt and never stored. Five steps, one at a time.

1. **API key.** Logged in as the owner, open `https://<console address>/network/default/integrations` (`default` is the site; a console with several sites uses another name there; on Network 9 and 10 the page may sit elsewhere under Settings: if it isn't there, ask for a screenshot of Settings) and select Create New API Key. A view-only user cannot create keys (seen on Network 11.1.61), so the key carries the owner's full rights; that is why the script itself only reads. Fields: Name `home-lab-docs`, Description empty, Expiry **1 Month** (the form preselects Never Expires: change it). Copy the key to the clipboard or a temporary 1Password item, never into the chat or a note.

2. **Run the export.** Where: Windows: PowerShell (normal). Mac: Terminal. `<console address>` is the console's private address from D.1. Interactive: the key prompt comes last.

**Windows:**
```powershell
# Read-only export of the UniFi console's network setup into Transfer (asks for the API key, input hidden)
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault path>\Home Lab\Kit\source\windows\unifi-export.ps1" "<console address>" "<vault path>\Home Lab\Transfer\unifi-export.json"
```

**macOS:**
```bash
# Read-only export of the UniFi console's network setup into Transfer (asks for the API key, input hidden)
V="<vault path>/Home Lab"; bash "$V/Kit/source/mac/unifi-export.sh" "<console address>" "$V/Transfer/unifi-export.json"
```

- **Expect:** `Console <address>, certificate SHA-256 …`, the key prompt, one line per site and page (`ok, N item(s)` or a status such as not available on this version), then `Written: … items, … secret field name(s) removed` and `Nothing was changed on the console`.
- **If not:** `the console rejected the API key (HTTP 401)`: key copied wrong or expired; create a new one. `/v1/info answered HTTP …`: the console's Network version is older than the API needs; record it and document the UniFi part by screenshots of the same pages instead. `jq is missing` (Mac): macOS older than 15; record it and use screenshots.
- **Then:** read `Transfer/unifi-export.json`, all of it. Record the certificate SHA-256 and the Network version for [[Network]] (Sources). Pages reported as not available are written as `unknown` in the notes. Firewall: document every policy, system-defined ones included, because migrations between Network versions can change or drop rules and the origin field does not show a modified built-in: user-defined and derived (return) policies one row each in `index` order with their port and IP lists resolved from `traffic-matching-lists/{id}`, built-ins grouped per zone pair, and any built-in with its own filters one row each.

3. **Delete the key, right after the export.** The screenshots of step 4 don't need it, and the script's last line asks for it now. Same page as step 1: delete `home-lab-docs`, then open the page again from the menu and check it is gone from the list. Delete the temporary 1Password item, if there was one.

4. **Screenshots of what the API does not show.** One page at a time, shared in the chat; an empty list is a result too: the port forwarding list (Settings, under Routing or Firewall & Security depending on the version), each WAN's settings (connection type, IPv6, DNS), fixed IP addresses (DHCP reservations, from the client list or the network's settings), the settings of each VPN server the export lists and the VPN Server page as a whole (a Teleport VPN shows only there), the NAT rules in the Policy Engine, and Settings → Identity (whether the console belongs to a UniFi Identity organisation, a cloud connection the export does not show). The key is not needed for any of them.

5. **Record** in the Hosts table: `UniFi export`, date, Network version.

## D.4 Router screenshots (FRITZ!Box or another router)

- **Goal:** the router's role, addresses, DNS, open ports, remote access and update setting are known from its own pages, without changing anything and without a secret reaching the chat.

The user shares screenshots in the chat (not saved in the vault). Go through the table in its order, which is the order of the router's menu: ask for one screen at a time, and for a screen with tabs ask for all its tabs in one step, left to right, so the user visits each screen once. How to find the pages on a router other than a FRITZ!Box, and the other ways to work (the user describes the page, or an official local API, read-only): [[Setup/03 Router#Your router]]; in docs mode nothing is changed through any of them (rule 19). Rule 9 of [[Start here]] applies: never drive the router with a browser tool.

**Pages to capture.** The first column is what to learn on any router; the second is where it is on a FRITZ!Box (menu names can differ between FRITZ!OS versions: if a page isn't there, ask for a screenshot of the menu).

| What to learn | FRITZ!Box |
|---|---|
| Model, firmware version, connection type, role | Overview |
| Role: own internet access, or behind another router. Cover the provider login if shown | Internet → Account Information (first tab only): own access, or "connected via external router" (IP client) |
| What hangs where (repeaters, switches, mesh) | Home Network → Mesh |
| Router address, DHCP on or off and its pool, the DNS server handed out, the IPv6 DNS announcement | Home Network → Network → Network Settings → IPv4 settings, and IPv6 settings |
| Upstream DNS of the router itself | Internet → Account Information → DNS Server |
| Port forwards, access to the router from the internet, dynamic DNS, VPN: one screen, all tabs in one step. Port forwards: an empty list is a result. VPN: only the overview lists (are there connections, of which kind) | Internet → Permit Access → the tabs Port Sharing, FRITZ!Box Services, DynDNS, VPN (IPsec), VPN (WireGuard) |
| Each port share in detail: the list shows only device and share names | In Port Sharing, open each device's shares with the pencil: ports, protocol, on or off. Close with **Cancel**, never OK. If the status is hard to read in a screenshot, the user says it in words |
| Vendor cloud account | Internet → MyFRITZ! Account |
| Static routes, when another router or gateway sits behind this one (double NAT) | Home Network → Network → Network Settings → static routing table (IPv4 routes, and the IPv6 routes next to it) |
| Update setting | System → Update → Auto-Update |

**Never capture**, on any router: pages that show a Wi-Fi key (FRITZ!Box: Wi-Fi → Security, and Wi-Fi → Guest Access: ask in words whether the guest network is on and whether its devices are isolated), the details of any VPN connection, telephony pages with credentials, user or account details (FRITZ!Box: System → FRITZ!Box Users), the public IP address and serial numbers (crop or black them out). If a screenshot shows a secret anyway: say so, don't repeat it, and suggest changing it (rule 6).

Record in the Hosts table: `screenshots`, date, model and firmware version.

## D.5 Interview

Ask **one question at a time** and record the answers under "Decisions on site" in [[Setup/Progress]] (it carries them between chats). Where several items belong together (a table per service, the open rows of a device checklist), ask them as one numbered list. Use what the audits and screenshots showed, so the questions are concrete ("The audit shows a container `nextcloud` on port 8443: what is it used for, and by whom?"):

- **Per service:** what it does for the household, who relies on it, how it is reached (address, app), where its data lives, whether it is backed up.
- **How do you update and start your containers today:** by hand, with a script, with a web tool? Where do the compose files come from: are they edited in place, or deployed from a repository? Ask for the script's place and its commands, not for passwords in it. What works is written down as it is; it is not replaced.
- **DNS:** which clients use which DNS server (two Pi-holes: primary and secondary, or split; are their settings kept in sync, and how).
- **Backups:** what is backed up, how, where to, how often, encrypted or not, when a restore was last tried. What is not backed up.
- **Remote access:** VPN, port forwards, cloud access (UniFi remote access, MyFRITZ!, Plex relay, Home Assistant Cloud): what, why, who uses it. "None" is an answer worth recording.
- **Devices without an audit** from D.1 (NAS, Home Assistant OS, switches, access points): their checklist from D.1 has the facts. Ask here only for rows still open, and for what a checklist cannot hold (why it is set up this way, who relies on it).
- **Accounts:** who administers what; whether a password manager holds the logins (never the logins themselves).
- **History and reasons:** why things are the way they are, where the user knows ("two Pi-holes so the internet keeps working when one is down"). Unknown reasons stay unknown.
- **Plans and known problems:** what the user wants to change or is unhappy with.

## D.6 Write the notes

1. **Move the kit's notes for a new setup out.** Several of them have the same names as the notes written now (Network, Runbooks, Decisions, Open Tasks, Home Lab), and none of them describes this home lab. Nothing is lost: the same notes stay in `Kit/source/examples/` as `Example <name>`, for Claude to reuse ([[Patterns#What the kit ships]]). Where: Windows: PowerShell (normal). Mac: Terminal. Restorable from the Recycle Bin or Trash.

**Windows:**
```powershell
# Move the kit's notes for a new Pi setup to the Recycle Bin and list what is left in the folder
$ErrorActionPreference = "Stop"; Add-Type -AssemblyName Microsoft.VisualBasic; $v = "<vault path>\Home Lab"; foreach ($n in @("Admin computer.md", "Backups and Recovery.md", "Decisions.md", "Home Assistant.md", "Home Lab.md", "If the internet doesn't work.md", "Network.md", "Open Tasks.md", "Pi-hole.md", "Pi.md", "Runbooks.md")) { if (Test-Path -LiteralPath "$v\$n") { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile("$v\$n", "OnlyErrorDialogs", "SendToRecycleBin"); "moved: $n" } }; Get-ChildItem -LiteralPath $v | Select-Object Name
```

**macOS:**
```bash
# Move the kit's notes for a new Pi setup to the Trash and list what is left in the folder
V="<vault path>/Home Lab"; T="$HOME/.Trash/Home Lab kit notes $(date +%Y%m%d-%H%M%S)"; mkdir -p "$T" && for n in "Admin computer.md" "Backups and Recovery.md" "Decisions.md" "Home Assistant.md" "Home Lab.md" "If the internet doesn't work.md" "Network.md" "Open Tasks.md" "Pi-hole.md" "Pi.md" "Runbooks.md"; do [ -e "$V/$n" ] && mv "$V/$n" "$T/" && echo "moved: $n"; done; ls "$V"
```

- **Expect:** eleven `moved:` lines; left are `Backup and recovery best practices.md`, `Claude Setup.md`, `Hardening best practices.md`, `Kit`, `Kit Feedback.md` (and `Kit Feedback Drafts`, if drafts were written), `Patterns.md`, `Setup`, `Start here.md`, `Templates`, `Transfer`, `Working with Claude.md`. When run again: no `moved:` line, the same list.
- **Then:** record the date in [[Setup/Progress]] (Docs mode).

2. **Write the notes**, one at a time, in this order: one note per host or device in `Hosts/`, named by its short name (for example `Hosts/pi4.md`), from the template that fits its row in the Hosts table: `Templates/Template Host.md` for a host documented by `audit`, `Templates/Template Device.md` for everything documented by `UniFi export`, `screenshots` or `interview` (its numbered rows are the D.1 checklist, so the answers are in Progress already), then `Network`, `Services`, `Backups and Recovery`, `Runbooks`, `Decisions`, `Open Tasks`, and last the index `Home Lab`, each from `Templates/Template <name>.md`, at the top of `Home Lab/` (without the word Template). For each note:
   - Read the template, fill its markers from the sources, delete rows and sections that don't apply (say `none` where "nothing" is the finding, for example no port forwards), keep its frontmatter and links, set `updated:` to today.
   - Every RISK finding of every audit becomes one line in [[Open Tasks]] under "Risks found while documenting", in the template's format. Every NOTE finding goes into the host note under Findings. Findings marked as about adopting a Pi don't exist in docs output; if an older adopt audit file is present, use only the `--docs` file.
   - **`Runbooks`** says how this home lab is maintained, with its real hosts, paths and container names. **The user's own way comes first** (step D.5): an existing script or command goes in as it is, with at most one or two suggestions next to it. `Kit/source/examples/Example Runbooks.md` is the model for what has no way yet. Write at least: updating a container, updating each host, and back up and restore for the service the household would miss first. A few commands each. Mark what nobody has tried as `never`, and leave out what isn't there.
   - Show the full note to the user, explain anything unexpected, and write it only after the user's OK. Tick the note in the Hosts table.

## D.7 Handover

1. **Checks** with the user: every host in the Hosts table has a note; every RISK finding is in Open Tasks; every `unknown` has a line under "From documenting"; [[Decisions]] holds the reasons the user gave; [[Home Lab]] links every note.

2. **Hardening of the admin computer.** Not required in docs mode (rule 13). Explain in a sentence why it matters (this computer holds the logins to everything) and add an Open Tasks line under "Later" unless the user declines. The goals are in [[Hardening best practices]] (C1 to C13); no new or adopt setup is needed for them.

3. **Remove the raw files.** The audit files and the UniFi export list names, addresses and ports, and their content is in the notes now. The kit's originals in `Kit/` and its guides in `Setup/` stay: Claude reuses them when something is hardened or added later ([[Patterns#What the kit ships]]). They describe a new setup, not this home lab, and their placeholders stay unfilled. Where: Windows: PowerShell (normal). Mac: Terminal. Restorable from the Recycle Bin or Trash.

**Windows:**
```powershell
# Move the raw files in Transfer to the Recycle Bin and list what is left
$ErrorActionPreference = "Stop"; Add-Type -AssemblyName Microsoft.VisualBasic; $v = "<vault path>\Home Lab"; Get-ChildItem -LiteralPath "$v\Transfer" -File | Where-Object { $_.Name -like "audit-*.txt" -or $_.Name -eq "unifi-export.json" } | ForEach-Object { $_.FullName } | ForEach-Object { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($_, "OnlyErrorDialogs", "SendToRecycleBin"); "moved: $_" }; Get-ChildItem -LiteralPath $v, "$v\Transfer" | Select-Object FullName
```

**macOS:**
```bash
# Move the raw files in Transfer to the Trash and list what is left
V="<vault path>/Home Lab"; T="$HOME/.Trash/Home Lab raw files $(date +%Y%m%d-%H%M%S)"; find "$V/Transfer" -maxdepth 1 \( -name 'audit-*.txt' -o -name 'unifi-export.json' \) -print | while IFS= read -r p; do mkdir -p "$T" && mv "$p" "$T/" && echo "moved: ${p#"$V"/}"; done; ls "$V" "$V/Transfer"
```

- **Expect:** a `moved:` line for each audit file and for the export (if there was one). Left: the notes written in D.6, `Hosts`, `Templates`, `Backup and recovery best practices.md`, `Claude Setup.md`, `Hardening best practices.md`, `Kit`, `Kit Feedback.md` (and `Kit Feedback Drafts`, if drafts were written), `Patterns.md`, `Setup`, `Start here.md`, `Working with Claude.md`; in `Transfer/` only `README.md`. When run again: no `moved:` line, the same lists.

4. **Pin check.** Give the check line from the project instructions once and compare it with the pin, so the user has seen it work. Then tell the user what changes now: from the next chat on, [[Working with Claude]] leads, `Templates/` is there for hosts and devices added later (Claude writes the new note from `Templates/Template Host.md` or `Templates/Template Device.md`), and everything in the table of step 6 can follow on the hardware that is there. A new or adopt setup, for a Raspberry Pi, can still start later from a fresh kit.

5. **Progress:** Status `complete (docs)`, the dates in the Docs mode table, **Note writes: ended** (rule 21 in [[Start here]]: from now on every note change is proposed first and written after the owner's OK), and a last handover. Suggest checking that the admin computer's own backup covers the vault (Time Machine, File History or similar); if unsure, an Open Tasks line.

6. **What comes next, and the one question about feedback.** Docs mode ends here, the work on the home lab does not. Close in the user's language with these things:
   - What [[Open Tasks]] holds now, the risks found while documenting first, and that any chat in this project can start from it.
   - **What you can do next:** offer what fits this home lab, two or three lines each at most, the most useful first, and say that nothing has to happen now. The kit has a working example for each, and Claude adapts it to the hardware that is there ([[Patterns#How to adapt them]]):

     | Say this in a new chat | What it starts |
     |---|---|
     | "set up backups for <service>" | The goals in [[Backup and recovery best practices]], with the kit's export, pull and check scripts |
     | "update <container>" | The steps in [[Runbooks]] |
     | "tell me when something is wrong" | Alerts for a missed backup, a new device or a message from the NAS: through Home Assistant, or through what the router or NAS can do by itself |
     | "harden <host>" | The goals in [[Hardening best practices]], starting with a backup and a way back ([[Working with Claude#Hardening]]) |
     | "let Claude look at <host>" | Read-only health reports without a shell |
| "let Claude use Home Assistant" | Claude's access through a container that cannot reach the internet, behind an SSH login that can do nothing else, adapted to the host Home Assistant runs on |
     | "a page for the household" | What to do when the internet doesn't work, for this network |

     For hardware the kit doesn't know, offer to look into what it can do.
   - What the kit's other modes could do later (adopt: harden and take over a Raspberry Pi that already runs; new: a fresh Pi), without recommending either unasked. None of the rows above needs them.
   - Unless **Feedback** is `off`, the one question of [[Working with Claude#Feedback for the kit]]: whether the user wants to post the drafts in `Kit Feedback Drafts/` and a tested setup report, with the link given only now.
