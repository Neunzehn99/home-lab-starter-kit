#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: start installs tftpd-hpa and nfs-kernel-server if they are missing, serves the boot folder read-only
#     over TFTP on SERVER_IP alone and exports the temporary system over NFS to PI_IP alone. stop ends both.
#     remove takes the export, every package this job installed (the two and what they brought along) and
#     NETBOOT_DIR away again.
#   Never: export to any address but PI_IP; let TFTP listen on all addresses; start a DHCP server; open a port
#     in a firewall; remove or stop a package or service that was there before the job; delete anything outside
#     NETBOOT_DIR except the leftovers of the packages it installed itself (their system users, an empty
#     /srv/tftp and an empty /etc/exports.d, each only if it was not there before); touch the Pi.
# server-serve.sh: step 2 (and the clean-up) of a network reinstall of a Raspberry Pi 4, as root on the server.
# EXAMPLE to adapt, not a finished kit script: Patterns, "Reinstalling a Pi over the network".
#   sudo bash server-serve.sh netboot.conf start     serve; run server-prepare.sh first
#   sudo bash server-serve.sh netboot.conf status    what listens and what is exported, changes nothing
#   sudo bash server-serve.sh netboot.conf tftp-off  after the card is written: the Pi must not start from here again
#   sudo bash server-serve.sh netboot.conf stop      end TFTP and the export; NETBOOT_DIR stays
#   sudo bash server-serve.sh netboot.conf remove    after stop: packages of this job and NETBOOT_DIR go
# While it serves, every device that reaches SERVER_IP can read the boot folder (no secrets in it), and whoever
# holds PI_IP can read and change the temporary system and the card image. Keep that time short.
set -euo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
fail() { echo "ERROR: $*" >&2; exit 1; }
say() { echo "== $*"; }

CONF="${1:-}"; ACTION="${2:-}"
[ -n "$CONF" ] && [ -f "$CONF" ] || fail "usage: server-serve.sh <netboot.conf> start|status|tftp-off|stop|remove"
[ "$(id -u)" = 0 ] || fail "run as root"
# shellcheck disable=SC1090
. "$CONF"
for v in PI_IP SERVER_IP NETBOOT_DIR; do
  [ -n "${!v:-}" ] || fail "$CONF: $v is empty"
  case "${!v}" in *"<"*|*">"*) fail "$CONF: $v still holds a marker" ;; esac
done
ip4() { [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; }
ip4 "$PI_IP" && ip4 "$SERVER_IP" || fail "$CONF: PI_IP or SERVER_IP is not an IPv4 address"
[[ "$NETBOOT_DIR" =~ ^/srv/[A-Za-z0-9._-]+$ ]] || fail "$CONF: NETBOOT_DIR must be one folder directly under /srv"
N="$NETBOOT_DIR"; R="$N/root"; T="$N/tftp"
STATE="$N/job-state"                       # which packages and services were there before the job
EXPORTS="/etc/exports.d/netboot-reinstall.exports"
PKGS="tftpd-hpa nfs-kernel-server"
installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q '^install ok installed$'; }
all_installed() { dpkg-query -W -f='${Package} ${Status}\n' | awk '$2=="install" && $4=="installed"{print $1}' | sort -u; }
exported() { exportfs -s 2>/dev/null | awk -v r="$R" '$1==r{print $2}'; }   # one line per client: address(options)
listening() { ss -H -lntu 2>/dev/null | awk '{print $1, $5}' | grep -E ":(69|2049)$" || true; }

status() {
  echo "exports:"; exportfs -s 2>/dev/null | sed 's/^/   /' || true
  echo "listening on 69 (TFTP) and 2049 (NFS):"; listening | sed 's/^/   /'
}

case "$ACTION" in
start)
  [ -s "$T/start4.elf" ] && [ -s "$R/srv/target.img" ] || fail "nothing to serve under $N: run server-prepare.sh first"
  command -v ss >/dev/null 2>&1 && command -v dpkg-query >/dev/null 2>&1 || fail "missing tool: ss or dpkg-query"
  if [ ! -e "$STATE" ]; then
    say "Record what was here before the job"
    {
      for p in $PKGS; do installed "$p" && echo "pkg-before $p" || echo "pkg-new $p"; done
      systemctl is-active --quiet nfs-server 2>/dev/null && echo "nfs-active-before yes" || echo "nfs-active-before no"
      systemctl is-active --quiet rpcbind 2>/dev/null && echo "rpcbind-before yes" || echo "rpcbind-before no"
      [ -d /srv/tftp ] && echo "srv-tftp-before yes" || echo "srv-tftp-before no"
      [ -d /etc/exports.d ] && echo "exports-d-before yes" || echo "exports-d-before no"
      getent passwd | cut -d: -f1 | sed 's/^/user-before /'
    } > "$STATE"
    grep -v '^user-before ' "$STATE" | sed 's/^/   /'
    if grep -q '^pkg-new tftpd-hpa' "$STATE" && listening | grep -q ':69$'; then rm -f "$STATE"; fail "port 69 is already in use by another program: two TFTP servers would answer"; fi
    if grep -q '^pkg-new nfs-kernel-server' "$STATE" && listening | grep -q ':2049$'; then rm -f "$STATE"; fail "port 2049 is already in use by another program"; fi
  fi
  grep -q '^pkg-before tftpd-hpa' "$STATE" && fail "tftpd-hpa was installed before this job: its settings are someone's own. Serve the boot folder from it by hand, or adapt a copy of this script"
  say "Export the temporary system to $PI_IP alone"
  install -d /etc/exports.d
  echo "$R $PI_IP(rw,sync,no_subtree_check,no_root_squash)" > "$EXPORTS"
  say "Install and configure (TFTP stays masked until its configuration is written)"
  # Debian starts a service as soon as its package is installed, with default settings: TFTP on every address
  systemctl mask --runtime tftpd-hpa.service >/dev/null 2>&1
  new=""; for p in $PKGS; do installed "$p" || new="$new $p"; done
  if [ -n "$new" ]; then
    all_installed > "$N/pkgs-before"
    apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends $new >/dev/null
    # everything the installation brought along (rpcbind and the NFS helpers, on a server that had none) goes again in remove
    all_installed | comm -13 "$N/pkgs-before" - | sed 's/^/pkg-added /' >> "$STATE"; rm -f "$N/pkgs-before"
  fi
  cat > /etc/default/tftpd-hpa <<C
# written by examples/netboot-reinstall/server-serve.sh
TFTP_USERNAME="tftp"
TFTP_DIRECTORY="$T"
TFTP_ADDRESS="$SERVER_IP:69"
TFTP_OPTIONS="--secure --verbose"
C
  systemctl unmask --runtime tftpd-hpa.service >/dev/null 2>&1; systemctl daemon-reload
  systemctl restart tftpd-hpa.service
  systemctl start nfs-server.service
  exportfs -ra
  say "Check"
  e="$(exported)"
  [ "$(grep -c '' <<<"$e")" = 1 ] && [[ "$e" == "$PI_IP("* ]] || { status; fail "the export of $R is missing or is not for $PI_IP alone"; }
  l="$(listening)"
  grep -q "^udp $SERVER_IP:69$" <<<"$l" || { status; fail "TFTP does not listen on $SERVER_IP:69"; }
  [ "$(grep -c ':69$' <<<"$l")" = 1 ] || { status; fail "TFTP listens on more than $SERVER_IP"; }
  status
  echo "Serving. Port 111 (rpcbind) belongs to NFS; if it was in use before, that is fine."
  ;;
status) status ;;
tftp-off)
  [ -e "$STATE" ] || fail "no job state under $N"
  systemctl stop tftpd-hpa.service; systemctl mask --runtime tftpd-hpa.service >/dev/null 2>&1
  listening | grep -q ':69$' && fail "something still listens on port 69"
  echo "TFTP is off: a restart of the Pi can no longer start from this server."
  ;;
stop)
  [ -e "$STATE" ] || fail "no job state under $N: nothing was started by this script"
  rm -f "$EXPORTS"; exportfs -ra 2>/dev/null || true
  systemctl stop tftpd-hpa.service 2>/dev/null || true
  grep -q '^nfs-active-before no' "$STATE" && systemctl stop nfs-server.service 2>/dev/null || true
  status
  [ -z "$(exported)" ] || fail "$R is still exported"
  echo "Stopped. $N is still there; remove takes it away."
  ;;
remove)
  [ -e "$STATE" ] || fail "no job state under $N: nothing to remove"
  [ ! -e "$EXPORTS" ] || fail "the export is still there: stop first"
  [ -z "$(exported)" ] || fail "$R is still exported: stop first"
  grep -qE "[[:space:]]$N(/|[[:space:]])" /proc/mounts && fail "something is mounted under $N"
  new="$(awk '$1=="pkg-added"{print $2}' "$STATE" | sort -u | paste -sd' ' -)"
  if [ -n "$new" ]; then
    say "Remove the packages this job installed: $new"
    would="$(apt-get purge -s $new | awk '$1=="Purg"{print $2}' | sort -u | paste -sd' ' -)"
    [ "$would" = "$new" ] || fail "removing them would remove exactly these instead: $would. Nothing was removed; decide by hand"
    systemctl unmask --runtime tftpd-hpa.service >/dev/null 2>&1 || true
    apt-get purge -y -q $new >/dev/null
  fi
  tftp_new="$(grep -c '^pkg-new tftpd-hpa' "$STATE" || true)"
  dir_before="$(grep -c '^srv-tftp-before yes' "$STATE" || true)"; exd_before="$(grep -c '^exports-d-before yes' "$STATE" || true)"
  # System users that the removed packages created (tftp, and on a server without NFS the two of rpcbind and nfs-common):
  # purging a package leaves its user behind. Only users that did not exist before the job, and only system users
  gone=""
  if [ -n "$new" ]; then
    for u in $(getent passwd | awk -F: '$3<1000{print $1}'); do
      grep -qx "user-before $u" "$STATE" || { deluser --system --quiet "$u" 2>/dev/null && gone="$gone $u" || true; }
    done
  fi
  users_before="$(awk '$1=="user-before"{print $2}' "$STATE" | sort)"
  say "Remove $N"
  rm -rf --one-file-system "$N"
  [ "$tftp_new" = 0 ] || [ "$dir_before" = 1 ] || rmdir /srv/tftp 2>/dev/null || true
  [ "$exd_before" = 1 ] || rmdir /etc/exports.d 2>/dev/null || true
  [ -z "$gone" ] || echo "   system users of the removed packages deleted:$gone"
  left=""; [ -e "$N" ] && left="$left $N"; [ "$tftp_new" = 1 ] && [ "$dir_before" = 0 ] && [ -e /srv/tftp ] && left="$left /srv/tftp"
  [ -z "$new" ] || for u in $(getent passwd | cut -d: -f1 | sort | comm -13 <(printf '%s\n' "$users_before") -); do left="$left user:$u"; done
  for p in $new; do installed "$p" && left="$left pkg:$p"; done
  listening | grep -q ':69$' && left="$left port:69"
  [ -z "$left" ] || fail "left over:$left"
  echo "Removed. Packages that were here before the job were left alone, rpcbind included if it was one of them."
  ;;
*) fail "usage: server-serve.sh <netboot.conf> start|status|tftp-off|stop|remove" ;;
esac
