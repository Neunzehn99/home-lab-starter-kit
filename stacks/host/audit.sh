#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: nothing.
#   Never: print values (file contents beyond single named keys, environment, command lines, key lines,
#     password hashes, Wi-Fi keys or connection names, remote URLs); drop the final mask filter; write,
#     install, restart or start anything (Docker included); use the network; call docker while the
#     daemon is stopped; run git without --no-optional-locks.
# audit.sh: read-only inventory of an existing Raspberry Pi before the Home Lab Starter Kit takes it
# over (MODE=adopt, step 1.4). Runs before the kit is rendered, so it has no placeholders.
#
#   sudo bash ~/audit.sh          as the Pi's admin user via sudo; paste the whole output to Claude
#
# Prints names, states, versions and ports, never values: no file contents except single named keys,
# no environment variables, no process command lines, no authorized_keys lines or comments, no password
# hashes, no Wi-Fi keys or connection names, no remote URLs, no fstab options, nothing from cron,
# compose, .env, pihole.toml, setupVars.conf or secrets.yaml. A last filter masks every run of 40 or
# more token-like characters (sha256 digests excepted).
# Changes nothing, installs nothing, uses no network, never starts a stopped service (Docker included).
# Ends with findings: BLOCKER (adopt cannot run), REBUILD (rebuild recommended for that part),
# DECIDE (needs a decision before adopt), INFO. On a 32-bit system or an older release (a rebuild either
# way) it still lists ports, Docker, containers, Pi-hole, Home Assistant and other services for the rebuild.
#
#   sudo bash ~/audit.sh --docs   documentation only (docs mode): any Debian-family host, Pi or not,
#                                 32-bit or old releases included; nothing about adopting the host
#
# Docs mode runs every section and adds container mounts and networks (names and paths), Docker networks
# (driver, subnet, gateway, parent interface) and Pi-hole's dns.upstreams. Findings are RISK
# (security-relevant, becomes an Open Tasks entry) or NOTE (worth documenting); none is an action.
# shellcheck disable=SC2088,SC2016  # literal ~/stacks in messages; Go templates in single quotes
set -uo pipefail
export LC_ALL=C
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
umask 077
AUDIT_VERSION=1.1.4
DOCS=no

case "${1:-}" in
  "") ;;
  --docs) DOCS=yes ;;
  -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
  *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || { echo "one option at most (see --help)" >&2; exit 2; }
[ "$(id -u)" -eq 0 ] || { echo "run with sudo: sudo bash $0" >&2; exit 1; }

OWNER="${SUDO_USER:-}"; [ "$OWNER" = root ] && OWNER=""
OWNER_HOME=""
FIND=()
DOCKER_UP=no
INVENTORY=no   # yes after a BLOCKER that still allows the inventory (os.arch, os.release)
# Containers (filled by s_containers): one entry per container, fields separated by |
CTR=()

finding() {          # category, id, text [, docs: "RISK|text" or "NOTE|text"] (no | in the texts)
  # Docs mode: only findings with a docs version count, under their docs category and text
  if [ "$DOCS" = yes ]; then
    [ -n "${4:-}" ] || return 0
    FIND+=("${4%%|*}|$2|${4#*|}"); return 0
  fi
  # Inventory only: keep what the rebuild decision needs, drop findings about adopting this system
  if [ "$INVENTORY" = yes ] && [ "$1" != BLOCKER ] && [ "$1" != REBUILD ]; then
    case "$2" in pihole.*|ha.*|svc.*|remote.*|cron.*|docker.down) ;; *) return 0 ;; esac
  fi
  FIND+=("$1|$2|$3")
}
sec()  { printf '\n== %s\n' "$1"; }
# kit_stage_done <stage>: 0 when the kit's setup-base.sh has finished that stage on this Pi (second audit after adopt)
kit_stage_done() { [ -r /var/lib/home-lab-kit/state ] && awk -v s="$1" '$1 == s || $1 == s "-partial" { l = $1 } END { exit !(l == s) }' /var/lib/home-lab-kit/state 2>/dev/null; }
HA_SEEN=no
kv()   { printf '   %s: %s\n' "$1" "$2"; }
have() { command -v "$1" >/dev/null 2>&1; }
osr()  { sed -nE "s/^$1=\"?([^\"]*)\"?\$/\\1/p" /etc/os-release 2>/dev/null | head -n 1; }
pkgv() { local v; v="$(pkg "$1")"; printf '%s' "${v:-not installed}"; }
pkg()  { dpkg-query -W -f='${db:Status-Abbrev} ${Version}\n' "$1" 2>/dev/null | awk '$1 ~ /^ii/{print $2; exit}'; }
# unit_state <unit>: "active, enabled" style, or empty when the unit does not exist
unit_state() {
  local load act file
  load="$(systemctl show -p LoadState --value "$1" 2>/dev/null)"
  [ "$load" = loaded ] || return 0
  act="$(systemctl show -p ActiveState --value "$1" 2>/dev/null)"
  file="$(systemctl show -p UnitFileState --value "$1" 2>/dev/null)"
  printf '%s, %s' "${act:-?}" "${file:-?}"
}
in_list() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }

# Last line of defence: mask runs of 40+ token-like characters. A sha256 digest is split in two
# before the check (so it stays readable) and joined again after it. "/" and "." are separators,
# so paths and image names are never masked.
mask() {
  sed -E -e 's/sha256:([0-9a-f]{32})([0-9a-f]{32})/sha256:\1\x01\2/g' \
         -e 's/[A-Za-z0-9+=_-]{40,}/[masked]/g' \
         -e 's/\x01//g'
}

# ---------------------------------------------------------------- system
s_system() {
  sec "System"
  local model id code pretty arch kernel memmb tgt
  model="$( { tr -d '\0' </proc/device-tree/model; } 2>/dev/null )"
  id="$(osr ID)"; code="$(osr VERSION_CODENAME)"; pretty="$(osr PRETTY_NAME)"
  if have dpkg; then arch="$(dpkg --print-architecture)"; else arch="$(uname -m)"; fi
  kernel="$(uname -r)"
  memmb="$(awk '/^MemTotal:/{printf "%d", $2/1024}' /proc/meminfo 2>/dev/null)"
  kv "board" "${model:-unknown}"
  kv "os" "${pretty:-unknown} (id ${id:-?}, codename ${code:-?})"
  kv "Raspberry Pi OS marker (/etc/rpi-issue)" "$([ -f /etc/rpi-issue ] && echo yes || echo no)"
  kv "architecture" "$arch"
  kv "kernel" "$kernel"
  kv "hostname" "$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null)"
  kv "memory" "${memmb:-?} MB"
  if [ "$DOCS" = yes ]; then s_system_docs "$id" "$code" "$pretty" "$arch"; return $?; fi
  case "$id" in
    haos) finding BLOCKER os.haos "Home Assistant OS, not Raspberry Pi OS: adopt cannot run here. Options: docs only (HA stays where it is), or a rebuild on Raspberry Pi OS with HA restored from a backup"; return 1 ;;
    alpine) finding BLOCKER os.notdebian "Alpine Linux: probably the SSH add-on of Home Assistant OS, not the Pi's own system. Adopt cannot run here (options as for Home Assistant OS)"; return 1 ;;
    debian) ;;
    *) finding BLOCKER os.notdebian "${pretty:-unknown system}: adopt runs on Raspberry Pi OS 64-bit only. Docs mode and single parts of the kit work on other systems"; return 1 ;;
  esac
  [ -f /etc/rpi-issue ] || [[ "$model" == Raspberry* ]] || { finding BLOCKER os.board "not a Raspberry Pi (${model:-unknown board}): adopt runs on a Raspberry Pi only. Docs mode and single parts of the kit work on other hardware"; return 1; }
  [ -f /etc/rpi-issue ] || finding DECIDE os.rpios "Debian without the Raspberry Pi OS marker: the kit is tested on Raspberry Pi OS only"
  [ "$arch" = arm64 ] || { finding BLOCKER os.arch "architecture $arch: the kit needs the 64-bit OS (arm64); a 32-bit system means a rebuild"; return 2; }
  case "$code" in
    trixie) ;;
    bookworm) finding DECIDE os.bookworm "Bookworm: adopt only detects it and is untested there. Continue knowingly, or rebuild on Trixie" ;;
    *) finding BLOCKER os.release "release ${code:-unknown}: adopt supports Trixie (tested path) and Bookworm (detection only), so this means a rebuild on Trixie"; return 2 ;;
  esac
  if [ -n "$memmb" ] && [ "$memmb" -lt 1900 ]; then finding INFO hw.ram "${memmb} MB RAM: enough for Pi-hole alone, tight once Home Assistant runs next to it; fine for a test board"; fi
  tgt="$(systemctl get-default 2>/dev/null)"
  kv "default target" "${tgt:-?}"
  [ "$tgt" = graphical.target ] && finding INFO os.desktop "desktop system (graphical.target): the kit is built for Lite; the desktop stays but adds packages and services"
  kv "unattended-upgrades" "$(pkgv unattended-upgrades)"
  return 0
}

# Docs mode: document any Debian-family system; stop only where there is no Debian system to read
s_system_docs() {  # id, codename, pretty name, architecture
  local like tgt
  like="$(osr ID_LIKE)"
  case "$1" in
    haos) finding NOTE os.haos "" "NOTE|Home Assistant OS: this audit cannot read it; document it from the Home Assistant UI (Settings, System) instead"; return 1 ;;
    alpine) finding NOTE os.notdebian "" "NOTE|Alpine Linux, probably the SSH add-on of Home Assistant OS and not the host itself: this audit cannot read it"; return 1 ;;
    debian|raspbian) ;;
    *) in_list debian "$like" || { finding NOTE os.notdebian "" "NOTE|${3:-unknown system} is not Debian-family: this audit cannot read it; document the host from the interview"; return 1; } ;;
  esac
  case "$4" in arm64|amd64) ;; *) finding NOTE os.arch "" "NOTE|architecture $4 (32-bit): many current images no longer ship for it, and moving to 64-bit means a reinstall" ;; esac
  # Debian releases only (another ID_LIKE=debian system keeps its own support dates)
  case "$1:$2" in
    debian:bookworm|raspbian:bookworm) finding NOTE os.bookworm.lts "" "NOTE|Debian 12 (bookworm): regular security support ended in July 2026; Debian LTS covers it until 2028-06-30. Plan the move to Debian 13 (trixie)" ;;
    debian:trixie|raspbian:trixie) ;;
    debian:*|raspbian:*) finding RISK os.eol "" "RISK|${3:-release ${2:-unknown}}: Debian no longer ships security updates for this release (bullseye LTS ended 2026-08-31, older releases earlier)" ;;
  esac
  tgt="$(systemctl get-default 2>/dev/null)"
  kv "default target" "${tgt:-?}"
  [ "$tgt" = graphical.target ] && finding INFO os.desktop "" "NOTE|desktop system (graphical.target): more packages and services than a Lite system"
  kv "unattended-upgrades" "$(pkgv unattended-upgrades)"
  [ -n "$(pkg unattended-upgrades)" ] || finding INFO os.noautoupdates "" "NOTE|unattended-upgrades is not installed: security updates are installed only by hand"
  return 0
}

# ---------------------------------------------------------------- users and login
keys_summary() {  # authorized_keys content on stdin -> "ssh-ed25519 x1, ssh-rsa x2 (1 with options)"
  awk 'BEGIN { split("ssh-ed25519 ssh-rsa ssh-dss ecdsa-sha2-nistp256 ecdsa-sha2-nistp384 ecdsa-sha2-nistp521 sk-ssh-ed25519@openssh.com sk-ecdsa-sha2-nistp256@openssh.com", t, " "); for (i in t) T[t[i]] = 1 }
       /^[[:space:]]*(#|$)/ { next }
       { for (i = 1; i <= NF; i++) if ($i in T) { c[$i]++; n++; if (i > 1) o++; next }; u++ }
       END { s = ""; for (k in c) s = s (s == "" ? "" : ", ") k " x" c[k]; if (n == 0) s = "none";
             if (o) s = s " (" o " with options)"; if (u) s = s " (" u " lines not recognised)"; print s }'
}

s_users() {
  sec "Users and login"
  local akf uakf sshd_ok=no u uid home shell st grp keys p f files sudoers=""
  akf="$(sshd -T 2>/dev/null | awk '$1 == "authorizedkeysfile" { $1 = ""; sub(/^ /, ""); print; exit }')"
  if [ -n "$akf" ]; then sshd_ok=yes; else akf=".ssh/authorized_keys .ssh/authorized_keys2"; fi
  kv "audit run by (sudo)" "${OWNER:-root directly, admin user unknown}"
  # An audit file describes this system in detail: one left in another account's home is forgotten there
  local lf=""
  for f in /home/*/audit.sh /home/*/audit.txt; do
    [ -e "$f" ] || continue
    case "$f" in "${OWNER_HOME:-/nonexistent}"/*) continue ;; esac
    lf="$lf $f"
  done
  [ -z "$lf" ] || finding INFO run.leftover "audit files of an earlier run are still in another account's home:$lf. Remove them in a deletion box of their own (they describe this system)" "NOTE|audit files of an earlier run are still in another account's home:$lf (they describe this host in detail)"
  [ -n "$OWNER" ] || finding DECIDE run.owner "the audit ran as root directly: run it again as the admin user with sudo, so the admin user and ~/stacks can be checked" "NOTE|the audit ran as root directly: run it again as the admin user with sudo, so the admin user and its compose folders can be checked"
  printf '   %-16s %6s  %-8s %-14s %-18s %s\n' user uid password shell groups "authorized keys"
  while IFS=: read -r u _ uid _ _ home shell; do
    [[ "$uid" =~ ^[0-9]+$ ]] || continue
    if ! { [ "$uid" -eq 0 ] || { [ "$uid" -ge 1000 ] && [ "$uid" -lt 60000 ]; }; }; then
      case "$shell" in */nologin|*/false|/bin/sync|"") continue ;; esac
    fi
    case "$(passwd -S "$u" 2>/dev/null | awk '{print $2}')" in
      P) st='set' ;; L) st=locked ;; NP) st=NONE ;; *) st=unknown ;;
    esac
    grp="$(id -nG "$u" 2>/dev/null | tr ' ' '\n' | grep -xE 'sudo|docker|adm|wheel' | tr '\n' ',' | sed 's/,$//')"
    files=""
    # AuthorizedKeysFile as sshd resolves it for this user (Match User blocks applied), else the global value
    uakf=""
    [ "$sshd_ok" = yes ] && uakf="$(sshd -T -C "user=$u,host=localhost,addr=127.0.0.1" 2>/dev/null | awk '$1 == "authorizedkeysfile" { $1 = ""; sub(/^ /, ""); print; exit }')"
    for p in ${uakf:-$akf}; do
      p="${p//%%/$'\001'}"; p="${p//%h/$home}"; p="${p//%u/$u}"; p="${p//$'\001'/%}"
      [ "${p#/}" = "$p" ] && p="$home/$p"
      [ -f "$p" ] && files="$files $p"
    done
    if [ -n "$files" ]; then
      # shellcheck disable=SC2086  # word splitting of the file list is intended
      keys="$(cat $files 2>/dev/null | keys_summary)"
    else keys=none; fi
    printf '   %-16s %6s  %-8s %-14s %-18s %s\n' "$u" "$uid" "$st" "${shell##*/}" "${grp:--}" "$keys"
    case "$shell" in */nologin|*/false) ;; *) [ "$st" = NONE ] && finding DECIDE "user.nopass.$u" "account $u has no password at all (console login without one)" "RISK|account $u has no password at all (console login without one)" ;; esac
    [ "$uid" -eq 0 ] && [ "$u" != root ] && finding DECIDE "user.uid0.$u" "account $u has uid 0 (a second root)" "RISK|account $u has uid 0 (a second root)"
    [ "$u" = root ] && [ "$keys" != none ] && finding DECIDE user.rootkeys "root has authorized SSH keys: the kit logs in as the admin user only" "RISK|root has authorized SSH keys (direct root login with a key)"
    [ "$u" != root ] && [ "$u" != "$OWNER" ] && in_list sudo "${grp//,/ }" && sudoers="$sudoers $u"
    if [ -n "$OWNER" ] && [ "$u" = "$OWNER" ]; then
      in_list sudo "${grp//,/ }" || finding DECIDE user.nosudo "$u is not in group sudo (sudo works through another rule): the kit's sudo stage needs the group"
      [ "$keys" = none ] && finding INFO user.nokeys "$u has no SSH keys yet: logs in with a password; Phase 2 sets up keys"
    fi
  done < /etc/passwd
  if grep -qisE '^[[:space:]]*Match[[:space:]].*(Address|Host|LocalAddress|LocalPort|RDomain)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; then
    kv "authorized keys" "resolved for a local connection; Match blocks by address or host can point elsewhere"
  fi
  [ -n "$sudoers" ] && finding INFO user.sudo "other users in group sudo:$sudoers" "NOTE|other users in group sudo:$sudoers"
  [ "$OWNER" = pi ] && finding DECIDE user.pi "the admin user is pi: the kit does not accept pi as admin name (decide with Claude: new admin user, or docs only)"
  for u in claude-ha claude-ro; do getent passwd "$u" >/dev/null && finding DECIDE "user.$u" "user $u exists already (the kit creates it): find out where it came from first"; done
  [ "$DOCS" = yes ] && return 0
  f="$(getent passwd 950 | cut -d: -f1)"
  kv "uid 950 (kit default for claude-ha)" "${f:-free}"
  [ -n "$f" ] && finding INFO user.uid950 "uid 950 is taken by $f: choose another CLAUDE_HA_UID in 1.6"
}

# ---------------------------------------------------------------- sudo
s_sudo() {
  sec "sudo"
  local f names="" nop who
  for f in /etc/sudoers.d/*; do
    [ -e "$f" ] || continue
    f="${f##*/}"
    case "$f" in *.*|*~) names="$names $f(ignored by sudo)" ;; *) names="$names $f" ;; esac
  done
  names="${names# }"; kv "sudoers.d files" "${names:-none}"
  nop="$(cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null | grep -vE '^[[:space:]]*(#|Defaults|$)' | grep -w NOPASSWD | awk '{print $1}' | sort -u | tr '\n' ' ')"
  nop="${nop% }"; kv "NOPASSWD rules for" "${nop:-nobody}"
  kv "timestamp_type=tty set" "$(grep -hsE '^[[:space:]]*Defaults.*timestamp_type[[:space:]]*=[[:space:]]*tty' /etc/sudoers /etc/sudoers.d/* >/dev/null && echo yes || echo no)"
  # Per user: ALL (or an alias, or anything that is not a plain path) counts as full root; otherwise the command paths
  declare -A NOPC=()
  while IFS='|' read -r who cmds; do
    [ -n "$who" ] || continue
    if [ "$cmds" = ALL ] || [ "${NOPC[$who]:-}" = ALL ]; then NOPC[$who]=ALL
    else NOPC[$who]="$(tr ' ' '\n' <<<"${NOPC[$who]:-} $cmds" | grep -v '^$' | sort -u | tr '\n' ' ')"; NOPC[$who]="${NOPC[$who]% }"; fi
  done < <(cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null | grep -vE '^[[:space:]]*(#|Defaults|$)' | grep -w NOPASSWD | awk '
    { who = $1; s = $0; sub(/^.*NOPASSWD:[[:space:]]*/, "", s)
      while (match(s, /^[A-Z_]+:[[:space:]]*/)) s = substr(s, RLENGTH + 1)
      n = split(s, c, ","); full = 0; paths = ""
      for (i = 1; i <= n; i++) { split(c[i], w, " "); x = w[1]
        if (x == "" ) continue
        if (x !~ /^\/[A-Za-z0-9._\/+-]+$/) { full = 1; break }
        paths = paths " " x }
      printf "%s|%s\n", who, (full ? "ALL" : substr(paths, 2)) }')
  for who in $nop; do
    if [ "${NOPC[$who]:-ALL}" != ALL ]; then
      kv "NOPASSWD for $who" "only ${NOPC[$who]}"
      if [ -n "$OWNER" ] && [ "$who" = "$OWNER" ]; then
        finding INFO sudo.nopasswd.owner "$who has sudo without password for named commands (${NOPC[$who]}): the kit's sudo stage removes the rule (asked first)" "NOTE|$who may run only these commands with sudo without password: ${NOPC[$who]}"
      else
        finding DECIDE "sudo.nopasswd.$who" "$who has sudo without password for named commands only (${NOPC[$who]}): find out what needs it before the sudo stage" "NOTE|$who may run only these commands with sudo without password: ${NOPC[$who]}"
      fi
    elif [ -n "$OWNER" ] && [ "$who" = "$OWNER" ]; then
      finding INFO sudo.nopasswd.owner "$who has sudo without password: the kit's sudo stage removes the rule (asked first)" "RISK|$who has sudo without password: whoever gets this account is root"
    else
      finding DECIDE "sudo.nopasswd.$who" "$who has sudo without password: find out what needs it before the sudo stage" "RISK|$who has sudo without password: whoever gets this account is root"
    fi
  done
}

# ---------------------------------------------------------------- ssh
s_ssh() {
  sec "SSH"
  local t keys v d before="" order=""
  kv "ssh.service" "$(unit_state ssh.service)"
  kv "ssh.socket" "$(unit_state ssh.socket)"
  t="$(sshd -T 2>/dev/null)"
  if [ -z "$t" ]; then
    kv "sshd -T" "failed"; finding INFO ssh.T "sshd -T printed nothing (config error or OpenSSH missing)" "NOTE|sshd -T printed nothing (config error or OpenSSH missing)"
  else
    keys="port listenaddress permitrootlogin passwordauthentication kbdinteractiveauthentication pubkeyauthentication authenticationmethods allowusers allowgroups denyusers denygroups maxauthtries x11forwarding allowagentforwarding allowtcpforwarding permittunnel gatewayports authorizedkeysfile"
    for v in $keys; do
      printf '%s\n' "$t" | awk -v k="$v" '$1 == k { $1 = ""; sub(/^ /, ""); printf "   %s: %s\n", k, $0; f = 1 } END { if (!f) printf "   %s: (not set)\n", k }'
    done
    grep -qx 'passwordauthentication yes' <<<"$t" && finding INFO ssh.password "password login is on: the sshd stage turns it off after keys work (asked first)" "RISK|SSH accepts passwords: keys only is safer"
    grep -qx 'permitrootlogin yes' <<<"$t" && finding INFO ssh.rootlogin "root may log in with a password: the sshd stage changes it (asked first)" "RISK|root may log in over SSH with a password"
    if [ "$OWNER" = pi ] && grep -qE '^(allowusers|allowgroups) ' <<<"$t"; then
      finding INFO ssh.allowlist "sshd lets only listed users or groups log in (allowusers, allowgroups above): a new admin user cannot log in until it is added there (step A.3 has the box for AllowUsers)"
    fi
    v="$(printf '%s\n' "$t" | awk '$1 == "port" { printf "%s ", $2 }')"
    [ "$v" = "22 " ] || finding DECIDE ssh.port "SSH listens on port(s) ${v% }: the kit expects 22 (firewall rule and SSH config)"
  fi
  # Drop-ins in the order sshd reads them; the first value of a setting wins
  for d in /etc/ssh/sshd_config.d/*; do   # glob order is byte order under LC_ALL=C, as sshd reads them
    [ -e "$d" ] || continue
    d="${d##*/}"; order="$order $d"
    case "$d" in *.conf) [[ "$d" < "10-hardening.conf" ]] && before="$before $d" ;; esac
  done
  order="${order# }"; kv "sshd_config.d (read order)" "${order:-none}"
  kv "Match blocks" "$(cat /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | grep -cE '^[[:space:]]*Match[[:space:]]')"
  [ -n "$before" ] && finding DECIDE ssh.dropin.order "drop-in(s)$before sort before the kit's 10-hardening.conf and win for every setting they contain"
  v="$(grep -vE '^[[:space:]]*(#|$)' /etc/ssh/sshd_config 2>/dev/null | head -n 1 | awk '{print tolower($1)}')"
  [ ! -f /etc/ssh/sshd_config ] || [ "$v" = include ] || finding DECIDE ssh.include "sshd_config has settings before its Include line: those win over every drop-in" "NOTE|sshd_config has settings before its Include line: those win over every drop-in"
}

# ---------------------------------------------------------------- network
s_network() {
  sec "Network"
  local veth gw uuid typ dev m dns n6 self=no
  veth="$(ip -br link 2>/dev/null | awk '$1 ~ /^veth/' | wc -l)"
  ip -br link 2>/dev/null | awk '$1 != "lo" && $1 !~ /^veth/ { sub(/@.*/, "", $1); printf "   link: %s %s\n", $1, $2 }'
  [ "$veth" -gt 0 ] && kv "veth (container) links" "$veth"
  ip -4 -o addr show scope global 2>/dev/null | awk '{ printf "   ipv4: %s %s\n", $2, $4 }'
  gw="$(ip route show default 2>/dev/null | awk '{ for (i = 1; i < NF; i++) { if ($i == "via") v = $(i + 1); if ($i == "dev") d = $(i + 1) }; r = r (r == "" ? "" : "; ") d " via " v } END { printf "%s", r }')"
  kv "default route" "${gw:-none}"
  dns="$(awk '/^nameserver/ { printf "%s ", $2 }' /etc/resolv.conf 2>/dev/null)"
  kv "host DNS (resolv.conf)" "${dns:-none}"
  n6="$(ip -6 -o addr show scope global 2>/dev/null | wc -l)"
  kv "global IPv6 addresses" "$n6"
  if systemctl is-active --quiet NetworkManager 2>/dev/null; then
    kv "network config" "NetworkManager"
    # By UUID, never by name (connection names of Wi-Fi are often the network name)
    while IFS=: read -r uuid typ dev; do
      [ -n "$uuid" ] || continue
      m="$(nmcli -g ipv4.method con show "$uuid" 2>/dev/null)"
      printf '   connection on %s: type %s, ipv4 %s\n' "${dev:-?}" "${typ##*-}" "${m:-?}"
      [ "$m" = manual ] && finding INFO "net.static.${dev}" "$dev has a fixed address set on the Pi: the kit uses a router reservation; the setting stays unless you decide otherwise" "NOTE|$dev has a fixed address set on the host, not by a router reservation"
      case "$typ" in *wireless*) finding INFO net.wifi "the Pi is on Wi-Fi ($dev): a cable is strongly preferred for the home's DNS" "NOTE|the host is on Wi-Fi ($dev): a cable is more reliable for a DNS server" ;; esac
    done < <(nmcli -t -f UUID,TYPE,DEVICE con show --active 2>/dev/null | grep -vE ':(lo|docker[0-9]*|br-[^:]*|veth[^:]*)$')
  elif systemctl is-active --quiet dhcpcd 2>/dev/null; then
    kv "network config" "dhcpcd$(grep -qsE '^[[:space:]]*static[[:space:]]+ip_address' /etc/dhcpcd.conf && echo ', static address set')"
    finding DECIDE net.nonm "dhcpcd instead of NetworkManager: setup-base expects NetworkManager"
  else
    kv "network config" "$(grep -hsE '^[[:space:]]*iface[[:space:]]' /etc/network/interfaces /etc/network/interfaces.d/* | awk '$2 != "lo" { printf "ifupdown %s %s; ", $2, $4 }')"
    finding DECIDE net.nonm "no NetworkManager: setup-base expects it"
  fi
  for m in $dns; do
    case "$m" in 127.0.0.1|::1) self=yes ;; esac
    grep -qF " $m/" <<<"$(ip -o addr show 2>/dev/null)" && self=yes
  done
  [ "$self" = yes ] && finding INFO net.selfdns "the host resolves through itself (Pi-hole on the Pi): the kit points the host at Quad9 (part of the DNS question, asked first)" "NOTE|the host resolves through itself: when Pi-hole is down, the host has no DNS either (updates, image pulls)"
  [ "$(ip route show default 2>/dev/null | wc -l)" -gt 1 ] && finding INFO net.routes "more than one default route" "NOTE|more than one default route"
}

# ---------------------------------------------------------------- ports
s_ports() {
  sec "Listening ports (protocol, address, port, process)"
  local out lan p
  out="$(ss -H -lntup 2>/dev/null | awk '{
      proto = $1; loc = $5; port = loc; sub(/.*:/, "", port); addr = loc; sub(/:[^:]*$/, "", addr)
      n = split($0, a, "\""); names = ""; delete seen
      for (i = 2; i <= n; i += 2) if (!(a[i] in seen)) { seen[a[i]] = 1; gsub(/ /, "_", a[i]); names = names (names == "" ? "" : ",") a[i] }
      printf "%s %s %s %s\n", proto, addr, port, (names == "" ? "-" : names) }' | sort -u -k3,3n -k1,1 -k2,2)"
  if [ -z "$out" ]; then kv "ports" "none found (ss missing or nothing listening)"; return 0; fi
  printf '%s\n' "$out" | awk '{ printf "   %-4s %-26s %-6s %s\n", $1, $2, $3, $4 }'
  lan="$(printf '%s\n' "$out" | awk '$2 !~ /^(127\.|\[::1\]|::1)/ && $2 !~ /%lo$/ { print $1 "/" $3 }' | sort -u | tr '\n' ' ')"
  printf '   (ports published by Docker without docker-proxy do not show here: see Containers)\n'
  local lantext="Each one goes to LAN_PORTS= or closed: before the firewall stage"
  if kit_stage_done ufw; then lantext="The kit's firewall stage has run: the decisions are LAN_PORTS in setup.conf, and only a port that is new since then needs one"; fi
  [ -n "$lan" ] && finding INFO ports.lan "listening on network addresses: ${lan% } (UFW and Docker decide what is reachable). $lantext" "NOTE|listening on network addresses: ${lan% } (UFW and Docker decide what is reachable)"
  while read -r p; do
    finding DECIDE "ports.plain.${p%%(*}" "port $p: remote desktop or plain-text login service" "RISK|port $p: remote desktop or plain-text login service"
  done < <(printf '%s\n' "$out" | awk '$2 !~ /^(127\.|\[::1\]|::1)/ && ($3 == 21 || $3 == 23 || $3 == 3389 || ($3 >= 5900 && $3 <= 5903)) { print $3 "(" $4 ")" }' | sort -u)
}

# ---------------------------------------------------------------- firewall
s_firewall() {
  sec "Firewall"
  local st tabs n num wide
  if have ufw; then
    st="$(ufw status 2>/dev/null | head -n 1)"
    kv "ufw" "${st:-unknown}"
    kv "ufw IPv6 (IPV6= in /etc/default/ufw)" "$(sed -nE 's/^IPV6=([a-z]+).*/\1/p' /etc/default/ufw 2>/dev/null | head -n 1)"
    if [ "$st" = "Status: active" ]; then
      num="$(ufw status numbered 2>/dev/null | grep -E '^\[' | sed -E 's/[[:space:]]*#.*$//')"
      [ -z "$num" ] || printf '%s\n' "$num" | sed 's/^/   /'
      if kit_stage_done ufw; then finding INFO fw.ufw.on "UFW is active and the kit's firewall stage has run: the rules above are its result" "NOTE|UFW is active (rules above)"
      else finding INFO fw.ufw.on "UFW is active: the firewall stage keeps its rules, adds the kit's rules for the home network and asks per listening port; every existing rule that lets traffic in from more than the home network is held there (fw.rule.<code>)" "NOTE|UFW is active (rules above)"; fi
      # Rules without a source address let traffic in from every network the host is on, over IPv4 and IPv6
      wide="$(printf '%s\n' "$num" | sed -E 's/^\[ *[0-9]+\] *//' | awk -F'  +' '$2 ~ /^(ALLOW|LIMIT)/ && $3 ~ /^Anywhere/ && $1 !~ / on lo/ && $3 !~ / on lo/ { print $1 }' | sort -u | tr '\n' ',' | sed 's/,$//; s/,/, /g')"
      [ -z "$wide" ] || finding INFO fw.ufw.wide "UFW lets traffic in from anywhere, not only from the home network, to: $wide. The firewall stage holds each such rule until it is decided" "NOTE|UFW lets traffic in from any source address (not limited to the local network) to: $wide"
    else
      finding INFO fw.ufw.off "UFW is installed but not active" "NOTE|UFW is installed but not active"
    fi
  else kv "ufw" "not installed"; fi
  if have nft; then
    tabs="$(nft list tables 2>/dev/null | awk '{ printf "%s %s; ", $2, $3 }')"
    kv "nftables tables" "${tabs:-none}"
    n="$(nft list tables 2>/dev/null | awk '$3 !~ /^(filter|nat|mangle|raw|security)$/ { printf "%s %s ", $2, $3 }')"
    [ -n "$n" ] && finding DECIDE fw.nft "nftables tables not made by iptables, UFW or Docker: ${n% }. Two firewalls on one host: keep one" "NOTE|nftables tables not made by iptables, UFW or Docker: ${n% }"
  fi
  for st in iptables-persistent netfilter-persistent firewalld; do
    n="$(pkg "$st")"; [ -n "$n" ] || continue
    kv "$st" "installed ($(unit_state "$st.service"))"
    finding DECIDE "fw.$st" "$st is installed: a second firewall layer next to UFW; keep one" "NOTE|$st is installed (saved firewall rules)"
  done
  if have iptables; then
    # Docker's own default rule (-j RETURN) is not counted
    n="$(iptables -S DOCKER-USER 2>/dev/null | grep '^-A' | grep -cvx -- '-A DOCKER-USER -j RETURN')"
    kv "DOCKER-USER rules (IPv4)" "$(iptables -S DOCKER-USER >/dev/null 2>&1 && echo "$n" || echo 'no chain')"
    [ "${n:-0}" -gt 0 ] && finding INFO fw.dockeruser "$n rule(s) in DOCKER-USER already: ha-mcp's egress block adds its own there" "NOTE|$n rule(s) in the DOCKER-USER chain"
  fi
}

# ---------------------------------------------------------------- docker
s_docker() {
  sec "Docker"
  local p v f origin keys any=no
  for p in docker-ce docker.io docker-compose-plugin docker-compose podman containerd.io; do
    v="$(pkg "$p")"; [ -n "$v" ] && { kv "package $p" "$v"; any=yes; }
  done
  if have snap && snap list docker >/dev/null 2>&1; then kv "snap" "docker installed as a snap"; any=yes
    finding DECIDE docker.snap "Docker from snap: the kit does not support it (move to the apt package or rebuild)" "NOTE|Docker installed as a snap"; fi
  [ "$any" = yes ] || { kv "docker" "not installed"; finding INFO docker.none "no Docker: the base stage installs it from Docker's apt repository"; return 0; }
  if [ -n "$(pkg docker-ce)" ]; then
    origin="$(apt-cache policy docker-ce 2>/dev/null | awk '/^ \*\*\* /{f = 1; next} f && /^ +[0-9]+ /{ print $2; exit }')"
    case "$origin" in
      http*://*) origin="${origin#*://}"; origin="${origin%%/*}" ;;
      /var/lib/dpkg/status) origin="no repository (installed from a .deb file)" ;;
    esac
    kv "docker-ce origin" "${origin:-unknown}"
  fi
  [ -n "$(pkg docker.io)" ] && finding INFO docker.debian "Docker from Debian's docker.io package: the kit uses Docker's repository; switched only on request" "NOTE|Docker from Debian's docker.io package, which lags behind Docker's own repository"
  f=""; for p in /etc/apt/sources.list.d/*[Dd]ocker*; do [ -e "$p" ] && f="$f ${p##*/}"; done
  f="${f# }"; kv "repository files" "${f:-none}"
  f=""; for p in /etc/apt/keyrings/*[Dd]ocker* /usr/share/keyrings/*[Dd]ocker*; do [ -e "$p" ] && f="$f $p"; done
  f="${f# }"; kv "keyrings" "${f:-none}"
  [ -e /etc/apt/sources.list.d/docker.list ] && finding DECIDE docker.list "docker.list from the older install method (get.docker.com): setup-base stops on it until the repository switch is decided"
  if [ -f /etc/docker/daemon.json ]; then
    if have python3; then
      keys="$(python3 -c 'import json,sys
try:
    d = json.load(open(sys.argv[1]))
    print(" ".join(sorted(d)) if isinstance(d, dict) else "not a JSON object")
except Exception:
    print("not readable as JSON")' /etc/docker/daemon.json 2>/dev/null)"
    else keys="(python3 missing: key names not read)"; fi
    kv "daemon.json keys" "${keys:-none}"
    if kit_stage_done base; then finding INFO docker.daemonjson "daemon.json exists and the kit's base stage has run: it is the kit's version, or the one kept on purpose (KEEP in setup.conf)"
    else finding INFO docker.daemonjson "daemon.json exists: the base stage shows the kit's version as a diff and replaces it only with --accept"; fi
  else kv "daemon.json" "none"; fi
  kv "docker.service" "$(unit_state docker.service)"
  kv "docker.socket" "$(unit_state docker.socket)"
  # Never call the docker CLI while the daemon is stopped: docker.socket would start it.
  if systemctl is-active --quiet docker.service 2>/dev/null; then
    DOCKER_UP=yes
    kv "server version" "$(docker version --format '{{.Server.Version}}' 2>/dev/null)"
    kv "compose plugin" "$(docker compose version --short 2>/dev/null || echo none)"
  else
    finding DECIDE docker.down "Docker is installed but not running: containers were not listed (the audit never starts it)" "NOTE|Docker is installed but not running: containers were not listed (the audit never starts it)"
  fi
}

s_containers() {
  sec "Containers"
  [ "$DOCKER_UP" = yes ] || { kv "containers" "not checked (Docker not running or not installed)"; return 0; }
  local ids name img iid state rp net priv proj dir ports sock cfg dig pinned fmt fmt2 sup=no f n c i t d
  local -a cf=()
  local -A DMNT=() DNET=() DCF=()
  local mn mm mt mc
  ids="$(docker ps -aq 2>/dev/null)"
  [ -n "$ids" ] || { kv "containers" "none"; return 0; }
  fmt='{{.Name}}|{{.Config.Image}}|{{.Image}}|{{.State.Status}}|{{.HostConfig.RestartPolicy.Name}}|{{.HostConfig.NetworkMode}}|{{.HostConfig.Privileged}}|{{index .Config.Labels "com.docker.compose.project"}}|{{index .Config.Labels "com.docker.compose.project.working_dir"}}|{{range $p, $b := .HostConfig.PortBindings}}{{range $b}}{{if .HostIp}}{{.HostIp}}:{{end}}{{.HostPort}}->{{$p}} {{end}}{{end}}|{{range .Mounts}}{{if eq .Destination "/var/run/docker.sock" "/run/docker.sock"}}yes{{end}}{{end}}|{{range .Mounts}}{{if eq .Destination "/config"}}{{.Source}}{{end}}{{end}}'
  fmt2='{{.Name}}|{{range .Mounts}}{{.Type}} {{if eq .Type "volume"}}{{.Name}}{{else}}{{.Source}}{{end}}:{{.Destination}}{{if not .RW}}:ro{{end}}, {{end}}|{{range $n, $x := .NetworkSettings.Networks}}{{$n}} {{end}}|{{with .Config.Labels}}{{index . "com.docker.compose.project.config_files"}}{{end}}'
  # Docs mode: mounts (type, source path or volume name, target), networks and compose files, names and paths only
  if [ "$DOCS" = yes ]; then
    # shellcheck disable=SC2086  # one argument per container ID
    while IFS='|' read -r mn mm mt mc; do
      mn="${mn#/}"; mc="${mc/<no value>/}"
      DMNT[$mn]="${mm%, }"; DNET[$mn]="${mt% }"; DCF[$mn]="$mc"
    done < <(docker inspect --format "$fmt2" $ids 2>/dev/null)
  fi
  # shellcheck disable=SC2086  # one argument per container ID
  while IFS='|' read -r name img iid state rp net priv proj dir ports sock cfg; do
    name="${name#/}"; proj="${proj/<no value>/}"; dir="${dir/<no value>/}"
    dig="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$iid" 2>/dev/null | tr ' ' '\n' | sed -n 's/^[^@]*@//p' | head -n 1)"
    pinned=no; [[ "$img" == *@sha256:* ]] && pinned=yes
    CTR+=("$name|${img%@*}|$state|$proj|$dir|$cfg")
    printf '   %s\n' "$name"
    printf '     image: %s (digest %s, pinned in config: %s)\n' "${img%@*}" "${dig:-none}" "$pinned"
    printf '     state %s, restart %s, network %s, privileged %s, docker.sock mounted: %s\n' "$state" "${rp:-no}" "$net" "$priv" "${sock:-no}"
    printf '     ports: %s\n' "${ports:-none}"
    if [ -n "$proj" ]; then printf '     compose: project %s, folder %s%s\n' "$proj" "$dir" "$([ -d "$dir" ] || echo ' (folder missing)')"
    else printf '     compose: none (started with docker run or a GUI)\n'; fi
    [ "$name" = hassio_supervisor ] && sup=yes
    # Container findings are collected first: containers run by the HA Supervisor get none (see ha.supervised)
    if [ "$DOCS" = yes ]; then
      printf '     mounts: %s\n' "${DMNT[$name]:-none}"
      printf '     networks: %s\n' "${DNET[$name]:-none}"
      [ -n "$proj" ] && printf '     compose files: %s\n' "${DCF[$name]:-unknown}"
    fi
    [ -n "$proj" ] || cf+=("$name|DECIDE|ctr.norun.$name|$name was not started from a compose file: adopt writes one for it or drops it|NOTE|$name was not started from a compose file (docker run or a GUI): its settings exist only in the container")
    [ -n "$sock" ] && cf+=("$name|DECIDE|ctr.sock.$name|$name has the Docker socket mounted (full control of the host)|RISK|$name has the Docker socket mounted (full control of the host)")
    [ "$priv" = true ] && cf+=("$name|DECIDE|ctr.priv.$name|$name runs privileged|RISK|$name runs privileged (full access to the host's devices)")
    [ "$pinned" = no ] && cf+=("$name|INFO|ctr.unpinned.$name|$name's image is not pinned by digest (the kit pins images)|NOTE|$name's image is not pinned by digest: a pull can change it silently")
    case "$img" in
      *portainer/portainer*|*containrrr/watchtower*|*/watchtower*) cf+=("$name|DECIDE|ctr.manager.$name|$name changes containers outside the config repo (GUI or automatic updates)|NOTE|$name changes containers outside the compose files (GUI or automatic updates)") ;;
    esac
  done < <(docker inspect --format "$fmt" $ids 2>/dev/null)
  [ "$sup" = yes ] && printf '   (hassio_*, addon_* and homeassistant are run by the Home Assistant Supervisor)\n'
  for f in "${cf[@]}"; do
    n="${f%%|*}"; f="${f#*|}"
    if [ "$sup" = yes ]; then case "$n" in hassio_*|addon_*|homeassistant) continue ;; esac; fi
    IFS='|' read -r c i t d <<<"$f"; finding "$c" "$i" "$t" "$d"
  done
}

# ---------------------------------------------------------------- docker networks (docs mode)
s_networks() {
  sec "Docker networks (name, driver, subnet and gateway, parent interface, internal)"
  [ "$DOCKER_UP" = yes ] || { kv "networks" "not checked (Docker not running or not installed)"; return 0; }
  local ids nfmt nn nd ns np ni
  ids="$(docker network ls -q 2>/dev/null)"
  [ -n "$ids" ] || { kv "networks" "none"; return 0; }
  nfmt='{{.Name}}|{{.Driver}}|{{range .IPAM.Config}}{{.Subnet}}{{if .Gateway}} gw {{.Gateway}}{{end}}; {{end}}|{{with .Options}}{{index . "parent"}}{{end}}|{{.Internal}}'
  # shellcheck disable=SC2086  # one argument per network ID
  while IFS='|' read -r nn nd ns np ni; do
    np="${np/<no value>/}"; ns="${ns%; }"
    printf '   %-24s %-8s %s%s%s\n' "$nn" "$nd" "${ns:--}" "${np:+, parent $np}" "$([ "$ni" = true ] && echo ', internal')"
  done < <(docker network inspect --format "$nfmt" $ids 2>/dev/null | sort)
}

# ---------------------------------------------------------------- pi-hole
pihole_dhcp() {  # $1 = version major, $2 = container name or empty -> on, off or unknown
  local v
  if [ "$1" = 6 ]; then
    if [ -n "$2" ]; then v="$(timeout 20 docker exec "$2" pihole-FTL --config dhcp.active 2>/dev/null)"
    else v="$(timeout 20 pihole-FTL --config dhcp.active 2>/dev/null)"; fi
  elif [ "$1" = 5 ]; then
    if [ -n "$2" ]; then v="$(timeout 20 docker exec "$2" sed -n 's/^DHCP_ACTIVE=//p' /etc/pihole/setupVars.conf 2>/dev/null)"
    else v="$(sed -n 's/^DHCP_ACTIVE=//p' /etc/pihole/setupVars.conf 2>/dev/null)"; fi
  fi
  case "$(printf '%s' "$v" | tr -d '[:space:]')" in true) echo on ;; false) echo off ;; *) echo unknown ;; esac
}

pihole_upstreams() {  # $1 = version major, $2 = container name or empty -> upstream servers (docs mode)
  local v
  if [ "$1" = 6 ]; then
    if [ -n "$2" ]; then v="$(timeout 20 docker exec "$2" pihole-FTL --config dns.upstreams 2>/dev/null)"
    else v="$(timeout 20 pihole-FTL --config dns.upstreams 2>/dev/null)"; fi
  elif [ "$1" = 5 ]; then
    if [ -n "$2" ]; then v="$(timeout 20 docker exec "$2" sed -n 's/^PIHOLE_DNS_[0-9]*=//p' /etc/pihole/setupVars.conf 2>/dev/null)"
    else v="$(sed -n 's/^PIHOLE_DNS_[0-9]*=//p' /etc/pihole/setupVars.conf 2>/dev/null)"; fi
  fi
  # one line, only characters an address, a port or a hostname needs
  v="$(printf '%s' "$v" | tr -d '[]' | tr ',\n' '  ' | tr -cd 'A-Za-z0-9.:#_ -' | tr -s ' ')"
  v="${v# }"; printf '%s' "${v% }"
}

s_pihole() {
  sec "Pi-hole"
  local e name img state ver major dhcp found=no count=0 envk k
  if have pihole && [ -d /etc/pihole ] && [ -n "$(unit_state pihole-FTL.service)" ]; then
    found=yes; count=$((count + 1))
    ver="$(timeout 20 pihole -v </dev/null 2>/dev/null | grep -i 'version' | head -n 3 | sed 's/^[[:space:]]*//' | tr '\n' ';')"
    major=5; [ -f /etc/pihole/pihole.toml ] && major=6
    dhcp="$(pihole_dhcp "$major" "")"
    kv "native install" "v$major ($(unit_state pihole-FTL.service)); ${ver:-version unknown}"
    kv "native DHCP server" "$dhcp"
    [ "$DOCS" = yes ] && kv "native upstream DNS" "$(pihole_upstreams "$major" "")"
    finding REBUILD pihole.native "native Pi-hole v$major: documented and connected, not migrated in place; the rebuild path restores its Teleporter export into the container" "NOTE|native Pi-hole v$major (installed on the host, not in a container)"
    [ "$major" = 5 ] && finding REBUILD pihole.v5 "Pi-hole v5 is the old major version; the kit uses v6" "RISK|Pi-hole v5, the previous major version: current development and fixes go into v6"
    [ "$dhcp" = on ] && finding DECIDE pihole.dhcp "Pi-hole is the home's DHCP server: moving DHCP back to the router is part of the DNS question (downtime stated first)" "NOTE|Pi-hole is the home's DHCP server"
  fi
  for e in "${CTR[@]}"; do
    IFS='|' read -r name img state _ _ _ <<<"$e"
    [[ "$img" =~ (^|/)pihole/pihole(:|$) ]] || continue
    found=yes; count=$((count + 1))
    if [ "$state" = running ]; then
      ver="$(timeout 20 docker exec "$name" pihole -v 2>/dev/null | grep -i 'version' | head -n 3 | sed 's/^[[:space:]]*//' | tr '\n' ';')"
      major=6; [[ "$ver" == *v5.* ]] && major=5
      dhcp="$(pihole_dhcp "$major" "$name")"
    else ver="not running"; major="?"; dhcp=unknown; fi
    kv "container $name" "${ver:-version unknown}"
    kv "container $name DHCP server" "$dhcp"
    # Settings given through the environment: key names only, never a value
    envk="$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$name" 2>/dev/null | sed -nE 's/^(FTLCONF_[A-Za-z0-9_]+|WEBPASSWORD|WEBPASSWORD_FILE)=.*/\1/p' | sort -u | tr '\n' ' ')"
    kv "container $name settings from the environment (names only)" "${envk:-none}"
    for k in $envk; do
      case "$k" in FTLCONF_webserver_api_password|WEBPASSWORD)
        finding DECIDE "pihole.envpassword.$name" "container $name gets its web password from the environment ($k): the password stands in plain text in the compose file or run command, 'pihole setpassword' is refused while the key is set, and the value is the only copy if 1Password has none. Decide before A.1: keep it, or take the key out and set the password with setpassword (stored as a hash)" "RISK|container $name gets its Pi-hole web password from the environment ($k): it stands in plain text in the compose file or run command" ;;
      esac
    done
    [ "$DOCS" = yes ] && [ "$state" = running ] && kv "container $name upstream DNS" "$(pihole_upstreams "$major" "$name")"
    if [ "$major" = 5 ]; then finding REBUILD "pihole.v5.$name" "container $name runs Pi-hole v5: the kit uses v6 (rebuild path)" "RISK|container $name runs Pi-hole v5, the previous major version: current development and fixes go into v6"
    elif [ "$INVENTORY" = yes ]; then finding INFO "pihole.container.$name" "Pi-hole container $name: the rebuild restores its Teleporter export"
    else finding INFO "pihole.container.$name" "Pi-hole container $name: adopted as PIHOLE_CONTAINER=$name"; fi
    [ "$dhcp" = on ] && finding DECIDE pihole.dhcp "Pi-hole is the home's DHCP server: moving DHCP back to the router is part of the DNS question (downtime stated first)" "NOTE|Pi-hole is the home's DHCP server"
  done
  [ "$found" = yes ] || { kv "Pi-hole" "not found"; finding INFO pihole.none "no Pi-hole on this Pi"; }
  [ "$count" -gt 1 ] && finding DECIDE pihole.multiple "more than one Pi-hole on this Pi" "NOTE|more than one Pi-hole on this host"
  return 0
}

# ---------------------------------------------------------------- home assistant
ha_version() {  # config folder -> version from .HA_VERSION (a single value) or "unknown"
  local v; v="$(head -c 40 "$1/.HA_VERSION" 2>/dev/null | tr -d '\r\n')"
  [[ "$v" =~ ^[0-9]{4}\.[0-9]{1,2}\.[0-9]+[a-z0-9.]*$ ]] && echo "$v" || echo unknown
}

s_ha() {
  sec "Home Assistant"
  local e name img state cfg addons="" sup=no kinds=0 d u
  for e in "${CTR[@]}"; do IFS='|' read -r name _ _ _ _ _ <<<"$e"; [ "$name" = hassio_supervisor ] && sup=yes; done
  [ -n "$(pkg homeassistant-supervised)" ] && sup=yes
  if [ "$sup" = yes ]; then
    kinds=$((kinds + 1))
    for e in "${CTR[@]}"; do IFS='|' read -r name _ _ _ _ _ <<<"$e"; [[ "$name" == addon_* ]] && addons="$addons ${name#addon_}"; done
    kv "Supervised" "yes (package homeassistant-supervised: $(pkgv homeassistant-supervised), os-agent: $(pkgv os-agent))"
    kv "Supervised version" "$(ha_version /usr/share/hassio/homeassistant)"
    kv "add-ons (containers)" "$( [ -n "$addons" ] && echo "${addons# }" || echo none)"
    finding REBUILD ha.supervised "Home Assistant Supervised: documented and connected, not migrated in place. Add-ons do not exist in HA Container:${addons:- none}. Each one is rebuilt as a container or dropped (decide before the rebuild)" "RISK|Home Assistant Supervised (add-ons:${addons:- none}): no longer a supported installation method since Home Assistant 2025.12"
  fi
  for e in "${CTR[@]}"; do
    IFS='|' read -r name img state _ _ cfg <<<"$e"
    [[ "$name" == hassio_* || "$name" == addon_* ]] && continue
    [ "$sup" = yes ] && [ "$name" = homeassistant ] && continue
    [[ "$img" =~ (^|/)(home-assistant|[a-z0-9]+(-[a-z0-9]+)*-homeassistant)(:|$) ]] || continue
    kinds=$((kinds + 1))
    kv "container $name" "$state, version $( [ -n "$cfg" ] && ha_version "$cfg" || echo unknown), config folder ${cfg:-NOT MOUNTED}"
    if [ -n "$cfg" ] && [ "$INVENTORY" = yes ]; then finding INFO "ha.container.$name" "Home Assistant container $name: the rebuild restores its backup"
    elif [ -n "$cfg" ]; then finding INFO "ha.container.$name" "Home Assistant container $name: adopted as HA_CONTAINER=$name, HA_CONFIG=$cfg"
    else finding DECIDE "ha.noconfig.$name" "Home Assistant container $name has no /config folder on the host: its data lives inside the container" "RISK|Home Assistant container $name has no /config folder on the host: its data is lost when the container is recreated"; fi
  done
  u="$(systemctl list-unit-files --no-legend --plain 'home-assistant*' 'hass*' 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
  if [ -n "$u" ] || [ -x /srv/homeassistant/bin/hass ]; then
    kinds=$((kinds + 1))
    kv "Core (Python, no container)" "units: ${u:-none}, venv /srv/homeassistant: $([ -d /srv/homeassistant ] && echo yes || echo no)"
    for d in /home/homeassistant/.homeassistant /srv/homeassistant/.homeassistant ${OWNER_HOME:+"$OWNER_HOME/.homeassistant"}; do
      [ -f "$d/.HA_VERSION" ] && kv "Core config $d" "version $(ha_version "$d")"
    done
    finding REBUILD ha.core "Home Assistant Core: documented and connected, not migrated in place; the rebuild path restores a backup into HA Container" "RISK|Home Assistant Core (Python install): no longer a supported installation method since Home Assistant 2025.12"
  fi
  if [ "$kinds" -gt 0 ]; then HA_SEEN=yes; fi
  [ "$kinds" -gt 0 ] || { kv "Home Assistant" "not found"; finding INFO ha.none "no Home Assistant on this Pi"; }
  [ "$kinds" -gt 1 ] && finding DECIDE ha.multiple "more than one Home Assistant on this Pi" "NOTE|more than one Home Assistant on this host"
  return 0
}

# ---------------------------------------------------------------- other services
s_other() {
  sec "Other services"
  local p s e name img wg n f u
  printf '   remote access:\n'
  for p in rpi-connect rpi-connect-lite tailscale cloudflared zerotier-one wireguard-tools wayvnc realvnc-vnc-server xrdp; do
    [ -n "$(pkg "$p")" ] || continue
    s=""
    case "$p" in
      rpi-connect*) pgrep -x rpi-connectd >/dev/null 2>&1 && s="running" || s="not running" ;;
      tailscale) s="$(unit_state tailscaled.service)" ;;
      cloudflared) s="$(unit_state cloudflared.service)" ;;
      zerotier-one|xrdp|wayvnc) s="$(unit_state "$p.service")" ;;
      realvnc-vnc-server) s="$(unit_state vncserver-x11-serviced.service)" ;;
    esac
    printf '     %s: installed%s\n' "$p" "${s:+ ($s)}"
    [ "$p" = wireguard-tools ] || finding DECIDE "remote.$p" "$p gives access from outside the home: kept only with an accepted-risk line; Claude advises against it" "RISK|$p gives access from outside the home: document who can reach what through it"
  done
  wg="$(ip -br link show type wireguard 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
  n=0; for f in /etc/wireguard/*.conf; do [ -e "$f" ] && n=$((n + 1)); done
  { [ -n "$wg" ] || [ "${n:-0}" -gt 0 ]; } && { printf '     WireGuard: interfaces %s, %s config file(s)\n' "${wg:-none}" "$n"
    finding DECIDE remote.wireguard "WireGuard tunnel(s) configured: kept only with an accepted-risk line; Claude advises against it" "RISK|WireGuard tunnel(s) configured: document who can reach what through them"; }
  { [ -d /etc/pivpn ] || have pivpn; } && { printf '     PiVPN: installed\n'; finding DECIDE remote.pivpn "PiVPN gives access from outside the home: kept only with an accepted-risk line; Claude advises against it" "RISK|PiVPN gives access from outside the home: document who can reach what through it"; }
  have ngrok && { printf '     ngrok: installed\n'; finding DECIDE remote.ngrok "ngrok can expose services to the internet: kept only with an accepted-risk line; Claude advises against it" "RISK|ngrok can expose services to the internet"; }
  for e in "${CTR[@]}"; do
    IFS='|' read -r name img _ _ _ _ <<<"$e"
    case "$img" in
      *cloudflare/cloudflared*|*tailscale/tailscale*|*wireguard*|*wg-easy*|*zerotier*)
        printf '     container %s: %s\n' "$name" "$img"
        finding DECIDE "remote.ctr.$name" "container $name gives access from outside the home: kept only with an accepted-risk line; Claude advises against it" "RISK|container $name gives access from outside the home: document who can reach what through it" ;;
    esac
  done
  if [ "$DOCS" = yes ]; then printf '     (port forwards are documented from the router)\n'
  else printf '     (port forwards on the router are checked in Phase 3)\n'; fi
  printf '   local services:\n'
  for u in unbound mosquitto smbd nmbd avahi-daemon nfs-server cups lighttpd nginx apache2 mariadb influxdb grafana-server nodered; do
    s="$(unit_state "$u.service")"; [ -n "$s" ] && printf '     %s: %s\n' "$u" "$s"
    case "$u:$s" in
      unbound:active*) finding INFO svc.unbound "Unbound is running (probably Pi-hole's upstream): kept and documented" "NOTE|Unbound is running (probably Pi-hole's upstream)" ;;
      avahi-daemon:active*) finding INFO svc.avahi "avahi is running: the base stage masks it (held in adopt until you say yes)" ;;
      smbd:active*) finding INFO svc.samba "Samba file sharing is running: kept and documented, its ports go into LAN_PORTS= or closed:" "NOTE|Samba file sharing is running" ;;
      mosquitto:active*) finding INFO svc.mosquitto "Mosquitto (MQTT) is running: kept and documented" "NOTE|Mosquitto (MQTT) is running" ;;
      lighttpd:active*|nginx:active*|apache2:active*) finding INFO "svc.$u" "web server $u is running: find out what it serves" "NOTE|web server $u is running: find out what it serves" ;;
    esac
  done
  printf '   cron (entry counts only, contents are not shown):\n'
  n="$(grep -cvsE '^[[:space:]]*(#|$)|^[[:space:]]*[A-Z_]+=' /etc/crontab)"; printf '     /etc/crontab: %s\n' "${n:-0}"
  for f in /etc/cron.d/*; do
    [ -f "$f" ] || continue
    printf '     /etc/cron.d/%s: %s\n' "${f##*/}" "$(grep -cvE '^[[:space:]]*(#|$)|^[[:space:]]*[A-Z_]+=' "$f")"
  done
  for f in /var/spool/cron/crontabs/*; do
    [ -f "$f" ] || continue
    u="${f##*/}"; n="$(crontab -l -u "$u" 2>/dev/null | grep -cvE '^[[:space:]]*(#|$)|^[[:space:]]*[A-Z_]+=')"
    printf '     crontab of %s: %s\n' "$u" "$n"
    [ "${n:-0}" -gt 0 ] && finding INFO "cron.$u" "$u has $n cron entries: Claude asks what they do (contents are not printed)" "NOTE|$u has $n cron entries: ask what they do (contents are not printed)"
  done
}

# ---------------------------------------------------------------- timers
s_timers() {
  sec "Timers (unit, state)"
  systemctl list-units --type=timer --all --no-legend --plain 2>/dev/null | awk '{ printf "   %s %s\n", $1, $3 }'
}

# ---------------------------------------------------------------- storage
s_storage() {
  sec "Storage"
  local src disk kind use
  src="$(findmnt -no SOURCE / 2>/dev/null)"; disk="$(lsblk -no PKNAME "$src" 2>/dev/null | head -n 1)"
  case "$disk" in mmcblk*) kind="SD card" ;; nvme*) kind="NVMe" ;; sd*) kind="USB disk" ;; *) kind="unknown" ;; esac
  kv "root" "$src on /dev/${disk:-?} ($kind)"
  lsblk -e 1,7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT 2>/dev/null | sed 's/^/   /'
  use="$(df -P / 2>/dev/null | awk 'NR == 2 { sub(/%/, "", $5); print $5 }')"
  kv "root filesystem used" "${use:-?}%"
  printf '   fstab (mount point and type only):\n'
  awk '!/^[[:space:]]*(#|$)/ { printf "     %s %s\n", $2, $3 }' /etc/fstab 2>/dev/null
  kv "swap" "$(swapon --noheadings --show=NAME,SIZE 2>/dev/null | awk '{ printf "%s %s; ", $1, $2 }')"
  local sdtext="cards wear out under constant writes (logs, databases); an SSD is recommended before Home Assistant is added (fine for a Pi-hole host or a test board)"
  if [ "$HA_SEEN" = yes ]; then sdtext="cards wear out under Home Assistant's database; an SSD is recommended (fine for a test board)"; fi
  [ "$kind" = "SD card" ] && finding INFO storage.sd "the Pi boots from an SD card: $sdtext" "NOTE|the host boots from an SD card: cards wear out under constant writes (logs, databases); keep backups current"
  [ "${use:-0}" -ge 85 ] 2>/dev/null && finding DECIDE storage.full "root filesystem ${use}% full: free space before backups and image pulls" "RISK|root filesystem ${use}% full: image pulls, logs and backups can fail"
  awk '!/^[[:space:]]*(#|$)/ && $3 ~ /^(cifs|smb3|nfs|nfs4|sshfs|fuse\.sshfs)$/ { f = 1 } END { exit !f }' /etc/fstab 2>/dev/null \
    && finding INFO storage.netfs "network mounts in fstab: options are not shown; make sure any credentials sit in a root-only file" "NOTE|network mounts in fstab: options are not shown; make sure any credentials sit in a root-only file"
}

# ---------------------------------------------------------------- ~/stacks
s_stacks() {
  sec "~/stacks"
  [ -n "$OWNER_HOME" ] || { kv "~/stacks" "not checked (admin user unknown)"; return 0; }
  local d="$OWNER_HOME/stacks" kit=no used=0 e dir n mod unt kinds url own
  [ -e "$OWNER_HOME/stacks-old" ] && finding DECIDE stacks.old "~/stacks-old exists already (adopt would rename a foreign ~/stacks to it)"
  if [ ! -d "$d" ]; then kv "~/stacks" "does not exist"; finding INFO stacks.none "no ~/stacks: adopt creates it"; return 0; fi
  own="$(stat -c %U "$d" 2>/dev/null)"
  kv "~/stacks" "exists, owned by ${own:-?}"
  [ "$own" = "$OWNER" ] || finding DECIDE stacks.owner "~/stacks belongs to ${own:-unknown}, not to $OWNER: the ownership is fixed before adopt (asked first)"
  [ -f "$d/host/setup-base.sh" ] && [ -f "$d/save.sh" ] && kit=yes
  kv "kit layout (host/setup-base.sh and save.sh)" "$kit"
  g() { runuser -u "$OWNER" -- env HOME="$OWNER_HOME" git --no-optional-locks -C "$d" "$@"; }
  if ! have git; then kv "git" "not installed"
  elif [ "$(g rev-parse --is-inside-work-tree 2>/dev/null)" = true ]; then
    mod="$(g status --porcelain 2>/dev/null | grep -vc '^??')"; unt="$(g status --porcelain 2>/dev/null | grep -c '^??')"
    kv "git" "repository; changed files $mod, untracked files $unt"
    kinds=""
    while read -r url; do
      case "$url" in
        /*|file://*) kinds="$kinds local-path" ;;
        http://*|https://*) kinds="$kinds https"; [[ "${url#*://}" == *@* ]] && finding DECIDE stacks.remotecreds "a git remote of ~/stacks has credentials in its URL (not shown): remove them" ;;
        ssh://*|*@*:*) kinds="$kinds ssh" ;;
        *) kinds="$kinds other" ;;
      esac
    done < <(g remote -v 2>/dev/null | awk '{print $2}' | sort -u)
    kinds="${kinds# }"; kv "remotes (kind only)" "${kinds:-none}"
  elif [ -e "$d/.git" ]; then kv "git" "repository, but git refuses it for $OWNER (owned by another user)"
  else kv "git" "not a repository"; fi
  for e in "${CTR[@]}"; do
    IFS='|' read -r _ _ _ _ dir _ <<<"$e"
    case "$dir" in "$d"|"$d"/*) used=$((used + 1)) ;; esac
  done
  n="$(grep -rlsF -e "$d" -e '~/stacks' /etc/systemd/system /etc/crontab /etc/cron.d 2>/dev/null | wc -l)"
  e="$(crontab -l -u "$OWNER" 2>/dev/null | grep -cF -e "$d" -e '~/stacks')"
  kv "used by" "$used container(s), $n system file(s) (units, cron), $e entry/entries in $OWNER's crontab"
  if [ "$kit" = yes ] && have git && [ -n "$(g tag -l pre-adopt 2>/dev/null)" ]; then
    finding INFO stacks.adopted "~/stacks is this kit's config repo, made by the adopt path (rollback point: tag pre-adopt)"
  elif [ "$kit" = yes ]; then
    finding INFO stacks.kit "~/stacks has the kit's layout (an earlier kit setup): Claude compares it with this kit version"
  elif [ $((used + n + e)) -gt 0 ]; then
    finding DECIDE stacks.foreign.used "a foreign ~/stacks is in use: adopt stops here until it is moved together with what uses it"
  else
    finding DECIDE stacks.foreign "a foreign ~/stacks that nothing running uses: adopt renames it to ~/stacks-old (asked first)"
  fi
}

# ---------------------------------------------------------------- compose folders (docs mode)
s_compose() {
  sec "Compose folders"
  local e dir dirs top tops="" own mod unt url kinds
  for e in "${CTR[@]}"; do IFS='|' read -r _ _ _ _ dir _ <<<"$e"; [ -n "$dir" ] && dirs="${dirs:-}$dir"$'\n'; done
  [ -n "${dirs:-}" ] || { kv "compose folders" "none (no container was started from a compose file)"; return 0; }
  gd() { local w="$1"; shift; runuser -u "$OWNER" -- env HOME="$OWNER_HOME" git --no-optional-locks -C "$w" "$@"; }
  while read -r dir; do
    [ -n "$dir" ] || continue
    if [ ! -d "$dir" ]; then kv "$dir" "folder missing"; continue; fi
    own="$(stat -c %U "$dir" 2>/dev/null)"
    if [ -z "$OWNER" ] || ! have git; then kv "$dir" "owned by ${own:-?}; git not checked"; continue; fi
    top="$(gd "$dir" rev-parse --show-toplevel 2>/dev/null)"
    if [ -z "$top" ]; then
      if [ "$own" != "$OWNER" ]; then kv "$dir" "owned by ${own:-?}; git not checked (not owned by $OWNER)"
      else kv "$dir" "owned by ${own:-?}; not in a git repository"; fi
      continue
    fi
    kv "$dir" "owned by ${own:-?}; in git repository $top"
    in_list "$top" "$tops" && continue
    tops="$tops $top"
    mod="$(gd "$top" status --porcelain 2>/dev/null | grep -vc '^??')"; unt="$(gd "$top" status --porcelain 2>/dev/null | grep -c '^??')"
    kinds=""
    while read -r url; do
      case "$url" in
        /*|file://*) kinds="$kinds local-path" ;;
        http://*|https://*) kinds="$kinds https"; [[ "${url#*://}" == *@* ]] && finding DECIDE stacks.remotecreds "" "RISK|a git remote of $top has credentials in its URL (not shown): remove them" ;;
        ssh://*|*@*:*) kinds="$kinds ssh" ;;
        *) kinds="$kinds other" ;;
      esac
    done < <(gd "$top" remote -v 2>/dev/null | awk '{print $2}' | sort -u)
    kinds="${kinds# }"
    kv "repository $top" "changed files $mod, untracked files $unt, remotes (kind only): ${kinds:-none}"
    [ -n "$kinds" ] || finding INFO "compose.noremote" "" "NOTE|repository $top has no remote: its only copy is on this host"
  done < <(printf '%s' "$dirs" | sort -u)
  [ -n "$tops" ] || finding INFO compose.nogit "" "NOTE|no compose folder is in a git repository: changes to the compose files leave no history"
}

# ---------------------------------------------------------------- findings
s_findings() {
  sec "Findings"
  local cat f c id t n
  local cats="BLOCKER REBUILD DECIDE INFO"
  [ "$DOCS" = yes ] && cats="RISK NOTE"
  for cat in $cats; do
    for f in "${FIND[@]}"; do
      IFS='|' read -r c id t <<<"$f"
      [ "$c" = "$cat" ] && printf '%-7s  %-26s %s\n' "$c" "$id" "$t"
    done
  done
  printf '\n'
  for cat in $cats; do
    n=0; for f in "${FIND[@]}"; do [ "${f%%|*}" = "$cat" ] && n=$((n + 1)); done
    printf '%s %s  ' "$cat" "$n"
  done
  if [ "$DOCS" = yes ]; then
    printf '\n\nNothing was changed. This output holds names, addresses, ports and paths, but no secrets.\n'
    return 0
  fi
  printf '\n\nNothing was changed. Paste everything from "Home Lab Starter Kit audit" to here to Claude.\n'
}

main() {
  printf 'Home Lab Starter Kit audit %s%s, %s\n' "$AUDIT_VERSION" "$([ "$DOCS" = yes ] && echo ', mode docs')" "$(date -u +%Y-%m-%dT%H:%MZ)"
  [ -n "$OWNER" ] && OWNER_HOME="$(getent passwd "$OWNER" | cut -d: -f6)"
  local rc=0
  s_system || rc=$?
  if [ "$rc" -eq 1 ]; then s_findings; return 0; fi
  if [ "$DOCS" = yes ]; then
    s_users; s_sudo; s_ssh; s_network; s_ports; s_firewall
    s_docker; s_containers; s_networks; s_pihole; s_ha; s_other; s_timers; s_storage; s_compose
    s_findings; return 0
  fi
  if [ "$rc" -eq 2 ]; then
    INVENTORY=yes
    sec "Inventory only"
    kv "why" "this system cannot be adopted (see Findings); the sections below list what runs on it for the rebuild decision"
    kv "note" "findings that say kept or LAN_PORTS describe adopt; in a rebuild each service is rebuilt or dropped, decided before the old system is wiped"
    s_ports; s_docker; s_containers; s_pihole; s_ha; s_other
    s_findings; return 0
  fi
  s_users; s_sudo; s_ssh; s_network; s_ports; s_firewall
  s_docker; s_containers; s_pihole; s_ha; s_other; s_timers; s_storage; s_stacks
  s_findings
}

main 2>&1 | mask
