#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies new backup files into DEST and removes the oldest automatic ones there beyond KEEP_*.
#   Never: write, change or delete anything at the source; overwrite a file in DEST; delete a backup made
#     by hand; count a file that was not compared and checked; put a password into this file or a command.
# scheduled-pull.sh: unattended daily copy of backups from one place to another, each file checked.
# EXAMPLE to adapt, not a finished kit script: Patterns, "Scheduled backup pull", says what to keep and what
# to change. As written it runs on a Mac and pulls Home Assistant backups and Pi-hole exports from a NAS over
# SMB into iCloud Drive. With NAS="" the two sources are folders on this computer (a USB disk, a synced folder).
#   bash scheduled-pull.sh            at most one attempt a day, so a scheduler may start it more than once
#   bash scheduled-pull.sh --force    run now, whatever happened today
# NAS access: an account of its own that can only read these shares. macOS keeps its password in the login
# Keychain: connect once in Finder (Cmd+K, smb://<user>@<NAS>/<share>) and tick "Remember this password".
# If this Mac also backs up to the same NAS with Time Machine, use Time Machine's NAS user here instead, read-only
# on these shares: macOS sends one saved login per NAS address, whatever user a mount names, so a second user
# fails without a person there ("share does not exist", and the NAS logs no login).
set -u

# ---- adapt from here ----
NAME="home-lab-pull"                         # used for the state folder, the log and the messages
NAS="<NAS address>"                          # "" = the sources below are folders on this computer
NAS_USER="<read-only user>"
HA_SRC="<share with the HA backups>"         # share name, or a full folder path when NAS is "" ("" = none)
TP_SRC="<share with the Pi-hole exports>"    # the same ("" = none)
TP_SUB=""                                    # folder inside TP_SRC, if the exports are not at its top
DEST="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/scheduled"
CHECK="$HOME/mcp/check-backup.sh"            # the kit's check: exit code 0 means the file is complete
KEEP_HA=7                                    # automatic HA backups (Automatic_backup_*.tar); others are never removed. At least as many as the source keeps, or old ones are copied again every day
KEEP_TP=14                                   # Pi-hole exports
STALE_DAYS=7                                 # away from home: stay quiet until the last success is older than this
AFTER=""                                     # a script to start whenever this one ends, for example the Mac's own backup (examples/mac-backup); "" = none
# ---- to here ----

STATE="$HOME/Library/Application Support/$NAME"
LOG="$HOME/Library/Logs/$NAME.log"
TODAY=$(date +%F)
case "$NAS$NAS_USER$HA_SRC$TP_SRC" in *"<"*) echo "fill in the values at the top first" >&2; exit 2 ;; esac
[ -n "$HA_SRC$TP_SRC" ] || { echo "no source given" >&2; exit 2; }
after() { [ -z "$AFTER" ] || bash "$AFTER" || echo "AFTER ended with an error: $AFTER"; }   # on every way out; it keeps its own once-a-day rule
trap after EXIT

mkdir -p "$STATE" "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1
LAST=$(cat "$STATE/last-success" 2>/dev/null || echo never)
TRIED=$(cat "$STATE/last-attempt" 2>/dev/null || echo never)
notify() { osascript -e "display notification \"$1\" with title \"$NAME\"" >/dev/null 2>&1 || true; }
fail() { echo "FAIL: $1"; notify "Pull failed: $1. Next try tomorrow, or run it with --force (last success: $LAST)"; exit 1; }
quiet_or_warn() {   # source not there: normal away from home, a problem after STALE_DAYS
  echo "$1: nothing done"
  if [ "$LAST" = never ] || [ $(( ($(date +%s) - $(date -j -f %F "$LAST" +%s)) / 86400 )) -gt "$STALE_DAYS" ]; then
    notify "No pull for more than $STALE_DAYS days: $1 (last success: $LAST)"
  fi
  exit 0
}

if [ "${1:-}" != "--force" ] && { [ "$LAST" = "$TODAY" ] || [ "$TRIED" = "$TODAY" ]; }; then exit 0; fi
caffeinate -i -s -w $$ &   # macOS: no sleep until this script has ended
echo "== $(date '+%F %T') start (last success: $LAST)"

MP_HA=""; MP_TP=""; MOUNTED=no
cleanup() { if [ "$MOUNTED" = yes ]; then for m in "$MP_HA" "$MP_TP"; do [ -n "$m" ] && diskutil unmount "$m" >/dev/null 2>&1; done; fi; }
trap 'cleanup; after' EXIT
mnt() {   # <share>: mount through macOS's own mount service (it reads the Keychain), print the mount point
  osascript -e "mount volume \"smb://$NAS_USER@$NAS/$1\"" >/dev/null 2>&1 || return 1
  mount | sed -n "s|^//$NAS_USER@$NAS/$1 on \(.*\) (smbfs.*|\1|p" | head -n 1
}

if [ -n "$NAS" ]; then
  # One connection test to the one known address and port, never a scan
  nc -z -G 3 "$NAS" 445 >/dev/null 2>&1 || quiet_or_warn "NAS not reachable"
  echo "$TODAY" > "$STATE/last-attempt"   # from here on, today's one attempt is used
  MOUNTED=yes
  if [ -n "$HA_SRC" ]; then MP_HA=$(mnt "$HA_SRC"); [ -n "$MP_HA" ] || fail "cannot mount $HA_SRC (password in the Keychain?)"; fi
  if [ -n "$TP_SRC" ]; then MP_TP=$(mnt "$TP_SRC"); [ -n "$MP_TP" ] || fail "cannot mount $TP_SRC (password in the Keychain?)"; fi
else
  for d in "$HA_SRC" "$TP_SRC"; do [ -z "$d" ] || [ -d "$d" ] || quiet_or_warn "source folder not there: $d"; done
  echo "$TODAY" > "$STATE/last-attempt"
  MP_HA="$HA_SRC"; MP_TP="$TP_SRC"
fi
[ -r "$CHECK" ] || fail "$CHECK is missing"
# An empty source is a failure, not "nothing new": a mount without permission also looks empty
if [ -n "$MP_HA" ]; then ls "$MP_HA"/*.tar >/dev/null 2>&1 || fail "no Home Assistant backup at the source"; fi
if [ -n "$MP_TP" ]; then ls "$MP_TP${TP_SUB:+/$TP_SUB}"/*.zip >/dev/null 2>&1 || fail "no Pi-hole export at the source"; fi

mkdir -p "$DEST/ha-backups" "$DEST/pihole-teleporter" || fail "cannot write to the target"
rm -f "$DEST/ha-backups"/.partial-* "$DEST/pihole-teleporter"/.partial-*   # leftovers of an interrupted run
NEW=0; BAD=0
copy_new() {   # <source file> <target folder>: copy, compare, check, then move into place
  local src="$1" dst="$2/${1##*/}" tmp="$2/.partial-${1##*/}"
  [ -e "$dst" ] && return 0
  if ! cp -p "$src" "$tmp" || ! cmp -s "$src" "$tmp"; then rm -f "$tmp"; echo "copy differs: ${src##*/}"; BAD=1; return 0; fi
  if bash "$CHECK" "$tmp" > "$STATE/check.txt" 2>&1; then
    mv "$tmp" "$dst"; NEW=$((NEW + 1)); echo "new: ${src##*/} (RESULT: OK)"
  else
    rm -f "$tmp"; BAD=1; echo "check failed: ${src##*/}"; grep '^RESULT' "$STATE/check.txt"
  fi
}
if [ -n "$MP_HA" ]; then for f in "$MP_HA"/*.tar; do [ -f "$f" ] && copy_new "$f" "$DEST/ha-backups"; done; fi
if [ -n "$MP_TP" ]; then for f in "$MP_TP${TP_SUB:+/$TP_SUB}"/*.zip; do [ -f "$f" ] && copy_new "$f" "$DEST/pihole-teleporter"; done; fi

[ "$BAD" = 0 ] || fail "a copy or check failed (see the log); nothing was rotated out"
# Rotation by file date (cp -p keeps the source's date). Only automatic backups; the newest KEEP_* stay
ls -1t "$DEST/ha-backups"/Automatic_backup_*.tar 2>/dev/null | tail -n +$((KEEP_HA + 1)) | while IFS= read -r f; do rm -f "$f"; echo "rotated out: ${f##*/}"; done
ls -1t "$DEST/pihole-teleporter"/*.zip 2>/dev/null | tail -n +$((KEEP_TP + 1)) | while IFS= read -r f; do rm -f "$f"; echo "rotated out: ${f##*/}"; done

echo "$TODAY" > "$STATE/last-success"
echo "== done: $NEW new; in the target: $(ls "$DEST/ha-backups" | wc -l | tr -d ' ') HA backups, $(ls "$DEST/pihole-teleporter" | wc -l | tr -d ' ') Pi-hole exports"
exit 0
