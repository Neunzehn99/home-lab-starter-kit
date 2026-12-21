---
tags: [homelab, dns, pihole, docker]
updated: {{TODAY}}
---

# Pi-hole

Network-wide DNS and ad blocking on [[Pi]]. Back to [[Home Lab]].

## Basics

| Item | Value |
|---|---|
| Image | `pihole/pihole:2026.12.0`, pinned by tag and digest. Digest of the running container: `docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' pihole)"` |
| Path | `~/stacks/pihole/` (data in `./etc-pihole`, not in git) |
| Ports | `53/tcp`, `53/udp`, `8080 → 80` (Docker bridge) |
| Web UI | `http://{{PI_IP}}:8080/admin` (password in 1Password `Pi-hole web`) |
| DHCP | **Off.** The router ({{ROUTER_NAME}}) does DHCP and hands out `{{PI_IP}}` as DNS server |

Settings come from environment variables in `compose.yml` (shown as read-only in the web UI): listening mode `all`, upstreams Quad9 `9.9.9.9` and `149.112.112.112` (filtered, DNSSEC, no ECS, IPv4 only: enough, although the Pi has IPv6 too), NTP off, `pi.hole` answers with `{{PI_IP}}` (`force4`). iCloud Private Relay stays at Pi-hole's default: `mask.icloud.com` gets NXDOMAIN, so Apple devices switch Private Relay off on the home network (it covers all of a device's DNS lookups and would bypass Pi-hole) and keep it elsewhere. No password variable on purpose (it would lock the setting and override a Teleporter import). Web server headers: Pi-hole default.

**No conditional forwarding while the router asks Pi-hole.** Conditional forwarding (`dns.revServers`: Pi-hole asks the router for the names of local devices) must stay off whenever the router's own upstream DNS is this Pi-hole ([[Network]], DNS flow): a reverse lookup the router cannot answer would come straight back to Pi-hole and travel in a circle. Check the router's upstream DNS before ever turning it on. Device names in the query log are the price of keeping it off.

**A temporary "disable blocking"** (web UI or `pihole disable 5m`) is kept in memory only since FTL v6.9.1 (image 2026.12.0): a restart of the container ends it early. Nothing in the kit relies on it.

## Blocklists

| List | URL |
|---|---|
| HaGeZi Multi PRO | `https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/pro.txt` |
| HaGeZi TIF (full) | `https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/tif.txt` |

Test domain: `ad.de.doubleclick.net` (HaGeZi Pro does not block bare `doubleclick.net`).

## Rate limiting

Default 1000 queries per 60 s per client, unchanged. A limited client gets **all** queries refused for a while (Tools → Diagnosis shows `RATE_LIMIT`). Find the retry loop instead of raising the limit.

## Checks

From the admin computer (`{{PC_OS}}`; the part for the other system can be deleted in step 11.5). Expect real addresses for the first name and `0.0.0.0` for the second.

**Windows** (PowerShell):
```powershell
Resolve-DnsName example.com -Server {{PI_IP}} -Type A
Resolve-DnsName ad.de.doubleclick.net -Server {{PI_IP}} -Type A
```

**macOS** (Terminal):
```bash
dig +short @{{PI_IP}} example.com A
dig +short @{{PI_IP}} ad.de.doubleclick.net A
```

On the Pi:
```bash
docker exec pihole pihole -q --partial <domain>   # which list blocks it
docker exec pihole pihole -g                      # rebuild gravity
```

## DNS downtime

Pi-hole is the whole network's DNS: if the Pi or the container is down, nobody resolves names. Before planned maintenance set the DNS server the router hands out (FRITZ!Box: Local DNS server) to `{{ROUTER_IP}}`, afterwards back to `{{PI_IP}}`. A container recreate costs 10 to 30 s, a reboot about a minute. The guest network uses the router's own DNS and is not filtered.

## Backup / restore

- Teleporter export daily at 05:50 (`pihole-teleporter-backup.timer`) to `~/backups/pihole-teleporter`, keeps 14; copied to the admin computer by `pull-backups`. Manual run: `~/stacks/pihole/teleporter-backup.sh`
- The zip holds the web password hash and the client list: never into git
- Restore: fresh container, web password, import the zip on the command line (copy it to the Pi, compare its hash, `docker cp`, `pihole-FTL --teleporter`, then remove both copies), web password again (the archive can carry the old hash), check that DHCP is off, then `pihole -g` ([[Setup/06 Pi-hole]] 6.2a). The command-line import skips the hosts file. A v5 `.tar.gz` export imports too; settings fixed by `compose.yml` (upstreams, listening mode, `pi.hole` answer) stay as they are
