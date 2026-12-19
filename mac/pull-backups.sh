#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies the backups to this computer and keeps the newest 12 config bundles; on the Pi only
#     its own temporary /tmp/stacks.bundle, removed again.
#   Never: change anything else on the Pi; delete Teleporter zips or Home Assistant backups; use
#     anything but ssh and scp with the kit's keys.
# Pull backups from {{PI_HOST}} to this Mac. Run by hand in Terminal, monthly and before updates:
#   bash ~/mcp/pull-backups.sh
# Copies: config repo as a git bundle, Pi-hole Teleporter zips, Home Assistant backups.
# Default target is iCloud Drive (second copy off the Mac); Time Machine keeps older versions.
# Uses scp only. Keeps the newest 12 bundles; Teleporter zips and HA backups are never deleted here.
set -euo pipefail
DEST="${1:-$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}}"
STAMP="$(date +%Y-%m-%d)"
MODULES=" {{MODULES}} "   # from site.conf: only the backups of the chosen modules are pulled
mkdir -p "$DEST/config-bundles" "$DEST/pihole-teleporter" "$DEST/ha-backups"

echo "== Config repo bundle"
ssh {{PI_HOST}} "git -C ~/stacks bundle create /tmp/stacks.bundle --all && git -C ~/stacks bundle verify /tmp/stacks.bundle >/dev/null 2>&1 && echo bundle ok"
scp "{{PI_HOST}}:/tmp/stacks.bundle" "$DEST/config-bundles/stacks-$STAMP.bundle"
ssh {{PI_HOST}} "rm -f /tmp/stacks.bundle"

case "$MODULES" in
  *" pihole "*)
    echo "== Pi-hole Teleporter exports"
    scp "{{PI_HOST}}:backups/pihole-teleporter/*.zip" "$DEST/pihole-teleporter/" ;;
  *) echo "== Pi-hole Teleporter exports: skipped (module pihole not chosen)" ;;
esac

case "$MODULES" in
  *" ha "*)
    echo "== Home Assistant backups"
    if ! scp "{{PI_HOST}}:stacks/homeassistant/config/backups/*.tar" "$DEST/ha-backups/"; then
      echo "WARNING: no HA backups copied: none created yet, or the copy failed. Check Settings > System > Backups in HA."
    fi ;;
  *) echo "== Home Assistant backups: skipped (module ha not chosen)" ;;
esac

# Keep the newest 12 bundles
ls -1t "$DEST/config-bundles"/stacks-*.bundle 2>/dev/null | tail -n +13 | while IFS= read -r f; do rm -f "$f"; done
echo "Done: $DEST"
