---
tags: [homelab, setup]
phase: 4A
---

# 04A Adopt existing Pi

Only with `MODE: adopt` in [[Setup/Progress]] (decided in step 1.4). Takes over the Pi that already runs in the home instead of flashing a new one: backups off the Pi first, the kit's key and files onto it, a rollback point, then the same stages as [[Setup/05 Pi base]], run with `--adopt` rules: changes that only add something run on their own, everything that replaces, removes or restarts something is **held** until the user decides. Replaces [[Setup/04 Flash and first boot]] and [[Setup/05 Pi base]]; it uses steps 4.6, 5.1, 5.2, 5.5, 5.9 and 5.10 from those notes as written. About 2 hours, more with many held items. Rules: [[Start here]] (rules 17 and 18). Next: [[Setup/06 Pi-hole]] (or the next chosen phase).

**Module · Needs:** `pi-base`, needs `admin`. A.1 parts as in [[Setup/04B Rebuild an existing Pi]]; A.3 only with `user.pi`; A.5 only with `stacks.foreign`; A.16 only for a container swap.

**Before A.1:** Phase 3 comes first, also in adopt. Its steps 3.1, 3.3 and 3.4 belong to `pi-base` (with `ROUTER_CHANGES=no` all three only read); a plan that lists Phases 1 and 2 and then this note has left them out.

**How held items work.** Each stage prints `HELD <ID>: <what it would do>` for every change it didn't make, and a summary. For each one, the user decides:
- **accept:** the next run of that stage gets `--accept <ID>` and makes the change (recorded on the Pi).
- **keep:** the ID goes into `KEEP=` in `~/stacks/host/setup.conf`; the stage leaves it alone from then on, and `check-base.sh` reports it as `INFO kept` instead of `FAIL`.

A stage is done when its summary shows `held: 0`. Items that can interrupt the home's DNS (host DNS, avahi, Docker restarts) form the **DNS group**: the stage shows them together with a six-character code and the expected downtime, and accepts them only all at once with `--accept dns-group=<code>` (or single ones go into `KEEP=`, which changes the code). Read the reference table at the end before each stage, explain every held item in plain words, and give your recommendation.

**setup.conf changes** (KEEP, LAN_PORTS) always use the box of step 5.2 with the complete file, so the user sees all of it.

## A.1 Backups off the Pi

Steps R.1 to R.5 of [[Setup/04B Rebuild an existing Pi]] as written, for what runs on the old Pi (R.1 if Pi-hole runs there, R.2 and R.4 if Home Assistant runs there). The folder is the same `pre-rebuild` folder. R.6 to R.8 are not part of adopt. R.1's way A runs over the login the Pi has today (with `user.pi`: as `pi`); the export file it writes into that home folder and removes again is the only thing on the Pi that this step touches.

- **Record** in [[Setup/Progress]] (Existing Pi): each file with `RESULT: OK` and its SHA-256, the key check. Rule 18: nothing on the Pi changes before this is recorded.

## A.2 Router: reservation for the existing address

- **Goal:** the router reserves `{{PI_IP}}` for the old Pi, so no other device can be given its address.
- **FRITZ!Box:** Home Network → Network → Network Connections → the old Pi's entry (by name or by address `{{PI_IP}}`) → edit → "Always assign this network device the same IPv4 address" on (some models: "Assign permanent IPv4 address" in the device's details), address `{{PI_IP}}` → OK.
- **Other router:** the DHCP reservation for the Pi's entry ([[Setup/03 Router#Your router]]).
- **Check:** open the entry again; it shows the setting with `{{PI_IP}}`. Close with Cancel. With `ROUTER_CHANGES=no` the router's owner makes this one change or agrees to it first.

The Pi keeps its address; nothing restarts. If the audit showed `net.static.*` (address set on the Pi), that setting stays as it is; the reservation keeps the router from handing the address to another device.

## A.3 New admin user (only with `user.pi`)

The kit doesn't accept `pi` as its admin user. `{{PI_USER}}` is created now, with sudo; `pi` stays untouched until the new user works (after A.11), then [[Open Tasks]] gets an item to lock it.

- **Where:** a session on the old Pi as `pi` (`ssh pi@{{PI_IP}}`). Interactive: sudo asks for pi's password, then `passwd` asks twice for the new password from 1Password `{{PI_HOST}} admin password`.

```bash
# Create the new admin user in group sudo, then set its password
sudo useradd -m -s /bin/bash -G sudo {{PI_USER}} && sudo passwd {{PI_USER}}
```

- **Run once:** a second run stops with `useradd: user '{{PI_USER}}' already exists` and does not ask for the password. If the password still has to be set, the user runs `sudo passwd {{PI_USER}}` in that session.
- **Expect:** `password updated successfully`. Then `exit`. sudo does not ask for pi's password when `pi` has a rule for sudo without a password (the audit's `sudo.nopasswd.owner`, or the old default file `010_pi-nopasswd`); then only `passwd` asks, twice.
- **Record now** in [[Setup/Progress]] (Existing Pi, decisions): "`pi` and its sudo rule stay as they are until `pi` is locked ([[Open Tasks]], added in A.11)". After this step the audit calls that rule `sudo.nopasswd.pi` (DECIDE); the sudo stage leaves other accounts alone, so this line is the decision the second audit in A.15 is compared with.
**Only with the audit finding `ssh.allowlist`** (sshd lets only listed users log in): add `{{PI_USER}}` to the list now, through the same session as `pi`. Without it the new user cannot log in in A.4, neither by key nor by password, and sshd only says `Permission denied`.

- **Where:** the session on the old Pi as `pi`.

```bash
# Add the new admin user to sshd's existing AllowUsers line (keeps a copy of the file), check the config and reload sshd
f="$(sudo grep -lsE '^[[:space:]]*AllowUsers[[:space:]]' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf | head -n 1)"; if [ -z "$f" ]; then echo "no AllowUsers line found: nothing done"; elif sudo grep -qE '^[[:space:]]*AllowUsers[[:space:]](.*[[:space:]])?{{PI_USER}}([[:space:]]|$)' "$f"; then echo "{{PI_USER}} is already listed in $f"; else sudo cp -p "$f" "$f.before-kit" && sudo sed -i -E '0,/^[[:space:]]*AllowUsers[[:space:]]/s/^([[:space:]]*AllowUsers[[:space:]].*)$/\1 {{PI_USER}}/' "$f" && if sudo sshd -t; then sudo systemctl reload ssh && echo "added to $f" && sudo sshd -T | grep -i '^allowusers'; else sudo cp -p "$f.before-kit" "$f"; echo "sshd refused the change: $f is back as it was, nothing reloaded"; fi; fi
```

- **Expect:** `added to <file>`, then one `allowusers` line per user, `{{PI_USER}}` among them and every user that was there before. The earlier version of the file stays next to it as `<file>.before-kit`; sshd does not read it. A second run prints `{{PI_USER}} is already listed`.
- **If not:** `no AllowUsers line found`: the limit comes from `AllowGroups` (the audit's SSH section shows `allowgroups`). Then put the new user into one of the listed groups instead: `sudo usermod -aG <group> {{PI_USER}}`, with the group from that line. `sshd refused the change`: stop and read the message above it with the user; the session as `pi` still works.
- The sshd stage (A.10) adds the kit's entries to that line and says that the plain `{{PI_USER}}` entry still lets it log in from any address.

- `{{PI_USER}}` is in the group `sudo` only. It is not in `video`, so `vcgencmd` without sudo fails for it with `Can't open device file`; the kit's checks that need it run with sudo.

## A.4 The kit's key on the Pi

Adds the public key from Phase 2 to `{{PI_USER}}`'s login over the existing access (password or an old key), then checks the kit's way in through 1Password.

**Windows** (PowerShell, normal):
```powershell
# Add the kit's admin public key to the Pi user's authorized keys (asks for the Pi password if it uses one)
Get-Content "$env:USERPROFILE\.ssh\{{PI_HOST}}-admin.pub" | ssh {{PI_USER}}@{{PI_IP}} "umask 077; mkdir -p ~/.ssh; tr -d '\r' >> ~/.ssh/authorized_keys"
```

**macOS** (Terminal):
```bash
# Add the kit's admin public key to the Pi user's authorized keys (asks for the Pi password if it uses one)
ssh {{PI_USER}}@{{PI_IP}} "umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys" < ~/.ssh/{{PI_HOST}}-admin.pub
```

- **Run once:** every run adds the key line again. A second copy of the same line is harmless; before running the box again after an unclear result, run the check below first: if it connects, the key is in place.
- **Expect:** no output.
- **If not:** "Too many authentication failures": 1Password offered its keys first; add `-o PubkeyAuthentication=no` after `ssh` and run it again. "Permission denied" with `user.pi` (A.3) on a Pi whose audit shows `ssh.allowlist`: the new user is not on sshd's list yet, run the second box of A.3 first. "Permission denied" with `user.pi` otherwise: the Pi allows no password logins; give the key through the `pi` session instead: `echo "<public key>" | sudo tee -a /home/{{PI_USER}}/.ssh/authorized_keys` after `sudo install -d -m 700 -o {{PI_USER}} -g {{PI_USER}} /home/{{PI_USER}}/.ssh` (the public key is printed by the box in 4.1; it is not a secret), then `sudo chown {{PI_USER}}: /home/{{PI_USER}}/.ssh/authorized_keys`.

Then the check through the kit's SSH config (same box on both systems; 1Password asks to approve the `{{PI_HOST}} admin` key):

```powershell
# Connect by name with the kit's key only (no password fallback) and show name, address, model, power state and boot disk
ssh -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no {{PI_HOST}} "hostname; hostname -I; tr -d '\0' < /proc/device-tree/model; echo; vcgencmd get_throttled 2>&1; lsblk -d -o NAME,TRAN,SIZE"
```

- **Why the two options:** on an adopted Pi password logins stay on until A.10. Without the options, ssh falls back to the password when the key is not accepted, and the check prints every expected line although the key was never used (seen in the kit's first adopt run).
- **Expect:** no password prompt; `{{PI_HOST}}`, `{{PI_IP}}` first, the board from the audit, `throttled=0x0`, the boot disk. `Can't open device file: /dev/vcio_gencmd` in place of the `throttled` line is fine: the account is not in the group `video` (a new admin user from A.3 is not), and `check-base.sh` reads the power state with sudo in A.13. `Permission denied (publickey)`: the key was not accepted; go back to box 1 of this step, never on with a password. "REMOTE HOST IDENTIFICATION HAS CHANGED" can't be right here (same Pi): stop and find out why. Permission denied: the agent check (2.8) and the SSH config (2.9).

From now on the Pi steps run in a **Pi session**: `ssh {{PI_HOST}}` in its own window.

**Optional, once: `cls` on the Pi.** Not before this point: the backups of A.1 are proven and the admin session exists. Offer it and give the box only on the user's yes. It adds one line to `{{PI_USER}}`'s `~/.bashrc`, so `cls` empties the window on the Pi as it does on the admin computer; without it, the hint next to each Pi box says `clear`. Record the answer in [[Setup/Progress]] (Existing Pi).

- **Where:** Pi session.

```bash
# Add a cls command to this account's shell (like cls on Windows), unless one exists, load it and show it
grep -q "^alias cls=" ~/.bashrc 2>/dev/null || printf '%s\n' "alias cls='clear'" >> ~/.bashrc; source ~/.bashrc; type cls
```

- **Expect:** `cls is aliased to `clear'`. A second run adds nothing.

## A.5 A foreign ~/stacks (only with `stacks.foreign`)

The audit found a `~/stacks` that nothing running uses. It is renamed, not deleted.

```bash
# Rename the old ~/stacks to ~/stacks-old and show the result
test ! -e ~/stacks-old && mv ~/stacks ~/stacks-old && ls -ld ~/stacks-old
```

- **Expect:** one line for `stacks-old`. Record it in [[Open Tasks]]: look through `~/stacks-old` with the user after the setup, then delete it.

## A.6 Copy the kit to the Pi

Step 4.6 of [[Setup/04 Flash and first boot]] as written (copy from the admin computer, then unpack and verify in the Pi session). Its unpack box does nothing if `~/stacks` exists: then stop and find out why.

## A.7 Detection and setup.conf

Steps 5.1 and 5.2 of [[Setup/05 Pi base]] as written, with `KEEP=` and `LAN_PORTS=` empty for now. Compare the detection with the audit; they read the same system. An SD card: `STORAGE=sd`, `TRIM=none` unless the detection says otherwise.

## A.8 Rollback point

- **Where:** Pi session.
- **What it does:** installs git if missing, then copies the live files the stages can change and lists of units, packages, groups, SSH settings, firewall rules, ports and containers into `~/stacks/host/pre-adopt` (no Wi-Fi keys, password hashes, keys or secrets), creates the config repo and tags two commits: `kit-templates` (the kit's files) and `pre-adopt` (the snapshot and setup.conf). Runs once; the stages refuse to run without it.

```bash
# Install git if missing, take the rollback point, show the two tagged commits
sudo apt-get install -y -q git && sudo bash ~/stacks/host/setup-base.sh --snapshot && git -C ~/stacks log --oneline --decorate
```

- **Expect:** `snapshot: kit-templates <id>, pre-adopt <id>`, then two commits, the newer one tagged `pre-adopt`, the older `kit-templates`. Record both short ids in [[Setup/Progress]] (Existing Pi).
- **If not:** "already a git repository" means `~/stacks` was not the kit's fresh copy: stop.

## A.9 Stage base

1. Dry run: shows what would run, every held item with its diff, and the DNS group with its code and downtime. With Debian's own Docker (`docker.io`), the `docker.repo` item also names every Debian package that goes, says when the standalone command `docker-compose` goes with them, and lists each container with its restart policy.

```bash
# Show what the base stage would do and which items it would hold, changing nothing
sudo bash ~/stacks/host/setup-base.sh --stage base --dry-run
```

2. Go through every `HELD` line with the user, one at a time, with the reference table below. Record each answer (accept or keep) under Existing Pi in [[Setup/Progress]]. Kept items: setup.conf box of 5.2 with the IDs in `KEEP=`.
3. **DNS group.** The downtime the dry run prints assumes that this Pi-hole is the network's DNS server. Check that first ([[Network]], or what the router hands out): if the devices get another DNS server, nobody but this Pi notices the gap, and the rest of this step does not apply. If it is the network's DNS: tell the household before it runs and state the downtime. If the group contains `docker.repo` or `apt.upgrade` (Docker restarts or is reinstalled, Pi-hole is down for minutes): move the household DNS to the router first, with the table of R.7 in [[Setup/04B Rebuild an existing Pi]], and back to `{{PI_IP}}` after step 4 (first row of the table in 6.6). Otherwise announcing it is enough.
   With `docker.repo` on `docker.io`, also go through its two lists with the user before accepting: a container whose restart policy is `no` stays stopped after the change until it is started by hand, and anything that calls `docker-compose` (a script, a cron job) has to be changed to `docker compose`.
4. The run, with every accepted item. Replace `<accept options>` with `--accept <ID>` for each accepted ID and `--accept dns-group=<code>` if the group was accepted (the code from the dry run).

```bash
# Run the base stage: additive changes plus the accepted items
sudo bash ~/stacks/host/setup-base.sh --stage base <accept options>
```

- **Expect:** the sections of 5.4, `accepted:` with exactly the IDs given (count them: an ID that is missing did not run), `held: 0`, no block that starts with `== STAGE FAILED`, and with the DNS group a wait for Pi-hole's health status that ends healthy. With `docker.repo` on `docker.io`: `ok: file check: ...`, then `changed: removed ...` with the packages the dry run named, then `changed: Docker installed`. Last line: `Next: ... --stage sshd`.
- **If not:** `== STAGE FAILED at: <step>`: the stage stopped in that step and nothing after it ran. Stop here, whatever the summary below it says. The block names the accepted items that did not run and says when Docker ran before and is down now (then every container on this Pi is down: if this Pi-hole is the network's DNS, [[If the internet doesn't work]] first). Read the command output right above the block with the user, find the cause, and only then run the box again. "these installed packages own files that the new Docker packages ship" or "could not list the files of the new Docker packages": nothing was removed and Docker runs as before; decide with the user what the named package is for before anything else. "the DNS group is now <other code>": its items changed since the dry run (for example new Docker packages in the update list); show the list again, decide again. Held items left: decide them, run the box again (it is idempotent). Pi-hole not healthy after the wait: [[If the internet doesn't work]], then find the cause before anything else.
- Bootloader warning: step 5.5 as written.

## A.10 Stage sshd

Before accepting `ssh.password`: every account that logs in over SSH (Users section of the audit) must have working key login; the audit's `user.nokeys` lists those without. Accounts that should not log in at all are named by the held `ssh.allowusers`.

Dry run first, decide, then the stage with the accepted items. Two windows, as in 5.6: the test runs in a new window.

**The admin user's address.** The kit's `AllowUsers` entry for the admin user is `{{PI_USER}}@{{CLIENT_IP}}` (plus `ADMIN_IPS`): once it is in effect, `{{PI_USER}}` logs in only from the admin computer. On a Pi that had no `AllowUsers` before, that entry is part of the held `ssh.allowusers`: before accepting it, check that this session comes from `{{CLIENT_IP}}` (`echo "${SSH_CONNECTION%% *}"` in the Pi session prints the address it comes from) and that nobody needs the admin login from another device. On a Pi that already has an `AllowUsers` line with the plain name `{{PI_USER}}`, that entry stays and the admin user keeps logging in from anywhere; the stage says so, and tightening it is an [[Open Tasks]] item, not part of adopt.

```bash
# Show the SSH changes and which ones would be held, changing nothing
sudo bash ~/stacks/host/setup-base.sh --stage sshd --dry-run
```

```bash
# Install the SSH drop-in with the accepted items, then pause for a login test from a new window
sudo bash ~/stacks/host/setup-base.sh --stage sshd <accept options>
```

- **Expect:** the effective settings, then the pause: `ssh {{PI_HOST}} true` in a new window, no output → `ok`. `held: 0`. An existing `AllowUsers` gets the kit's users added (that runs on its own). If `sshd -T` doesn't show a value, the stage restores the old state and names an earlier drop-in that wins: decide with the user (keep, or accept the file).
- **On `fail`:** the stage restores the previous config. Find out why before trying again.

## A.11 Stage sudo

As 5.7, with `--accept sudo.nopasswd.owner` if the user accepted removing the NOPASSWD rule (other `sudo.nopasswd.*` findings belong to other accounts: decided in 1.5, not here).

```bash
# Make sudo ask for the password per terminal, with the accepted items; pauses for tests
sudo bash ~/stacks/host/setup-base.sh --stage sudo <accept options>
```

- **Expect:** as in 5.7, `held: 0`. With `user.pi`: add the item "lock `pi` (`sudo passwd -l pi`, remove its keys) once `{{PI_USER}}` has worked for a week" to [[Open Tasks]].

## A.12 Stage ufw

The firewall turns on only when every port reachable from the network is decided.

1. First run, as a dry run: it changes nothing and prints the plan. `kit ports (by module):` lists what the kit opens for the home network with this setup's modules (SSH always; 53 and the Pi-hole web port with `pihole`; 8123 and 5353 only with `ha`). For an adopted Pi-hole container the web port is the one Docker publishes (a line says so), not 8080. A line `LAN_PORTS=... DECIDE:<port>` names every other port that needs a decision. If UFW has rules already (the audit's `fw.ufw.on`), every existing rule that lets traffic in from more than `{{LAN_CIDR}}` is a `HELD fw.rule.<code>` line, with what happens to the port when the rule is removed. A rule whose source is a Docker network on this Pi (the kit's own ha-mcp network `{{MCP_SUBNET}}`, or a network of a container here) is not held: that traffic starts on the Pi itself. It gets a line `from a Docker network on this Pi (...) ... stays`.

```bash
# Show the firewall plan: kit ports, ports to decide and existing rules wider than the home network, changing nothing
sudo bash ~/stacks/host/setup-base.sh --stage ufw --dry-run
```

2. For each `DECIDE:` entry: which program listens (Ports section of the audit), what it is for, and the user's choice: `N/proto` (reachable from the home network) or `closed:N/proto` (not reachable; existing allow rules for it are removed). `closed:` is refused for a port Docker publishes: that container's port mapping decides, not the firewall. Write the line into `LAN_PORTS=` with the box of 5.2.
3. For each `HELD fw.rule.<code>` line: show the user the rule and where it lets traffic in from (a rule without a source means from anywhere, over IPv4 and IPv6, which matters as soon as the Pi has a public IPv6 address or a port is forwarded). The kit's promise is "home network only", so the default is to remove it: `--accept fw.rule.<code>`. The line says whether the home network still reaches the port afterwards through a kit rule or a `LAN_PORTS` entry; if it says the port is closed for everyone afterwards and the home network needs it, add the port to `LAN_PORTS` first. To leave a rule open on purpose: its ID into `KEEP=` (5.2 box) and an accepted-risk line in [[Decisions]]. Record each answer under Existing Pi in [[Setup/Progress]]. Run the dry run of step 1 again until it shows no `DECIDE:` entry and only the held rules that were just decided.
4. The run. Replace `<accept options>` with `--accept fw.rule.<code>` for each rule to remove (nothing if there is none).

```bash
# Apply the firewall: LAN rules for the kit ports and LAN_PORTS, accepted wide rules removed, pauses for a login test
sudo bash ~/stacks/host/setup-base.sh --stage ufw <accept options>
```

- **Expect, UFW was off:** as in 5.8 (safety net, `UFW enabled`, the login test, `rollback timer stopped`), plus one rule per `LAN_PORTS` entry.
- **Expect, UFW was already active:** `logging left as it is`, the LAN rules (`Skipping adding existing rule` for those that exist), then one of two endings. Rules are removed (accepted `fw.rule.<code>` or `closed:` ports): "Safety net: <n> rule(s) are removed from a running firewall", one `changed: ufw rule removed: ...` per rule, the pause for the login test from a new window → `ok` → `rollback timer stopped`. Nothing is removed: `UFW already active: rules were only added, so there is no pause for a login test`. In both cases UFW is never switched off and on.
- **Expect, always:** `held: 0`, and in the rule list at the end no `ALLOW IN` line whose source is `Anywhere` or `Anywhere (v6)` except for rules in `KEEP=`. Read that list with the user line by line; it is the proof of "home network only".
- **If not:** `held:` above 0: a wide rule is not decided; decide it and run again. `fw.rule.<code>: no such rule now`: the rules changed since the dry run, or a `closed:` entry decides that rule; take the ID out and run the dry run again. "login test failed: the removed rule(s) are back": the stage restored them and UFW runs as before; find out why the login failed (is this computer inside `{{LAN_CIDR}}`?) before trying again. If the session hangs after rules were removed: wait 5 minutes, UFW switches itself off, reconnect and find the cause.
- A second firewall (`fw.nft` and the others) stops the stage unless it is in `KEEP=`: one firewall is enough; decide with the user which stays.

## A.13 Bootloader, reboot, check

Steps 5.5 (only if offered; a Pi 3 has no bootloader EEPROM and shows INFO), 5.9 and 5.10 of [[Setup/05 Pi base]] as written. Kept items show as `INFO kept`; every `FAIL` is explained before going on.

## A.14 Commit

```bash
# Record the adopted base in the config repo and show the history
cd ~/stacks && ./save.sh "Adopt: base, sshd, sudo and UFW stages" && git log --oneline --decorate
```

- **Expect:** a third commit above `pre-adopt`. No `git init` here: A.8 created the repo. Kept items, if there are any, are in `host/setup.conf` (`KEEP=`), which this commit includes, as it includes `host/kit-install.conf`, the record of the kit version and the site values (see [[Pi]]).

## A.15 Audit again

The same read-only audit, now from the kit's copy, as a record of what changed.

```bash
# Run the read-only audit again into ~/audit-after.txt
sudo bash ~/stacks/host/audit.sh > ~/audit-after.txt
```

Then, on the admin computer:

**Windows:**
```powershell
# Copy the second audit into Transfer
scp "{{PI_HOST}}:audit-after.txt" ([IO.Path]::GetFullPath("{{VAULT_PATH}}\Home Lab\Transfer\audit-after.txt")); if ($LASTEXITCODE -eq 0) { "copied" }
```

**macOS:**
```bash
# Copy the second audit into Transfer
scp "{{PI_HOST}}:audit-after.txt" "{{VAULT_PATH}}/Home Lab/Transfer/audit-after.txt" && echo copied
```

- **Expect:** `copied`, and `Transfer/audit-after.txt` holds the audit.

Then remove the copy on the Pi (it lists names, addresses and ports).

- **Where:** Pi session.
- **Separate yes:** this box deletes one file on the Pi, `~/audit-after.txt`, which the first box of this step wrote. Give it only after the copy in `Transfer/` has been read.

```bash
# Delete the audit file from the Pi's home folder (one file) and show that it is gone
rm ~/audit-after.txt; ls ~/audit-after.txt 2>&1
```

- **Expect:** `No such file or directory`.

- Compare `audit-after.txt` with `audit-before.txt` and tell the user what changed. **Expect:** `stacks.adopted` in place of `stacks.none`; `ports.lan`, `fw.ufw.on` and `docker.daemonjson` now say that the kit's stage has run; no `fw.ufw.wide` unless a wide rule is in `KEEP=`; no `run.leftover`. Every remaining DECIDE finding is a kept item, a port in `LAN_PORTS` or a decision recorded in [[Setup/Progress]] (with `user.pi`, the `sudo.nopasswd.pi` decision recorded in A.3; a `pihole.envpassword.<name>` decision from 1.4c). Anything else: explain and decide before Phase 6.

## A.16 Container swap (only for a Pi-hole v5 container)

The old v5 container is stopped and kept as the way back; [[Setup/06 Pi-hole]] then starts the kit's Pi-hole and restores the export from A.1 in 6.2a.

1. Household DNS to the router: the table of R.7 in [[Setup/04B Rebuild an existing Pi]], with the PC check there. Tell the household: no ad blocking until 6.6.
2. Pi session. Replace `<old container>` with its name from the audit (`pihole.v5.<name>`).

```bash
# Rename the old Pi-hole container, stop it and keep it from starting again; show its state
docker rename <old container> pihole-v5-old && docker update --restart=no pihole-v5-old && docker stop pihole-v5-old && docker ps -a --filter name=pihole-v5-old --format '{{.Names}}: {{.Status}}'
```

- **Run once:** a second run stops at the rename (`No such container`), because the container already has its new name. Check its state with `docker ps -a --filter name=pihole-v5-old` instead of running the box again.
- **Expect:** `pihole-v5-old: Exited ...`. Its compose file (if any) stays where it is; never run `docker compose up` there again, or it comes back on port 53.
- Record in [[Open Tasks]]: remove `pihole-v5-old` and its image after a week of the kit's Pi-hole.
- Next: [[Setup/06 Pi-hole]] from 6.1 (6.1 checks that port 53 is free).

## Way back

Only when a stage failed or the user asks (rule 4); never as a box next to a step.

- Each stage restores its own change on `fail` (sshd, sudo, ufw), and UFW switches itself off after 5 minutes without `ok`.
- Every file a stage replaced is in `/var/backups/home-lab-kit` with a time stamp.
- `~/stacks/host/pre-adopt` holds the state before A.9: files (path with `/` replaced by `_`) and lists. Restore single files or units from it with the user, one step at a time, after explaining what each changes.
- Pi-hole and Home Assistant: the checked files from A.1.

## Reference: held items

| ID | What it changes | Recommend |
|---|---|---|
| `dns.host` (DNS group) | The Pi's own lookups go to Quad9 instead of the router or Pi-hole | accept |
| `apt.upgrade` (DNS group with Docker packages) | Full system update | accept |
| `svc.smartd` | Disables smartmontools | accept (SD cards have no SMART) |
| `svc.avahi` (DNS group) | Masks avahi (`.local` names, AirPrint, Samba discovery) | accept, unless a kept service announces itself on the network |
| `svc.wpa` | Masks Wi-Fi (never while the Pi uses Wi-Fi) | accept with `NET=ethernet` |
| `svc.serial` | Masks the serial console | accept, unless a cable console is used |
| `remote.rpi-connect`, `remote.rpi-connect-lite` | Removes Raspberry Pi Connect (remote access from outside) | accept; keep only with an accepted-risk line |
| `trim.timer` | Disables the TRIM timer (`TRIM=none`) | as the profile says |
| `docker.repo` (DNS group when replacing `docker.io`) | Docker from Docker's checked repository. With `docker.io`: Debian's Docker packages (named in the item) are removed and Docker's are installed, Docker stops and starts, images, containers and volumes stay. Before anything is removed the stage downloads the new packages and checks that no other installed package owns one of their files. The standalone `docker-compose` command goes; containers with restart policy `no` stay stopped | accept, after going through the two lists (A.9 step 3) |
| `docker.daemonjson` | The kit's `/etc/docker/daemon.json` (log limits); Docker restarts | accept, unless the diff shows a setting in use (data folder, registry) |
| `boot.cmdline` | `cmdline.txt` (memory cgroup, UAS quirk) at the next reboot | accept |
| `boot.radios` | Wi-Fi and Bluetooth off in `config.txt` | as `NET` and `BLUETOOTH` say |
| file paths | A kit file replaces a different existing one (diff shown) | accept, unless the diff removes something the user relies on |
| `ssh.password` | No password logins | accept once every SSH account has key login |
| `ssh.rootlogin` | No root login over SSH | accept; if root logs in, find out why first |
| `ssh.allowusers` | A first `AllowUsers` line; the accounts named can no longer log in over SSH, and the admin user logs in only from the admin computer's address | accept if none of them needs SSH and the admin computer is on `CLIENT_IP` (A.10) |
| `ssh.hardening` | The rest of the kit's SSH settings | accept |
| `sudo.nopasswd.owner` | Removes sudo without password for `{{PI_USER}}` | accept, unless a script of the user needs it (then find another way) |
| `fw.nft`, `fw.iptables-persistent`, `fw.netfilter-persistent`, `fw.firewalld` | Keep only: a second firewall next to UFW | decide which one stays; KEEP keeps it and its rules are documented |
