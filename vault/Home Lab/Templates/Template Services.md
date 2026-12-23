---
tags: [homelab, services]
updated: <date>
---

# Services

Everything the home lab provides, across all hosts. Back to [[Home Lab]]. Details per host in its note in `Hosts/`; how a service is updated, step by step, in [[Runbooks]].

| Service | Host | How to reach it | Purpose | Who relies on it | Updated how | Data and config | Backup |
|---|---|---|---|---|---|---|---|
| <name> | [[Hosts/<host>]] | <address:port or app> | <what it does> | <household, one person, devices> | <by hand, watchtower, auto> | <path or volume> | <yes, where, or no> |

## Dependencies

<What depends on what: for example everything depends on DNS; Home Assistant depends on the MQTT broker; the media server depends on the NAS share.>

## When a host is down

| Host | What stops working | Fallback |
|---|---|---|
| <host> | <services> | <what to do meanwhile, or none> |
