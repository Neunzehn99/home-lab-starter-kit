#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: creates NETBOOT_DIR on this server (default /srv/netboot) and fills it: the downloaded image, a copy
#     of its root system for the network start, a folder with its boot files, and the image that goes onto the card.
#   Never: write to a disk or a partition (only to loop devices of its own image files); start, stop or install a
#     service or a package; change anything outside NETBOOT_DIR; go on after a failed check or a hash that differs;
#     put a password, a token or a private key into the image (public keys only); print the content of KEYS_FILE.
# server-prepare.sh: step 1 of a network reinstall of a Raspberry Pi 4, run as root on a second Linux machine.
# EXAMPLE to adapt, not a finished kit script: Patterns, "Reinstalling a Pi over the network", says what to keep
# and what to change, and "Reinstall over the network.md" next to this file has the whole order with its gates.
#   sudo bash server-prepare.sh netboot.conf            build everything, then check it
#   sudo bash server-prepare.sh netboot.conf --check    only the checks of a finished build, changes nothing
# It ends with the two values the write script needs (image size and SHA-256) and the temporary system's host key.
set -euo pipefail
export LC_ALL=C
fail() { echo "ERROR: $*" >&2; exit 1; }
say() { echo "== $*"; }

CONF="${1:-}"; MODE="${2:-build}"
[ -n "$CONF" ] && [ -f "$CONF" ] || fail "usage: server-prepare.sh <netboot.conf> [--check]"
case "$MODE" in build|--check) ;; *) fail "unknown option $MODE" ;; esac
[ "$(id -u)" = 0 ] || fail "run as root"
# shellcheck disable=SC1090
. "$CONF"
for v in PI_IP SERVER_IP GATEWAY_IP DNS_IP NETMASK PREFIX IMAGE_URL IMAGE_SHA256 TEMP_HOSTNAME NETBOOT_DIR NEW_HOSTNAME PI_USER KEYS_FILE TIME_ZONE LOCALE KEYBOARD SSH_PASSWORD_LOGIN; do
  [ -n "${!v:-}" ] || fail "$CONF: $v is empty"
  case "${!v}" in *"<"*|*">"*) fail "$CONF: $v still holds a marker" ;; esac
done
ip4() { [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] && [ "${BASH_REMATCH[1]}" -le 255 ] && [ "${BASH_REMATCH[2]}" -le 255 ] && [ "${BASH_REMATCH[3]}" -le 255 ] && [ "${BASH_REMATCH[4]}" -le 255 ]; }
for v in PI_IP SERVER_IP GATEWAY_IP DNS_IP NETMASK; do ip4 "${!v}" || fail "$CONF: $v is not an IPv4 address"; done
[ "$PI_IP" != "$SERVER_IP" ] || fail "$CONF: PI_IP and SERVER_IP are the same"
[ "$DNS_IP" != "$PI_IP" ] || fail "$CONF: DNS_IP is the Pi itself: the temporary system needs a DNS server that keeps running"
[[ "$PREFIX" =~ ^[0-9]+$ ]] && [ "$PREFIX" -ge 8 ] && [ "$PREFIX" -le 30 ] || fail "$CONF: PREFIX is not a number from 8 to 30"
[[ "$IMAGE_SHA256" =~ ^[0-9a-f]{64}$ ]] || fail "$CONF: IMAGE_SHA256 is not 64 hex characters"
[[ "$IMAGE_URL" =~ ^https?://[^[:space:]]+\.img\.xz$ ]] || fail "$CONF: IMAGE_URL does not end in .img.xz"
[[ "$TEMP_HOSTNAME" =~ ^[a-z0-9][a-z0-9-]{0,62}$ && "$NEW_HOSTNAME" =~ ^[a-z0-9][a-z0-9-]{0,62}$ ]] || fail "$CONF: a host name has characters other than a-z, 0-9 and -"
[ "$TEMP_HOSTNAME" != "$NEW_HOSTNAME" ] || fail "$CONF: TEMP_HOSTNAME and NEW_HOSTNAME must differ (the write script tells the systems apart by it)"
[[ "$PI_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || fail "$CONF: PI_USER is not a plain user name"
[ "$PI_USER" != root ] || fail "$CONF: PI_USER must not be root"
[[ "$NETBOOT_DIR" =~ ^/srv/[A-Za-z0-9._-]+$ ]] || fail "$CONF: NETBOOT_DIR must be one folder directly under /srv"
case "$SSH_PASSWORD_LOGIN" in yes|no) ;; *) fail "$CONF: SSH_PASSWORD_LOGIN is yes or no" ;; esac
[ -f "$KEYS_FILE" ] || fail "KEYS_FILE not found: $KEYS_FILE"
grep -q 'PRIVATE KEY' "$KEYS_FILE" && fail "KEYS_FILE holds a private key: public keys only"
KEYS="$(grep -E '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+|sk-[a-z0-9@.-]+) [A-Za-z0-9+/=]+( .*)?$' "$KEYS_FILE" || true)"
[ -n "$KEYS" ] || fail "KEYS_FILE holds no public key line"
[ "$(grep -cvE '^\s*(#|$)' "$KEYS_FILE")" = "$(printf '%s\n' "$KEYS" | grep -c '')" ] || fail "KEYS_FILE holds a line that is not a public key"

N="$NETBOOT_DIR"; R="$N/root"; T="$N/tftp"; W="$N/work"

check() {  # the state the network start and the write script rely on; read-only
  local bad=0 f
  ok() { echo "   ok: $*"; }
  no() { echo "   FAIL: $*"; bad=1; }
  for f in start4.elf fixup4.dat kernel8.img initramfs8 bcm2711-rpi-4-b.dtb config.txt cmdline.txt; do
    [ -s "$T/$f" ] && ok "boot file $f" || no "boot file $f is missing in $T"
  done
  for f in user-data network-config meta-data; do [ ! -e "$T/$f" ] && ok "no $f in the boot folder" || no "$f lies in $T (it would be served to every device)"; done
  ls "$T" 2>/dev/null | grep -qE '^(pieeprom|recovery\.)' && no "boot chip update files lie in $T" || ok "no boot chip update files in the boot folder"
  grep -q "root=/dev/nfs nfsroot=$SERVER_IP:$R,vers=3,tcp rw ip=$PI_IP::$GATEWAY_IP:$NETMASK:$TEMP_HOSTNAME:eth0:off" "$T/cmdline.txt" 2>/dev/null && ok "cmdline.txt starts from this server" || no "cmdline.txt does not name this server and the Pi's address"
  if command -v lsinitramfs >/dev/null 2>&1; then
    local l; l="$(lsinitramfs "$T/initramfs8" 2>/dev/null || true)"
    for f in nfsmount nfsv3 genet; do grep -q "$f" <<<"$l" && ok "initramfs holds $f" || no "initramfs lacks $f (NFS root or the Pi 4 network driver)"; done
  else echo "   not checked: lsinitramfs is not installed (package initramfs-tools-core), so whether the initramfs can mount NFS is unknown"; fi
  [ "$(awk -F: -v u="$PI_USER" '$1==u{print $3":"$7}' "$R/etc/passwd" 2>/dev/null)" = "1000:/bin/bash" ] && ok "user $PI_USER has ID 1000 and a login shell" || no "user $PI_USER is missing in the root copy, has another ID, or cannot log in (shell)"
  [ -s "$R/home/$PI_USER/.ssh/authorized_keys" ] && [ "$(stat -c '%u %a' "$R/home/$PI_USER/.ssh/authorized_keys")" = "1000 600" ] && ok "authorized_keys of the temporary system" || no "authorized_keys of the temporary system is missing or has wrong rights"
  [ -e "$R/etc/cloud/cloud-init.disabled" ] && ok "cloud-init is off in the temporary system" || no "cloud-init is not switched off in the temporary system"
  grep -qE '^[^#[:space:]]+[[:space:]]+(/|/boot/firmware)[[:space:]]' "$R/etc/fstab" 2>/dev/null && no "fstab of the temporary system still mounts the card" || ok "fstab of the temporary system mounts nothing from the card"
  [ "$(cat "$R/etc/hostname" 2>/dev/null)" = "$TEMP_HOSTNAME" ] && ok "temporary host name" || no "host name of the temporary system is not $TEMP_HOSTNAME"
  ls "$R"/etc/ssh/ssh_host_*_key >/dev/null 2>&1 && ok "host keys of the temporary system" || no "the temporary system has no host keys"
  [ -s "$R/srv/target.img" ] && cmp -s "$R/srv/target.img" "$W/target.img" && ok "the card image lies in the temporary system, equal to the built one" || no "the card image in the temporary system is missing or differs from $W/target.img"
  return $bad
}

if [ "$MODE" = build ]; then
  say "Checks before anything is written"
  [ -r /etc/debian_version ] || fail "not a Debian-family system: package and service names here are Debian's (adapt a copy)"
  for c in curl xz losetup rsync sha256sum ssh-keygen visudo udevadm mount umount usermod systemctl; do command -v "$c" >/dev/null 2>&1 || fail "missing tool: $c"; done
  [ ! -e "$N" ] || fail "$N exists already: look at it, move it away or remove it yourself, then start again"
  free_kb="$(df -Pk "$(dirname "$N")" | awk 'NR==2{print $4}')"
  [ "$free_kb" -ge $((15 * 1024 * 1024)) ] || fail "less than 15 GB free under $(dirname "$N")"
  ip -4 -o addr show 2>/dev/null | grep -qw "$SERVER_IP" || fail "SERVER_IP $SERVER_IP is not an address of this machine"
  echo "   ok"

  say "Download and verify the image"
  install -d -m 755 "$N"; install -d -m 700 "$W"; install -d "$R" "$T" "$W/b" "$W/r"
  cleanup() { umount "$W/b" 2>/dev/null || true; umount "$W/r" 2>/dev/null || true; [ -z "${L:-}" ] || losetup -d "$L" 2>/dev/null || true; }
  trap cleanup EXIT
  curl -fL --proto '=https,http' --progress-bar -o "$W/image.img.xz" "$IMAGE_URL"
  got="$(sha256sum "$W/image.img.xz" | cut -d' ' -f1)"
  [ "$got" = "$IMAGE_SHA256" ] || fail "the image's SHA-256 is $got, not the published $IMAGE_SHA256"
  echo "   SHA-256 equals the published value"
  xz -T0 -dkc "$W/image.img.xz" > "$W/base.img"
  cp "$W/base.img" "$W/target.img"

  say "Temporary system: a copy of the unchanged image"
  L="$(losetup -r -fP --show "$W/base.img")"; udevadm settle
  [ -b "${L}p1" ] && [ -b "${L}p2" ] || fail "the image does not have two partitions"
  mount -o ro,noload "${L}p2" "$W/r"; mount -o ro "${L}p1" "$W/b"
  rsync -aHAX --numeric-ids "$W/r/" "$R/"
  rsync -rt "$W/b/" "$T/"
  umount "$W/b" "$W/r"; losetup -d "$L"; L=""
  old="$(awk -F: '$3==1000{print $1}' "$R/etc/passwd")"
  [ -n "$old" ] || fail "the image has no user with ID 1000"
  GROUPS_CSV="$(awk -F: -v u="$old" '{n=split($4,m,","); for(i=1;i<=n;i++) if(m[i]==u) print $1}' "$R/etc/group" | paste -sd, -)"
  sed -i -E '\#^[^#[:space:]]+[[:space:]]+(/|/boot/firmware)[[:space:]]#d' "$R/etc/fstab"
  install -d "$R/etc/cloud"; touch "$R/etc/cloud/cloud-init.disabled"
  echo "$TEMP_HOSTNAME" > "$R/etc/hostname"
  sed -i '/^127\.0\.1\.1/d' "$R/etc/hosts"; printf '127.0.1.1\t%s\n' "$TEMP_HOSTNAME" >> "$R/etc/hosts"
  if [ "$old" != "$PI_USER" ]; then usermod -R "$R" -l "$PI_USER" -d "/home/$PI_USER" "$old"; [ ! -d "$R/home/$old" ] || mv "$R/home/$old" "$R/home/$PI_USER"; fi
  # The image's default user has no login shell until cloud-init has run, and cloud-init is off here:
  # without this line every login to the temporary system is refused ("This account is currently not available")
  usermod -R "$R" -s /bin/bash "$PI_USER"
  install -d -o 1000 -g 1000 -m 755 "$R/home/$PI_USER"
  install -d -o 1000 -g 1000 -m 700 "$R/home/$PI_USER/.ssh"
  printf '%s\n' "$KEYS" > "$R/home/$PI_USER/.ssh/authorized_keys"
  chown 1000:1000 "$R/home/$PI_USER/.ssh/authorized_keys"; chmod 600 "$R/home/$PI_USER/.ssh/authorized_keys"
  rm -f "$R"/etc/ssh/ssh_host_*; ssh-keygen -A -f "$R" >/dev/null
  # Passwordless sudo in the temporary system only: it has no password and exists for this one job
  printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$PI_USER" > "$R/etc/sudoers.d/010_netboot-temp"
  chmod 440 "$R/etc/sudoers.d/010_netboot-temp"; visudo -cf "$R/etc/sudoers.d/010_netboot-temp" >/dev/null
  install -d "$R/etc/NetworkManager/conf.d"
  printf '[keyfile]\nunmanaged-devices=interface-name:eth0\n' > "$R/etc/NetworkManager/conf.d/90-netboot.conf"   # the kernel set the address; a manager that takes the interface cuts the root file system
  rm -f "$R/etc/resolv.conf"; echo "nameserver $DNS_IP" > "$R/etc/resolv.conf"
  systemctl --root="$R" enable ssh.service >/dev/null 2>&1 || true
  install -d "$R/etc/systemd/system"
  for u in regenerate_ssh_host_keys userconfig rpi-eeprom-update rpi-resize rpi-resize-swap-file resize2fs_once systemd-growfs-root dphys-swapfile; do
    ln -sfn /dev/null "$R/etc/systemd/system/$u.service"   # nothing in the temporary system may touch the card, the boot chip or swap
  done
  ln -sfn /dev/null "$R/etc/systemd/system/apt-daily.timer"
  ln -sfn /dev/null "$R/etc/systemd/system/apt-daily-upgrade.timer"
  install -d "$R/etc/rpi/swap.conf.d"; printf '[Main]\nMechanism=none\n' > "$R/etc/rpi/swap.conf.d/90-netboot.conf"

  say "Card image: only its boot partition changes"
  L="$(losetup -fP --show "$W/target.img")"; udevadm settle; mount "${L}p1" "$W/b"
  cat > "$W/b/user-data" <<UD
#cloud-config
hostname: $NEW_HOSTNAME
manage_etc_hosts: true
timezone: $TIME_ZONE
locale: $LOCALE
keyboard:
  model: pc105
  layout: $KEYBOARD
users:
  - name: $PI_USER
    groups: $GROUPS_CSV
    shell: /bin/bash
    lock_passwd: true
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
$(printf '%s\n' "$KEYS" | sed 's/^/      - /')
enable_ssh: true
ssh_pwauth: $([ "$SSH_PASSWORD_LOGIN" = yes ] && echo true || echo false)
UD
  cat > "$W/b/network-config" <<NC
network:
  version: 2
  ethernets:
    eth0:
      renderer: NetworkManager
      dhcp4: false
      addresses: [$PI_IP/$PREFIX]
      routes:
        - to: default
          via: $GATEWAY_IP
      nameservers:
        addresses: [$DNS_IP]
NC
  id_new="netboot-reinstall-$(date -u +%Y%m%d%H%M%S)"
  if [ -f "$W/b/meta-data" ] && grep -qE '^instance[-_]id:' "$W/b/meta-data"; then sed -i -E "s/^(instance[-_]id:).*/\1 $id_new/" "$W/b/meta-data"; else echo "instance-id: $id_new" >> "$W/b/meta-data"; fi
  # The image's own cloud-init checks the two files. It is an ARM program: on another kind of server it runs
  # only with qemu-user-binfmt installed. Without it the check is skipped and this run says so.
  if [ -x "$R/usr/bin/cloud-init" ] && chroot "$R" /bin/true 2>/dev/null; then
    install -d "$R/tmp/ci"; cp "$W/b/user-data" "$W/b/network-config" "$R/tmp/ci/"
    chroot "$R" cloud-init schema -c /tmp/ci/user-data -t cloud-config || fail "user-data did not pass cloud-init's schema check"
    chroot "$R" cloud-init schema -c /tmp/ci/network-config -t network-config || fail "network-config did not pass cloud-init's schema check"
    rm -r "$R/tmp/ci"
  else
    echo "   NOT CHECKED: user-data and network-config against cloud-init's schema (the image's programs do not run on this server)"
  fi
  umount "$W/b"; sync; losetup -d "$L"; L=""
  install -d "$R/srv"; cp "$W/target.img" "$R/srv/target.img"

  say "Boot folder for the network start"
  rm -f "$T/user-data" "$T/network-config" "$T/meta-data" "$T"/pieeprom* "$T"/recovery.*
  echo "console=tty1 root=/dev/nfs nfsroot=$SERVER_IP:$R,vers=3,tcp rw ip=$PI_IP::$GATEWAY_IP:$NETMASK:$TEMP_HOSTNAME:eth0:off rootwait panic=30" > "$T/cmdline.txt"
  chmod -R a+rX "$T"
  trap - EXIT
fi

say "Checks of the finished build"
check || fail "the build is not usable: see the FAIL lines"
echo
echo "Ready. Nothing is served yet (server-serve.sh does that). Note these for the write script:"
echo "  image bytes:  $(stat -c %s "$W/target.img")"
echo "  image SHA-256: $(sha256sum "$W/target.img" | cut -d' ' -f1)"
echo "Host key of the temporary system, to compare at the first login:"
ssh-keygen -lf "$R/etc/ssh/ssh_host_ed25519_key.pub"
