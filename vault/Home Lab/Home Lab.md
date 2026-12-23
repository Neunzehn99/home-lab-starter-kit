---
tags: [homelab, index]
updated: {{TODAY}}
---

# Home Lab

My self-hosted home lab: reliable, small attack surface, everything reproducible from config. Claude reads these notes as the source of truth for the current setup (see [[Claude Setup]]).

| What | Where | Note |
|---|---|---|
| Raspberry Pi `{{PI_HOST}}` | `{{PI_IP}}` | [[Pi]] |
| Pi-hole (network DNS, ad blocking) | `http://{{PI_IP}}:8080/admin` | [[Pi-hole]] |
| Home Assistant | `http://{{PI_IP}}:8123` | [[Home Assistant]] |
| {{ROUTER_NAME}} (router, DHCP) | `{{ROUTER_IP}}` | [[Network]] |
| Admin computer ({{PC_OS}}: Claude Desktop, 1Password) | `{{CLIENT_IP}}` | [[Admin computer]] |

- How to do things: [[Runbooks]]
- What is backed up where: [[Backups and Recovery]]
- Why things are the way they are: [[Decisions]]
- What is still open: [[Open Tasks]]
- What else is worth hardening, with a proof for each goal: [[Hardening best practices]]
- What good backups look like, and the way back: [[Backup and recovery best practices]]
- For the household, printed near the router: [[If the internet doesn't work]]
- How it was set up, step by step: [[Start here]], [[Setup/Progress]] and the phase notes in `Setup/`
- Files Claude prepares for the Pi: folder `Transfer` (read them before copying)
- How Claude is set up: [[Claude Setup]]

Secrets (passwords, keys, tokens) live only in 1Password, never in these notes.
