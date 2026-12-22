---
tags: [homelab, network]
updated: <date>
---

# Network

Back to [[Home Lab]].

## Overview

```
Internet ── <router or gateway, model> ── <switches, access points, repeaters>
                                     └── <hosts>
```

<Two or three sentences: which device routes, which does DHCP, which answers DNS.>

## Infrastructure devices

| Device | Role | Model | Firmware | Address | Note |
|---|---|---|---|---|---|
| <name> | <router, gateway, switch, access point, repeater> | <model> | <version> | <private address> | <host note link, if any> |

## Networks and addresses

| Network | VLAN | Subnet | Gateway | DHCP by, pool | DNS handed out | Purpose, isolation |
|---|---|---|---|---|---|---|
| <name> | <id or none> | <subnet> | <address> | <device>, <range> | <addresses> | <who uses it, isolated or not> |

Fixed addresses and reservations: <list or "see the host notes">.

## Wi-Fi

| SSID | Network | Bands | Security | Note |
|---|---|---|---|---|
| <name> | <network or VLAN> | <2.4/5/6 GHz> | <WPA2, WPA3, mixed> (the key lives in the password manager) | <guest, client isolation> |

## DNS

<Which clients ask which server; Pi-hole instances and how they relate (primary and secondary, split, in sync or not); their upstreams; what the hosts themselves use; what happens when a DNS server is down.>

## Firewall and zones

<From the export or screenshots: zones, policies that matter, ACL and DNS policies. "unknown" where not readable.>

## Remote access

| What | Details | Who uses it, why |
|---|---|---|
| Port forwards | <list or none> | |
| VPN servers and tunnels | <kind and name, never keys, or none> | |
| Cloud access | <UniFi remote access, MyFRITZ!, other, or none> | |

## IPv6

<Whether IPv6 is on, which device announces what, whether an IPv6 DNS server is handed out.>

## Sources

- <UniFi export: date, Network version, console certificate SHA-256>
- <Router screenshots: date, model, firmware>
- <Audits: hosts and dates>
