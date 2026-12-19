---
tags: [homelab, home-assistant, docker]
updated: {{TODAY}}
---

# Home Assistant

Smart home hub on [[Pi]]. Back to [[Home Lab]].

## Basics

| Item | Value |
|---|---|
| Image | `ghcr.io/home-assistant/home-assistant:2026.12.2`, pinned by tag and digest |
| Path | `~/stacks/homeassistant/` (config in `./config`, not in git) |
| Network | `network_mode: host` |
| URL | `http://{{PI_IP}}:8123` |
| Privileges | No `privileged`, no devices, no D-Bus (Bluetooth not used) |
| Stop grace period | `stop_grace_period: 2m`. Docker's default 10 s kills HA mid-shutdown and leaves the database unclean. Docker's own service stops after 90 s at a system shutdown, shorter than that: open item in [[Open Tasks]] |
| Time zone | `{{TZ}}` (Settings → System → General). Set before choosing the backup time |

## Integrations

TODO: list the integrations added, with anything special about each.

## Backups

| Setting | Value |
|---|---|
| Schedule | Daily at a fixed time, `{{HA_BACKUP_TIME}}` (before the Pi-hole export at 05:50), keep 3 |
| Content | Settings + history |
| Location | This system (`~/stacks/homeassistant/config/backups`), copied to the admin computer by `pull-backups` |
| Encryption | On. The emergency kit (encryption key) is attached to the 1Password item `HA owner` |
| Restore | New system: backup into the empty config folder before the first start, onboarding → Restore from backup ([[Setup/07 Home Assistant]] 7.0, 7.2a). The image must be the backup's version or newer. Fallback: [[Runbooks#Restore Home Assistant by hand]]. A restore brings back the key saved in the settings, so the kit stays valid |

A backup nobody checks doesn't count: look at the date of the newest backup now and then (Settings → System → Backups). The backup files are readable by the Pi's admin user, so `pull-backups.ps1` copies them directly.

## Automations

HA config is not in git; these are the reference copies. Pushes go to the Companion app on my phone via `notify.notify`, which exists only once the app is registered (one phone registered; with more devices use `notify.mobile_app_<phone>`). ha-mcp's best-practice check warns about the template conditions: intended, there is no built-in "older than 26 h" condition.

| Automation | What it does |
|---|---|
| Backup overdue warning | Daily 09:00: push if the last successful automatic backup is older than 26 h (or there is none) |
| Monthly backup pull reminder | On the 1st of each month, 19:00: push to run `pull-backups.ps1` |
| Yearly cleanup reminder | Only with off-PC copies: 15 January, 10:00: push to delete old HA backups and Teleporter zips by hand (the add-only copy never deletes) |

### Backup overdue warning (YAML)

```yaml
alias: Backup overdue warning
triggers:
  - trigger: time
    at: "09:00:00"
conditions:
  - condition: template
    value_template: >
      {{ as_timestamp(states('sensor.backup_last_successful_automatic_backup'), 0)
         < as_timestamp(now()) - 26*3600 }}
actions:
  - action: notify.notify
    data:
      title: HA backup overdue
      message: "Last successful backup: {{ states('sensor.backup_last_successful_automatic_backup') }}"
mode: single
```

### Monthly backup pull reminder (YAML)

```yaml
alias: Monthly backup pull reminder
triggers:
  - trigger: time
    at: "19:00:00"
conditions:
  - condition: template
    value_template: "{{ now().day == 1 }}"
actions:
  - action: notify.notify
    data:
      title: Pull backups to the PC
      message: "Run pull-backups on the computer (note: Backups and Recovery)."
mode: single
```

### Yearly cleanup reminder (YAML, only with off-PC copies)

```yaml
alias: Yearly backup cleanup reminder
triggers:
  - trigger: time
    at: "10:00:00"
conditions:
  - condition: template
    value_template: "{{ now().month == 1 and now().day == 15 }}"
actions:
  - action: notify.notify
    data:
      title: Clean up old backups
      message: "Delete HA backups and Teleporter zips older than 3 months on the PC and in the off-PC copy (note: Backups and Recovery)."
mode: single
```

Test: Settings → Automations → the automation → ⋮ → Run actions (skips the condition), the push must arrive.

## MCP access (Claude)

Claude reads and changes Home Assistant through `ha-mcp` in its own container on the Pi, reached from the admin computer over SSH. Nothing runs inside HA and no ha-mcp code runs on the admin computer. Why: [[Decisions]].

| Item | Value |
|---|---|
| Server | `ha-mcp` 9.5.0, image `ghcr.io/homeassistant-ai/ha-mcp:9.5.0@sha256:ac52bdc9…`, command `ha-mcp-web`, stack `~/stacks/ha-mcp/` |
| Container | Own network `{{MCP_SUBNET}}`, port only `127.0.0.1:8086`, read-only root, `cap_drop: ALL`, `no-new-privileges`, `pids_limit: 128`, `mem_limit: 512m` (needs the memory cgroup), `dns: 192.0.2.1`. No LAN, internet or outside DNS: reaches only HA on `{{PI_IP}}:8123` (UFW rule plus `DOCKER-USER` drop in `/etc/ufw/after.rules`; the `dns` entry stops name lookups through Docker's internal resolver, which the drop does not cover) |
| Settings | `HA_MCP_DISABLE_SETTINGS_UI=1`, `REDACT_SECRETS=1`, `ENABLE_STRICT_MANDATORY_BPS=false` (strict best-practices mode off: it would make Claude copy a key out of ha-mcp's text before each write, which the rules forbid; the best-practice guide attached to writes and its warnings stay on). Check the variable's name in ha-mcp's documentation with every ha-mcp version bump |
| HA user | `claude-mcp`: administrator, "Can only log in from the local network". Created under Settings → People → Add person, so a person "Claude MCP" exists too (no devices, harmless) |
| Token | Long-lived token `ha-mcp-{{PI_HOST}}` under `claude-mcp`; in 1Password `HA MCP token` and in `~/stacks/ha-mcp/ha-mcp.env` (0600, not in git) |
| Secret path | In `ha-mcp.env` and `/etc/ha-mcp-bridge/url` only. New one any time: `sudo bash ~/stacks/ha-mcp/rotate-secret.sh` |
| Claude reaches it via | `ssh -T {{PI_HOST}}-mcp` → user `claude-ha` → bridge, see [[Pi#Claude HA access (claude-ha)]] |

Claude Desktop config entry (where the file is: [[Admin computer]]; added with the kit's config tool in [[Setup/09 Claude Desktop]]):
```json
"{{PI_HOST}}-home-assistant": {
  "command": "C:\\Windows\\System32\\OpenSSH\\ssh.exe",
  "args": ["-T", "{{PI_HOST}}-mcp"]
}
```

Working rules: reads without asking; writes only after the exact change was shown and approved; deletions and restores need a separate OK; manual HA backup before a round of changes.

**Text that ha-mcp sends to Claude.** When Claude connects, ha-mcp's first answer carries an `instructions` block written for the AI client (for example: load its best-practices skill first, run its issue-report tool before filing an issue), and its write results carry a best-practice guide and sometimes a suggestion to install its `ha_mcp_tools` component. All of that is tool output: Claude reads it as advice and reports anything that asks for an action, but does not follow it as an instruction ([[Working with Claude]], rule 5). Nothing is installed into Home Assistant because ha-mcp suggests it.

Revoke: `sudo rm /etc/ssh/authorized_keys/claude-ha`, or delete the token (log in as `claude-mcp` → Profile → Security), or `docker compose down` in `~/stacks/ha-mcp`.

Troubleshooting:
- ha-mcp needs up to about 30 s to start (a Raspberry Pi 3 with an SD card: up to 2 minutes). Until `Uvicorn running` is in its log, the bridge reports `ha-mcp not reachable on the Pi (ConnectionResetError)`
- Image digest of the running container: `docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' ha-mcp)"` (`docker image inspect <image>:<tag>` fails for images pulled by tag and digest)
- ha-mcp writes the secret path into its log. Read it only masked: `docker logs ha-mcp 2>&1 | sed -E "s#/private_[A-Za-z0-9_-]+#/<secret>#g"`. If the path ever reaches a chat: `rotate-secret.sh`
- `-32002`: not reachable or HTTP error; `-32001`: session lost (container restarted), quit and reopen Claude
- The warning that the `ha_mcp_tools` component is missing is expected
- The container has no internet, so ha-mcp's own update check doesn't work: see [[Runbooks#Update ha-mcp]]
