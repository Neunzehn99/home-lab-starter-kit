#!/bin/sh
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies the listed host config files into ~/stacks/host.
#   Never: copy /etc/ha-mcp-bridge/url (secret path), ha-mcp.env, keys, shadow or any other secret;
#     change a live system file.
# Copies host configs into the repo (no secrets). Files that are not installed
# (for example the optional claude-ro access) are skipped with a note.
# /etc/ha-mcp-bridge/url (secret path) and ha-mcp.env are never copied.
set -e
D="$(cd "$(dirname "$0")" && pwd)"
get() {  # get <live file> <name in host/>
  if sudo test -e "$1"; then
    sudo cp "$1" "$D/$2"
    sudo chown "$(id -u):$(id -g)" "$D/$2"
    # The boot partition is FAT: every file there shows as executable. In the repo they are plain text files.
    case "$1" in /boot/firmware/*) chmod 0644 "$D/$2" ;; esac
  else
    echo "collect: $1 not present, skipped"
  fi
}
get /etc/fstab                                   fstab
get /etc/udev/rules.d/10-ssd-trim.rules          10-ssd-trim.rules
get /etc/systemd/system/fstrim.service.d/10-discard-limit.conf fstrim-10-discard-limit.conf
get /etc/ssh/sshd_config.d/10-hardening.conf     10-hardening.conf
get /etc/systemd/journald.conf.d/size.conf       journald-size.conf
get /etc/systemd/journald.conf.d/persistent.conf persistent.conf
get /boot/firmware/config.txt                    config.txt
get /boot/firmware/cmdline.txt                   cmdline.txt
get /etc/ufw/user.rules                          ufw-user.rules
get /etc/ufw/user6.rules                         ufw-user6.rules
get /etc/ufw/after.rules                         ufw-after.rules
get /etc/sudoers.d/90-timestamp-tty              sudoers-90-timestamp-tty
get /etc/apt/apt.conf.d/20auto-upgrades          20auto-upgrades
get /etc/docker/daemon.json                      docker-daemon.json
get /etc/apt/sources.list.d/docker.sources      docker.sources
get /etc/systemd/timesyncd.conf.d/10-router.conf timesyncd-10-router.conf
get /etc/systemd/system/pihole-teleporter-backup.service pihole-teleporter-backup.service
get /etc/systemd/system/pihole-teleporter-backup.timer   pihole-teleporter-backup.timer
# Claude HA access (claude-ha)
get /etc/ssh/sshd_config.d/21-claude-ha.conf     21-claude-ha.conf
get /etc/ssh/authorized_keys/claude-ha           authorized_keys-claude-ha
get /usr/local/lib/ha-mcp-bridge/ha-mcp-bridge.py ha-mcp-bridge.py
# Claude read-only reports (claude-ro, optional)
get /etc/ssh/sshd_config.d/20-claude-ro.conf     20-claude-ro.conf
get /etc/ssh/authorized_keys/claude-ro           authorized_keys-claude-ro
get /usr/local/sbin/pi-report                    pi-report
get /etc/sudoers.d/20-claude-ro                  sudoers-20-claude-ro
get /etc/pi-report/expected.conf                 pi-report-expected.conf
