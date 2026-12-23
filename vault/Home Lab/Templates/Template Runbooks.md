---
tags: [homelab, runbook]
updated: <date>
---

# Runbooks

How routine work is done here, in a few commands each. Back to [[Home Lab]].

A runbook holds the real host names, paths and container names, so its commands can be pasted as they are. Write one for each thing that is done more than once, and leave out what this home lab doesn't have. `Tried` says when it last worked; `never` means untested. The kit's own runbooks, for a Pi it has set up, are the model: `Kit/source/examples/Example Runbooks.md`.

## Update calendar

| When | What | How |
|---|---|---|
| <automatic, weekly, monthly, quarterly> | <for example Pi-hole on <host>> | <link to the section below, or where to click> |

## Update a container

**If the owner has a way that works, it stands here first:** the command or script, where it lives, and how long it takes. The table and the steps below are for containers without one.

| Container | Host | How it is updated today | Quick export first | How to check it | Tried |
|---|---|---|---|---|---|
| <name> | <host> | <script and where it is, or the steps below> | <command, or not needed> | <version command> | <date or never> |

If the compose files come from a repository or a deploy script, change the version there, or the next deployment brings the old line back.

1. While everything runs: read the release notes, make the quick export, download the new image, and check that the compose file can start the container (no output is good; an error about a missing variable means it is started another way):
   ```bash
   docker pull <image>:<new version> && cd <compose folder> && docker compose config -q
   ```
2. Change only the image line:
   ```bash
   cd <compose folder> && nano <compose file>
   ```
3. Switch, and look at the version. The service is off only for these seconds:
   ```bash
   cd <compose folder> && docker compose up -d && sleep 20 && <version command>
   ```

With an image pinned as `<image>:<version>@sha256:<digest>`, Docker follows the digest: change both together.

**Way back:** the old image line and `docker compose up -d`; the old image is still on the host. If the old version can't read its data any more: a fresh container and the export from step 1. A full copy of the data folder is only worth it when the export leaves out something that must not be lost.

## Update a host

| Host | Command | What is down meanwhile | Tried |
|---|---|---|---|
| <host> | <for example `sudo apt update && sudo apt full-upgrade`> | <services, and for how long> | <date or never> |

Afterwards: <is a restart needed, and what to check>.

## Back up and restore

One section per service that matters. What is backed up where: [[Backups and Recovery]].

### <service>

- **Back up:** <command or click path>, about <time>, the service is <up or down> meanwhile
- **Copy goes to:** <where>
- **Restore:** <steps>
- **Tried:** <date and result, or never>

## If something doesn't work

| What you see | Look here first | Then |
|---|---|---|
| No website opens on any device, Wi-Fi is fine | The DNS server: <host> | <fallback: which setting on the router, or the second DNS server> |
| DNS still works, but SSH and the web pages of the same host fail | The host's disk or card: running services can go on from memory for days | <switch it off and on; then look at the kernel messages> |
| One service is gone | `docker ps -a` and its log on <host> | <restart it, then the way back above> |
| Everything on one host is slow | Memory and disk (`free -h`, `df -h`) | <which service usually grows> |

Write down what helped, so it is a runbook next time.
