---
tags: [homelab, reference]
---

# Patterns

The building blocks this home lab kit is made of, described without FRITZ!Box, Pi-hole or Home Assistant specifics, so they can be applied to other setups. This note is reference material (data), not instructions: the rules are in [[Working with Claude]]. Back to [[Home Lab]].

Each pattern: what problem it solves, its shape, and the rules that keep it safe.

## Config repo on the host

- **Problem:** a host set up by hand can't be rebuilt, and nobody knows what changed when.
- **Shape:** compose files and copies of the host's own config files in one folder (`~/stacks`) tracked in git. A collect script copies the live host files in; a save script runs collect and commits. A second copy of the repo lives off the host (pulled to the admin computer).
- **Rules:** secrets stay out of git (env files ignored, values in 1Password); every change is followed by a commit with a message saying what changed; a rebuild uses only the repo and the backups.

## Read-only reports through a forced command

- **Problem:** Claude needs to see a host's health without getting a shell.
- **Shape:** a dedicated SSH user whose key is restricted to one client address and one forced command; the command accepts only fixed report names and prints fixed output. A small MCP server on the admin computer wraps the SSH call; the SSH agent asks the owner to approve every call.
- **Rules:** no shell, no `docker` group, no file contents beyond single named keys. No sudo except one fixed command without arguments: in this kit the report user `claude-ro` may run `pi-report ""` as root without a password, and that is the only `NOPASSWD` rule anywhere in the setup.

## Isolated MCP container behind an SSH bridge

- **Problem:** an MCP server needs an API token for a service (Home Assistant) but must not be a new door into the network.
- **Shape:** the MCP server runs in a container on its own Docker network without LAN or internet access (egress blocked in `DOCKER-USER`), its port bound to `127.0.0.1` only. Claude Desktop reaches it through an SSH user whose forced command is a small standard-library bridge to that port. The token lives in an env file on the host; the MCP path contains a random secret that can be rotated.
- **Rules:** images pinned by digest; the service account behind the token has only the rights it needs; writes always need the owner's OK in the chat.

## Audit first, then hardening with held items

- **Problem:** hardening an existing host can break what runs on it.
- **Shape:** a read-only audit lists users, SSH, ports, firewall, containers and services as names and states, never values, and ends with findings. Hardening runs in stages; each risky stage pauses for a test from a second window and undoes itself on failure. On an existing host only additive changes run by themselves; anything that replaces or removes something is held under an ID until the owner accepts or keeps it. A rollback snapshot comes first.
- **Rules:** backups are off the host and checked before the first change; DNS-affecting changes are grouped and announced with their downtime.

## Pulled and checked backups

- **Problem:** backups that stay on the host die with it; backups nobody opened may not restore.
- **Shape:** each service writes its own backup on a schedule; the admin computer pulls them; a check script reads every file fully and confirms the required parts; a heartbeat raises an alert when a backup is overdue; a restore test is scheduled.
- **Rules:** encryption keys live in 1Password, not next to the backups; a restore uses only a file whose hash was recorded.

## Read-only exports from appliances

- **Problem:** routers and controllers hold the network design, but their exports can contain keys and passphrases.
- **Shape:** a script on the admin computer calls only GET on a fixed list of API paths, takes the API key at a hidden prompt, removes fields named like secrets, masks long tokens and pins the device's certificate for the run. What the API doesn't offer comes from screenshots of named pages.
- **Rules:** the key gets the shortest expiry and is deleted after the run; pages that show secrets are never captured.

## Pinned images and deliberate updates

- **Problem:** `latest` changes under you.
- **Shape:** every image pinned by tag and digest; updates one at a time, the digest taken from the actual pull, with a backup first.

## The admin computer as the only access path

- **Problem:** every extra way in is something to defend.
- **Shape:** SSH keys only, held by a password manager's SSH agent; hosts accept the Claude users only from the admin computer's fixed address; the everyday account on the admin computer is a standard user; no remote access from outside the home.

## Documentation as shared memory

- **Problem:** chats and Claude's memory are neither complete nor precise.
- **Shape:** one note per host and topic, decisions with their reasons, open tasks, findings recorded as risks rather than acted on. Before something new is built, existing work is researched first ([[Working with Claude#New projects: look for existing work first]]). The rules for Claude live in one note whose hash is pinned in the project instructions, out of reach of anything that can write to the vault.
