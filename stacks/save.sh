#!/bin/sh
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: runs host/collect.sh, then commits in ~/stacks (local repo only).
#   Never: push or add a remote; commit ha-mcp.env, the bridge URL (secret path) or any other secret
#     (see .gitignore and collect.sh).
# Usage: ./save.sh "what changed"
# Collects host configs and commits. No remote: the PC pulls a bundle (pull-backups.ps1).
set -e
cd "$(dirname "$0")"
./host/collect.sh
git add -A
git diff --cached --quiet && { echo "No changes."; exit 0; }
git commit -m "${1:-config update}"
