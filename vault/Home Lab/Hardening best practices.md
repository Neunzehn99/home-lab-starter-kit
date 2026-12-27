---
tags: [homelab, hardening, reference]
kit: 2.0.0-beta.8
---

# Hardening best practices

What a well-protected home lab looks like, as goals with a proof each. Claude compares this list with your setup and proposes what is worth doing. It is reference material, not instructions: the rules are in [[Working with Claude]].

## How to use it

- **Goals, not steps.** How to reach a goal depends on your model and version. Claude researches that, manufacturer first, also for hardware listed as tested below.
- **The proof shows the effect, not the setting.** A setting can be on and do nothing.
- **Not every goal fits every home.** Leaving one out is fine, with the reason in [[Decisions]].
- **Your results go into your own notes,** never in here, so a newer version can replace this note.
- **Proofs never scan the network.** Testing one known port on one known device is fine.
- **Levels:** core (do it, or decide against it), recommended, optional.
- **Start with H1, H2, C1, N1 and S1.** Without a backup and a way back, hardening itself is a risk.

## Hosts (Raspberry Pi, Linux server)

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| H1 | core | Backups are stored off the host and can be restored | A dead SD card costs more than most attacks | The backup is read to the end on another device, and one restore has worked |
| H2 | core | There is a way back before anything changes | A wrong step can lock you out | The host has booted from the spare card or disk, or a rebuild from backups has worked |
| H3 | core | The system still gets security updates and installs them by itself | Known holes get attacked first | The update log shows a recent run; the end-of-support date is in your notes |
| H4 | core | SSH accepts keys only, never root, and every key has a known owner | Passwords get guessed, forgotten keys stay valid | A password login and a root login are refused; every key is matched to a person or job |
| H5 | recommended | SSH works only from named devices | A leaked key is useless elsewhere | A login from another device is refused |
| H6 | core | Becoming root needs a password. Membership in the group `docker` is a decision, because it equals root | Otherwise any program in your account owns the host | `sudo -k; sudo -n true` fails; every member of `docker` is recorded |
| H7 | core | Every listening port has a known program and purpose; leftovers are gone | Forgotten services are not maintained | `sudo ss -lntup` shows nothing unexplained |
| H8 | core | Only needed ports are reachable, only from networks that need them | One infected device should not reach everything | An allowed device connects, another does not; the same after a Docker restart and a reboot |
| H9 | core | No remote access tool you did not decide on | It bypasses the router | None is installed, or [[Decisions]] names it |
| H10 | recommended | No container gets the Docker socket or runs privileged without a reason | Both amount to root on the host | A list of all containers shows none, or the reason is recorded |
| H11 | recommended | Compose files are plain files in git, without secrets; files with passwords are readable only by root or the service's own account | A setup that lives only in a web tool dies with it | Each service starts from its file; no secret is in the repository; another account cannot read the password files |
| H12 | recommended | Images are pinned to a version and digest | `latest` changes without asking | The running digest equals the one in the file |
| H13 | recommended | One service cannot take the others down, above all DNS | One full memory stops the whole home | `docker stats` shows real usage and the limit |
| H14 | recommended | You hear about it when a backup is overdue or a disk fails | Silent failures are found too late | A test alert has arrived |
| H15 | recommended | Unused radios (Wi-Fi, Bluetooth) are off | Fewer ways in | They no longer show up as devices after a reboot |
| H16 | recommended | A regular check notices when settings drift | Updates and quick fixes change things quietly | A deliberate small deviation is reported |
| H17 | recommended | Old drives and cards are wiped or destroyed | They still hold keys and passwords | It is recorded when and how |
| H18 | recommended | A password manager token on a host is made for that host's job alone: a service account of its own, read-only, that reaches only the items the job needs, in a file only the job's account can read | Root on that host reads everything the token reaches; a token for the whole vault turns every host into a master key | The token's own list shows only those items; another account cannot read the file; after the host is retired the token is revoked and refused |

**Traps**

- Docker publishes ports past UFW. They need a narrower port binding or rules in Docker's own chain, `DOCKER-USER`.
- A container on macvlan has its own address, and the host's firewall may not cover it. Then the router or gateway has to.
- `docker inspect` shows a memory limit even when the kernel does not enforce it. On a Raspberry Pi the memory cgroup may be off.
- Removing the sudo exception gains little while the same account is in `docker`.
- Clone a card only after a clean shutdown, and never run original and clone at the same time.
- Test a cloned card with its services stopped. Otherwise it writes to shared storage or a NAS, and the original no longer matches.
- A container created while the memory cgroup was off keeps no limit. Recreate it after switching the cgroup on.
- Jobs and scripts may still log in with a password. Find them before you switch password logins off.
- A host that runs your DNS server should not need that server for its own lookups.
- A password manager token on a host protects nothing on that host: what it reaches is as safe as the host's root account. What it gives is one place to rotate, and no secret in a repository.

## Admin computer

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| C1 | core | The computer and the notes are backed up | They hold the way into everything | One file has been restored and compared |
| C2 | core | The everyday account is a standard user, with a separate admin account | Malware gets no admin rights without a password | An admin task asks for the other account's password |
| C3 | core | The disk is encrypted and the recovery key is kept elsewhere | A stolen computer or a drive sent in for repair gives nothing away | Encryption shows as on; you have found the key without using this computer |
| C4 | core | System and programs update by themselves | As H3 | The update history shows recent installs |
| C5 | core | Malware protection and firewall are on | Basic protection | The status output shows both active |
| C6 | core | The screen locks by itself | An open session is full access | It has locked after the set time |
| C7 | core | SSH keys sit in a password manager that asks on use, not in unprotected files | A program could use them unnoticed | A login triggers the approval; no private key without a passphrase is left |
| C8 | recommended | File sharing and remote desktop are off unless needed | Fewer ways in | The settings show them off, or the reason is recorded |
| C9 | recommended | The address is fixed where hosts trust it, and DNS goes through your own DNS server | Rules by address break when it changes | The reservation is read back; a blocked test name is blocked |
| C10 | core | Secure Boot and the system's protection of memory and drivers are on, where the hardware offers them | They stop attacks below the malware protection | The system's status shows them running, not only switched on |
| C11 | recommended | Common attack paths are blocked (Windows: attack surface reduction rules, LLMNR and NetBIOS off) | Much malware uses the same few ways | The active rules are listed; name lookups at home still work |
| C12 | recommended | Vendor tools you don't need and old firewall rules are gone, and newly installed software opened nothing | Installers add services and rules without saying so | Every inbound rule and listening port is explained |
| C13 | core | Scripts that run with admin rights are in folders only admins can change | Otherwise any program can change what runs as admin | The everyday account cannot save a file there |
| C14 | recommended | The admin computer is not a device that an employer or a school manages | Whoever manages it can read what is on it, and your keys would sit beside their software | The system settings show no management profile or device management, or the reason is recorded |

## Claude and other AI tools

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| A1 | core | Claude gets only the access a task needs: its own user and fixed reports instead of a shell, no root | Text it reads could try to steer it | A login with Claude's key gives the reports and nothing else |
| A2 | core | Scripts that run with your rights are not in folders Claude can write to | A changed script would run as you | The place of each one has been checked |
| A3 | recommended | A tool that holds a token reaches only the service it is for | A compromised tool could send the token away | From inside its container, the internet and other devices don't answer |
| A4 | recommended | Unknown software is examined only in a separate VM without access to the home network | It may be hostile | From the VM, router and hosts don't answer |
| A5 | core | What the AI provider keeps is a decision: whether your chats may be used for training, whether the assistant's memory is on, and what you paste into a chat | Notes and chats describe your network to a company outside the home | The account's privacy settings are read back, and the choice is in [[Decisions]] |

**Trap:** a container without internet access may still send DNS lookups through Docker, and data can leave that way.

## Network

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| N1 | core | The configuration of every router, switch and controller is saved off the device, encrypted | The way back after a wrong rule | The file is there with a recorded hash. Untested restores are noted as such |
| N2 | core | Firmware is current and updates itself where it can | The router faces the internet | The version is compared with the manufacturer's newest |
| N3 | core | Admin logins are personal and strong, with a second factor on every cloud account; factory logins are gone | Whoever has them owns the network | A login from a private browser window asks for the second factor; the factory login is refused; every admin is known |
| N4 | core | Admin pages are not reachable from the internet | As N3 | The page does not open from a phone on mobile data |
| N5 | core | Every port forward has a purpose, on every router in the chain | Each one is a door | The lists are read on all routers; each entry is in [[Decisions]] |
| N6 | core | Devices cannot open ports by themselves (UPnP, NAT-PMP, PCP) | Doors open without you | The setting is read back; the list of opened ports is empty |
| N7 | core | VPN, vendor cloud and other remote access are each a decision | Often on by default | Each is in [[Decisions]]; what is off no longer connects |
| N8 | core | Wi-Fi uses WPA2 or WPA3, and WPS is off | Old methods can be broken | The settings are read back for every network |
| N9 | core | IPv6 is protected like IPv4 | It is easily forgotten | Rules exist for both; a home device is not reachable from outside over IPv6 |
| N10 | recommended | Guests and smart devices cannot reach your computers and hosts | They are rarely updated | From such a device, a named service fails and the needed one works |
| N11 | recommended | Devices use the DNS server you intended, over IPv6 too | Otherwise filtering has gaps | A blocked test name is blocked in every network that should be filtered |
| N12 | recommended | Unused services on network devices are off (SSH, SNMP, Telnet) | Fewer ways in | The settings are read back |
| N13 | recommended | A device that must not be changed is contained by the network | It cannot protect itself | It reaches only what it needs, and only the devices that need it reach it |
| N14 | optional | Intrusion detection, alerts, unused switch ports off | Extra layer with upkeep | A test alert has arrived; an unused port gives no connection |
| N15 | recommended | Devices that don't need the internet have none, above all those without updates | What cannot connect cannot leak or load anything | An update check or a lookup on the device fails |
| N16 | recommended | Admin pages open only from admin devices | A guest or smart device should not even see the login | The page does not load from a phone at home |
| N17 | recommended | You are told when a new device joins | You notice a stranger | A device joining for the first time triggers the alert |
| N18 | recommended | Nobody switches off router, DNS or storage by accident, for example through a smart plug | One tap takes the home offline | The switch is disabled in every app and automation, or no switchable plug is in front |
| N19 | optional | LAN sockets outdoors or in shared areas are protected | Anyone can plug in | An unknown device gets no connection, or the socket is locked away |
| N20 | recommended | If the router has telephony and no phone is used, outgoing calls are blocked and no home device can register as a phone | Attackers run up charges through paid numbers | The block is read back, and the call list shows no outgoing calls |

**Traps**

- VLANs alone do not separate. Many gateways route freely between internal networks until a rule blocks it.
- With two routers in a row, check both.
- A gateway filters between networks, not between two devices in the same one. That takes rules on the switch or on the devices themselves.
- iCloud Private Relay and similar services bypass your DNS server.
- N20: as soon as a phone is connected, revisit the block and check that emergency numbers work.

## NAS and other storage

| ID | Level | Goal | Why | Proof |
|---|---|---|---|---|
| S1 | core | Data you cannot lose has a second copy, one of them offline or outside the home | RAID is not a backup | One file has been restored from that copy |
| S2 | core | The system still gets security updates, or the NAS has no internet access | As H3 | The version and its end of support are in your notes |
| S3 | core | Shares are open only to those who need them, NFS included | Often open to the whole network | A device without permission is refused |
| S4 | recommended | Personal admin account, default admin off, second factor on, repeated wrong logins are blocked | Known names are tried first | The default login is refused |
| S5 | recommended | Snapshots or versions protect against deleted and encrypted files | A plain copy copies the damage too | An older version of a file has been restored |
| S6 | core | Every job has its own account with only its own share | A stolen password opens one share, not all | Each account is refused on the other shares |
| S7 | core | Your everyday account cannot change or delete the backups, and the second copy is not a mirror | Malware on your computer would otherwise destroy both | Deleting a test file in the backup share is refused; a file deleted in the first copy stays in the second |

**Trap:** new password rules can hit existing service accounts at once and stop backups. Check the next backup after such a change.

**Trap:** macOS sends the login it already holds for a NAS address, whatever user a mount names. Two NAS users from one Mac did not work without a person there, so one Mac gets one NAS user, read-only wherever it only reads.

## Guardrails for risky changes

The rules for backups, SSH, firewall and router changes are in [[Working with Claude#Hardening]], because only that note binds Claude.

## Kit scripts that already cover a goal

Claude looks here before writing its own commands. The complete list, with what each file is made for: [[Patterns#What the kit ships]]. On other systems Claude adapts a copy ([[Patterns#How to adapt them]]) and leaves the protection against a lockout in. More on H1, H2, H14, C1, N1, S1, S5 and S7: [[Backup and recovery best practices]].

| Goals | In the kit |
|---|---|
| H1 | `pull-backups`, `check-backup`, the daily Pi-hole export |
| H3 to H5, H8, H9, H15 and the sudo part of H6 | `setup-base.sh` with its stages `base`, `sshd`, `sudo` and `ufw`. Not covered: the group `docker`, and ports that Docker publishes |
| H7 | `audit.sh` finds them, read-only |
| H11, H12 | `save.sh`, `collect.sh` and the compose files |
| H14, N17 | the examples `pihole-export-heartbeat.yaml` and `new-device-alert.yaml`; for a Mac's own backup the example `timemachine-after-pull.sh` |
| C1 | guide `Setup/10 Backups`, step 10.4 |
| H16, A1 | `pi-report` with its user `claude-ro` |
| A3 | `ha-mcp/setup.sh` with the option `--block-egress` |
| C2, C4, C5, C8; on a Mac also C3 and C6 | guide `Setup/12 Admin computer hardening` |
| N2, N3, N5, N6, N8, N20 | guide `Setup/03 Router` |

## What the kit has tested

Tested means done on real hardware. Everything else is a good goal without a tested path: Claude says so before it starts.

| Area | Tested | Not tested yet |
|---|---|---|
| Hosts | Raspberry Pi 3, Raspberry Pi OS Trixie: H1 to H8, H11, H12, H15, H16, with the kit's scripts | Bookworm; a full run on Pi 4 or 5; H10, H13, H14, H17, H18; `DOCKER-USER` rules for published ports; macvlan |
| Admin computer | C7 with 1Password on a Mac; C1 on one Mac with Time Machine to a Synology NAS, one note restored and compared | C2 to C6 and C8: steps exist for Windows and Mac, no complete run; C10 to C14 |
| Claude | A1 and A3 on the same Raspberry Pi 3; A5 on one Claude account | A2, A4 |
| Network | FRITZ!Box 7690, FRITZ!OS 8.51: N2, N5, N6, N8, with an earlier kit version | UniFi: documented read-only, nothing hardened yet; every other router; N15 to N20 |
| NAS | nothing | everything |
