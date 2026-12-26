#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: starts one Time Machine backup to the destination DEST_ID, writes two date stamps and a log, and after
#     a completed backup sends one web request to Home Assistant.
#   Never: change Time Machine's settings, destinations or exclusions; delete a backup; count a run because tmutil
#     ended with 0; print the webhook ID; put the ID or a password into this file or a command.
# timemachine-after-pull.sh: one Time Machine backup of this Mac a day, at a time you choose, with its own proof
# that the backup completed and a heartbeat for an overdue alert.
# EXAMPLE to adapt, not a finished kit script: Patterns, "The Mac's own backup at a set time", says what to keep and
# what to change. If Time Machine's built-in schedule is fine for you, you do not need this file.
#   bash timemachine-after-pull.sh            at most one attempt a day that reaches the NAS
#   bash timemachine-after-pull.sh --force    run now, whatever happened today
#   bash timemachine-after-pull.sh --check    print what the script reads in Time Machine's settings, start nothing
# Before the first run, in System Settings > General > Time Machine: the destination is added and encrypted, and the
#   backup frequency is "Manually", so nothing else starts a backup. "tmutil destinationinfo" prints the ID for DEST_ID.
# Start: as written it is started by scheduled-pull.sh when that script ends (its value AFTER), so the backup follows
#   the pull in the same wake, a NAS with hibernation wakes once, and the pull's wrapper app and launchd agent stay
#   as they are. Quiet skip on battery, when the NAS is not reachable (away from home) or while a backup is running.
# tmutil's exit code proves nothing: a cancelled backup also ended with 0. A run counts only when Time Machine's own
#   settings list a completed backup that is newer than the start of this run.
# Alert: examples/home-assistant/pihole-export-heartbeat.yaml with a helper and a webhook ID of its own, and 50
#   instead of 26 hours, so that one missed day stays quiet. The ID is a secret. It is one line in the file
#   HA_ID_FILE below, readable only by you, and it also belongs in the password manager. To create the file without
#   the ID in the shell history, fill in the values, run the next line, paste the ID, press Enter and then Ctrl+D:
#     ( umask 077; d="$HOME/Library/Application Support/mac-backup"; mkdir -p "$d" && cat > "$d/ha-webhook-id" )
#   Without the file, or with HA="", no heartbeat is sent.
# One NAS user: macOS sends one saved login per NAS address, whatever user a mount names. If a pull on this Mac reads
#   from the same NAS, it has to use the same NAS user as Time Machine (read-only on the shares it pulls from).
set -u
PATH=/usr/bin:/bin:/usr/sbin:/sbin

# ---- adapt from here ----
NAME="mac-backup"                            # used for the state folder, the log and the messages
DEST_ID="<destination ID>"                   # the line "ID" of this destination in: tmutil destinationinfo
NAS="<NAS address>"                          # one connection test to its SMB port decides "at home or away"
HA="http://<Home Assistant address>:8123"    # "" = no heartbeat
STALE_DAYS=3                                 # away from home: stay quiet until the last success is older than this
# ---- to here ----

STATE="$HOME/Library/Application Support/$NAME"
HA_ID_FILE="$STATE/ha-webhook-id"
LOG="$HOME/Library/Logs/$NAME.log"
TODAY=$(date +%F)
case "$DEST_ID$NAS$HA" in *"<"*) echo "fill in the values at the top first" >&2; exit 2 ;; esac

mkdir -p "$STATE" "$(dirname "$LOG")"; chmod 700 "$STATE"
tm_state() {   # prints "<RESULT> <epoch> <date>" of the newest completed backup on DEST_ID; plutil cannot open the file itself
  local x i id res d e
  x=$(defaults export /Library/Preferences/com.apple.TimeMachine - 2>/dev/null) || return 1
  for i in 0 1 2 3; do
    id=$(printf '%s' "$x" | plutil -extract "Destinations.$i.DestinationID" raw -o - - 2>/dev/null) || return 1
    [ "$id" = "$DEST_ID" ] || continue
    res=$(printf '%s' "$x" | plutil -extract "Destinations.$i.RESULT" raw -o - - 2>/dev/null) || res="none"
    d=$(printf '%s' "$x" | plutil -extract "Destinations.$i.SnapshotDates" xml1 -o - - 2>/dev/null | grep -o '<date>[^<]*' | tail -n 1 | cut -c7-)
    e=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$d" +%s 2>/dev/null) || e=0
    echo "$res $e ${d:-none}"; return 0
  done
  return 1
}
if [ "${1:-}" = "--check" ]; then tm_state || echo "cannot read the Time Machine settings for $DEST_ID"; exit 0; fi
LAST=$(cat "$STATE/last-success" 2>/dev/null || echo never)
TRIED=$(cat "$STATE/last-attempt" 2>/dev/null || echo never)
if [ "${1:-}" != "--force" ] && { [ "$LAST" = "$TODAY" ] || [ "$TRIED" = "$TODAY" ]; }; then exit 0; fi
if [ -t 1 ]; then exec > >(tee -a "$LOG") 2>&1; else exec >> "$LOG" 2>&1; fi
notify() { osascript -e "display notification \"$1\" with title \"$NAME\"" >/dev/null 2>&1 || true; }
fail() { echo "FAIL: $1"; notify "Time Machine backup failed: $1. Next try tomorrow, or run it with --force (last success: $LAST)"; exit 1; }
echo "== $(date '+%F %T') start (last success: $LAST)"

if ! pmset -g batt | head -n 1 | grep -q "AC Power"; then echo "on battery: nothing done"; exit 0; fi
# Away from home: one connection test to the one known address and port, never a scan
if ! nc -z -G 3 "$NAS" 445 >/dev/null 2>&1; then
  echo "NAS not reachable: nothing done"
  if [ "$LAST" = never ] || [ $(( ($(date +%s) - $(date -j -f %F "$LAST" +%s)) / 86400 )) -gt "$STALE_DAYS" ]; then
    notify "No Time Machine backup for more than $STALE_DAYS days: NAS not reachable (last success: $LAST)"
  fi
  exit 0
fi
if tmutil status | grep -q "Running = 1"; then echo "a backup is already running: nothing done"; exit 0; fi

echo "$TODAY" > "$STATE/last-attempt"   # from here on, today's one attempt is used
tmutil destinationinfo | grep -q "$DEST_ID" || fail "destination $DEST_ID is not configured in Time Machine"
caffeinate -i -s -w $$ &   # no sleep until this script has ended (scheduled wake, on power)
T0=$(date +%s)
tmutil startbackup --auto --block --destination "$DEST_ID"
RC=$?
MIN=$(( ($(date +%s) - T0) / 60 ))
[ "$RC" = 0 ] || fail "tmutil ended with exit code $RC after $MIN min (see the log)"
# Proof of a completed backup: its date in Time Machine's settings is newer than this run's start (up to 60 s to appear)
ST=""; NEWEST=0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
  ST=$(tm_state) || ST=""
  NEWEST=$(echo "$ST" | cut -d" " -f2); [ "${NEWEST:-0}" -ge "$T0" ] 2>/dev/null && break
  sleep 5
done
[ "${NEWEST:-0}" -ge "$T0" ] 2>/dev/null || fail "no completed backup after $MIN min (Time Machine result: $(echo "${ST:-unreadable}" | cut -d" " -f1), newest backup: $(echo "${ST:-? ? none}" | cut -d" " -f3))"
echo "completed backup: $(echo "$ST" | cut -d" " -f3)"

echo "$TODAY" > "$STATE/last-success"
HB="heartbeat not sent (no Home Assistant address or no webhook ID file)"
if [ -n "$HA" ] && [ -r "$HA_ID_FILE" ]; then
  if curl -fsS -m 10 -o /dev/null -X POST "$HA/api/webhook/$(head -n 1 "$HA_ID_FILE")" 2>/dev/null; then
    HB="heartbeat sent"
  else
    HB="heartbeat NOT sent (curl exit $?)"; notify "Backup done, but the heartbeat to Home Assistant failed: expect an overdue alert"
  fi
fi
echo "== done in $MIN min; $HB"
exit 0
