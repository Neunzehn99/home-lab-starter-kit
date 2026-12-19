---
tags: [homelab, host]
updated: <date>
---

# <host>

Back to [[Home Lab]]. <One sentence: what this host does for the household.>

## Hardware and system

| Item | Value |
|---|---|
| Model or board, RAM | <model> |
| Boot disk | <SD card, SSD via USB adapter, NVMe, disk> |
| System and version, architecture | <for example Raspberry Pi OS 13 (trixie), arm64> |
| Address and how it is set | <private address>, <router reservation, fixed on the host, or plain DHCP> |
| Network | <cable or Wi-Fi>, <network or VLAN> |
| Admin user and login | <user>, <SSH with key or password>, <from where> |
| Updates | <unattended-upgrades or by hand>, last update <date or unknown> |
| Documented from | <audit version and date, export, screenshots, interview> |

## Services

| Service | Runs as | Image or version | Reachable from the network | Config or compose folder | Purpose |
|---|---|---|---|---|---|
| <name> | <container or native> | <image:tag or version> | <port/proto, or no> | <path> | <what it does> |

Who relies on which service and how they connect: [[Services]].

## Security

- SSH: <password login on or off, root login, AllowUsers>
- sudo: <users in group sudo, NOPASSWD rules>
- Firewall: <UFW on or off and its allow rules, DOCKER-USER rules, other firewalls>
- Other login users: <names and whether they have keys>

## Storage and backups

- Disks and use: <root disk size and use, other disks or mounts>
- Backed up: <what, see [[Backups and Recovery]]>; not backed up: <what>

## Findings

NOTE findings from the audit, one line each (`<id>`: text). RISK findings are listed in [[Open Tasks]].

- `<id>`: <text>

## History

- <date>: documented (docs mode)
