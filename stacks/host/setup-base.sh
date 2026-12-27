#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: the base system, stage by stage, only as setup.conf and the stage say (packages, services,
#     journal, TRIM, NTP, Docker from its apt repository, boot settings, sshd drop-in, sudo, UFW).
#   Never: flash the bootloader; run a downloaded script; touch a disk or partition; install Docker
#     without the key fingerprint check; apply sshd, sudo or UFW without the pause for a test from a
#     second window and the undo on fail; allow password SSH, root login or NOPASSWD sudo for the
#     admin user; open a port that is neither the kit's nor in LAN_PORTS; give an untested USB
#     adapter the UAS quirk or TRIM limit without CONFIRMED_UNTESTED=yes; in adopt, change a held
#     item without --accept or restart anything that runs.
# setup-base.sh: base setup of {{PI_HOST}} in stages. Every stage is idempotent (safe to run again),
# prints what it does and ends with a summary. Run inside an SSH session as {{PI_USER}}:
#
#   sudo bash ~/stacks/host/setup-base.sh --detect          read-only: hardware facts + suggested setup.conf
#   sudo bash ~/stacks/host/setup-base.sh --snapshot        adopt only: rollback point in host/pre-adopt (once)
#   sudo bash ~/stacks/host/setup-base.sh --stage base      DNS, packages, services, journal, TRIM, NTP,
#                                                           Docker, boot settings, bootloader check, image pulls
#   sudo bash ~/stacks/host/setup-base.sh --stage sshd      key-only SSH drop-in, pauses for a login test
#   sudo bash ~/stacks/host/setup-base.sh --stage sudo      sudo asks for the password (tty), pauses for a test
#   sudo bash ~/stacks/host/setup-base.sh --stage ufw       firewall with 5-minute auto-rollback, pauses for a test
#
# Options: --dry-run (show plan and diffs, change nothing), --only <step> (base stage: one step;
# steps: dns packages unattended services journal trim ntp docker boot eeprom pull),
# --accept <ID or file> (adopt only, repeatable: apply one held item now; dns-group=<code> for the DNS group).
# Needs ~/stacks/host/setup.conf (from setup.conf.example) for every stage except --detect.
# Never flashes the bootloader, never runs a downloaded script, never touches a disk.
set -euo pipefail
export LC_ALL=C

OWNER_EXPECTED="{{PI_USER}}"
LAN_CIDR="{{LAN_CIDR}}"
HOST_ALIAS="{{PI_HOST}}"
KIT_MODE="{{MODE}}"
MODULES=" {{MODULES}} "
PIHOLE_CONTAINER="{{PIHOLE_CONTAINER}}"
HA_CONTAINER="{{HA_CONTAINER}}"
MCP_SUBNET="{{MCP_SUBNET}}"
STACKS="/home/$OWNER_EXPECTED/stacks"
HOSTDIR="$STACKS/host"
CONF="$HOSTDIR/setup.conf"
STATE_DIR=/var/lib/home-lab-kit
BACKUP_DIR=/var/backups/home-lab-kit
DT=/sys/firmware/devicetree/base   # same as /proc/device-tree
# Docker's release key (Docker Release (CE deb) <docker@docker.com>, rsa4096, 2017-02-22).
# Same value as in Docker's former install docs and as seen with gpg --show-keys on 2026-12-12.
DOCKER_FPR=9DC858229FC7DD38854AE2D88D81803C0EBFCD88
# Adapters tested with this kit: USB ID -> TRIM limit in bytes
declare -A KNOWN_USB=( ["14b0:0206"]=2147450880 )

case "$KIT_MODE" in new|adopt) ;; *) echo "ERROR: MODE '$KIT_MODE' is not supported by this script" >&2; exit 1 ;; esac
ADOPT=no; [ "$KIT_MODE" = adopt ] && ADOPT=yes

ACTION=""; STAGE=""; ONLY=""; DRY=no; ACCEPT_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --detect) ACTION=detect ;;
    --snapshot) ACTION=snapshot ;;
    --stage) STAGE="${2:-}"; ACTION=stage; shift ;;
    --only) ONLY="${2:-}"; shift ;;
    --accept) [ -n "${2:-}" ] || { echo "--accept needs an ID or a file" >&2; exit 2; }; ACCEPT_ARGS+=("$2"); shift ;;
    --dry-run) DRY=yes ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

CHANGED=(); SKIPPED=(); WARNED=(); HELD=(); KEPT=(); ACCEPTED=()
CUR_STEP=""; STARTED=no; FAIL_MSG=no; DOCKER_WAS_UP=no
step() { CUR_STEP="$1"; printf '\n== %s\n' "$1"; }
ok()   { printf '   ok: %s\n' "$1"; }
chg()  { printf '   changed: %s\n' "$1"; CHANGED+=("$1"); }
skip() { printf '   skipped: %s\n' "$1"; SKIPPED+=("$1"); }
warn() { printf '   WARNING: %s\n' "$1"; WARNED+=("$1"); }
fail() { FAIL_MSG=yes; printf '\nERROR: %s\n' "$1" >&2; exit 1; }
dry()  { [ "$DRY" = yes ]; }
run()  { if dry; then { printf '   [dry-run] would run:'; printf ' %q' "$@"; printf '\n'; } >&2; else "$@"; fi; }
adopt() { [ "$ADOPT" = yes ]; }
in_list() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }
has_mod() { in_list "$1" "$MODULES"; }
in_group() { grep -qw -- "$2" <<<"$(id -nG "$1")"; }
pkg_ok() { [[ "$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null)" == ii* ]]; }

# A stage that stops early says so above its summary: without this, a summary after a failed
# command looks like a normal one (the first real adopt run: apt failed in docker.repo and the summary showed held: 0).
stage_failed() {
  local rc="$1" id rest=""
  printf '\n== STAGE FAILED at: %s (exit %s)\n' "${CUR_STEP:-before the first step}" "$rc"
  if [ "$FAIL_MSG" = yes ]; then printf '   Stage %s stopped with the ERROR above.\n' "$STAGE"
  else printf '   Stage %s stopped because a command failed: its output is right above this block.\n' "$STAGE"; fi
  printf '   Nothing after this step ran. Do not go on to the next stage: find the cause first, then run this stage again.\n'
  if adopt; then
    for id in "${!ACC[@]}"; do [ -n "${DECIDED[$id]:-}" ] || rest="$rest $id"; done
    if [ "${#ACCEPTED[@]}" -gt 0 ]; then printf '   accepted and started (the last one may be half done): %s\n' "${ACCEPTED[*]}"; fi
    if [ -n "$rest" ]; then printf '   accepted, NOT run:%s\n' "$(printf ' %s\n' $rest | sort | tr -d '\n')"; fi
  fi
  if [ "$DOCKER_WAS_UP" = yes ] && ! docker_up; then
    printf '   Docker ran before this stage and is NOT running now: every container on this Pi is down until that is repaired.\n'
  fi
  return 0
}

summary() {
  local rc="${1:-0}"
  if [ "$rc" -ne 0 ] && [ "$STARTED" = yes ]; then stage_failed "$rc" || true; fi
  printf '\n== Summary (%s%s)\n' "${STAGE:-${ACTION:-detect}}" "$(dry && echo ', dry run' || true)"
  printf '   changed: %s\n' "${#CHANGED[@]}"; for x in "${CHANGED[@]}"; do printf '     - %s\n' "$x"; done
  printf '   skipped: %s\n' "${#SKIPPED[@]}"; for x in "${SKIPPED[@]}"; do printf '     - %s\n' "$x"; done
  printf '   warnings: %s\n' "${#WARNED[@]}"; for x in "${WARNED[@]}"; do printf '     - %s\n' "$x"; done
  if adopt; then
    printf '   accepted: %s\n' "${#ACCEPTED[@]}"; for x in "${ACCEPTED[@]}"; do printf '     - %s\n' "$x"; done
    printf '   kept: %s\n' "${#KEPT[@]}"; for x in "${KEPT[@]}"; do printf '     - %s\n' "$x"; done
    printf '   held: %s\n' "${#HELD[@]}"; for x in "${HELD[@]}"; do printf '     - %s\n' "$x"; done
    [ "${#HELD[@]}" -eq 0 ] || printf '   Decide each held item: --accept <ID> on the next run, or KEEP=<ID> in setup.conf.\n'
  fi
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

# ---------------------------------------------------------------- held items (MODE=adopt)
# Every change that is not purely additive has an ID. In adopt it runs only with --accept <ID>;
# KEEP=<ID> in setup.conf records a no. In MODE=new everything runs, as before.
# Files are items too: their ID is the destination path (docker.daemonjson = /etc/docker/daemon.json).
IDS_BASE="dns.host apt.upgrade svc.smartd svc.avahi svc.wpa svc.serial remote.rpi-connect remote.rpi-connect-lite trim.timer docker.repo docker.daemonjson boot.cmdline boot.radios"
FILES_BASE="/etc/apt/apt.conf.d/20auto-upgrades /etc/systemd/journald.conf.d/size.conf /etc/systemd/journald.conf.d/persistent.conf /etc/udev/rules.d/10-ssd-trim.rules /etc/systemd/system/fstrim.service.d/10-discard-limit.conf /etc/systemd/timesyncd.conf.d/10-router.conf /etc/apt/keyrings/docker.asc /etc/apt/sources.list.d/docker.sources"
IDS_SSHD="ssh.password ssh.rootlogin ssh.allowusers ssh.hardening"
IDS_SUDO="sudo.nopasswd.owner"
FILES_SUDO="/etc/sudoers.d/90-timestamp-tty"
IDS_KEEP_ONLY="fw.nft fw.iptables-persistent fw.netfilter-persistent fw.firewalld"
DNS_IDS="dns.host apt.upgrade svc.avahi docker.repo docker.daemonjson"
canon() { case "$1" in /etc/docker/daemon.json) echo docker.daemonjson ;; *) echo "$1" ;; esac; }
stage_of() {
  if in_list "$1" "$IDS_BASE $FILES_BASE"; then echo base
  elif in_list "$1" "$IDS_SSHD"; then echo sshd
  elif in_list "$1" "$IDS_SUDO $FILES_SUDO"; then echo sudo
  elif in_list "$1" "$IDS_KEEP_ONLY"; then echo ufw
  elif [[ "$1" =~ ^fw\.rule\.[0-9a-f]{6}$ ]]; then echo ufw   # an existing UFW rule wider than the home network
  fi
}
ids_of() { case "$1" in base) echo "$IDS_BASE, or a file path" ;; sshd) echo "$IDS_SSHD" ;; sudo) echo "$IDS_SUDO $FILES_SUDO" ;; ufw) echo "fw.rule.<code> as the stage prints it" ;; *) echo "none" ;; esac; }
declare -A ACC=() KEEPS=() DECIDED=() DNSI=()
DNSA=""; DNS_GROUP_CODE=""; DNS_GROUP_ACCEPTED=no; APT_UPDATED=no

# gate <id> <what it does>: 0 = go ahead, 1 = leave it. Always 0 in MODE=new.
gate() {
  local id; id="$(canon "$1")"
  adopt || return 0
  if [ -n "${DECIDED[$id]:-}" ]; then return "${DECIDED[$id]}"; fi
  if [ -n "${KEEPS[$id]:-}" ]; then
    printf '   kept: %s (KEEP in setup.conf)\n' "$id"; KEPT+=("$id"); DECIDED[$id]=1; return 1
  fi
  if [ -n "${ACC[$id]:-}" ]; then
    printf '   accepted: %s\n' "$id"; ACCEPTED+=("$id"); DECIDED[$id]=0
    dry || { install -d -m 0755 "$STATE_DIR"; printf 'accept %s %s\n' "$id" "$(date -Is)" >> "$STATE_DIR/state"; }
    return 0
  fi
  if [ -n "${DNSI[$id]:-}" ]; then
    printf '   HELD %s: %s\n     part of the DNS group: --accept dns-group=%s (or KEEP=%s)\n' "$id" "$2" "$DNS_GROUP_CODE" "$id"
  else
    printf '   HELD %s: %s\n     decide: --accept %s  or  KEEP=%s in setup.conf\n' "$id" "$2" "$id" "$id"
  fi
  HELD+=("$id: $2"); DECIDED[$id]=1; return 1
}

# put_file <source> <destination> <mode> [force-gate]: install if different, show the diff, keep a backup.
# In adopt a missing file is added on its own; a different one is replaced only after gate.
# force-gate=yes gates even a missing file (daemon.json when containers exist: it restarts Docker).
put_file() {
  local src="$1" dst="$2" mode="$3" force="${4:-no}"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then ok "$dst unchanged"; return 0; fi
  if [ -f "$dst" ]; then diff -u "$dst" "$src" | sed 's/^/     /' || true
  else printf '     new file %s:\n' "$dst"; sed 's/^/     + /' "$src"; fi
  if adopt && { [ -f "$dst" ] || [ "$force" = yes ]; }; then
    gate "$dst" "$([ -f "$dst" ] && echo "replace $dst with the kit's version (diff above)" || echo "add $dst (shown above)")" || return 0
  fi
  if dry; then printf '   [dry-run] would write %s\n' "$dst"; return 0; fi
  if [ -f "$dst" ]; then install -d -m 0700 "$BACKUP_DIR"; cp -p "$dst" "$BACKUP_DIR/$(basename "$dst").$(date +%Y%m%d-%H%M%S)"; fi
  install -o root -g root -m "$mode" -D "$src" "$dst"
  chg "$dst"
}
# put_text <destination> <mode>: content on stdin
put_text() { local t; t="$(mktemp)"; cat > "$t"; put_file "$t" "$1" "$2"; rm -f "$t"; }

mark_done() { dry && return 0; install -d -m 0755 "$STATE_DIR"; printf '%s %s\n' "$1" "$(date -Is)" >> "$STATE_DIR/state"; }
# finish_stage <stage>: done only when nothing is held
finish_stage() {
  if adopt && [ "${#HELD[@]}" -gt 0 ]; then mark_done "$1-partial"; printf '\n%s stage: %s item(s) held, see the summary.\n' "$1" "${#HELD[@]}"
  else mark_done "$1"; fi
}

# Templates: in MODE=new from ~/stacks/host; in adopt from the git tag kit-templates (set by --snapshot),
# because save.sh copies live files over host/ and a later --accept would compare a file with itself.
TPL_DIR=""
owner_git() { runuser -u "$OWNER_EXPECTED" -- env HOME="/home/$OWNER_EXPECTED" git --no-optional-locks -C "$STACKS" "$@"; }
has_snapshot() { owner_git rev-parse -q --verify refs/tags/pre-adopt >/dev/null 2>&1 && owner_git rev-parse -q --verify refs/tags/kit-templates >/dev/null 2>&1; }
tpl() {  # tpl <name in host/> -> path of the kit's version
  if ! adopt || [ -z "$TPL_DIR" ]; then printf '%s' "$HOSTDIR/$1"; return 0; fi
  [ -f "$TPL_DIR/$1" ] || owner_git show "kit-templates:host/$1" > "$TPL_DIR/$1" || fail "cannot read host/$1 from the tag kit-templates"
  printf '%s' "$TPL_DIR/$1"
}
adopt_templates() {
  adopt || return 0
  [ -z "$TPL_DIR" ] || return 0
  if has_snapshot; then
    TPL_DIR="$(mktemp -d)"; chmod 0755 "$TPL_DIR"
    printf 'Kit templates from the git tag kit-templates (commit %s).\n' "$(owner_git rev-parse --short kit-templates)"
  elif dry; then
    printf 'No snapshot yet: the dry run reads the templates from %s.\n' "$HOSTDIR"
  else
    fail "no rollback point yet: run sudo bash ~/stacks/host/setup-base.sh --snapshot first"
  fi
}

# Read setup.conf as data (never sourced: no code runs from it)
declare -A C=()
LAN_OPEN=""; LAN_CLOSED=""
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
  C[KEEP]="${C[KEEP]:-}"; C[LAN_PORTS]="${C[LAN_PORTS]:-}"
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
  # Adopt only: KEEP and LAN_PORTS
  if ! adopt; then
    [ -z "${C[KEEP]}" ] || fail "setup.conf: KEEP is for MODE=adopt only (leave it empty)"
    [ -z "${C[LAN_PORTS]}" ] || fail "setup.conf: LAN_PORTS is for MODE=adopt only (leave it empty)"
    return 0
  fi
  local t id p n
  for t in ${C[KEEP]}; do
    id="$(canon "$t")"
    [ -n "$(stage_of "$id")" ] || fail "setup.conf: KEEP=$t is not a known item (IDs: $IDS_BASE $IDS_SSHD $IDS_SUDO $IDS_KEEP_ONLY, fw.rule.<code> or a file path from setup-base's output)"
    KEEPS[$id]=1
  done
  for t in ${C[LAN_PORTS]}; do
    [[ "$t" =~ ^(closed:)?([0-9]{1,5})/(tcp|udp)$ ]] || fail "setup.conf: LAN_PORTS entry '$t' must look like 1883/tcp or closed:5000/tcp"
    n="${BASH_REMATCH[2]}"; p="$n/${BASH_REMATCH[3]}"
    [ "$n" -ge 1 ] && [ "$n" -le 65535 ] || fail "setup.conf: LAN_PORTS port $n is out of range"
    if in_list "$p" "$LAN_OPEN $LAN_CLOSED"; then fail "setup.conf: LAN_PORTS lists $p more than once"; fi
    if [ -n "${BASH_REMATCH[1]}" ]; then LAN_CLOSED="$LAN_CLOSED $p"; else LAN_OPEN="$LAN_OPEN $p"; fi
  done
}

# --accept: checked before anything changes
check_accepts() {
  local a id s
  [ "${#ACCEPT_ARGS[@]}" -eq 0 ] && return 0
  adopt || fail "--accept is for MODE=adopt only"
  for a in "${ACCEPT_ARGS[@]}"; do
    if [[ "$a" == dns-group=* ]]; then
      [ "$STAGE" = base ] || fail "--accept $a belongs to stage base"
      [[ "${a#dns-group=}" =~ ^[0-9a-f]{6}$ ]] || fail "--accept $a: the code has six characters, as printed under DNS group"
      continue
    fi
    id="$(canon "$a")"; s="$(stage_of "$id")"
    [ -n "$s" ] || fail "--accept $a: unknown item (stage $STAGE: $(ids_of "$STAGE"))"
    if in_list "$id" "$IDS_KEEP_ONLY"; then fail "--accept $a: a second firewall can only be kept knowingly (KEEP=$id) or removed by hand"; fi
    [ "$s" = "$STAGE" ] || fail "--accept $a belongs to stage $s, not $STAGE"
    [ -z "${KEEPS[$id]:-}" ] || fail "--accept $a: $id is in KEEP in setup.conf; remove it from KEEP first"
    if in_list "$id" "$DNS_IDS"; then DNSA="$DNSA $id"; fi
    ACC[$id]=1
  done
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
# Boards with a bootloader EEPROM: Pi 4, 400, CM4 (BCM2711) and Pi 5, 500, CM5 (BCM2712)
has_eeprom() { [ -r "$DT/compatible" ] && grep -qxE 'brcm,bcm271[12]' <<<"$(tr '\0' '\n' < "$DT/compatible")"; }
default_dev() { ip route show default 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit } }'; }
# usb_intf <sysfs device dir of the disk>: the USB interface directory above the disk (name like 2-1:1.0), or nothing
usb_intf() {
  local d="$1"
  while [ -n "$d" ] && [ "$d" != / ]; do
    case "${d##*/}" in [0-9]*-[0-9.]*:[0-9]*.[0-9]*) printf '%s' "$d"; return 0 ;; esac
    d="${d%/*}"
  done
}
# usb_ids <sysfs device dir of the disk> <disk>: "vvvv:pppp" of the USB device the disk hangs on, or nothing.
# sysfs first (the USB device directly above the disk's interface, never further up); then udev:
# ID_USB_VENDOR_ID/ID_USB_MODEL_ID (systemd 252 and later, trixie), then the older ID_VENDOR_ID/ID_MODEL_ID.
usb_ids() {
  local i v="" p="" props
  i="$(usb_intf "$1")"
  if [ -n "$i" ] && [ -r "${i%/*}/idVendor" ] && [ -r "${i%/*}/idProduct" ]; then v="$(cat "${i%/*}/idVendor")"; p="$(cat "${i%/*}/idProduct")"; fi
  if ! [[ "$v:$p" =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then
    props="$(udevadm info -q property -n "/dev/$2" 2>/dev/null)"
    v="$(sed -n 's/^ID_USB_VENDOR_ID=//p' <<<"$props")"; p="$(sed -n 's/^ID_USB_MODEL_ID=//p' <<<"$props")"
    [[ "$v:$p" =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]] || { v="$(sed -n 's/^ID_VENDOR_ID=//p' <<<"$props")"; p="$(sed -n 's/^ID_MODEL_ID=//p' <<<"$props")"; }
  fi
  if [[ "$v:$p" =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then printf '%s:%s' "$v" "$p"; fi
}
# usb_driver <sysfs device dir of the disk>: driver of the disk's USB interface (uas or usb-storage), or nothing
usb_driver() {
  local i; i="$(usb_intf "$1")"
  if [ -n "$i" ] && [ -e "$i/driver" ]; then basename "$(readlink -f "$i/driver")"; fi
}
docker_up() { systemctl is-active --quiet docker.service 2>/dev/null; }
ctr_running() { docker_up && [ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" = true ]; }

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
      usbid="$(usb_ids "$(readlink -f "/sys/block/$disk/device")" "$disk")"
      drv="$(usb_driver "$(readlink -f "/sys/block/$disk/device")")"
      if [ -n "$usbid" ]; then
        printf '   usb adapter: %s  (%s)\n' "$usbid" "$(lsusb -d "$usbid" 2>/dev/null | head -n 1 | sed 's/^.*ID [0-9a-f:]* //')"
      else printf '   usb adapter: unknown (no USB ID found in sysfs or udev)\n'; fi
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
      if [ -z "$usbid" ]; then
        printf '   USB ID not found: stop and ask for help (no STORAGE suggestion without it)\n'
      elif [ -n "${KNOWN_USB[$usbid]:-}" ]; then
        printf '   KNOWN adapter (tested): STORAGE=usb-sata USB_ID=%s UAS_QUIRK=yes TRIM=rule TRIM_LIMIT=%s\n' "$usbid" "${KNOWN_USB[$usbid]}"
      else
        printf '   UNKNOWN adapter: suggested STORAGE=usb-sata USB_ID=%s UAS_QUIRK=no TRIM=none.\n' "$usbid"
        printf '   UAS quirk and TRIM only after checking with Claude (CONFIRMED_UNTESTED=yes); values above are what the adapter reports.\n'
      fi ;;
    *) printf '   boot disk %s not recognised: stop and ask for help\n' "$disk" ;;
  esac
  step "Network and radios"
  ip -br link | sed 's/^/   /'
  wifi="$(ip -br link | awk '$1 ~ /^wlan/' | wc -l)"; bt="$(find /sys/class/bluetooth -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)"
  printf '   wlan interfaces: %s, bluetooth adapters: %s\n' "$wifi" "$bt"
  printf '   default route: %s\n' "$(ip route show default | head -n 1)"
  printf '   active connections:\n'; nmcli -t -f NAME,DEVICE,TYPE con show --active | sed 's/^/     /'
  step "Serial console"
  getty="$(systemctl list-units --all --no-legend --plain 'serial-getty@*' | awk '{print $1}' | tr '\n' ' ')"
  printf '   serial getty units: %s\n' "${getty:-none}"
  step "Firmware and boot"
  printf '   cmdline: %s\n' "$(cat /boot/firmware/cmdline.txt)"
  printf '   memory cgroup: %s\n' "$(grep -qw memory /sys/fs/cgroup/cgroup.controllers && echo on || echo off)"
  if has_eeprom; then printf '   bootloader:\n'; rpi-eeprom-update </dev/null 2>&1 | sed 's/^/     /' || true
  else printf '   bootloader: no bootloader EEPROM on this board (Pi 3 and older): nothing to check\n'; fi
  step "sudo and ssh"
  printf '   NOPASSWD rules: %s\n' "$(grep -rlE 'NOPASSWD' /etc/sudoers.d/ 2>/dev/null | tr '\n' ' ' || true)"
  printf '   sshd drop-ins: %s\n' "$(find /etc/ssh/sshd_config.d/ -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort | tr '\n' ' ')"
  printf '   rpi-connect installed: %s\n' "$(dpkg-query -W -f='${Package} ' rpi-connect rpi-connect-lite 2>/dev/null || echo none)"
  printf '\nNothing was changed. Fill ~/stacks/host/setup.conf with Claude, then: sudo bash ~/stacks/host/setup-base.sh --stage base --dry-run\n'
}

# ---------------------------------------------------------------- snapshot (adopt, once)
snapshot() {
  adopt || fail "--snapshot is for MODE=adopt only"
  preflight; load_conf
  local P="$HOSTDIR/pre-adopt" f n u
  [ ! -e "$P" ] || fail "$P exists: the rollback point is taken once and never overwritten"
  [ ! -e "$STACKS/.git" ] || fail "$STACKS is already a git repository (an earlier kit setup?): handled with Claude (Setup/04A), not by --snapshot"
  command -v git >/dev/null || fail "git is not installed: sudo apt-get install -y git, then run --snapshot again"
  step "Rollback point: live state into host/pre-adopt, kit files tagged kit-templates"
  # Never copied: NetworkManager connection files (Wi-Fi keys), shadow, authorized_keys, fstab (mount
  # options can hold credentials), pihole.toml, *.env, secrets.yaml
  local FILES="/etc/ssh/sshd_config /etc/ssh/sshd_config.d/* /etc/sudoers.d/* /etc/default/ufw /etc/ufw/user.rules /etc/ufw/user6.rules /etc/ufw/before.rules /etc/ufw/after.rules /etc/docker/daemon.json /etc/apt/sources.list.d/*[Dd]ocker* /etc/apt/apt.conf.d/20auto-upgrades /etc/systemd/journald.conf.d/* /etc/systemd/timesyncd.conf.d/* /boot/firmware/cmdline.txt /boot/firmware/config.txt /etc/udev/rules.d/10-ssd-trim.rules /etc/systemd/system/fstrim.service.d/*"
  if dry; then
    printf '   [dry-run] would copy (if present): %s\n' "$FILES"
    printf '   [dry-run] would write units.txt packages.txt groups.txt sshd-T.txt ufw.txt ports.txt nm-dns.txt docker.txt README.txt\n'
    printf '   [dry-run] would run as %s in %s: git init, commit the kit files, tag kit-templates, commit pre-adopt and setup.conf, tag pre-adopt\n' "$OWNER_EXPECTED" "$STACKS"
    return 0
  fi
  install -d -m 0755 "$P/files"
  n=0
  # shellcheck disable=SC2086  # the globs in FILES are meant to expand
  for f in $FILES; do
    [ -f "$f" ] || continue
    cp "$f" "$P/files/$(printf '%s' "${f#/}" | tr '/' '_')"; n=$((n + 1))
  done
  {
    for u in avahi-daemon.service avahi-daemon.socket wpa_supplicant.service smartmontools.service fstrim.timer docker.service ssh.service ufw.service \
             $(systemctl list-units --all --no-legend --plain 'serial-getty@*' | awk '{print $1}'); do
      printf '%s enabled=%s active=%s\n' "$u" "$(systemctl is-enabled "$u" 2>/dev/null || true)" "$(systemctl is-active "$u" 2>/dev/null || true)"
    done
  } > "$P/units.txt"
  dpkg-query -W -f='${Package} ${Version}\n' > "$P/packages.txt" 2>/dev/null || true
  id -nG "$OWNER_EXPECTED" > "$P/groups.txt"
  sshd -T > "$P/sshd-T.txt" 2>/dev/null || true
  { if command -v ufw >/dev/null; then ufw status verbose; ufw show added; else echo "ufw not installed"; fi; } > "$P/ufw.txt" 2>&1 || true
  ss -H -lntu > "$P/ports.txt" 2>/dev/null || true
  { nmcli -t -f UUID,TYPE,DEVICE con show --active 2>/dev/null | while IFS=: read -r u _ _; do
      [ -n "$u" ] && printf '%s %s\n' "$u" "$(nmcli -g ipv4.method,ipv4.dns,ipv4.ignore-auto-dns con show "$u" 2>/dev/null | tr '\n' ' ')"
    done; } > "$P/nm-dns.txt" || true
  if docker_up; then docker ps -a --format '{{.Names}} {{.Image}} {{.Status}}' > "$P/docker.txt" 2>/dev/null || true
  else echo "docker not running or not installed" > "$P/docker.txt"; fi
  cat > "$P/README.txt" <<EOF
Rollback point taken by setup-base.sh --snapshot on $(date -Is), before the first adopt stage.
files/  copies of the live files the stages can change (path with / replaced by _)
*.txt   unit states, packages, groups of $OWNER_EXPECTED, sshd -T, ufw rules, ports, NetworkManager DNS
        settings per connection UUID, containers. No Wi-Fi keys, no password hashes, no keys, no secrets.
Restore by hand with Claude (Setup/04A): copy a file back to its path, or undo a unit change.
setup-base.sh keeps its own backup of every file it replaces in $BACKUP_DIR.
EOF
  chown -R "$OWNER_EXPECTED:" "$P"
  chmod -R u=rwX,go=rX "$P"
  printf '   %s files and 9 state files in %s\n' "$n" "$P"
  owner_git init -q -b main
  owner_git config user.name >/dev/null 2>&1 || owner_git config user.name "$OWNER_EXPECTED"
  owner_git config user.email >/dev/null 2>&1 || owner_git config user.email "$OWNER_EXPECTED@$HOST_ALIAS.local"
  owner_git add -A -- . ':(exclude)host/setup.conf' ':(exclude)host/pre-adopt'
  owner_git commit -q -m "Kit templates (adopt)"
  owner_git tag kit-templates
  owner_git add -- host/setup.conf host/pre-adopt
  owner_git commit -q -m "Pre-adopt snapshot of the live system"
  owner_git tag pre-adopt
  chg "snapshot: kit-templates $(owner_git rev-parse --short kit-templates), pre-adopt $(owner_git rev-parse --short pre-adopt)"
  mark_done snapshot
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage base --dry-run\n'
}

# ---------------------------------------------------------------- DNS group (adopt, base stage)
# Items that can interrupt the home's DNS are decided together: --accept dns-group=<code>.
# The code is a hash of the item list, so a yes only applies to exactly what was shown.
dns_group() {
  adopt || return 0
  local pih=no lines con t dj id want bad=""
  ctr_running "$PIHOLE_CONTAINER" && pih=yes
  t=802-3-ethernet; [ "${C[NET]}" = wifi ] && t=802-11-wireless
  con="$(nmcli -t -f NAME,TYPE con show --active | awk -F: -v t="$t" '$2==t{print $1; exit}')"
  if [ -n "$con" ] && ! { [ "$(nmcli -g ipv4.dns con show "$con")" = "9.9.9.9,149.112.112.112" ] && [ "$(nmcli -g ipv4.ignore-auto-dns con show "$con")" = yes ]; }; then
    DNSI[dns.host]="host resolver to Quad9: the connection restarts, about 5-10 s without network"
  fi
  for t in avahi-daemon.service avahi-daemon.socket; do
    [ "$(systemctl is-enabled "$t" 2>/dev/null || true)" = masked ] || DNSI[svc.avahi]="mask avahi: no DNS downtime; .local names of this Pi stop resolving"
  done
  if [ "$pih" = yes ]; then
    # A full-upgrade restarts Docker when it upgrades Docker packages: fresh package lists first
    if dry; then printf 'Dry run: package lists not refreshed, the upgrade list may be older than on the real run.\n'
    else apt-get update -q >/dev/null; APT_UPDATED=yes; fi
    t="$(apt-get -s full-upgrade 2>/dev/null | awk '/^Inst /{print $2}' | grep -xE 'docker-ce|docker-ce-cli|containerd\.io|docker\.io|containerd|runc|docker-compose-plugin|docker-buildx-plugin' | tr '\n' ' ' || true)"
    [ -z "$t" ] || DNSI[apt.upgrade]="full-upgrade upgrades ${t% }: Docker restarts, all containers restart, Pi-hole down about 30-90 s (estimate)"
    if pkg_ok docker.io; then
      DNSI[docker.repo]="replace Debian's docker.io with Docker's docker-ce: all containers restart, Pi-hole down about 1-3 min (estimate)"
    fi
    dj="$(tpl docker-daemon.json)"
    if ! { [ -f /etc/docker/daemon.json ] && cmp -s "$dj" /etc/docker/daemon.json; }; then
      DNSI[docker.daemonjson]="Docker restart for daemon.json: all containers restart, Pi-hole down about 30-90 s (estimate)"
    fi
  fi
  for id in "${!DNSI[@]}"; do [ -z "${KEEPS[$id]:-}" ] || unset "DNSI[$id]"; done
  for id in $DNSA; do [ -z "${DNSI[$id]:-}" ] || bad="$bad $id"; done
  [ -z "$bad" ] || fail "--accept$bad: part of the DNS group, decided together with --accept dns-group=<code> (or KEEP= for the ones to leave)"
  if [ "${#DNSI[@]}" -eq 0 ]; then
    for want in "${ACCEPT_ARGS[@]}"; do [[ "$want" != dns-group=* ]] || fail "--accept $want: no DNS group is pending"; done
    return 0
  fi
  lines="$(printf '%s\n' "${!DNSI[@]}" | sort)"
  DNS_GROUP_CODE="$(printf '%s' "$lines" | sha256sum | cut -c1-6)"
  step "DNS group (a Pi-hole container runs on this Pi: $pih)"
  for id in $lines; do printf '   %-18s %s\n' "$id" "${DNSI[$id]}"; done
  if [ "$pih" = no ]; then
    printf '   No Pi-hole container on this Pi: no DNS downtime for the household.\n'
  elif [ -n "${DNSI[apt.upgrade]:-}${DNSI[docker.repo]:-}${DNSI[docker.daemonjson]:-}" ]; then
    printf '   Total: about 1-2 minutes without DNS for the household (estimate). Fallback: run it at a quiet time;\n'
    printf '   if Pi-hole stays down, follow the note "If the internet doesn'"'"'t work". The reboot after the ufw stage is a similar gap.\n'
  else
    printf '   Total: a few seconds without network for this Pi (estimate). The reboot after the ufw stage is a longer gap.\n'
  fi
  for want in "${ACCEPT_ARGS[@]}"; do
    [[ "$want" == dns-group=* ]] || continue
    [ "${want#dns-group=}" = "$DNS_GROUP_CODE" ] || fail "--accept $want: the DNS group is now $DNS_GROUP_CODE (its items changed since it was shown): read the list above and decide again"
    DNS_GROUP_ACCEPTED=yes
    for id in $lines; do ACC[$id]=1; done
    printf '   accepted: the whole group (%s)\n' "$DNS_GROUP_CODE"
  done
  [ "$DNS_GROUP_ACCEPTED" = yes ] || printf '   Decide together: --accept dns-group=%s, or put single IDs in KEEP (the code then changes).\n' "$DNS_GROUP_CODE"
}
dns_group_check() {  # after the stage: is Pi-hole back?
  [ "$DNS_GROUP_ACCEPTED" = yes ] || return 0
  dry && return 0
  docker_up || return 0
  docker inspect "$PIHOLE_CONTAINER" >/dev/null 2>&1 || return 0
  step "Pi-hole after the DNS group"
  local i h=""
  for i in $(seq 1 24); do
    h="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$PIHOLE_CONTAINER" 2>/dev/null || echo missing)"
    case "$h" in
      healthy) ok "$PIHOLE_CONTAINER healthy"; return 0 ;;
      none) if [ "$(docker inspect -f '{{.State.Running}}' "$PIHOLE_CONTAINER" 2>/dev/null)" = true ]; then warn "$PIHOLE_CONTAINER runs but has no healthcheck: check DNS by hand"; return 0; fi ;;
    esac
    [ "$i" -eq 24 ] || sleep 5
  done
  warn "$PIHOLE_CONTAINER is not healthy after 120 s (status $h): household DNS may be down, follow \"If the internet doesn't work\""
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
    gate dns.host "host resolver of '$con' to Quad9" || return 0
    run nmcli con mod "$con" ipv4.dns "9.9.9.9 149.112.112.112" ipv4.ignore-auto-dns yes
    run nmcli con up "$con" >/dev/null
    dry || chg "NetworkManager '$con': DNS Quad9"
  fi
  dry || { grep -E '^nameserver' /etc/resolv.conf | sed 's/^/   /'; }
}

INSTALLED_NOW=""
b_packages() {
  step "Updates and packages (takes a while)"
  local pkgs="git ufw unattended-upgrades smartmontools sg3-utils ca-certificates curl gnupg" p missing="" up
  if ! adopt; then
    run apt-get update -q
    run env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q
    # shellcheck disable=SC2086  # one argument per package
    run env DEBIAN_FRONTEND=noninteractive apt-get install -y -q $pkgs
    dry || chg "apt full-upgrade and packages"
  else
    [ "$APT_UPDATED" = yes ] || run apt-get update -q
    for p in $pkgs; do pkg_ok "$p" || missing="$missing $p"; done
    if [ -n "$missing" ]; then
      # shellcheck disable=SC2086
      run env DEBIAN_FRONTEND=noninteractive apt-get install -y -q $missing
      dry || chg "installed:$missing"
      INSTALLED_NOW="$missing"
    else ok "kit packages installed"; fi
    up="$(apt-get -s full-upgrade 2>/dev/null | awk '/^Inst /{print $2}' | tr '\n' ' ')"
    if [ -n "$up" ]; then
      printf '   upgradable: %s\n' "$up"
      if gate apt.upgrade "apt full-upgrade ($(wc -w <<<"$up") packages)"; then
        run env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y -q
        dry || chg "apt full-upgrade"
      fi
    else ok "nothing to upgrade"; fi
  fi
  if [ "${C[STORAGE]}" = usb-sata ] || [ "${C[STORAGE]}" = sd ]; then
    if systemctl is-enabled smartmontools.service >/dev/null 2>&1; then
      if [ "${C[STORAGE]}" = sd ]; then
        printf '   smartd has no disk to watch on an SD card (no SMART; it fails at every boot): disabled\n'
      else
        printf '   smartd finds no disk behind USB-SATA adapters (DEVICESCAN): disabled; check SMART by hand\n'
      fi
      if in_list smartmontools "$INSTALLED_NOW" || gate svc.smartd "disable smartmontools.service"; then
        run systemctl disable --now smartmontools.service
        dry || chg "smartmontools.service disabled"
      fi
    else ok "smartmontools.service already disabled"; fi
  fi
}

b_unattended() {
  step "Automatic security updates (no automatic reboot)"
  put_file "$(tpl 20auto-upgrades)" /etc/apt/apt.conf.d/20auto-upgrades 0644
  if grep -rhs 'Automatic-Reboot "true"' /etc/apt/apt.conf.d/ >/dev/null; then warn "an apt config enables Automatic-Reboot"; else ok "no automatic reboot"; fi
}

b_services() {
  step "Unused services"
  local u units id
  units="avahi-daemon.service avahi-daemon.socket"
  [ "${C[NET]}" = ethernet ] && units="$units wpa_supplicant.service"
  units="$units $(systemctl list-units --all --no-legend --plain 'serial-getty@*' | awk '{print $1}' | tr '\n' ' ')"
  local st
  for u in $units; do
    st="$(systemctl is-enabled "$u" 2>/dev/null || true)"
    if [ "$st" = masked ]; then ok "$u masked"
    elif [ "$u" = wpa_supplicant.service ] && { [ -z "$st" ] || [ "$st" = not-found ]; }; then ok "$u not installed"
    else
      case "$u" in avahi-*) id=svc.avahi ;; wpa_*) id=svc.wpa ;; *) id=svc.serial ;; esac
      if adopt && [ "$id" = svc.wpa ] && [[ "$(default_dev)" == wlan* ]]; then
        warn "wpa_supplicant stays: the Pi reaches the network over $(default_dev) although setup.conf says NET=ethernet"; continue
      fi
      gate "$id" "mask $u" || continue
      run systemctl mask --now "$u" || true; dry || chg "$u masked"
    fi
  done
  [ "${C[NET]}" = wifi ] && skip "wpa_supplicant stays on (NET=wifi)"
  local pk p
  pk="$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' rpi-connect rpi-connect-lite 2>/dev/null | awk '$1 ~ /^ii/{print $2}' | tr '\n' ' ' || true)"
  if [ -n "${pk// /}" ]; then
    if adopt; then
      for p in $pk; do
        printf '   Raspberry Pi Connect is installed (%s). apt would remove:\n' "$p"
        apt-get -s purge "$p" | grep -E '^(Purg|Remv)' | sed 's/^/     /' || true
        gate "remote.$p" "purge $p (remote access from outside the home)" || continue
        run env DEBIAN_FRONTEND=noninteractive apt-get purge -y -q "$p"
        dry || chg "purged $p"
      done
    else
      printf '   Raspberry Pi Connect is installed (%s). Purging; apt would remove:\n' "$pk"
      # shellcheck disable=SC2086
      apt-get -s purge $pk | grep -E '^(Purg|Remv)' | sed 's/^/     /' || true
      # shellcheck disable=SC2086
      run env DEBIAN_FRONTEND=noninteractive apt-get purge -y -q $pk
      dry || chg "purged $pk"
    fi
  else ok "Raspberry Pi Connect not installed"; fi
}

b_journal() {
  step "Journal: persistent, capped at 200M"
  local before=("${CHANGED[@]}")
  put_file "$(tpl journald-size.conf)" /etc/systemd/journald.conf.d/size.conf 0644
  put_file "$(tpl persistent.conf)" /etc/systemd/journald.conf.d/persistent.conf 0644
  if [ "${#CHANGED[@]}" -gt "${#before[@]}" ]; then run systemctl restart systemd-journald; fi
}

b_trim() {
  step "TRIM (${C[TRIM]})"
  local disk nch="${#CHANGED[@]}"; disk="$(root_disk)"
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
      if ! adopt; then
        run udevadm control --reload
        run systemctl daemon-reload
        run systemctl enable fstrim.timer
      else
        if [ "${#CHANGED[@]}" -gt "$nch" ]; then run udevadm control --reload; run systemctl daemon-reload; fi
        systemctl is-enabled fstrim.timer >/dev/null 2>&1 || run systemctl enable fstrim.timer
      fi
      printf '   The limit is checked after the reboot (check-base.sh), not now: a udevadm trigger now would hide the boot order problem.\n' ;;
    native)
      if ! adopt || ! systemctl is-enabled fstrim.timer >/dev/null 2>&1; then run systemctl enable fstrim.timer; fi
      ok "fstrim.timer enabled (native TRIM)" ;;
    none)
      if systemctl is-enabled fstrim.timer >/dev/null 2>&1; then
        if gate trim.timer "disable fstrim.timer (TRIM=none)"; then run systemctl disable fstrim.timer; dry || chg "fstrim.timer disabled (TRIM=none)"; fi
      fi
      skip "TRIM (TRIM=none)" ;;
  esac
}

b_ntp() {
  step "Time server"
  if [ -n "${C[NTP_SERVER]}" ]; then
    local nch="${#CHANGED[@]}"
    put_text /etc/systemd/timesyncd.conf.d/10-router.conf 0644 <<EOF
# Written by setup-base.sh from setup.conf (NTP_SERVER). Asked first; Debian's pool stays the fallback.
[Time]
NTP=${C[NTP_SERVER]}
EOF
    if ! adopt || [ "${#CHANGED[@]}" -gt "$nch" ]; then run systemctl restart systemd-timesyncd; fi
  else skip "time server: Debian default (NTP_SERVER empty)"; fi
}

# Debian's Docker packages, by name. Debian 13 splits Docker into docker.io, docker-cli and docker-buildx.
DOCKER_NEW="docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin"
DOCKER_OLD_NAMES="docker.io docker-doc docker-cli docker-buildx docker-compose docker-compose-v2 podman-docker containerd runc"
# Files the new packages are known to ship; whoever owns one of them today has to go first.
DOCKER_NEW_PATHS="/usr/bin/docker /usr/bin/dockerd /usr/bin/docker-proxy /usr/bin/docker-init /usr/bin/containerd /usr/bin/containerd-shim-runc-v2 /usr/bin/ctr /usr/bin/runc /usr/libexec/docker/cli-plugins/docker-buildx /usr/libexec/docker/cli-plugins/docker-compose /usr/lib/systemd/system/docker.service /usr/lib/systemd/system/docker.socket /usr/lib/systemd/system/containerd.service"
docker_family() { case "$1" in docker.io|docker-*|containerd|runc|podman-docker|moby-*) return 0 ;; esac; return 1; }
# owners_of <path>...: installed packages that own one of the paths, without Docker's own new packages
owners_of() {
  [ "$#" -gt 0 ] || return 0
  { dpkg-query -S "$@" 2>/dev/null || true; } | awk -F': ' '!/^diversion /{n=split($1,a,", "); for(i=1;i<=n;i++){sub(/:.*/,"",a[i]); print a[i]}}' | sort -u \
    | while read -r o; do in_list "$o" "$DOCKER_NEW docker-ce-rootless-extras" || printf '%s\n' "$o"; done
}
# docker_old: Debian's Docker packages installed now, by name and by the known paths
docker_old() {
  local p o
  { for p in $DOCKER_OLD_NAMES; do if pkg_ok "$p"; then printf '%s\n' "$p"; fi; done
    # shellcheck disable=SC2086
    owners_of $DOCKER_NEW_PATHS | while read -r o; do if docker_family "$o"; then printf '%s\n' "$o"; fi; done
  } | sort -u | tr '\n' ' ' | sed 's/ $//'
}
# docker_conflicts: download the new packages (nothing is installed or removed) and ask dpkg who owns
# each file they ship. Prints the owners; fails when the files cannot be listed.
docker_conflicts() {
  local names n deb files
  # shellcheck disable=SC2086
  names="$(apt-get -s install $DOCKER_NEW 2>/dev/null | awk '/^Inst /{print $2}')"
  [ -n "$names" ] || { echo "apt-get -s install listed no package to install" >&2; return 1; }
  # shellcheck disable=SC2086
  env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --download-only $DOCKER_NEW >&2 || return 1
  files="$(mktemp)"
  for n in $names; do
    case "$n" in docker-ce|docker-ce-cli|docker-ce-rootless-extras|containerd.io|docker-buildx-plugin|docker-compose-plugin) ;; *) continue ;; esac
    deb="$(find /var/cache/apt/archives -maxdepth 1 -name "${n}_*.deb" 2>/dev/null | sort | tail -n 1)"
    [ -n "$deb" ] || { rm -f "$files"; echo "downloaded package file for $n not found in /var/cache/apt/archives" >&2; return 1; }
    dpkg-deb -c "$deb" | awk '$1 !~ /^d/ {print $6}' | sed 's/^\.//' >> "$files" || { rm -f "$files"; return 1; }
  done
  [ -s "$files" ] || { rm -f "$files"; echo "the new packages list no files" >&2; return 1; }
  # one dpkg-query call per 200 paths keeps the command line short
  xargs -r -n 200 bash -c 'dpkg-query -S "$@" 2>/dev/null || true' _ < "$files" \
    | awk -F': ' '!/^diversion /{n=split($1,a,", "); for(i=1;i<=n;i++){sub(/:.*/,"",a[i]); print a[i]}}' | sort -u \
    | while read -r n; do in_list "$n" "$DOCKER_NEW docker-ce-rootless-extras" || printf '%s\n' "$n"; done
  rm -f "$files"
}

b_docker() {
  step "Docker from Docker's apt repository (key fingerprint checked)"
  . /etc/os-release
  local arch tmp fpr repo=yes
  arch="$(dpkg --print-architecture)"
  if adopt; then
    local ce=no dio=no
    pkg_ok docker-ce && ce=yes
    pkg_ok docker.io && dio=yes
    if command -v snap >/dev/null && snap list docker >/dev/null 2>&1; then warn "Docker from snap is not supported: decide with Claude (audit docker.snap); Docker step skipped"; return 0; fi
    if { [ "$ce" = yes ] || [ "$dio" = yes ]; } && ! docker_up; then
      warn "Docker is installed but not running: start it or decide with Claude first (audit docker.down); Docker step skipped"; return 0
    fi
    if [ -e /etc/apt/sources.list.d/docker.list ] || [ "$dio" = yes ]; then
      if [ "$dio" = yes ]; then printf "   Docker comes from Debian's docker.io package; the kit uses Docker's repository (docker-ce).\n"
      else printf '   docker.list from the older install method; the kit uses docker.sources with a checked key.\n'; fi
      local oldnow=""
      if [ "$dio" = yes ]; then
        oldnow="$(docker_old)"
        printf '   Debian packages that go: %s\n' "$oldnow"
        if in_list docker-compose "$oldnow" || in_list docker-compose-v2 "$oldnow"; then
          printf '   The standalone command docker-compose goes with them (scripts and cron jobs that call it stop working); "docker compose" comes back with docker-compose-plugin.\n'
        fi
        if docker_up; then
          printf '   Containers and their restart policy (Docker stops and starts; a container with "no" stays stopped until it is started by hand):\n'
          local cid
          for cid in $(docker ps -aq 2>/dev/null); do docker inspect -f '     {{.Name}}  restart: {{.HostConfig.RestartPolicy.Name}}' "$cid" 2>/dev/null | sed 's|^     /|     |' || true; done
        fi
      fi
      if gate docker.repo "$([ "$dio" = yes ] && echo "replace Debian's Docker with docker-ce: removes $oldnow, installs $DOCKER_NEW (Docker stops and starts; images, containers and volumes stay)" || echo "replace docker.list with docker.sources and the checked key (no restart)")"; then
        if [ -e /etc/apt/sources.list.d/docker.list ]; then
          if dry; then printf '   [dry-run] would move docker.list to %s\n' "$BACKUP_DIR"
          else install -d -m 0700 "$BACKUP_DIR"; mv /etc/apt/sources.list.d/docker.list "$BACKUP_DIR/docker.list.$(date +%Y%m%d-%H%M%S)"; chg "docker.list moved to $BACKUP_DIR"; fi
        fi
      else repo=no; fi
    fi
  elif [ -e /etc/apt/sources.list.d/docker.list ]; then fail "/etc/apt/sources.list.d/docker.list exists (older install method): remove it with help first"; fi
  if [ "$repo" = yes ]; then
    tmp="$(mktemp)"
    if dry; then printf '   [dry-run] would download https://download.docker.com/linux/debian/gpg and compare its fingerprint with %s\n' "$DOCKER_FPR"
    else
      curl -fsSL https://download.docker.com/linux/debian/gpg -o "$tmp"
      fpr="$(gpg --show-keys --with-colons "$tmp" 2>/dev/null | awk -F: '/^fpr:/{print $10; exit}')"
      [ "$fpr" = "$DOCKER_FPR" ] || { rm -f "$tmp"; fail "Docker key fingerprint is '$fpr', expected $DOCKER_FPR: stop and ask for help"; }
      ok "Docker key fingerprint $fpr matches"
      if cmp -s "$tmp" /etc/apt/keyrings/docker.asc; then ok "/etc/apt/keyrings/docker.asc unchanged"
      elif ! adopt || [ ! -e /etc/apt/keyrings/docker.asc ] || gate /etc/apt/keyrings/docker.asc "replace the Docker key file with the checked key"; then
        install -o root -g root -m 0644 -D "$tmp" /etc/apt/keyrings/docker.asc; chg "/etc/apt/keyrings/docker.asc"
      fi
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
    if pkg_ok docker-ce; then ok "docker-ce installed"
    else
      run apt-get update -q
      if adopt; then
        local old p own strangers=""
        old="$(docker_old)"
        if dry; then printf '   [dry-run] would download the new packages and check that no other installed package owns one of their files (nothing is removed before that check passes)\n'
        else
          # Before anything is removed: every installed package that owns a file the new packages ship
          # has to be one of Debian's Docker packages. Anything else stops the step with Docker untouched.
          own="$(docker_conflicts)" || fail "could not list the files of the new Docker packages: nothing was removed or installed, Docker runs as before"
          for p in $own; do
            if docker_family "$p"; then in_list "$p" "$old" || old="$old $p"; else strangers="$strangers $p"; fi
          done
          [ -z "$strangers" ] || fail "these installed packages own files that the new Docker packages ship:$strangers. They are not Debian's Docker packages, so the kit does not remove them: nothing was removed or installed, Docker runs as before. Decide with Claude"
          ok "file check: no installed package other than Debian's Docker packages owns a file of the new ones"
        fi
        old="${old# }"
        if [ -n "$old" ]; then
          # shellcheck disable=SC2086
          run env DEBIAN_FRONTEND=noninteractive apt-get remove -y -q $old
          dry || chg "removed $old (Debian's Docker packages; images, containers and volumes stay)"
        fi
      fi
      # shellcheck disable=SC2086
      run env DEBIAN_FRONTEND=noninteractive apt-get install -y -q $DOCKER_NEW
      dry || chg "Docker installed"
      if adopt && ! dry; then docker_up || fail "Docker is not running after the install: check 'systemctl status docker' and 'dpkg -l | grep -E \"docker|containerd\"' with Claude before anything else"; fi
    fi
  else skip "Docker repository: stays as it is (docker.repo not accepted)"; fi
  if adopt && ! command -v docker >/dev/null && ! dry; then warn "docker not installed: daemon.json and group skipped"; return 0; fi
  local before=("${CHANGED[@]}") force=no
  if adopt && docker_up && [ -n "$(docker ps -aq 2>/dev/null)" ]; then force=yes; fi
  put_file "$(tpl docker-daemon.json)" /etc/docker/daemon.json 0644 "$force"
  if [ "${#CHANGED[@]}" -gt "${#before[@]}" ]; then
    [ -z "$(docker ps -aq 2>/dev/null)" ] || warn "containers already exist: log rotation applies only to containers created from now on"
    run systemctl restart docker
  fi
  if in_group "$OWNER_EXPECTED" docker; then ok "$OWNER_EXPECTED in group docker"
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
    if gate boot.cmdline "change $f (old and new above)"; then
      if dry; then printf '   [dry-run] would write %s\n' "$f"
      else
        [ -e "$f.orig" ] || cp -p "$f" "$f.orig"
        if [ -n "$nl" ]; then printf '%s\n' "$new" > "$f"; else printf '%s' "$new" > "$f"; fi
        chg "$f (backup $f.orig)"
      fi
    fi
  fi
  local cfg=/boot/firmware/config.txt add=''
  [ "${C[NET]}" = ethernet ] && ! grep -qE '^dtoverlay=disable-wifi' "$cfg" && add="${add}dtoverlay=disable-wifi\n"
  [ "${C[BLUETOOTH]}" = off ] && ! grep -qE '^dtoverlay=disable-bt' "$cfg" && add="${add}dtoverlay=disable-bt\n"
  if [ -n "$add" ]; then
    printf '     append to %s:\n' "$cfg"; printf '[all]\n%b' "$add" | sed 's/^/     + /'
    if adopt && [[ "$add" == *disable-wifi* ]] && [[ "$(default_dev)" == wlan* ]]; then
      warn "radio overlays not written: the Pi reaches the network over $(default_dev) although setup.conf says NET=ethernet"
    elif gate boot.radios "append the radio overlays to $cfg (shown above)"; then
      if dry; then printf '   [dry-run] would append\n'
      else [ -e "$cfg.orig" ] || cp -p "$cfg" "$cfg.orig"; printf '\n[all]\n%b' "$add" >> "$cfg"; chg "$cfg (radios off)"; fi
    fi
  else ok "radio overlays as configured"; fi
  [ "${C[NET]}" = wifi ] && skip "Wi-Fi stays on (NET=wifi)"
  [ "${C[BLUETOOTH]}" = keep ] && skip "Bluetooth stays on (BLUETOOTH=keep)"
  return 0
}

b_eeprom() {
  step "Bootloader (check only, never flashes)"
  if ! has_eeprom; then ok "no bootloader EEPROM on this board (Pi 3 and older): nothing to check"; return 0; fi
  local out; out="$(rpi-eeprom-update </dev/null 2>&1 || true)"
  printf '%s\n' "$out" | sed 's/^/   /'
  if grep -q 'UPDATE AVAILABLE' <<<"$out"; then warn "bootloader update available: separate step after reading the release notes (Setup note 05)"; fi
}

b_pull() {
  step "Pull the pinned container images (a few minutes)"
  local img files=""
  if adopt; then
    # Only for containers the kit will create: chosen modules, not adopted, not there yet
    docker_up || dry || { warn "Docker not running: images not pulled"; return 0; }
    if has_mod pihole && ! { docker_up && docker inspect "$PIHOLE_CONTAINER" >/dev/null 2>&1; }; then files="$files $STACKS/pihole/compose.yml"; fi
    if has_mod ha && ! { docker_up && docker inspect "$HA_CONTAINER" >/dev/null 2>&1; }; then files="$files $STACKS/homeassistant/compose.yml"; fi
    if has_mod claude-ha && ! { docker_up && docker inspect ha-mcp >/dev/null 2>&1; }; then files="$files $STACKS/ha-mcp/compose.yml"; fi
    [ -n "$files" ] || { ok "nothing to pull (modules not chosen or containers adopted)"; return 0; }
  else
    # A new Pi: the images of the chosen modules only (a Pi-hole host needs no Home Assistant image)
    has_mod pihole && files="$files $STACKS/pihole/compose.yml"
    has_mod ha && files="$files $STACKS/homeassistant/compose.yml"
    has_mod claude-ha && files="$files $STACKS/ha-mcp/compose.yml"
    [ -n "$files" ] || { ok "nothing to pull (no module with a container chosen)"; return 0; }
  fi
  # shellcheck disable=SC2086  # one argument per compose file
  for img in $(sed -nE 's/^[[:space:]]*image:[[:space:]]*([^[:space:]]+).*/\1/p' $files); do
    if dry; then printf '   [dry-run] would pull %s\n' "$img"
    elif docker image inspect "$img" >/dev/null 2>&1; then ok "present: ${img%@*}"
    else printf '   pulling %s\n' "${img%@*}"; docker pull -q "$img" >/dev/null && chg "pulled ${img%@*}"; fi
  done
}

stage_base() {
  local s steps="dns packages unattended services journal trim ntp docker boot eeprom pull"
  if adopt && docker_up; then DOCKER_WAS_UP=yes; fi
  if [ -n "$ONLY" ]; then
    grep -qw -- "$ONLY" <<<"$steps" || fail "--only: unknown step $ONLY (steps: $steps)"
    steps="$ONLY"
  fi
  adopt_templates
  dns_group
  for s in $steps; do "b_$s"; done
  dns_group_check
  [ -n "$ONLY" ] || finish_stage base
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage sshd\n'
}

# ---------------------------------------------------------------- stage sshd
stage_sshd() {
  if adopt; then stage_sshd_adopt; return 0; fi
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

# Adopt: the drop-in holds only the lines of items that are accepted or already in effect. Existing
# AllowUsers entries are kept (adding the kit's users to them is additive); a first AllowUsers is held.
# After writing, sshd -T must show every value of the drop-in, else the old state comes back.
SSHD_T0=""
sshd_eff() { awk -v k="$1" '$1 == k { $1 = ""; sub(/^ /, ""); print }' <<<"$SSHD_T0"; }
stage_sshd_adopt() {
  step "SSH: key-only login, hardening drop-in (adopt)"
  adopt_templates
  local dst=/etc/ssh/sshd_config.d/10-hardening.conf src out bak='' key val id l u sh have merged names shut="" line text effect=no
  src="$(tpl 10-hardening.conf)"
  SSHD_T0="$(sshd -T 2>/dev/null)" || fail "sshd -T failed: fix the SSH config with help first"
  out="$(mktemp)"
  have="$(sshd_eff allowusers | tr '\n' ' ')"; have="${have% }"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) printf '%s\n' "$line" >> "$out"; continue ;; esac
    key="$(awk '{print tolower($1)}' <<<"$line")"; val="$(cut -d' ' -f2- <<<"$line")"
    if [ "$key" = allowusers ]; then
      merged="$val"
      for u in $have; do in_list "$u" "$merged" || merged="$merged $u"; done
      line="AllowUsers $merged"
      if [ -n "$have" ]; then
        printf '%s\n' "$line" >> "$out"
        if [ "$(tr ' ' '\n' <<<"$have" | sort -u | tr '\n' ' ')" != "$(tr ' ' '\n' <<<"$merged" | sort -u | tr '\n' ' ')" ]; then
          printf '   AllowUsers: kit users added, existing entries kept (%s)\n' "$have"; effect=yes
        fi
        # an existing entry without an address keeps that user allowed from everywhere, next to the kit's user@address
        names=" "
        for u in $val; do
          case "$u" in *@*) if in_list "${u%%@*}" "$have" && ! in_list "${u%%@*}" "$names"; then names="$names${u%%@*} "; printf '   AllowUsers: the existing entry %s stays, so %s may still log in from any address (the kit'"'"'s entries name an address, like %s)\n' "${u%%@*}" "${u%%@*}" "$u"; fi ;; esac
        done
        continue
      fi
      names="$(tr ' ' '\n' <<<"$merged" | sed 's/@.*$//' | tr '\n' ' ')"
      while IFS=: read -r u _ l _ _ _ sh; do
        case "$sh" in */nologin|*/false|"") continue ;; esac
        { [ "$l" -ge 1000 ] 2>/dev/null && [ "$l" -lt 60000 ]; } || continue
        in_list "$u" "$names" || shut="$shut $u"
      done < /etc/passwd
      if gate ssh.allowusers "first AllowUsers: $merged (a user@address entry allows that user only from that address)${shut:+ (can no longer log in over SSH:$shut)}"; then printf '%s\n' "$line" >> "$out"; effect=yes; fi
      continue
    fi
    case "$key" in
      permitrootlogin) id=ssh.rootlogin; text="PermitRootLogin no" ;;
      passwordauthentication|kbdinteractiveauthentication) id=ssh.password; text="no password login (PasswordAuthentication no, KbdInteractiveAuthentication no)" ;;
      *) id=ssh.hardening; text="X11Forwarding no, MaxAuthTries 3, AllowAgentForwarding no" ;;
    esac
    if [ "$(sshd_eff "$key" | head -n 1)" = "$(tr '[:upper:]' '[:lower:]' <<<"$val")" ]; then printf '%s\n' "$line" >> "$out"; continue; fi
    if gate "$id" "$text"; then printf '%s\n' "$line" >> "$out"; effect=yes; fi
  done < "$src"
  if [ -f "$dst" ] && cmp -s "$out" "$dst"; then ok "$dst unchanged"
  elif [ "$effect" = no ] && [ ! -f "$dst" ]; then ok "nothing to change now (every line is held, kept or already in effect)"
  else
    [ -f "$dst" ] && bak="$(mktemp)" && cp -p "$dst" "$bak"
    ADOPT=no put_file "$out" "$dst" 0644   # the items were decided line by line above
    if ! dry; then
      if ! sshd -t; then
        if [ -n "$bak" ]; then cp -p "$bak" "$dst"; else rm -f "$dst"; fi
        fail "sshd config test failed: previous state restored"
      fi
      local t1 bad="" early
      t1="$(sshd -T 2>/dev/null)"
      while IFS= read -r line; do
        case "$line" in ''|'#'*) continue ;; esac
        key="$(awk '{print tolower($1)}' <<<"$line")"; val="$(cut -d' ' -f2- <<<"$line" | tr '[:upper:]' '[:lower:]')"
        if [ "$key" = allowusers ]; then
          [ "$(awk '$1 == "allowusers" { print $2 }' <<<"$t1" | sort -u | tr '\n' ' ')" = "$(tr ' ' '\n' <<<"$val" | sort -u | tr '\n' ' ')" ] || bad="$bad allowusers"
        else
          [ "$(awk -v k="$key" '$1 == k { $1 = ""; sub(/^ /, ""); print; exit }' <<<"$t1")" = "$val" ] || bad="$bad $key"
        fi
      done < "$out"
      if [ -n "$bad" ]; then
        if [ -n "$bak" ]; then cp -p "$bak" "$dst"; else rm -f "$dst"; fi
        early="$(find /etc/ssh/sshd_config.d -maxdepth 1 -name '*.conf' -printf '%f\n' 2>/dev/null | sort | awk '$0 < "10-hardening.conf"' | tr '\n' ' ')"
        fail "sshd does not use the new value(s) for:$bad. Something read earlier wins: drop-ins before 10-hardening.conf (${early:-none}) or lines before Include in /etc/ssh/sshd_config (audit ssh.dropin.order, ssh.include). Previous state restored, sshd not reloaded"
      fi
      systemctl reload ssh
    fi
  fi
  rm -f "$out"
  dry || sshd -T | grep -iE '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowusers|maxauthtries|x11forwarding|allowagentforwarding) ' | sed 's/^/   /'
  if [ "${#CHANGED[@]}" -gt 0 ] || dry; then
    if ! confirm "Keep THIS session open. In a NEW PowerShell or Terminal window run:  ssh $HOST_ALIAS true   (no error = works)"; then
      if [ -n "$bak" ]; then cp -p "$bak" "$dst"; else rm -f "$dst"; fi
      systemctl reload ssh
      fail "login test failed: previous sshd config restored and reloaded"
    fi
  fi
  rm -f "${bak:-/nonexistent}"
  finish_stage sshd
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage sudo\n'
}

# ---------------------------------------------------------------- stage sudo
stage_sudo() {
  step "sudo asks for the password, unlock only per terminal"
  adopt_templates
  in_group "$OWNER_EXPECTED" sudo || fail "$OWNER_EXPECTED is not in group sudo: removing a NOPASSWD rule would lock out sudo"
  local rules f moved=''
  rules="$(grep -lE "^[[:space:]]*${OWNER_EXPECTED}[[:space:]].*NOPASSWD" /etc/sudoers.d/* 2>/dev/null || true)"
  if [ -z "$rules" ]; then ok "no NOPASSWD rule for $OWNER_EXPECTED (expected on current images)"
  else
    for f in $rules; do
      printf '   %s:\n' "$f"; sed 's/^/     /' "$f"
      [ "$(grep -cvE '^[[:space:]]*(#|$)' "$f")" -eq 1 ] || fail "$f contains more than the NOPASSWD rule: remove it by hand with help"
    done
    if gate sudo.nopasswd.owner "remove the NOPASSWD rule for $OWNER_EXPECTED ($(tr '\n' ' ' <<<"$rules"))"; then
      confirm "In a SECOND window open a root shell with:  sudo -s   and leave it open until this stage is done" || fail "stopped before changing sudo"
      if ! dry; then
        install -d -m 0700 "$BACKUP_DIR"
        for f in $rules; do mv "$f" "$BACKUP_DIR/$(basename "$f").$(date +%Y%m%d-%H%M%S)"; moved="$moved $f"; chg "removed $f (backup in $BACKUP_DIR)"; done
      fi
    else rules=""; fi
  fi
  put_file "$(tpl sudoers-90-timestamp-tty)" /etc/sudoers.d/90-timestamp-tty 0440
  if ! dry && ! visudo -c >/dev/null; then
    rm -f /etc/sudoers.d/90-timestamp-tty
    fail "visudo -c failed: tty rule removed; restore the old rule from $BACKUP_DIR with help"
  fi
  if ! confirm "In a NEW PowerShell or Terminal window: ssh $HOST_ALIAS  then run:  sudo -k; sudo true   (it must ask for the password)"; then
    fail "sudo test failed. Use the root shell from the second window; the old rule is in $BACKUP_DIR"
  fi
  [ -z "$rules" ] || printf '   You can close the root shell in the second window now (exit).\n'
  finish_stage sudo
  printf '\nNext: sudo bash ~/stacks/host/setup-base.sh --stage ufw\n'
}

# ---------------------------------------------------------------- stage ufw
# Adopt: every port reachable from the network is decided in LAN_PORTS= before UFW is switched on.
UFW_SSH="22"
ufw_adopt_plan() {
  step "Ports and other firewalls (adopt)"
  local n p pk listen="" dports="" kit client undecided="" t stale=""
  n="$( { nft list tables 2>/dev/null || true; } | awk '$3 !~ /^(filter|nat|mangle|raw|security)$/ { printf "%s %s ", $2, $3 }')"
  if [ -n "$n" ]; then
    if [ -n "${KEEPS[fw.nft]:-}" ]; then warn "nftables tables kept next to UFW (KEEP=fw.nft): $n"; KEPT+=("fw.nft")
    else fail "nftables tables not made by iptables, UFW or Docker: $n. Two firewalls on one host: decide with Claude (remove, or KEEP=fw.nft)"; fi
  fi
  for pk in iptables-persistent netfilter-persistent firewalld; do
    pkg_ok "$pk" || continue
    if [ -n "${KEEPS[fw.$pk]:-}" ]; then warn "$pk kept next to UFW (KEEP=fw.$pk)"; KEPT+=("fw.$pk")
    else fail "$pk is installed: a second firewall layer next to UFW. Decide with Claude (remove it, or KEEP=fw.$pk)"; fi
  done
  UFW_SSH="$(sshd -T 2>/dev/null | awk '$1 == "port" { print $2 }' | sort -un | tr '\n' ' ')"; UFW_SSH="${UFW_SSH% }"
  [ -n "$UFW_SSH" ] || UFW_SSH=22
  [ "$UFW_SSH" = 22 ] || printf '   SSH listens on %s: the SSH rule uses that\n' "$UFW_SSH"
  listen="$(ss -H -lntu 2>/dev/null | awk '{ loc = $5; port = loc; sub(/.*:/, "", port); addr = loc; sub(/:[^:]*$/, "", addr)
      if (addr ~ /^(127\.|\[::1\]|::1)/ || addr ~ /%lo$/) next; print port "/" $1 }' | sort -u | tr '\n' ' ')"
  if docker_up; then
    dports="$(docker ps --format '{{.Ports}}' 2>/dev/null | tr ',' '\n' | sed -nE 's/^ *(\[?[0-9a-f.:]*\]?):([0-9]+)->[0-9]+\/(tcp|udp).*/\1 \2\/\3/p' \
      | awk '$1 !~ /^(127\.|\[::1\])/ { print $2 }' | sort -u | tr '\n' ' ')"
  fi
  # The kit's ports follow MODULES; an adopted Pi-hole keeps the web port its container publishes.
  if has_mod pihole && docker_up; then
    t="$( { docker port "$PIHOLE_CONTAINER" 2>/dev/null || true; } | awk '$1 ~ /^(80|443)\/tcp$/ && $3 !~ /^(127\.|\[::1\])/ { p = $3; sub(/.*:/, "", p); print p }' | sort -un | tr '\n' ' ')"
    if [ -n "${t% }" ]; then PIHOLE_UI="${t% }"; [ "$PIHOLE_UI" = 8080 ] || printf '   Pi-hole web UI: the container %s publishes it on %s, so the rule uses that (not 8080)\n' "$PIHOLE_CONTAINER" "$PIHOLE_UI"; fi
  fi
  kit="$(kit_ports)"
  client="68/udp 546/udp"   # DHCP clients: replies pass the firewall as part of the connection, no rule needed
  for p in $LAN_OPEN $LAN_CLOSED; do
    in_list "$p" "$kit $client" && fail "LAN_PORTS: $p is handled by the kit already; take it out of LAN_PORTS"
  done
  for p in $listen $dports; do
    in_list "$p" "$kit $client $LAN_OPEN $LAN_CLOSED $undecided" || undecided="$undecided $p"
  done
  for p in $LAN_CLOSED; do
    in_list "$p" "$dports" && fail "closed:$p: the port is published by Docker and UFW cannot filter it. Change the container's ports (bind to 127.0.0.1 or drop them) with help"
  done
  for p in $LAN_OPEN $LAN_CLOSED; do in_list "$p" "$listen $dports" || stale="$stale $p"; done
  [ -z "$stale" ] || warn "LAN_PORTS lists port(s) nothing listens on now:$stale"
  printf '   listening on the network: %s\n' "${listen:-none}"
  [ -z "$dports" ] || printf '   published by Docker (UFW does not filter these): %s\n' "$dports"
  printf '   kit ports (by module): %s\n   LAN_PORTS open:%s  closed:%s\n' "$kit" "${LAN_OPEN:- none}" "${LAN_CLOSED:- none}"
  ufw_closed
  ufw_wide_plan "$kit"
  if [ -n "$undecided" ]; then
    t="${C[LAN_PORTS]}"; for p in $undecided; do t="$t DECIDE:$p"; done
    printf '\n   Undecided port(s):%s\n   Each one goes into LAN_PORTS in setup.conf: N/proto = reachable from the home network,\n   closed:N/proto = not reachable. Start from this line and replace every DECIDE: entry:\n\n   LAN_PORTS=%s\n' "$undecided" "${t# }"
    fail "ports not decided yet: UFW was not changed"
  fi
}
ufw_closed() {  # existing allow rules for the closed: ports go on the removal list
  local p n pr r
  for p in $LAN_CLOSED; do
    n="${p%/*}"; pr="${p#*/}"
    while IFS= read -r r; do
      [ -n "$r" ] || continue
      r="${r#ufw }"; r="$(sed -E "s/ comment '[^']*'\$//" <<<"$r")"
      printf '   closed:%s removes the rule: ufw %s\n' "$p" "$r"
      in_array "$r" "${UFW_DEL[@]}" || UFW_DEL+=("$r")
    done < <(ufw show added 2>/dev/null | grep -E '^ufw allow' | grep -E "(port $n proto $pr( |\$)|port $n( comment|\$)| $n/$pr( |\$)| $n( comment|\$))" || true)
  done
}
in_array() { local x="$1" y; shift; for y in "$@"; do [ "$x" = "$y" ] && return 0; done; return 1; }
PIHOLE_UI="8080"; UFW_DEL=()
kit_ports() {  # the ports the kit opens for the home network, by module
  local k="" p
  for p in $UFW_SSH; do k="$k $p/tcp"; done
  if has_mod pihole; then k="$k 53/tcp 53/udp"; for p in $PIHOLE_UI; do k="$k $p/tcp"; done; fi
  if has_mod ha; then k="$k 8123/tcp 5353/udp"; fi
  printf '%s' "${k# }"
}
ip4_int() {
  local a b c d x
  IFS=. read -r a b c d <<<"$1"
  for x in "$a" "$b" "$c" "$d"; do [[ "$x" =~ ^[0-9]{1,3}$ ]] && [ "$x" -le 255 ] || return 1; done
  printf '%s' $(( (a << 24) | (b << 16) | (c << 8) | d ))
}
# src_in_net <address or network> <network>: 0 when the first is IPv4 and lies inside the second
src_in_net() {
  local src="$1" net="$2" spre=32 lpre si li mask
  case "$src$net" in *:*) return 1 ;; esac
  case "$net" in */*) ;; *) return 1 ;; esac
  case "$src" in */*) spre="${src#*/}" ;; esac
  lpre="${net#*/}"
  [[ "$spre" =~ ^[0-9]{1,2}$ && "$lpre" =~ ^[0-9]{1,2}$ ]] || return 1
  { [ "$spre" -le 32 ] && [ "$lpre" -le 32 ] && [ "$spre" -ge "$lpre" ]; } || return 1
  si="$(ip4_int "${src%/*}")" || return 1; li="$(ip4_int "${net%/*}")" || return 1
  if [ "$lpre" -eq 0 ]; then mask=0; else mask=$(( (0xFFFFFFFF << (32 - lpre)) & 0xFFFFFFFF )); fi
  [ $(( si & mask )) -eq $(( li & mask )) ]
}
src_in_lan() { src_in_net "$1" "$LAN_CIDR"; }
# The IPv4 networks of Docker on this Pi, plus the kit's ha-mcp network (also while it is down). Traffic from them
# starts on the Pi itself, so a rule for them is not wider than the home network (the kit's own ha-mcp rule is one).
local_nets() {
  local n="" x
  if [[ "$MCP_SUBNET" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]]; then n="$MCP_SUBNET"; fi
  if docker_up; then
    for x in $( { docker network ls -q 2>/dev/null || true; } | xargs -r docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}} {{end}}' 2>/dev/null || true); do
      case "$x" in *:*) ;; */*) in_list "$x" "$n" || n="$n $x" ;; esac
    done
  fi
  printf '%s' "${n# }"
}
# Existing UFW rules that let traffic in from more than the home network. The kit promises "LAN only",
# so each of them is a held item: --accept removes the rule (the kit's own rule, or LAN_PORTS, then
# decides who reaches the port), KEEP leaves it. Rules for closed: ports are decided by LAN_PORTS already.
# One "ufw allow 22/tcp" stands for IPv4 and IPv6: removing it removes both.
ufw_wide_plan() {
  local kit="$1" r act src i id n=0 wide=0 port covered seen=" " ln locals
  local -a words
  locals="$(local_nets)"
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    r="${r#ufw }"; r="$(sed -E "s/ comment '[^']*'\$//" <<<"$r")"; n=$((n+1))
    read -r -a words <<<"$r"
    act="${words[0]}"; if [ "$act" = route ]; then act="${words[1]:-}"; fi
    case "$act" in allow|limit) ;; *) continue ;; esac
    case " $r " in *" on lo "*) continue ;; esac
    src=""
    for i in "${!words[@]}"; do if [ "${words[$i]}" = from ]; then src="${words[$((i+1))]:-}"; fi; done
    if [ -n "$src" ] && [ "$src" != any ] && src_in_lan "$src"; then continue; fi
    if [ -n "$src" ] && [ "$src" != any ]; then
      for ln in $locals; do
        if src_in_net "$src" "$ln"; then printf "   from a Docker network on this Pi (%s), not wider than the home network, stays: 'ufw %s'\n" "$ln" "$r"; continue 2; fi
      done
    fi
    if in_array "$r" "${UFW_DEL[@]}"; then continue; fi   # a closed: port: LAN_PORTS decided it already
    port=""
    if [[ "$r" =~ \ port\ ([0-9]+)(\ proto\ (tcp|udp))? ]]; then port="${BASH_REMATCH[1]}${BASH_REMATCH[3]:+/${BASH_REMATCH[3]}}"
    elif [[ "$r" =~ ^(allow|limit)\ ([0-9]+)(/(tcp|udp))?$ ]]; then port="${BASH_REMATCH[2]}${BASH_REMATCH[4]:+/${BASH_REMATCH[4]}}"; fi
    wide=$((wide+1))
    covered="nothing else allows it, so it is closed for everyone afterwards (put it into LAN_PORTS first if the home network needs it)"
    if [ -z "$port" ]; then covered="check with Claude what it covers before removing it"
    elif [[ "$port" == */* ]]; then
      if in_list "$port" "$kit $LAN_OPEN"; then covered="the home network still reaches it through the rule for $LAN_CIDR"; fi
    elif in_list "$port/tcp" "$kit $LAN_OPEN" || in_list "$port/udp" "$kit $LAN_OPEN"; then
      covered="the home network still reaches it through the rule for $LAN_CIDR (only for the protocol named there)"
    fi
    if [ "$src" = any ]; then src=""; fi
    id="fw.rule.$(printf '%s' "$r" | sha256sum | cut -c1-6)"
    seen="$seen$id "
    if gate "$id" "existing rule 'ufw $r' lets traffic in from ${src:-anywhere (IPv4 and IPv6)}, not only from $LAN_CIDR. Accept removes the rule: $covered"; then
      UFW_DEL+=("$r")
    elif [ -n "${KEEPS[$id]:-}" ]; then
      printf "   stays open wider than the home network: 'ufw %s'\n" "$r"
    fi
  done < <(ufw show added 2>/dev/null | grep -E '^ufw ' || true)
  printf '   existing UFW rules: %s, wider than the home network and not decided by a closed: entry: %s\n' "$n" "$wide"
  for id in "${!ACC[@]}" "${!KEEPS[@]}"; do
    [[ "$id" =~ ^fw\.rule\. ]] || continue
    in_list "$id" "$seen" || fail "$id: no such rule now (the rules changed since it was shown, or a closed: entry decides it): take it out of --accept or KEEP and run the stage again"
  done
}
stage_ufw() {
  step "Firewall (UFW), LAN only"
  command -v ufw >/dev/null || fail "ufw missing: run --stage base first"
  local active=no p
  if adopt; then
    grep -q '^Status: active' <<<"$(ufw status)" && active=yes
    ufw_adopt_plan
    step "Firewall (UFW): rules"
  fi
  grep -q '^IPV6=yes' /etc/default/ufw && ok "IPv6 filtered too (IPV6=yes)" || warn "IPV6 is not yes in /etc/default/ufw"
  run ufw default deny incoming >/dev/null
  run ufw default allow outgoing >/dev/null
  run ufw default deny routed >/dev/null
  if adopt && [ "$active" = yes ]; then ok "logging left as it is (UFW was already active)"; else run ufw logging off >/dev/null; fi
  for p in $UFW_SSH; do run ufw allow from "$LAN_CIDR" to any port "$p" proto tcp comment 'SSH LAN'; done
  if has_mod ha; then run ufw allow from "$LAN_CIDR" to any port 8123 proto tcp comment 'Home Assistant'; fi
  if has_mod pihole; then
    run ufw allow from "$LAN_CIDR" to any port 53 comment 'Pi-hole DNS (Docker, informational)'
    for p in $PIHOLE_UI; do run ufw allow from "$LAN_CIDR" to any port "$p" proto tcp comment 'Pi-hole UI (Docker, informational)'; done
  fi
  if has_mod ha; then run ufw allow from "$LAN_CIDR" to any port 5353 proto udp comment 'mDNS for HA discovery'; fi
  if adopt; then
    for p in $LAN_OPEN; do run ufw allow from "$LAN_CIDR" to any port "${p%/*}" proto "${p#*/}" comment 'LAN_PORTS'; done
  else
    grep -q '^Status: active' <<<"$(ufw status)" && active=yes
  fi
  # Removals come after the LAN rules exist, so the home network never loses a port in between.
  local r net=no
  if [ "$active" = yes ] && [ "${#UFW_DEL[@]}" -gt 0 ]; then
    # UFW is live, so removing a rule acts at once: the same safety net and login test as for a first enable.
    systemctl is-active --quiet ufw-rollback.timer || run systemd-run --on-active=5min --unit=ufw-rollback /usr/sbin/ufw disable >/dev/null
    printf '   Safety net: %s rule(s) are removed from a running firewall. UFW switches itself off in 5 minutes unless the test below passes.\n' "${#UFW_DEL[@]}"
    net=yes
  fi
  for r in "${UFW_DEL[@]}"; do
    # shellcheck disable=SC2086  # the rule words are separate arguments
    run ufw --force delete $r >/dev/null
    dry || chg "ufw rule removed: $r"
  done
  if [ "$net" = yes ]; then
    if ! confirm "Keep THIS session open. In a NEW PowerShell or Terminal window run:  ssh $HOST_ALIAS true   (no error = works)"; then
      # shellcheck disable=SC2086
      for r in "${UFW_DEL[@]}"; do ufw $r >/dev/null || true; done
      systemctl stop ufw-rollback.timer 2>/dev/null || true
      fail "login test failed: the removed rule(s) are back (${UFW_DEL[*]}), UFW stays active as before"
    fi
    run systemctl stop ufw-rollback.timer
    ok "rollback timer stopped"
  fi
  if [ "$active" = yes ]; then
    if adopt && [ "$net" = no ]; then ok "UFW already active: rules were only added, so there is no pause for a login test"
    elif ! adopt; then ok "UFW already active"; fi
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
  finish_stage ufw
  printf '\nNext: reboot (sudo reboot), then: sudo bash ~/stacks/host/check-base.sh\n'
}

# ---------------------------------------------------------------- main
trap 'summary "$?"' EXIT
case "$ACTION" in
  detect) detect ;;
  snapshot) snapshot ;;
  stage)
    preflight; load_conf; check_accepts
    printf 'setup.conf: STORAGE=%s USB_ID=%s UAS_QUIRK=%s TRIM=%s TRIM_LIMIT=%s NET=%s BLUETOOTH=%s NTP_SERVER=%s\n' \
      "${C[STORAGE]}" "${C[USB_ID]:--}" "${C[UAS_QUIRK]}" "${C[TRIM]}" "${C[TRIM_LIMIT]:--}" "${C[NET]}" "${C[BLUETOOTH]}" "${C[NTP_SERVER]:--}"
    if adopt; then printf 'MODE=adopt: additive changes run, everything else is held per ID. KEEP=%s\n' "${C[KEEP]:--}"; fi
    dry && printf 'DRY RUN: nothing will be changed.\n'
    STARTED=yes
    case "$STAGE" in
      base) stage_base ;;
      sshd) stage_sshd ;;
      sudo) stage_sudo ;;
      ufw) stage_ufw ;;
      *) fail "--stage needs base, sshd, sudo or ufw" ;;
    esac ;;
  *) sed -n '2,19p' "$0"; trap - EXIT; exit 2 ;;
esac
