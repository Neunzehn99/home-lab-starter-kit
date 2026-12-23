---
tags: [homelab, setup]
phase: 6
---

# 06 Pi-hole

Start Pi-hole, set its lists and daily export, test it, then make it the network's DNS (router visit 3). About 30 minutes. Rules: [[Start here]]. Details: [[Pi-hole]]. Next: [[Setup/07 Home Assistant]].

**Module · Needs:** `pihole`, needs `pi-base`.

**Adopt** ([[Setup/Progress]], Existing Pi says how Pi-hole came in):
- **Container swap:** every step as written; 6.2a restores the v5 export from A.1.
- **Not there before:** every step as written.
- **Adopted container** (named `pihole`, its compose file stays where it was): 6.1 is replaced by the check below; 6.2 only if the password in 1Password `Pi-hole web` doesn't log in (then run the 6.2 box; with the audit finding `pihole.envpassword.pihole` see the paragraph below first); 6.2a is skipped; 6.3: ask whether to keep the existing lists or switch to the kit's two (as in 6.2a step 5), and use the web address with the port the container publishes (the firewall stage printed it, the audit's Ports section shows it: often 80, not the kit's 8080; the rendered [[Pi-hole]] note still says 8080 until step 11.5 corrects it); 6.4 to 6.8 as written (6.6 and 6.7 are usually checks: the router may point at `{{PI_IP}}` already, but the IPv6 settings still apply). Never run `docker compose up` in `~/stacks/pihole` for an adopted container: it would collide with the running one. Updates of the adopted container happen in its own compose folder, outside the kit for now: record that under Open questions.

```bash
# Adopted Pi-hole: show its state, image, version and restart policy (changes nothing)
docker ps --filter name='^pihole$' --format '{{.Names}}: {{.Status}}, {{.Image}}' && docker exec pihole pihole -v && docker inspect -f 'restart: {{.HostConfig.RestartPolicy.Name}}' pihole
```

- **Expect (adopted):** `pihole: Up ... (healthy)`, Pi-hole v6 versions, restart `unless-stopped` or `always`. Record the versions under Existing Pi; an older version than the kit's `image:` line is noted, not changed now.

**Adopted container with its web password in the environment** (audit `pihole.envpassword.pihole`, decided in 1.4c). While the key `FTLCONF_webserver_api_password` (v5: `WEBPASSWORD`) is set, the 6.2 box asks twice and then refuses with `webserver.api.password set by environment variable`: nothing is changed, and the password stays what the compose file says. If the decision was to keep it: nothing to do, and 1Password `Pi-hole web` holds that value. If the decision was a hash instead of plain text: the user takes that one line out of the container's own compose file (name the key; never print the file or the value), recreates the container in its folder with the box below (DNS on this Pi is gone for some seconds: state it first, as for every DNS downtime), then runs the 6.2 box with a new generated password from 1Password. `<folder>` is the compose folder from the audit's Containers section.

```bash
# Recreate the adopted Pi-hole container from its own compose file after the password key was removed, and show its state
cd <folder> && docker compose up -d && sleep 20 && docker ps --filter name='^pihole$' --format '{{.Names}}: {{.Status}}'
```

- **Expect:** `pihole: Up ... (healthy)` or `(health: starting)`; then 6.2.

Boxes marked "Pi session" run in `ssh {{PI_HOST}}`. The image was already downloaded in Phase 5.

## 6.1 Start and check the image

- **Where:** Pi session.

```bash
# Port 53 must be free; start Pi-hole, wait, show the status and the digest of the image it runs
sudo ss -tulpn | grep -E ':53\s' || echo "port 53 free"; cd ~/stacks/pihole && docker compose up -d && sleep 30 && docker ps --format '{{.Names}}: {{.Status}}' && docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' pihole)" && grep 'image:' compose.yml
```

- **Expect:** `port 53 free`, `pihole: Up ... (healthy)` (`health: starting` in the first minute is fine; on a Raspberry Pi 3 or an SD card it can take 2 to 3 minutes: check again with `docker ps` before 6.2), then the digest `pihole/pihole@sha256:66c798d7...`, which must match the `@sha256:` part of the `image:` line.
- Why not `docker image inspect pihole/pihole:<tag>`: an image pulled by tag **and** digest is stored without its tag, so that lookup fails with "No such image". Reading the digest from the running container is the reliable way.

## 6.2 Web password

- **Where:** Pi session. Interactive: type the password from 1Password `Pi-hole web` twice (nothing is shown).

```bash
# Set the Pi-hole web password (asks twice)
docker exec -it pihole pihole setpassword
```

- **Expect:** "New password set". There is no password variable in `compose.yml` on purpose: it would lock the setting and override a Teleporter import.

## 6.2a Restore the old Pi-hole's export (rebuild only)

Only with **Rebuild: yes** and a Pi-hole export recorded in [[Setup/Progress]] (step R.3 of [[Setup/04B Rebuild an existing Pi]]). Brings back the old lists, groups, clients, local DNS records and CNAMEs. The upstream servers, the listening mode and the `pi.hole` answer stay as `compose.yml` sets them: those settings are fixed by the container's environment and an import can't change them.

1. **A Pi-hole v6 export (`.zip`): import on the command line.** Four boxes; `<export file>` is the file in `pre-rebuild` with the hash recorded in Progress.

**Windows** (PowerShell, normal):
```powershell
# Copy the export to the Pi's home folder
scp "$env:USERPROFILE\Backups\{{PI_HOST}}\pre-rebuild\<export file>" "{{PI_HOST}}:pihole-import.zip"; if ($LASTEXITCODE -eq 0) { "copied" }
```

**macOS** (Terminal):
```bash
# Copy the export to the Pi's home folder
scp "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/pre-rebuild/<export file>" "{{PI_HOST}}:pihole-import.zip" && echo copied
```

- **Where:** Pi session, for the next three boxes.

```bash
# Show the hash of the copied export
sha256sum ~/pihole-import.zip
```

- **Expect:** the hash recorded in R.3, all 64 characters. Another hash: stop and find out which file was copied; never import it.

```bash
# Import the export into the Pi-hole container (settings, lists, groups, clients, local DNS records)
docker cp ~/pihole-import.zip pihole:/tmp/pihole-import.zip && docker exec pihole pihole-FTL --teleporter /tmp/pihole-import.zip
```

- **Expect:** a list of what was imported: the settings (`pihole.toml`), the DHCP leases and the block database's tables (lists, groups, clients, domains). Files of the old system that the container does not use (`etc/hosts`, the query database) are skipped; that is normal. A second run is harmless.
- **If not:** an error from `pihole-FTL`: the file is not a v6 export; use the web import in 2.

- **Separate yes:** this box deletes two files, both put there by this step: `~/pihole-import.zip` on the Pi and `/tmp/pihole-import.zip` inside the container. Give it only after the import's output has been read. The export itself stays in `pre-rebuild`.

```bash
# Delete the copied export on the Pi and inside the container (two files) and show that the first is gone
rm ~/pihole-import.zip; docker exec pihole rm /tmp/pihole-import.zip; ls ~/pihole-import.zip 2>&1
```

- **Expect:** `No such file or directory`.

2. **A Pi-hole v5 export (`.tar.gz`): import in the web UI.** The command line does not read the v5 format. Open the web UI, log in with the password from 6.2, then Settings → Teleporter → **Import**: choose the export from `pre-rebuild` (the file with the hash recorded in Progress), keep every part ticked, Import. If the Mac's file dialog greys the file out, switch the dialog to all files.

```text
http://{{PI_IP}}:8080/admin
```

3. Run the box of **6.2 again**: the archive can carry the old password hash, which would replace the one just set. Log in again with the password from 1Password.
4. Check what came over:

- **Where:** Pi session.

```bash
# DHCP must be off; count the local DNS records and CNAMEs that came over (counts only, no names)
echo "dhcp.active: $(docker exec pihole pihole-FTL --config dhcp.active)"; echo "local DNS records: $(docker exec pihole pihole-FTL --config dns.hosts | grep -o '"[^"]*"' | wc -l)"; echo "CNAMEs: $(docker exec pihole pihole-FTL --config dns.cnameRecords | grep -o '"[^"]*"' | wc -l)"
```

- **Expect:** `dhcp.active: false`; the two counts as the user remembers them from the old Pi-hole (0 is fine if there were none). The web UI (Settings → DNS) shows the upstream servers as set by the environment: expected.
- **If `dhcp.active: true`** (the old Pi-hole was the DHCP server; step 3.3 moved DHCP to the router): turn it off in the container, then check again with the box above.

```bash
# Turn Pi-hole's DHCP server off (the router hands out addresses)
docker exec pihole pihole-FTL --config dhcp.active false
```

5. **Lists:** the import brought the old blocklists. Ask the user: keep them, or switch to the kit's two lists. Then 6.3 either way: switching follows the table there, keeping skips to the gravity run. Record the choice under Decisions on site in [[Setup/Progress]].

A later `WARN` from `pi_report selftest` about a setting the import carried over (for example `dns.interface` from a v5 install) is settled in Phase 8: keep it in `expected.conf` or reset it.

## 6.3 Blocklists and gravity

Open the web UI and log in:

```text
http://{{PI_IP}}:8080/admin
```

The list page directly:

```text
http://{{PI_IP}}:8080/admin/groups/lists
```

**Lists**: add both, each with its comment; then remove or disable every other list so only these two remain. (Rebuild with the old lists kept, 6.2a: leave the lists and only build the block database.)

| Address | Comment |
|---|---|
| `https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/pro.txt` | `HaGeZi Multi PRO` |
| `https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/tif.txt` | `HaGeZi TIF` |

Then build the block database:

- **Where:** Pi session.

```bash
# Download the lists and build Pi-hole's block database (takes a minute or two)
docker exec pihole pihole -g
```

- **Expect:** for each of the two lists a block with `Status: Retrieval successful`, then `[✓] Done.` at the end. The number of domains is about 1.1 million for the two lists (measured December 2026: 236,690 for PRO and 865,864 for TIF, 1,064,766 unique). List sizes change, so a number in that region is fine; what counts is that both lists were retrieved. (These lists are in adblock format, where one entry covers a domain and its subdomains; older descriptions that count every name give higher numbers.)

## 6.4 Daily export (Teleporter)

- **Where:** Pi session.
- **What it does:** installs the timer that exports Pi-hole's settings every day at 05:50 to `~/backups/pihole-teleporter` (keeps 14), and runs it once now.

```bash
# Install and start the daily Pi-hole export, run it once and show the result
sudo install -m 644 ~/stacks/host/pihole-teleporter-backup.service ~/stacks/host/pihole-teleporter-backup.timer /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl enable --now pihole-teleporter-backup.timer && sudo systemctl start pihole-teleporter-backup.service && journalctl -u pihole-teleporter-backup.service -n 5 --no-pager
```

- **Expect:** a line `saved pi-hole_..._teleporter_....zip (about 27000 bytes), 1 archives kept`. The zip contains the password hash and client list: never into git (it isn't).

## 6.5 Test from the admin computer

**Windows** (PowerShell, normal):
```powershell
# Ask Pi-hole directly: a normal name, an ad domain, and its own name
Resolve-DnsName example.com -Server {{PI_IP}} -Type A; Resolve-DnsName ad.de.doubleclick.net -Server {{PI_IP}} -Type A; Resolve-DnsName pi.hole -Server {{PI_IP}} -Type A
```

**macOS** (Terminal):
```bash
# Ask Pi-hole directly: a normal name, an ad domain, and its own name
dig +short @{{PI_IP}} example.com A; echo ---; dig +short @{{PI_IP}} ad.de.doubleclick.net A; echo ---; dig +short @{{PI_IP}} pi.hole A
```

- **Expect:** real addresses for `example.com`; `0.0.0.0` for `ad.de.doubleclick.net`; `{{PI_IP}}` for `pi.hole`.
- **If not:** a timeout means Pi-hole isn't reachable (`docker ps`, UFW, wrong address); stop here: the next step would take the whole house's DNS down.

## 6.6 Router visit 3

- **Goal:** every device in the home gets Pi-hole (`{{PI_IP}}`) as its only DNS server from the router, for IPv4 and for IPv6, so nothing bypasses it.

From now on, Pi-hole is the whole house's DNS. Tell the user: if the Pi is down, nobody can open websites; [[If the internet doesn't work]] is the fallback.

**With `ROUTER_CHANGES=no`:** nothing is changed in the router. Tick 6.6 as skipped and tell the user what that means: the router keeps handing out its own DNS server, so only devices whose DNS server is set to `{{PI_IP}}` by hand use Pi-hole. 6.7 does that for the admin computer if the user wants it; other devices are the user's choice, one by one. Record it in [[Network]] and [[Pi-hole]].

Three settings, one at a time:

| Goal | FRITZ!Box |
|---|---|
| The DNS server the router hands to devices (IPv4, through DHCP) is `{{PI_IP}}` | Home Network → Network → Network Settings → IPv4 settings → **Local DNS server**: `{{PI_IP}}` → OK |
| The router does not announce itself as DNS server over IPv6 (see below) | Home Network → Network → Network Settings → IPv6 settings: the options that announce the FRITZ!Box as DNS server for IPv6 (DNSv6 server in router advertisements, RFC 5006, and DNS servers from DHCPv6) **off**. Leave IPv6 itself on |
| Nothing became reachable from the internet in the meantime | Diagnostics → Security: read once more, no port sharing, no remote access |

**Other router:** the first setting is usually on the LAN or DHCP server page ("DNS server", sometimes two fields: put `{{PI_IP}}` in the first and leave the second empty, never a public DNS server there, or devices use it to get around Pi-hole). If the router can't hand out another DNS server at all, the kit has no step that puts the whole household on Pi-hole (Pi-hole as the DHCP server is planned, not built). Don't stop: go on as with `ROUTER_CHANGES=no`, so only devices set by hand use Pi-hole (6.7), and 11.5 and 11.6 correct the notes. Tell the owner, and record it under Deviations and in [[Kit Feedback]].

After each Apply, open the same page again from the menu and read the value back. Don't change the router's own upstream DNS (the DNS servers the router itself asks; FRITZ!Box: Internet → Account Information → DNS Server). Read it once, though, also with `ROUTER_CHANGES=no`, and record it in [[Network]] (DNS flow, "The router's own lookups"), for IPv4 and IPv6: the provider's servers, other servers, or this Pi. It decides how guest-network lookups travel, and when it is this Pi, conditional forwarding in Pi-hole stays off ([[Pi-hole]]). Close the page with Cancel.

**IPv6 DNS announcement.** Many routers also announce themselves as DNS server over IPv6 (in router advertisements, RDNSS, or through DHCPv6). Devices that prefer that server bypass Pi-hole without any sign of it. Pi-hole can't prevent this from its side while the router keeps announcing. So:

1. Look for the setting that stops the announcement (FRITZ!Box: the row above). If it exists: switch it off and go on.
2. If the router has no such setting, or it can't be switched off, **ask the user and record the choice** in [[Decisions]] and [[Network]]. Explain both options with their cost and suggest the first:
   - **IPv6 off in the home network** (suggested): the router stops giving devices IPv6 addresses, so the announcement is gone and every lookup goes through Pi-hole. Cost: no IPv6 for the home's devices; almost everything works over IPv4, but say so. Some connections need IPv6 on the router itself (DS-Lite, common with cable), and a router may then not allow switching it off for the home network: check the manufacturer's documentation first, and if it can't be done, this option is out.
   - **Accept and document the bypass:** IPv6 stays on, and devices that use the router's IPv6 DNS server are not filtered. Record it as an accepted risk in [[Open Tasks]], with which devices showed it in 6.7.
3. Whatever was chosen, 6.7 shows the result on the admin computer.

## 6.7 The admin computer uses Pi-hole

- **Goal:** the admin computer asks only `{{PI_IP}}` for names, proven by its own list of DNS servers.

How the computer gets its DNS server follows from how it gets its address (`CLIENT_IP_HELD` in [[Setup/Progress]]: `{{CLIENT_IP_HELD}}`):

- **`reservation`:** it takes the DNS server from the router. The boxes below renew the lease and show the result.
- **`static`:** the DNS server is typed in on the computer, next to the address, so renewing a lease changes nothing. Set it by hand first, then run the check. **Windows:** Settings → Network & internet → the adapter (Ethernet or Wi-Fi) → DNS server assignment → Edit → Manual → IPv4 on → Preferred DNS `{{PI_IP}}`, Alternate DNS empty → Save. **Mac:** System Settings → Network → the service → Details → DNS → under DNS Servers add `{{PI_IP}}` and remove any other entry → OK. A hand-set IPv4 DNS server does not stop the computer from learning an IPv6 DNS server from the router: the check below shows it, and the answer to it is in 6.6.
- **6.6 was skipped** (`ROUTER_CHANGES=no`, or a router that can't hand out a DNS server): the router still hands out its own DNS server, so with `reservation` there is nothing to renew. Either skip 6.7 (tick it as skipped with the reason; 6.5 has already tested Pi-hole directly), or, if the user wants the admin computer filtered, set its DNS server by hand as under `static` and run the check.

**Windows** (PowerShell, normal):
```powershell
# Renew the PC's address and show which DNS servers it now uses
ipconfig /renew | Out-Null; Get-DnsClientServerAddress | Where-Object { $_.ServerAddresses } | Select-Object InterfaceAlias, AddressFamily, ServerAddresses
```

**macOS:** with `reservation`, first renew the lease: System Settings → Network → Ethernet or Wi-Fi → Details → TCP/IP → **Renew DHCP Lease** (or switch Wi-Fi off and on). Then in Terminal:
```bash
# Which DNS servers the Mac now uses
scutil --dns | awk '/nameserver\[/{print $3}' | sort -u
```

- **Expect (Mac):** only `{{PI_IP}}`. An IPv6 address there (often starting with `fd` or `fe80`) is the router announcing itself over IPv6: the setting or the decision of 6.6 isn't in effect yet.
- **Expect (Windows):** for the network adapter: IPv4 only `{{PI_IP}}`, IPv6 empty or only `fec0:0:0:ffff::1` to `::3` (Windows placeholders, harmless); loopback or virtual adapters may list others: ignore them. Any other IPv6 DNS server (often starting with `fd` or `fe80`) is the router announcing itself over IPv6: the setting or the decision of 6.6 isn't in effect yet.
- With **accept and document** chosen in 6.6, an IPv6 DNS server of the router is the expected result here: record it instead of stopping.
- Other devices pick up the change when they reconnect or renew their lease (Wi-Fi off and on).

## 6.8 Commit

- **Where:** Pi session.

```bash
# Record the Pi-hole setup in the config repo
cd ~/stacks && ./save.sh "Pi-hole, HaGeZi lists, Teleporter timer"
```

- **Expect:** `save.sh` may ask for the sudo password, lists files of later phases as `not present, skipped`, then makes a commit or says `No changes.`. `No changes.` is normal here: the compose file and the timer files were committed in 5.11 and are installed unchanged, and Pi-hole's own settings (lists, password) are not in git; they are in the Teleporter export of 6.4.
