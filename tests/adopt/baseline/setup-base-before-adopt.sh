#!/bin/bash
# setup-base.sh: base setup of {{PI_HOST}} in stages. Every stage is idempotent (safe to run again),
# prints what it does and ends with a summary. Run inside an SSH session as {{PI_USER}}:
#
#   sudo bash ~/stacks/host/setup-base.sh --detect          read-only: hardware facts + suggested setup.conf
#   sudo bash ~/stacks/host/setup-base.sh --stage base      DNS, packages, services, journal, TRIM, NTP,
#                                                           Docker, boot settings, bootloader check, image pulls
#   sudo bash ~/stacks/host/setup-base.sh --stage sshd      key-only SSH drop-in, pauses for a login test
#   sudo bash ~/stacks/host/setup-base.sh --stage sudo      sudo asks for the password (tty), pauses for a test
#   sudo bash ~/stacks/host/setup-base.sh --stage ufw       firewall with 5-minute auto-rollback, pauses for a test
#
# Options: --dry-run (show plan and diffs, change nothing), --only <step> (base stage: one step;
# steps: dns packages unattended services journal trim ntp docker boot eeprom pull).
# Needs ~/stacks/host/setup.conf (from setup.conf.example) for every stage except --detect.
# Never flashes the bootloader, never runs a downloaded script, never touches a disk.
set -euo pipefail
export LC_ALL=C

OWNER_EXPECTED="{{PI_USER}}"
LAN_CIDR="{{LAN_CIDR}}"
HOST_ALIAS="{{PI_HOST}}"
STACKS="/home/$OWNER_EXPECTED/stacks"
HOSTDIR="$STACKS/host"
CONF="$HOSTDIR/setup.conf"
STATE_DIR=/var/lib/home-lab-kit
BACKUP_DIR=/var/backups/home-lab-kit
# Docker's release key (Docker Release (CE deb) <docker@docker.com>, rsa4096, 2017-02-22).
# Same value as in Docker's former install docs and as seen with gpg --show-keys on 2026-12-12.
DOCKER_FPR=9DC858229FC7DD38854AE2D88D81803C0EBFCD88
# Adapters tested with this kit: USB ID -> TRIM limit in bytes
declare -A KNOWN_USB=( ["14b0:0206"]=2147450880 )

MODE=""; STAGE=""; ONLY=""; DRY=no
while [ $# -gt 0 ]; do
  case "$1" in
    --detect) MODE=detect ;;
    --stage) STAGE="${2:-}"; MODE=stage; shift ;;
    --only) ONLY="${2:-}"; shift ;;
    --dry-run) DRY=yes ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

CHANGED=(); SKIPPED=(); WARNED=()
step() { printf '\n== %s\n' "$1"; }
ok()   { printf '   ok: %s\n' "$1"; }
chg()  { printf '   changed: %s\n' "$1"; CHANGED+=("$1"); }
skip() { printf '   skipped: %s\n' "$1"; SKIPPED+=("$1"); }
warn() { printf '   WARNING: %s\n' "$1"; WARNED+=("$1"); }
fail() { printf '\nERROR: %s\n' "$1" >&2; exit 1; }
dry()  { [ "$DRY" = yes ]; }
run()  { if dry; then { printf '   [dry-run] would run:'; printf ' %q' "$@"; printf '\n'; } >&2; else "$@"; fi; }

summary() {
  printf '\n== Summary (%s%s)\n' "${STAGE:-detect}" "$(dry && echo ', dry run' || true)"
  printf '   changed: %s\n' "${#CHANGED[@]}"; for x in "${CHANGED[@]}"; do printf '     - %s\n' "$x"; done
  printf '   skipped: %s\n' "${#SKIPPED[@]}"; for x in "${SKIPPED[@]}"; do printf '     - %s\n' "$x"; done
  printf '   warnings: %s\n' "${#WARNED[@]}"; for x in "${WARNED[@]}"; do printf '     - %s\n' "$x"; done
}

# Ask the person at the keyboard. Returns 0 for "ok", 1 for "fail". Reads from the terminal.
confirm() {
  dry && { printf '   [dry-run] would pause: %s\n' "$1"; return 0; }
  local a
  while true; do
    printf '\n>>> %s\n>>> Type ok or fail, then Enter: ' "$1"
    read -r a </dev/tty || a=fail
    case "$a" in ok) return 0 ;; fail) return 1 ;; esac
  done
}

# put_file <source> <destination> <mode>: install if different, show the diff, keep a backup
put_file() {
  local src="$1" dst="$2" mode="$3"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then ok "$dst unchanged"; return 0; fi
  if [ -f "$dst" ]; then diff -u "$dst" "$src" | sed 's/^/     /' || true
  else printf '     new file %s:\n' "$dst"; sed 's/^/     + /' "$src"; fi
  if dry; then printf '   [dry-run] would write %s\n' "$dst"; return 0; fi
  if [ -f "$dst" ]; then install -d -m 0700 "$BACKUP_DIR"; cp -p "$dst" "$BACKUP_DIR/$(basename "$dst").$(date +%Y%m%d-%H%M%S)"; fi
  install -o root -g root -m "$mode" -D "$src" "$dst"
  chg "$dst"
}
# put_text <destination> <mode>: content on stdin
put_text() { local t; t="$(mktemp)"; cat > "$t"; put_file "$t" "$1" "$2"; rm -f "$t"; }

mark_done() { dry && return 0; install -d -m 0755 "$STATE_DIR"; printf '%s %s\n' "$1" "$(date -Is)" >> "$STATE_DIR/state"; }

# Read setup.conf as data (never sourced: no code runs from it)
declare -A C=()
load_conf() {
  [ -f "$CONF" ] || fail "$CONF missing. Run --detect, then create it from setup.conf.example with Claude."
  local line k v
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"; line="${line//$'\r'/}"
    line="$(printf '%s' "$line" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [ -z "$line" ] && continue
    [[ "$line" =~ ^([A-Z_]+)=(.*)$ ]] || fail "setup.conf: cannot read line: $line"
    k="${BASH_REMATCH[1]}"; v="${BASH_REMATCH[2]}"; C[$k]="$v"
  done < "$CONF"
  local want
  for want in STORAGE NET BLUETOOTH TRIM; do [ -n "${C[$want]:-}" ] || fail "setup.conf: $want is empty"; done
  [[ "${C[STORAGE]}" =~ ^(usb-sata|nvme|sd)$ ]] || fail "setup.conf: STORAGE must be usb-sata, nvme or sd"
  [[ "${C[TRIM]}" =~ ^(rule|native|none)$ ]] || fail "setup.conf: TRIM must be rule, native or none"
  [[ "${C[NET]}" =~ ^(ethernet|wifi)$ ]] || fail "setup.conf: NET must be ethernet or wifi"
  [[ "${C[BLUETOOTH]}" =~ ^(off|keep)$ ]] || fail "setup.conf: BLUETOOTH must be off or keep"
  C[UAS_QUIRK]="${C[UAS_QUIRK]:-no}"; C[USB_ID]="${C[USB_ID]:-}"; C[TRIM_LIMIT]="${C[TRIM_LIMIT]:-}"
  C[NTP_SERVER]="${C[NTP_SERVER]:-}"; C[CONFIRMED_UNTESTED]="${C[CONFIRMED_UNTESTED]:-no}"
  if [ "${C[STORAGE]}" = usb-sata ]; then
    [[ "${C[USB_ID]}" =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]] || fail "setup.conf: USB_ID must look like 14b0:0206"
  else
    [ "${C[UAS_QUIRK]}" = no ] || fail "setup.conf: UAS_QUIRK only applies to STORAGE=usb-sata"
    [ "${C[TRIM]}" != rule ] || fail "setup.conf: TRIM=rule only applies to STORAGE=usb-sata"
  fi
  [ "${C[STORAGE]}" != nvme ] || [ "${C[TRIM]}" != none ] || warn "NVMe with TRIM=none: NVMe drives normally support TRIM (TRIM=native)"
  if [ "${C[TRIM]}" = rule ]; then
    [[ "${C[TRIM_LIMIT]}" =~ ^[1-9][0-9]{5,12}$ ]] || fail "setup.conf: TRIM_LIMIT must be a byte count"
  fi
  if [ -n "${C[NTP_SERVER]}" ]; then
    [[ "${C[NTP_SERVER]}" =~ ^[A-Za-z0-9.:-]+$ ]] || fail "setup.conf: NTP_SERVER has invalid characters"
  fi
  # Unknown adapters: nothing hardware-specific unless explicitly confirmed
  if [ "${C[STORAGE]}" = usb-sata ] && [ -z "${KNOWN_USB[${C[USB_ID]}]:-}" ]; then
    if { [ "${C[UAS_QUIRK]}" = yes ] || [ "${C[TRIM]}" = rule ]; } && [ "${C[CONFIRMED_UNTESTED]}" != yes ]; then
      fail "adapter ${C[USB_ID]} is not tested with this kit. Use UAS_QUIRK=no and TRIM=none, or check the values with Claude and set CONFIRMED_UNTESTED=yes"
    fi
  fi
  if [ "${C[STORAGE]}" = usb-sata ] && [ -n "${KNOWN_USB[${C[USB_ID]}]:-}" ] && [ "${C[TRIM]}" = rule ] \
     && [ "${C[TRIM_LIMIT]}" != "${KNOWN_USB[${C[USB_ID]}]}" ]; then
    fail "TRIM_LIMIT ${C[TRIM_LIMIT]} differs from the tested value ${KNOWN_USB[${C[USB_ID]}]} for ${C[USB_ID]}"
  fi
}

preflight() {
  [ "$(id -u)" -eq 0 ] || fail "run with sudo: sudo bash $0 ..."
  [ "${SUDO_USER:-}" = "$OWNER_EXPECTED" ] || fail "run as $OWNER_EXPECTED via sudo (not as root directly)"
  [ -d "$HOSTDIR" ] || fail "$HOSTDIR missing: the kit is not in ~/stacks yet"
  . /etc/os-release
  [ "${ID:-}" = debian ] || fail "expected Raspberry Pi OS (Debian), found ${PRETTY_NAME:-unknown}"
  [ "${VERSION_CODENAME:-}" = trixie ] || warn "tested on Debian 13 trixie, this is ${VERSION_CODENAME:-unknown}"
  [ "$(dpkg --print-architecture)" = arm64 ] || fail "expected the 64-bit OS (arm64), found $(dpkg --print-architecture)"
}

root_disk() { lsblk -no PKNAME "$(findmnt -no SOURCE /)" | head -n 1; }

# ---------------------------------------------------------------- detect (read-only)
detect() {
  [ "$(id -u)" -eq 0 ] || fail "run with sudo (needed to read the disk's VPD pages)"
  set +e  # read-only report: keep going when a single fact can't be read
  local model disk tran usbid drv lbpu maxlba bs limit wifi bt getty
  model="$( { tr -d '\0' < /proc/device-tree/model; } 2>/dev/null || echo unknown)"
  . /etc/os-release
  disk="$(root_disk)"; tran="$(lsblk -dno TRAN "/dev/$disk" 2>/dev/null || true)"
  step "Board and OS"
  printf '   model: %s\n   os: %s (%s), arch %s, kernel %s\n' "$model" "${PRETTY_NAME:-?}" "${VERSION_CODENAME:-?}" "$(dpkg --print-architecture)" "$(uname -r)"
  printf '   memory: %s\n' "$(free -h | awk '/^Mem:/{print $2}')"
  step "Boot disk"
  printf '   root: %s on /dev/%s, transport %s\n' "$(findmnt -no SOURCE /)" "$disk" "${tran:-unknown}"
  lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL "/dev/$disk" | sed 's/^/   /'
  case "$disk" in
    nvme*) printf '   suggestion: STORAGE=nvme, TRIM=native\n' ;;
    mmcblk*) printf '   suggestion: STORAGE=sd, TRIM=none (SD cards wear out under a database; an SSD is recommended)\n' ;;
    sd*)
      usbid="$(udevadm info -q property -n "/dev/$disk" | sed -n 's/^ID_VENDOR_ID=//p'):$(udevadm info -q property -n "/dev/$disk" | sed -n 's/^ID_MODEL_ID=//p')"
      drv="$(lsusb -t | grep -oE 'Driver=(uas|usb-storage)' | sort -u | tr '\n' ' ' || true)"
      printf '   usb adapter: %s  (%s)\n' "$usbid" "$(lsusb | grep -i "$usbid" | sed 's/^.*ID [0-9a-f:]* //' || true)"
      printf '   driver: %s\n' "${drv:-unknown}"
      command -v sg_vpd >/dev/null || printf '   (sg3-utils not installed: TRIM facts unknown. Install it with: sudo apt-get install -y sg3-utils, then run --detect again)\n'
      if command -v sg_vpd >/dev/null; then
        lbpu="$(sg_vpd -p lbpv "/dev/$disk" 2>/dev/null | grep -iE 'lbpu' | grep -oE '[01]$|: *[01]' | grep -oE '[01]' | head -n 1 || true)"
        maxlba="$(sg_vpd -p bl "/dev/$disk" 2>/dev/null | sed -n 's/.*[Mm]aximum unmap LBA count: *//p' | head -n 1 || true)"
        bs="$(cat "/sys/block/$disk/queue/logical_block_size")"
        printf '   unmap supported (LBPU): %s\n   maximum unmap LBA count: %s, logical block size: %s\n' "${lbpu:-unknown}" "${maxlba:-unknown}" "$bs"
        if [[ "${maxlba:-}" =~ ^0x[0-9a-fA-F]+$|^[0-9]+$ ]]; then limit=$(( maxlba * bs )); printf '   adapter TRIM limit: %s bytes\n' "$limit"; fi
        printf '   kernel discard_max_bytes now: %s\n' "$(cat "/sys/block/$disk/queue/discard_max_bytes")"
      fi
      if [ -n "${KNOWN_USB[$usbid]:-}" ]; then
        printf '   KNOWN adapter (tested): STORAGE=usb-sata USB_ID=%s UAS_QUIRK=yes TRIM=rule TRIM_LIMIT=%s\n' "$usbid" "${KNOWN_USB[$usbid]}"
      else
        printf '   UNKNOWN adapter: suggested STORAGE=usb-sata USB_ID=%s UAS_QUIRK=no TRIM=none.\n' "$usbid"
        printf '   UAS quirk and TRIM only after checking with Claude (CONFIRMED_UNTESTED=yes); values above are what the adapter reports.\n'
      fi ;;
    *) printf '   boot disk %s not recognised: stop and ask for help\n' "$disk" ;;
  esac
  step "Network and radios"
  ip -br link | sed 's/^/   /'
  wifi="$(ip -br link | awk '$1 ~ /^wlan/' | wc -l)"; bt="$(ls /sys/class/bluetooth 2>/dev/null | wc -l)"
  printf '   wlan interfaces: %s, bluetooth adapters: %s\n' "$wifi" "$bt"
  printf '   default route: %s\n' "$(ip route show default | head -n 1)"
  printf '   active connections:\n'; nmcli -t -f NAME,DEVICE,TYPE con show --active | sed 's/^/     /'
  step "Serial console"
  getty="$(systemctl list-units --all --no-legend --plain 'serial-getty@*' | awk '{print $1}' | tr '\n' ' ')"
  printf '   serial getty units: %s\n' "${getty:-none}"
  step "Firmware and boot"
  printf '   cmdline: %s\n' "$(cat /boot/firmware/cmdline.txt)"
  printf '   memory cgroup: %s\n' "$(grep -qw memory /sys/fs/cgroup/cgroup.controllers && echo on || echo off)"
  printf '   bootloader:\n'; rpi-eeprom-update </dev/null 2>&1 | sed 's/^/     /' || true
  step "sudo and ssh"
  printf '   NOPASSWD rules: %s\n' "$(grep -rlE 'NOPASSWD' /etc/sudoers.d/ 2>/dev/null | tr '\n' ' ' || true)"
  printf '   sshd drop-ins: %s\n' "$(ls /etc/ssh/sshd_config.d/ | tr '\n' ' ')"
  printf '   rpi-connect installed: %s\n' "$(dpkg-query -W -f='${Package} ' rpi-connect rpi-connect-lite 2>/dev/null || echo none)"
  printf '\nNothing was changed. Fill ~/stacks/host/setup.conf with Claude, then: sudo bash ~/stacks/host/setup-base.sh --stage base --dry-run\n'
}

# ---------------------------------------------------------------- stage base
b_dns() {
  step "Host DNS (Quad9; the Pi must not depend on its own Pi-hole)"
  local type con dev
  type=802-3-ethernet; [ "${C[NET]}" = wifi ] && type=802-11-wireless
  con="$(nmcli -t -f NAME,TYPE con show --active | awk -F: -v t="$type" '$2==t{print $1; exit}')"
  [ -n "$con" ] || fail "no active $type connection found (nmcli con show --active)"
  dev="$(nmcli -g GENERAL.DEVICES con show "$con")"
  if [ "$(nmcli -g ipv4.dns con show "$con")" = "9.9.9.9,149.112.112.112" ] && [ "$(nmcli -g ipv4.ignore-auto-dns con show "$con")" = yes ]; then
    ok "connection '$con' ($dev) already uses Quad9 only"
  else
    printf '   connection "%s" (%s): set DNS 9.9.9.9 149.112.112.112, ignore DHCP DNS.\n   The SSH session may freeze for a few seconds.\n' "$con" "$dev"
    run nmcli con mod "$con" ipv4.dns "9.9.9.9 149.112.112.112" ipv4.ignore-auto-dns yes
    run nmcli con up "$con" >/dev/null
    dry || chg "NetworkManager '$con': DNS Quad9"
  fi
  dry || { grep -E '^nameserver' /etc/resolv.conf | sed 's/^/   /'; }
}

b_packages() {
  step "Updates and packages (takes a while)"
  run apt-get update -q
  run env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q
  run env DEBIAN_FRONTEND=noninteractive apt-get install -y -q git ufw unattended-upgrades smartmontools sg3-utils ca-certificates curl gnupg
  dry || chg "apt full-upgrade and packages"
  if [ "${C[STORAGE]}" = usb-sata ]; then
    if systemctl is-enabled smartmontools.service >/dev/null 2>&1; then
      printf '   smartd finds no disk behind USB-SATA adapters (DEVICESCAN): disabled; check SMART by hand\n'
      run systemctl disable --now smartmontools.service
      dry || chg "smartmontools.service disabled"
    else ok "smartmontools.service already disabled"; fi
  fi
}

b_unattended() {
  step "Automatic security updates (no automatic reboot)"
  put_file "$HOSTDIR/20auto-upgrades" /etc/apt/apt.conf.d/20auto-upgrades 0644
  if grep -rhs 'Automatic-Reboot "true"' /etc/apt/apt.conf.d/ >/dev/null; then warn "an apt config enables Automatic-Reboot"; else ok "no automatic reboot"; fi
}

b_services() {
  step "Unused services"
  local u units
  units="avahi-daemon.service avahi-daemon.socket"
  [ "${C[NET]}" = ethernet ] && units="$units wpa_supplicant.service"
  units="$units $(systemctl list-units --all --no-legend --plain 'serial-getty@*' | awk '{print $1}' | tr '\n' ' ')"
  for u in $units; do
    if [ "$(systemctl is-enabled "$u" 2>/dev/null || true)" = masked ]; then ok "$u masked"
    else run systemctl mask --now "$u" || true; dry || chg "$u masked"; fi
  done
  [ "${C[NET]}" = wifi ] && skip "wpa_supplicant stays on (NET=wifi)"
  local pk
  pk="$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' rpi-connect rpi-connect-lite 2>/dev/null | awk '$1 ~ /^ii/{print $2}' | tr '\n' ' ' || true)"
  if [ -n "${pk// /}" ]; then
    printf '   Raspberry Pi Connect is installed (%s). Purging; apt would remove:\n' "$pk"
    apt-get -s purge $pk | grep -E '^(Purg|Remv)' | sed 's/^/     /' || true
    run env DEBIAN_FRONTEND=noninteractive apt-get purge -y -q $pk
    dry || chg "purged $pk"
  else ok "Raspberry Pi Connect not installed"; fi
}

b_journal() {
  step "Journal: persistent, capped at 200M"
  local before=("${CHANGED[@]}")
  put_file "$HOSTDIR/journald-size.conf" /etc/systemd/journald.conf.d/size.conf 0644
  put_file "$HOSTDIR/persistent.conf" /etc/systemd/journald.conf.d/persistent.conf 0644
  if [ "${#CHANGED[@]}" -gt "${#before[@]}" ]; then run systemctl restart systemd-journald; fi
}

b_trim() {
  step "TRIM (${C[TRIM]})"
  local disk; disk="$(root_disk)"
  case "${C[TRIM]}" in
    rule)
      local vid="${C[USB_ID]%:*}" pid="${C[USB_ID]#*:}" lim="${C[TRIM_LIMIT]}"
      [[ "$disk" =~ ^sd[a-z]$ ]] || fail "TRIM=rule needs a USB disk (sdX), root disk is $disk"
      put_text /etc/udev/rules.d/10-ssd-trim.rules 0644 <<EOF
# Written by setup-base.sh from setup.conf (USB_ID ${C[USB_ID]}, TRIM_LIMIT $lim): enable UNMAP, then set
# the adapter's limit. One rule, fixed order: writing provisioning_mode resets discard_max_bytes to the
# kernel fallback, so the limit must be written after it.
ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd?", ATTRS{idVendor}=="$vid", ATTRS{idProduct}=="$pid", RUN+="/bin/sh -c 'for f in /sys/block/%k/device/scsi_disk/*/provisioning_mode; do echo unmap > \$\$f; done; echo $lim > /sys/block/%k/queue/discard_max_bytes'"
EOF
      put_text /etc/systemd/system/fstrim.service.d/10-discard-limit.conf 0644 <<EOF
# Written by setup-base.sh (TRIM=rule). Refuse to trim unless the adapter limit from 10-ssd-trim.rules
# is set. Check only, no repair: a wrong value must show up as a failed fstrim.service.
# Manual TRIM: sudo systemctl start fstrim.service (plain fstrim skips this check).
[Service]
ExecStartPre=/bin/sh -c 'test "\$\$(cat /sys/block/$disk/queue/discard_max_bytes)" = $lim'
EOF
      run udevadm control --reload
      run systemctl daemon-reload
      run systemctl enable fstrim.timer
      printf '   The limit is checked after the reboot (check-base.sh), not now: a udevadm trigger now would hide the boot order problem.\n' ;;
    native)
      run systemctl enable fstrim.timer; ok "fstrim.timer enabled (native TRIM)" ;;
    none)
      if systemctl is-enabled fstrim.timer >/dev/null 2>&1; then run systemctl disable fstrim.timer; dry || chg "fstrim.timer disabled (TRIM=none)"; fi
      skip "TRIM (TRIM=none)" ;;
  esac
}

b_ntp() {
  step "Time server"
  if [ -n "${C[NTP_SERVER]}" ]; then
    put_text /etc/systemd/timesyncd.conf.d/10-router.conf 0644 <<EOF
# Written by setup-base.sh from setup.conf (NTP_SERVER). Asked first; Debian's pool stays the fallback.
[Time]
NTP=${C[NTP_SERVER]}
EOF
    run systemctl restart systemd-timesyncd
  else skip "time server: Debian default (NTP_SERVER empty)"; fi
}

b_docker() {
  step "Docker from Docker's apt repository (key fingerprint checked)"
  . /etc/os-release
  local arch tmp fpr
  arch="$(dpkg --print-architecture)"
  if [ -e /etc/apt/sources.list.d/docker.list ]; then fail "/etc/apt/sources.list.d/docker.list exists (older install method): remove it with help first"; fi
  tmp="$(mktemp)"
  if dry; then printf '   [dry-run] would download https://download.docker.com/linux/debian/gpg and compare its fingerprint with %s\n' "$DOCKER_FPR"
  else
    curl -fsSL https://download.docker.com/linux/debian/gpg -o "$tmp"
    fpr="$(gpg --show-keys --with-colons "$tmp" 2>/dev/null | awk -F: '/^fpr:/{print $10; exit}')"
    [ "$fpr" = "$DOCKER_FPR" ] || { rm -f "$tmp"; fail "Docker key fingerprint is '$fpr', expected $DOCKER_FPR: stop and ask for help"; }
    ok "Docker key fingerprint $fpr matches"
    if cmp -s "$tmp" /etc/apt/keyrings/docker.asc; then ok "/etc/apt/keyrings/docker.asc unchanged"
    else install -o root -g root -m 0644 -D "$tmp" /etc/apt/keyrings/docker.asc; chg "/etc/apt/keyrings/docker.asc"; fi
  fi
  rm -f "$tmp"
  put_text /etc/apt/sources.list.d/docker.sources 0644 <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $VERSION_CODENAME
Components: stable
Architectures: $arch
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  if dpkg-query -W -f='${db:Status-Abbrev}' docker-ce 2>/dev/null | grep -q '^ii'; then ok "docker-ce installed"
  else
    run apt-get update -q
    run env DEBIAN_FRONTEND=noninteractive apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    dry || chg "Docker installed"
  fi
  local before=("${CHANGED[@]}")
  put_file "$HOSTDIR/docker-daemon.json" /etc/docker/daemon.json 0644
  if [ "${#CHANGED[@]}" -gt "${#before[@]}" ]; then
    [ -z "$(docker ps -aq 2>/dev/null)" ] || warn "containers already exist: log rotation applies only to containers created from now on"
    run systemctl restart docker
  fi
  if id -nG "$OWNER_EXPECTED" | grep -qw docker; then ok "$OWNER_EXPECTED in group docker"
  else run usermod -aG docker "$OWNER_EXPECTED"; dry || chg "$OWNER_EXPECTED added to group docker (active after the reboot)"; fi
  dry || docker version --format '   docker {{.Server.Version}}'
}

b_boot() {
  step "Boot settings (active after the reboot)"
  local f=/boot/firmware/cmdline.txt line new nl='' t
  line="$(cat "$f")"
  [ "$(tail -c 1 "$f" | od -An -c | tr -d ' ')" = '\n' ] && nl=yes
  [ "$(printf '%s' "$line" | grep -c '')" -le 1 ] || fail "$f has more than one line: fix by hand with help"
  new="$line"
  if [ "${C[UAS_QUIRK]}" = yes ]; then
    t="usb-storage.quirks=${C[USB_ID]}:u"
    if grep -qw -- "$t" <<<"$new"; then ok "UAS quirk present"
    elif grep -q 'usb-storage.quirks=' <<<"$new"; then fail "cmdline already has another usb-storage.quirks entry: fix by hand with help"
    else new="$t $new"; fi
  fi
  if grep -qw 'cgroup_enable=memory' <<<"$new"; then ok "memory cgroup entry present"; else new="$new cgroup_enable=memory"; fi
  if [ "$new" != "$line" ]; then
    printf '     old: %s\n     new: %s\n' "$line" "$new"
    if dry; then printf '   [dry-run] would write %s\n' "$f"
    else
      [ -e "$f.orig" ] || cp -p "$f" "$f.orig"
      if [ -n "$nl" ]; then printf '%s\n' "$new" > "$f"; else printf '%s' "$new" > "$f"; fi
      chg "$f (backup $f.orig)"
    fi
  fi
  local cfg=/boot/firmware/config.txt add=''
  [ "${C[NET]}" = ethernet ] && ! grep -qE '^dtoverlay=disable-wifi' "$cfg" && add="${add}dtoverlay=disable-wifi\n"
  [ "${C[BLUETOOTH]}" = off ] && ! grep -qE '^dtoverlay=disable-bt' "$cfg" && add="${add}dtoverlay=disable-bt\n"
  if [ -n "$add" ]; then
    printf '     append to %s:\n' "$cfg"; printf "[all]\n$add" | sed 's/^/     + /'
    if dry; then printf '   [dry-run] would append\n'
    else [ -e "$cfg.orig" ] || cp -p "$cfg" "$cfg.orig"; printf "\n[all]\n$add" >> "$cfg"; chg "$cfg (radios off)"; fi
  else ok "radio overlays as configured"; fi
  [ "${C[NET]}" = wifi ] && skip "Wi-Fi stays on (NET=wifi)"
  [ "${C[BLUETOOTH]}" = keep ] && skip "Bluetooth stays on (BLUETOOTH=keep)"
  return 0
}

b_eeprom() {
  step "Bootloader (check only, never flashes)"
  local out; out="$(rpi-eeprom-update </dev/null 2>&1 || true)"
  printf '%s\n' "$out" | sed 's/^/   /'
  if grep -q 'UPDATE AVAILABLE' <<<"$out"; then warn "bootloader update available: separate step after reading the release notes (Setup note 05)"; fi
}

b_pull() {
  step "Pull the pinned container images (a few minutes)"
  local img
  for img in $(sed -nE 's/^[[:space:]]*image:[[:space:]]*([^[:space:]]+).*/\1/p' "$STACKS/pihole/compose.yml" "$STACKS/homeassistant/compose.yml" "$STACKS/ha-mcp/compose.yml"); do
    if dry; then printf '   [dry-run] would pull %s\n' "$img"
    elif docker image inspect "$img" >/dev/null 2>&1; then ok "present: ${img%@*}"
    else printf '   pulling %s\n' "${img%@*}"; docker pull -q "$img" >/dev/null && chg "pulled ${img%@*}"; fi
  done
}

stage_base() {
  local s steps="dns packages unattended services journal trim ntp docker boot eeprom pull"
  if [ -n "$ONLY" ]; then
    grep -qw -- "$ONLY" <<<"$steps" || fail "--only: unknown step $ONLY (steps: $steps)"
    steps="$ONLY"
  fi
  for s in $steps; do "b_$s"; done
  [ -n "$ONLY" ] || mark_done base
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage sshd\n'
}

# ---------------------------------------------------------------- stage sshd
stage_sshd() {
  step "SSH: key-only login, hardening drop-in"
  local dst=/etc/ssh/sshd_config.d/10-hardening.conf bak=''
  if [ -f "$dst" ] && cmp -s "$HOSTDIR/10-hardening.conf" "$dst"; then ok "$dst unchanged"
  else
    [ -f "$dst" ] && bak="$(mktemp)" && cp -p "$dst" "$bak"
    put_file "$HOSTDIR/10-hardening.conf" "$dst" 0644
    if ! dry; then
      if ! sshd -t; then
        if [ -n "$bak" ]; then cp -p "$bak" "$dst"; else rm -f "$dst"; fi
        fail "sshd config test failed: previous state restored"
      fi
      systemctl reload ssh
    fi
  fi
  dry || sshd -T | grep -iE '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowusers|maxauthtries|x11forwarding|allowagentforwarding) ' | sed 's/^/   /'
  if ! confirm "Keep THIS session open. In a NEW PowerShell or Terminal window run:  ssh $HOST_ALIAS true   (no error = works)"; then
    if [ -n "$bak" ]; then cp -p "$bak" "$dst"; else rm -f "$dst"; fi
    systemctl reload ssh
    fail "login test failed: previous sshd config restored and reloaded"
  fi
  rm -f "${bak:-/nonexistent}"
  mark_done sshd
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage sudo\n'
}

# ---------------------------------------------------------------- stage sudo
stage_sudo() {
  step "sudo asks for the password, unlock only per terminal"
  id -nG "$OWNER_EXPECTED" | grep -qw sudo || fail "$OWNER_EXPECTED is not in group sudo: removing a NOPASSWD rule would lock out sudo"
  local rules f moved=''
  rules="$(grep -lE "^[[:space:]]*${OWNER_EXPECTED}[[:space:]].*NOPASSWD" /etc/sudoers.d/* 2>/dev/null || true)"
  if [ -z "$rules" ]; then ok "no NOPASSWD rule for $OWNER_EXPECTED (expected on current images)"
  else
    for f in $rules; do
      printf '   %s:\n' "$f"; sed 's/^/     /' "$f"
      [ "$(grep -cvE '^[[:space:]]*(#|$)' "$f")" -eq 1 ] || fail "$f contains more than the NOPASSWD rule: remove it by hand with help"
    done
    confirm "In a SECOND window open a root shell with:  sudo -s   and leave it open until this stage is done" || fail "stopped before changing sudo"
    if ! dry; then
      install -d -m 0700 "$BACKUP_DIR"
      for f in $rules; do mv "$f" "$BACKUP_DIR/$(basename "$f").$(date +%Y%m%d-%H%M%S)"; moved="$moved $f"; chg "removed $f (backup in $BACKUP_DIR)"; done
    fi
  fi
  put_file "$HOSTDIR/sudoers-90-timestamp-tty" /etc/sudoers.d/90-timestamp-tty 0440
  if ! dry && ! visudo -c >/dev/null; then
    rm -f /etc/sudoers.d/90-timestamp-tty
    fail "visudo -c failed: tty rule removed; restore the old rule from $BACKUP_DIR with help"
  fi
  if ! confirm "In a NEW PowerShell or Terminal window: ssh $HOST_ALIAS  then run:  sudo -k; sudo true   (it must ask for the password)"; then
    fail "sudo test failed. Use the root shell from the second window; the old rule is in $BACKUP_DIR"
  fi
  [ -z "$rules" ] || printf '   You can close the root shell in the second window now (exit).\n'
  mark_done sudo
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage ufw\n'
}

# ---------------------------------------------------------------- stage ufw
stage_ufw() {
  step "Firewall (UFW), LAN only"
  command -v ufw >/dev/null || fail "ufw missing: run --stage base first"
  grep -q '^IPV6=yes' /etc/default/ufw && ok "IPv6 filtered too (IPV6=yes)" || warn "IPV6 is not yes in /etc/default/ufw"
  run ufw default deny incoming >/dev/null
  run ufw default allow outgoing >/dev/null
  run ufw default deny routed >/dev/null
  run ufw logging off >/dev/null
  run ufw allow from "$LAN_CIDR" to any port 22 proto tcp comment 'SSH LAN'
  run ufw allow from "$LAN_CIDR" to any port 8123 proto tcp comment 'Home Assistant'
  run ufw allow from "$LAN_CIDR" to any port 53 comment 'Pi-hole DNS (Docker, informational)'
  run ufw allow from "$LAN_CIDR" to any port 8080 proto tcp comment 'Pi-hole UI (Docker, informational)'
  run ufw allow from "$LAN_CIDR" to any port 5353 proto udp comment 'mDNS for HA discovery'
  if ufw status | grep -q '^Status: active'; then ok "UFW already active"
  else
    systemctl is-active --quiet ufw-rollback.timer || run systemd-run --on-active=5min --unit=ufw-rollback /usr/sbin/ufw disable >/dev/null
    printf '   Safety net: UFW switches itself off again in 5 minutes unless the test below passes.\n'
    run ufw --force enable
    dry || chg "UFW enabled"
    if ! confirm "In a NEW PowerShell or Terminal window run:  ssh $HOST_ALIAS true   (no error = works)"; then
      ufw disable; systemctl stop ufw-rollback.timer 2>/dev/null || true
      fail "login test failed: UFW disabled again"
    fi
    run systemctl stop ufw-rollback.timer
    ok "rollback timer stopped"
  fi
  dry || ufw status verbose | sed 's/^/   /'
  mark_done ufw
  printf '\nNext: reboot (sudo reboot), then: sudo bash ~/stacks/host/check-base.sh\n'
}

# ---------------------------------------------------------------- main
trap 'summary' EXIT
case "$MODE" in
  detect) detect ;;
  stage)
    preflight; load_conf
    printf 'setup.conf: STORAGE=%s USB_ID=%s UAS_QUIRK=%s TRIM=%s TRIM_LIMIT=%s NET=%s BLUETOOTH=%s NTP_SERVER=%s\n' \
      "${C[STORAGE]}" "${C[USB_ID]:--}" "${C[UAS_QUIRK]}" "${C[TRIM]}" "${C[TRIM_LIMIT]:--}" "${C[NET]}" "${C[BLUETOOTH]}" "${C[NTP_SERVER]:--}"
    dry && printf 'DRY RUN: nothing will be changed.\n'
    case "$STAGE" in
      base) stage_base ;;
      sshd) stage_sshd ;;
      sudo) stage_sudo ;;
      ufw) stage_ufw ;;
      *) fail "--stage needs base, sshd, sudo or ufw" ;;
    esac ;;
  *) sed -n '2,16p' "$0"; trap - EXIT; exit 2 ;;
esac
