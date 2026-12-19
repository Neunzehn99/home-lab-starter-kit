# Security policy

## Reporting a vulnerability

Please report security problems **privately**, through GitHub's private vulnerability reporting:
[Report a vulnerability](https://github.com/Neunzehn99/home-lab-starter-kit/security/advisories/new).
Please don't open a public issue for them.

Useful in a report: the kit version (`Kit/VERSION` in the zip), the file and step, what an attacker could do, and how to reproduce it. Leave out your IP addresses, hostnames, user names, keys and tokens; they are never needed.

This is a hobby project. Reports are read and answered as time allows, usually within two weeks. A confirmed problem gets a fix in a new release, and the release notes credit you if you want that.

## Supported versions

Only the latest release. Older releases are not patched; their tags stay, because releases are immutable.

## In scope

- Scripts and templates in this repository: `stacks/`, `windows/`, `mac/`, `render.sh`, `render.ps1`, `pack.sh`
- Notes in `vault/` that lead Claude or the owner into an unsafe step: exposing a port, weakening SSH, sudo or the firewall, leaking a secret into a chat, a note or a log
- The release process: hashes, tags, the kickstart prompt

## Out of scope

- Vulnerabilities in Raspberry Pi OS, Docker, Pi-hole, Home Assistant, ha-mcp, 1Password, Obsidian, Claude Desktop or your router: report those to their projects
- The accepted risks listed in the README, unless you found a way to make them worse than described
- Setups changed after the kit's steps were completed
