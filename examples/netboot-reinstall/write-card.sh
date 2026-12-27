#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: with --erase it overwrites the SD card /dev/mmcblk0 of the Pi it runs on with the image, then reads
#     the card back and compares it. Without --erase it only runs the checks and writes nothing.
#   Never: write to anything but /dev/mmcblk0; choose a target by itself; write when this is not the temporary
#     system, when / is not NFS, when a second card is present, when the card's size is not the expected one, when
#     a partition of the card is mounted or used as swap, or when the image's size or SHA-256 differs; go on after
#     a failed check; restart the Pi; skip the read-back; write a third time after two failed read-backs.
# write-card.sh: step 3 of a network reinstall of a Raspberry Pi 4. It runs on the Pi, as root, in the temporary
# system that was started from the network. It erases the card. There is no way back after it.
# EXAMPLE to adapt, not a finished kit script: Patterns, "Reinstalling a Pi over the network".
#   sudo bash write-card.sh --host <temporary host name> --card-bytes <n> --image-bytes <n> --sha256 <hash>
#       the checks only; "CHECKS PASSED, nothing written" is what the owner sees before the yes
#   sudo bash write-card.sh ... --erase
#       the write, only after the owner's own yes for exactly this step
#   --image <file>  where the image lies, if not /srv/target.img (the target is never an option)
# The four values come from outside this system: the host name from netboot.conf, the card's size from the check
# on the old system before the network start, image size and hash from the end of server-prepare.sh. A changed
# image on the server is then noticed here, because the hash it is compared with never lay on that server.
set -euo pipefail
export LC_ALL=C
CARD=/dev/mmcblk0
IMAGE=/srv/target.img
fail() { echo "ABORT: $*"; exit 1; }

HOST=""; CARD_BYTES=""; IMAGE_BYTES=""; SHA=""; ERASE=no
while [ $# -gt 0 ]; do
  case "$1" in
    --host) HOST="${2:-}"; shift 2 ;;
    --card-bytes) CARD_BYTES="${2:-}"; shift 2 ;;
    --image-bytes) IMAGE_BYTES="${2:-}"; shift 2 ;;
    --sha256) SHA="${2:-}"; shift 2 ;;
    --image) IMAGE="${2:-}"; shift 2 ;;
    --erase) ERASE=yes; shift ;;
    *) fail "unknown option $1" ;;
  esac
done
[ -n "$HOST" ] || fail "--host is missing"
[[ "$CARD_BYTES" =~ ^[1-9][0-9]*$ ]] || fail "--card-bytes is missing or not a number"
[[ "$IMAGE_BYTES" =~ ^[1-9][0-9]*$ ]] || fail "--image-bytes is missing or not a number"
[[ "$SHA" =~ ^[0-9a-f]{64}$ ]] || fail "--sha256 is missing or not 64 hex characters"

[ "$(id -u)" = 0 ] || fail "not root"
[ "$(hostname)" = "$HOST" ] || fail "wrong machine: this is $(hostname), not $HOST"
case "$(findmnt -no FSTYPE /)" in nfs|nfs4) ;; *) fail "/ is not NFS: this is not the system started from the network" ;; esac
cards="$(lsblk -dno NAME | { grep '^mmcblk' || true; } | { grep -vE 'boot|rpmb' || true; } | paste -sd, -)"
[ "$cards" = mmcblk0 ] || fail "expected exactly one card, mmcblk0, found: ${cards:-none}"
[ "$(lsblk -bdno SIZE "$CARD")" = "$CARD_BYTES" ] || fail "card size differs: $(lsblk -bdno SIZE "$CARD") bytes, expected $CARD_BYTES"
if findmnt -rno SOURCE | grep -q '^/dev/mmcblk'; then fail "a partition of the card is mounted"; fi
if swapon --noheadings --show=NAME | grep -q '^/dev/mmcblk'; then fail "swap on the card is in use"; fi
[ -f "$IMAGE" ] || fail "image not found: $IMAGE"
[ "$(stat -c %s "$IMAGE")" = "$IMAGE_BYTES" ] || fail "image size differs: $(stat -c %s "$IMAGE") bytes, expected $IMAGE_BYTES"
[ "$IMAGE_BYTES" -le "$CARD_BYTES" ] || fail "the image is larger than the card"
[ "$(sha256sum "$IMAGE" | cut -d' ' -f1)" = "$SHA" ] || fail "image hash differs from the expected one"
if command -v vcgencmd >/dev/null 2>&1; then
  t="$(vcgencmd get_throttled 2>/dev/null || true)"
  [ "$t" = "throttled=0x0" ] || fail "the Pi reports a power or heat problem ($t): fix that before writing a card"
else
  echo "not checked: power supply (vcgencmd is not here)"
fi

if [ "$ERASE" != yes ]; then
  echo "CHECKS PASSED, nothing written. Card: $CARD, $CARD_BYTES bytes. Image: $IMAGE_BYTES bytes."
  echo "With --erase the card is overwritten. That cannot be undone."
  exit 0
fi

for try in 1 2; do
  echo "write $try of at most 2: started $(date +%T), do not cut the power"
  dd if="$IMAGE" of="$CARD" bs=4M conv=fsync status=none
  sync
  sysctl -q vm.drop_caches=3
  back="$(dd if="$CARD" bs=4M iflag=count_bytes count="$IMAGE_BYTES" status=none | sha256sum | cut -d' ' -f1)"
  if [ "$back" = "$SHA" ]; then echo "VERIFIED: the card holds the image, read back $(date +%T)"; exit 0; fi
  echo "read-back $try differs from the image"
done
fail "the card differs from the image after two writes. Do NOT restart: the Pi would not start from this card. Keep the temporary system running and look at the card (dmesg)"
