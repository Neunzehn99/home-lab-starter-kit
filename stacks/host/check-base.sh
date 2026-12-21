#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: nothing, except one run of fstrim.service.
#   Never: fix what it finds; print a secret; turn a FAIL into OK by loosening the expected value.
# check-base.sh: read-only checks after the reboot that follows setup-base.sh. Changes nothing,
# except that it starts fstrim.service once (a real TRIM, which also runs the limit check).
#   sudo bash ~/stacks/host/check-base.sh
#   sudo bash ~/stacks/host/check-base.sh --print-expected   (hardware lines for /etc/pi-report/expected.conf,
#                                                             Phase 8; prints only, runs no checks)
# Every line is OK, FAIL or INFO with the expected value. Paste the whole output to Claude.
set -uo pipefail
export LC_ALL=C

OWNER_EXPECTED="{{PI_USER}}"
CONF="/home/$OWNER_EXPECTED/stacks/host/setup.conf"
PASS=0; FAILS=0
okl()  { printf 'OK    %s\n' "$1"; PASS=$((PASS+1)); }
bad()  { printf 'FAIL  %s\n' "$1"; FAILS=$((FAILS+1)); }
info() { printf 'INFO  %s\n' "$1"; }
chk()  { if [ "$2" = "$3" ]; then okl "$1: $2"; else bad "$1: got '$2', expected '$3'"; fi; }
# Adopt: items left as they are on purpose (KEEP= in setup.conf) are INFO, not FAIL
kept() { case " ${C[KEEP]:-} " in *" $1 "*) return 0 ;; esac; [ "$1" = docker.daemonjson ] && case " ${C[KEEP]:-} " in *" /etc/docker/daemon.json "*) return 0 ;; esac; return 1; }
kchk() { if [ "$3" = "$4" ]; then okl "$2: $3"; elif kept "$1"; then info "$2: '$3' (kept: KEEP=$1)"; else bad "$2: got '$3', expected '$4'"; fi; }
kres() { if [ "$2" = 0 ]; then okl "$3"; elif kept "$1"; then info "$4 (kept: KEEP=$1)"; else bad "$4"; fi; }   # kres <id> <0 = ok> <ok text> <fail text>

[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }
[ -f "$CONF" ] || { echo "$CONF missing"; exit 1; }
declare -A C=()
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%%#*}"; line="${line//$'\r'/}"; line="$(printf '%s' "$line" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  [[ "$line" =~ ^([A-Z_]+)=(.*)$ ]] && C[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}"
done < "$CONF"

if [ "${1:-}" = "--print-expected" ]; then
  # Lines for pi-report's selftest, from the profile in setup.conf and the installed timer units.
  t="${C[TRIM]:-none}"; timers=""
  printf '\n# Hardware profile, from check-base.sh --print-expected (%s)\n' "$(date +%Y-%m-%d)"
  printf 'trim=%s\n' "$t"
  [ "$t" = rule ] && printf 'discard_max_bytes=%s\n' "${C[TRIM_LIMIT]:?TRIM_LIMIT missing in setup.conf}"
  [ "${C[UAS_QUIRK]:-no}" = yes ] && printf 'usb_quirk=%s:u\n' "${C[USB_ID]:?USB_ID missing in setup.conf}"
  [ "$t" = none ] || timers="fstrim.timer"
  [ -f /etc/systemd/system/pihole-teleporter-backup.timer ] && timers="${timers:+$timers }pihole-teleporter-backup.timer"
  printf '# systemd timers that must be active\ntimers=%s\n' "$timers"
  exit 0
fi

disk="$(lsblk -no PKNAME "$(findmnt -no SOURCE /)" | head -n 1)"
info "board: $(tr -d '\0' < /proc/device-tree/model), kernel $(uname -r), root disk $disk"
info "profile: STORAGE=${C[STORAGE]:-?} UAS_QUIRK=${C[UAS_QUIRK]:-no} TRIM=${C[TRIM]:-?} NET=${C[NET]:-?} BLUETOOTH=${C[BLUETOOTH]:-?}"

# Storage driver
if [ "${C[UAS_QUIRK]:-no}" = yes ]; then
  if grep -q 'UAS is ignored for this device' <<<"$(dmesg)"; then okl "UAS quirk active (dmesg: UAS is ignored)"; else bad "UAS quirk not active (no 'UAS is ignored' in dmesg)"; fi
  if grep -q 'Driver=usb-storage' <<<"$(lsusb -t)"; then okl "driver usb-storage"; else bad "driver is not usb-storage: $(lsusb -t | grep -oE 'Driver=[a-z-]+' | sort -u | tr '\n' ' ')"; fi
fi
n="$(dmesg | grep -ciE 'uas_eh_abort|I/O error|reset (high|super)-speed' || true)"
chk "storage errors in dmesg" "$n" 0

# TRIM
case "${C[TRIM]:-none}" in
  rule)
    chk "discard_max_bytes after boot" "$(cat "/sys/block/$disk/queue/discard_max_bytes")" "${C[TRIM_LIMIT]:-?}"
    for f in /sys/block/"$disk"/device/scsi_disk/*/provisioning_mode; do chk "provisioning_mode" "$(cat "$f")" unmap; done
    systemctl start fstrim.service; chk "fstrim.service (runs the limit check)" "$(systemctl show -p Result --value fstrim.service)" success ;;
  native)
    systemctl start fstrim.service; chk "fstrim.service" "$(systemctl show -p Result --value fstrim.service)" success ;;
  none) info "TRIM not configured (TRIM=none)" ;;
esac
[ "${C[TRIM]:-none}" = none ] || chk "fstrim.timer enabled" "$(systemctl is-enabled fstrim.timer 2>/dev/null)" enabled

# Kernel and firmware
r=0; grep -qw memory /sys/fs/cgroup/cgroup.controllers || r=1; kres boot.cmdline "$r" "memory cgroup on" "memory cgroup off (cgroup_enable=memory in cmdline.txt?)"
chk "power/throttling (vcgencmd get_throttled)" "$(vcgencmd get_throttled)" "throttled=0x0"
info "temperature: $(vcgencmd measure_temp)"
if [ "${C[NET]:-ethernet}" = ethernet ]; then
  kchk boot.radios "wlan interfaces" "$(ip -br link | awk '$1 ~ /^wlan/' | wc -l)" 0
fi
if [ "${C[BLUETOOTH]:-off}" = off ]; then
  kchk boot.radios "bluetooth adapters" "$(find /sys/class/bluetooth -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)" 0
fi
# Boards with a bootloader EEPROM: Pi 4, 400, CM4 (BCM2711) and Pi 5, 500, CM5 (BCM2712)
if [ -r /sys/firmware/devicetree/base/compatible ] && grep -qxE 'brcm,bcm271[12]' <<<"$(tr '\0' '\n' < /sys/firmware/devicetree/base/compatible)"; then
  out="$(rpi-eeprom-update </dev/null 2>&1 || true)"
  if grep -q 'UPDATE AVAILABLE' <<<"$out"; then info "bootloader update available (separate step, read the release notes first)"; else okl "bootloader up to date"; fi
else
  info "no bootloader EEPROM on this board (Pi 3 and older): nothing to check"
fi

# Journal, time
if [ -d /var/log/journal ]; then okl "journal persistent (/var/log/journal)"; else bad "journal not persistent"; fi
info "boots in the journal: $(journalctl --list-boots --no-pager 2>/dev/null | wc -l) (the boot that enabled it shows only from the next reboot on)"
chk "clock synchronized" "$(timedatectl show -p NTPSynchronized --value)" yes
[ -n "${C[NTP_SERVER]:-}" ] && info "time server: $(timedatectl show-timesync -p ServerName --value 2>/dev/null)"

# DNS of the host itself
r=0; [ "$(grep -E '^nameserver' /etc/resolv.conf | awk '{print $2}' | sort | tr '\n' ' ')" = '149.112.112.112 9.9.9.9 ' ] || r=1
kres dns.host "$r" "host DNS: Quad9 only" "host DNS: $(grep -E '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ')"

# SSH, sudo, firewall
t="$(sshd -T 2>/dev/null)"
kchk ssh.password "sshd passwordauthentication" "$(awk '$1=="passwordauthentication"{print $2}' <<<"$t")" no
kchk ssh.password "sshd kbdinteractiveauthentication" "$(awk '$1=="kbdinteractiveauthentication"{print $2}' <<<"$t")" no
kchk ssh.rootlogin "sshd permitrootlogin" "$(awk '$1=="permitrootlogin"{print $2}' <<<"$t")" no
nop="$(grep -lE "^[[:space:]]*${OWNER_EXPECTED}[[:space:]].*NOPASSWD" /etc/sudoers.d/* 2>/dev/null | tr '\n' ' ' || true)"
kchk sudo.nopasswd.owner "NOPASSWD rules for $OWNER_EXPECTED" "${nop:-none}" none
if [ -f /etc/sudoers.d/90-timestamp-tty ]; then okl "sudo timestamp per terminal (90-timestamp-tty)"; else bad "90-timestamp-tty missing"; fi
if grep -q '^Status: active' <<<"$(ufw status)"; then okl "UFW active"; else bad "UFW not active"; fi
if systemctl is-active --quiet ufw-rollback.timer; then bad "ufw-rollback.timer still active"; else okl "no UFW rollback pending"; fi
# "LAN only": no allow or limit rule without a source address (one such rule covers IPv4 and IPv6)
w="$( { ufw show added 2>/dev/null || true; } | grep -E '^ufw (route )?(allow|limit) ' | grep -vE ' from ([0-9]+\.|[0-9a-fA-F]*:)' | grep -v ' on lo' | sed -E "s/^ufw //; s/ comment '[^']*'\$//" | tr '\n' ';' || true)"
if [ -z "$w" ]; then okl "UFW: no rule lets traffic in from anywhere"
elif grep -q 'fw\.rule\.' <<<"${C[KEEP]:-}"; then info "UFW rules open to any source (kept: KEEP=fw.rule.<code> in setup.conf): ${w%;}"
else bad "UFW rules open to any source, not only the home network: ${w%;}"; fi

# Services
for u in avahi-daemon.service avahi-daemon.socket; do kchk svc.avahi "$u" "$(systemctl is-enabled "$u" 2>/dev/null)" masked; done
f="$(systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\n' ' ')"
chk "failed units" "${f:-none}" none

# Docker
if command -v docker >/dev/null; then
  info "docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"
  kchk docker.daemonjson "docker log driver" "$(docker info --format '{{.LoggingDriver}}' 2>/dev/null)" json-file
  r=0; grep -qi 'No memory limit support' <<<"$(docker info 2>&1)" && r=1; kres boot.cmdline "$r" "Docker memory limits supported" "Docker: no memory limit support"
  if grep -qw docker <<<"$(id -nG "$OWNER_EXPECTED")"; then okl "$OWNER_EXPECTED in group docker"; else bad "$OWNER_EXPECTED not in group docker"; fi
  info "images: $(docker images --format '{{.Repository}}' | sort -u | tr '\n' ' ')"
else
  bad "docker not installed"
fi

printf '\n%s OK, %s FAIL\n' "$PASS" "$FAILS"
[ "$FAILS" -eq 0 ]
