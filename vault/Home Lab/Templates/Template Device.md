---
tags: [homelab, device]
updated: <date>
---

# <device>

Back to [[Home Lab]]. <One sentence: what this device does for the household.>

For a router, switch, access point, NAS or another device that is documented from its own pages, an export or an interview, not from an audit. A Linux host with an audit uses `Template Host`. The numbered rows are also the checklist for this device in step D.1: one login, one pass through the rows. What nobody could read or answer is written as `unknown`, never as `none`.

## Device

| No. | Item | Value |
|---|---|---|
| 1 | Kind and role | <main router, router behind another router, switch, access point, NAS, appliance> |
| 2 | Model | <model> |
| 3 | Firmware or system version | <version> |
| 4 | Address and how it is set | <private address>, <fixed on the device, reservation, plain DHCP> |
| 5 | Where it is connected | <port or device it hangs on; cable or Wi-Fi; network or VLAN> |
| 6 | Administered by, and how | <who>, <web UI, app, controller, SSH on or off> |
| 7 | Login kept in a password manager | <yes or no; never the login itself> |
| 8 | Updates | <automatic or by hand>, last update <date or unknown> |
| 9 | Reachable from the internet or through a vendor cloud | <no, or what and why> |
| 10 | Documented from | <screenshots, export, interview>, <date> |

## What it does

Keep the table that fits the kind and delete the others.

**Router or gateway**

| No. | Item | Value |
|---|---|---|
| 11 | DHCP server | <on or off>, pool <from to> |
| 12 | DNS server handed to devices (IPv4) | <address> |
| 13 | DNS announced over IPv6 | <on or off, which address> |
| 14 | The router's own upstream DNS (IPv4 and IPv6) | <provider's, or which servers; a Pi-hole in the home?> |
| 15 | IPv6 in the home network | <on or off> |
| 16 | Port sharing or forwards | <port, protocol, to which device, on or off; or none> |
| 17 | Static routes | <network, via which address; or none> |
| 18 | VPN | <kind and number of connections; never keys or peer details; or none> |
| 19 | Guest network | <on or off, isolated from the home network or not> |

**Switch**

| No. | Item | Value |
|---|---|---|
| 11 | Ports and what hangs on each | <port: device, link speed> |
| 12 | Uplink | <port, to which device> |
| 13 | Link aggregation | <ports, to which device; or none> |
| 14 | VLANs | <which ports carry which networks; or none> |

**Access point**

| No. | Item | Value |
|---|---|---|
| 11 | Uplink | <cable to which port, or wireless to which device> |
| 12 | Networks it serves | <which networks or VLANs; never a Wi-Fi key> |
| 13 | Managed by | <its own UI, a controller, the router's mesh> |

**NAS or appliance**

| No. | Item | Value |
|---|---|---|
| 11 | Drives | <number, size, RAID level or pool, health as the device reports it> |
| 12 | Memory | <RAM> |
| 13 | Shares | <name, protocol (SMB, NFS), used by whom> |
| 14 | Services that run on it | <name, purpose, reachable on which port> |
| 15 | SSH and firewall | <SSH on or off; firewall on or off and what it allows> |
| 16 | Backups of the device itself | <what, where to, see [[Backups and Recovery]]; or none> |

Who relies on which service and how they connect: [[Services]]. How the networks fit together: [[Network]].

## Findings

Things seen while documenting, one line each. A risk goes to [[Open Tasks]] under "Risks found while documenting".

- <text>

## History

- <date>: documented (docs mode)
