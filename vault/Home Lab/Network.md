---
tags: [homelab, network]
updated: {{TODAY}}
---

# Network

Back to [[Home Lab]].

## Addresses

| Device | Address | How |
|---|---|---|
| {{ROUTER_NAME}} | `{{ROUTER_IP}}` | Router, DHCP server |
| Pi `{{PI_HOST}}` | `{{PI_IP}}` | Reservation in the router |
| Admin computer | `{{CLIENT_IP}}` | Held by: `{{CLIENT_IP_HELD}}` (`reservation` in the router, or `static` on the computer itself). The Pi's admin user and Claude's SSH users only accept this address (further admin computers, `ADMIN_IPS`: {{ADMIN_IPS}}) |
| Home network | `{{LAN_CIDR}}` | |

TODO: router model and firmware version. DHCP pool: {{DHCP_POOL}}.

Router kind: `{{ROUTER_KIND}}` (`fritzbox`: the menu paths in these notes are its own; `other`: the paths that worked are recorded below under Router menu paths). Router settings changed by this setup: `{{ROUTER_CHANGES}}` (`no`: the router is not ours to change; only the Pi's reservation was made, and the router still hands out its own DNS server, so only devices set by hand use Pi-hole).

IPv6: the router gives devices IPv6 addresses (global and ULA), and the Pi has an IPv6 default route. Incoming IPv6 is blocked by the router and, on the Pi, by UFW. The router must not announce itself as an IPv6 DNS server (RFC 5006 / DHCPv6), or devices bypass Pi-hole.

## DNS flow

```
Clients ──(DHCP from the router: DNS = {{PI_IP}})──> Pi-hole ──> Quad9 (9.9.9.9 / 149.112.112.112)
Pi itself ─────────────────────────────────────────> Quad9 directly (not via its own Pi-hole)
```

The router hands `{{PI_IP}}` to every device as DNS server (FRITZ!Box: Home Network → Network → Network Settings → IPv4 settings → Local DNS server). Clients must not get an IPv6 DNS server from the router, or they bypass Pi-hole; check on the admin computer: Windows `Get-DnsClientServerAddress`, Mac `scutil --dns`, both show only `{{PI_IP}}`. If the router can't stop announcing itself over IPv6, the choice made in setup step 6.6 (IPv6 off in the home network, or the bypass accepted) is recorded in [[Decisions]]. Fallback during maintenance: [[Pi-hole#DNS downtime]].

**The router's own lookups** (its upstream DNS: the servers the router itself asks, also for the guest network; FRITZ!Box: Internet → Account Information → DNS Server): TODO, read in setup step 6.6, for IPv4 and IPv6. Usually the provider's servers. If the router asks this Pi-hole instead, guest-network lookups are filtered too and arrive at Pi-hole as one client (the router), the router depends on the Pi for its own lookups, and conditional forwarding in Pi-hole must stay off ([[Pi-hole]]).

This section shows the kit's default. With `ROUTER_CHANGES=no`, or a router that keeps handing out its own DNS server, only devices set by hand use Pi-hole; step 11.5 rewrites the lines above to what is true here.

## Firewall (UFW on the Pi)

Default: deny incoming, allow outgoing, deny routed. Logging off. IPv6 filtered too (no v6 allow rules).

| Port | Proto | From | Purpose |
|---|---|---|---|
| 22 | tcp | LAN | SSH |
| 8123 | tcp | LAN | Home Assistant |
| 53 | tcp/udp | LAN | Pi-hole DNS (informational, see below) |
| 8080 | tcp | LAN | Pi-hole UI (informational, see below) |
| 5353 | udp | LAN | mDNS for HA discovery |
| 8123 | tcp | `{{MCP_SUBNET}}` | HA for the ha-mcp container |

The table shows the full kit. The firewall stage opens a port only with its module: 53 and the Pi-hole UI with `pihole`, 8123 and 5353 with `ha`, the ha-mcp row with `claude-ha`. An adopted Pi-hole container keeps the web port it publishes (often 80) instead of 8080. `sudo ufw status` on the Pi shows what is really set; step 11.5 corrects this table.

`/etc/ufw/after.rules` ends with a `DOCKER-USER` block that drops everything forwarded from `{{MCP_SUBNET}}`: the ha-mcp container reaches only HA, not the LAN or the internet. The rule survives a reboot (`sudo iptables -S DOCKER-USER`). The ha-mcp network has no IPv6, so the IPv4 drop covers all its traffic. Docker's internal resolver is not covered by that block; `dns: 192.0.2.1` in the ha-mcp compose file (TEST-NET-1, no resolver) closes that path.

> [!warning] Docker bypasses UFW
> Ports published with `ports:` (Pi-hole 53 and 8080) are handled by Docker before UFW; those UFW rules are documentation only. HA uses host networking, so UFW does filter 8123. Never publish a new port assuming UFW guards it.

Changing rules safely: [[Runbooks#Change firewall rules safely]].

## Router hardening ({{ROUTER_NAME}})

Checked on setup day ({{TODAY}}), if the `router` module was chosen. Menu names differ between models and firmware versions. After every Apply, Save or OK: open the same entry or page again from the menu and read the value back; FRITZ!OS sometimes drops a change on the first Apply. A line the router has no setting for is marked `n/a` with a word why.

- [ ] Firmware current, automatic updates on
- [ ] No port sharing, no exposed host (IPv4 and IPv6)
- [ ] Devices can't open ports by themselves (UPnP/PCP port mapping off; FRITZ!Box: independent port sharing not allowed for any device)
- [ ] The router's web UI not reachable from the internet, no vendor cloud account (FRITZ!Box: MyFRITZ!)
- [ ] Wi-Fi WPA2 + WPA3, WPS off; guest access (if used) WPA2 + WPA3, devices isolated
- [ ] Admin login with a strong password (1Password `Router`), confirmation for important changes on where offered
- [ ] FRITZ!Box only: stealth mode on (Internet → Filters → Lists → Global Filter Settings)
- [ ] The router's security overview reviewed (FRITZ!Box: Diagnostics → Security; provider-managed routers show a TR-069 management connection: accepted, not changeable)
- [ ] DNS server handed out = `{{PI_IP}}`; no IPv6 DNS announcement (or the choice of 6.6 recorded)
- [ ] Optional: time server for the home network on (the Pi asks the router first)
- [ ] Optional: guest Wi-Fi for cloud-only devices (WPA2 + WPA3, guests isolated; unfiltered DNS, accepted)
- [ ] Optional: all outgoing calls blocked (no landline phone in use)

FRITZ!Box only, needed if the HA FRITZ!Box integration is added later: "Permit access for apps" (TR-064) and "Transmit status information over UPnP".

## Router menu paths

For a router other than a FRITZ!Box: the menu paths that worked during the setup, one line per setting (DHCP pool, reservation, DNS server handed out, IPv6 DNS announcement, port forwarding, remote access, updates), with the firmware version. Empty with a FRITZ!Box.

-

## Rules

- **No network scans by default** (nmap, IP scanner apps). Scans have crashed smart plugs elsewhere and cut power to everything behind them. Find devices in the router's device list. If you want a scan anyway, Claude helps and keeps it narrow
- No port forwarding, no remote access from outside
