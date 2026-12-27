#!/bin/sh
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: writes a Teleporter export into its local folder and removes the oldest beyond KEEP.
#   Never: write into the git repository; send anything off the Pi; delete anything but its own older
#     exports.
# Pi-hole Teleporter export to a local folder (not in git); pull-backups.ps1 copies it to the PC.
# The zip contains the web password hash and the client list: keep it out of the repo.
set -eu
umask 077
DEST=/home/{{PI_USER}}/backups/pihole-teleporter
KEEP=14

mkdir -p "$DEST"
NAME=$(docker exec -w /tmp pihole pihole-FTL --teleporter | tail -n 1 | tr -d '\r')
case "$NAME" in
  pi-hole_*_teleporter_*.zip) ;;
  *) echo "unexpected Teleporter output: $NAME" >&2; exit 1 ;;
esac

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"; docker exec pihole rm -f "/tmp/$NAME" 2>/dev/null || true' EXIT
docker cp "pihole:/tmp/$NAME" "$TMP/$NAME"
# Test the archive before it replaces anything. unzip is not on every Debian system (missing on a minimal Debian 13, 2026-12-27);
# python3 is, because unattended-upgrades needs it.
if command -v unzip >/dev/null 2>&1; then unzip -tq "$TMP/$NAME" >/dev/null
else python3 -m zipfile -t "$TMP/$NAME" >/dev/null; fi

cp "$TMP/$NAME" "$DEST/$NAME.part"
mv "$DEST/$NAME.part" "$DEST/$NAME"

# retention: keep the newest $KEEP archives
ls -1t "$DEST"/pi-hole_*_teleporter_*.zip | tail -n +$((KEEP + 1)) | xargs -r rm -f --

echo "saved $NAME ($(stat -c %s "$DEST/$NAME") bytes), $(ls -1 "$DEST"/pi-hole_*_teleporter_*.zip | wc -l) archives kept"
