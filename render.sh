#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: renders Kit/pi, Kit/pc and the vault notes in place.
#   Never: run before Kit/source matches Kit/KIT-SHA256SUMS; accept a site.conf value outside its
#     pattern; write outside the Home Lab folder; produce output that differs from render.ps1.
# render.sh: fill the {{PLACEHOLDERS}} of the Home Lab Starter Kit from site.conf (macOS or Linux).
# Same result as render.ps1 on Windows. Run it on the unpacked vault folder:
#   bash "<vault>/Home Lab/Kit/source/render.sh" ["<vault>/Home Lab"] [site.conf] [--kit-only]
# Defaults: the Home Lab folder is two folders above this script, site.conf is <vault>/Transfer/site.conf.
# Steps: verify Kit/source against Kit/KIT-SHA256SUMS, validate site.conf, render Kit/source into
# Kit/pi (stacks for the Pi, plus SHA256SUMS and pi.tgz) and Kit/pc (Windows and Mac files, plus SHA256SUMS),
# render the vault notes in place (once; --kit-only skips them), refuse leftover placeholders.
# Works with bash 3.2 (macOS); no associative arrays.
set -euo pipefail
export LC_ALL=C

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
here="$(cd "$(dirname "$0")" && pwd)"
KIT_ONLY=no; POS=()
for a in "$@"; do case "$a" in --kit-only) KIT_ONLY=yes ;; *) POS+=("$a") ;; esac; done
VAULT="${POS[0]:-$here/../..}"; VAULT="$(cd "$VAULT" && pwd)"
CONF="${POS[1]:-$VAULT/Transfer/site.conf}"
KIT="$VAULT/Kit"; SRC="$KIT/source"
[ -d "$SRC/stacks" ] && [ -d "$SRC/windows" ] && [ -d "$SRC/mac" ] || fail "$SRC/stacks, $SRC/windows or $SRC/mac missing"
[ -f "$CONF" ] || fail "$CONF not found (Claude writes it in Phase 1 from Kit/source/site.conf.example)"

if command -v sha256sum >/dev/null 2>&1; then SHA="sha256sum"; else SHA="shasum -a 256"; fi
hash_of() { $SHA "$1" | awk '{print $1}'; }

echo "== Verify Kit/source against Kit/KIT-SHA256SUMS"
[ -f "$KIT/KIT-SHA256SUMS" ] || fail "$KIT/KIT-SHA256SUMS missing"
n=0
while read -r h p; do
  case "$p" in ./Kit/source/*) ;; *) continue ;; esac
  [ -f "$VAULT/${p#./}" ] || fail "missing: $p"
  [ "$(hash_of "$VAULT/${p#./}")" = "$h" ] || fail "changed since packing: $p (stop: compare with the published hashes)"
  n=$((n+1))
done < "$KIT/KIT-SHA256SUMS"
[ "$n" -gt 0 ] || fail "no Kit/source entries in KIT-SHA256SUMS"
echo "   $n files OK. SHA-256 of KIT-SHA256SUMS: $(hash_of "$KIT/KIT-SHA256SUMS")"

echo "== Read and check $CONF"
KEYS="MODE MODULES PI_HOST PI_USER PI_IP LAN_CIDR CLIENT_IP CLIENT_IP_HELD ADMIN_IPS ROUTER_IP ROUTER_NAME ROUTER_KIND ROUTER_CHANGES DHCP_POOL MCP_SUBNET CLAUDE_HA_UID TZ PC_OS PC_USER VAULT VAULT_PATH OWNER OP_VAULT HA_BACKUP_TIME PIHOLE_CONTAINER HA_CONTAINER HA_CONFIG"
for k in $KEYS; do eval "V_$k=''"; done
while IFS= read -r line || [ -n "$line" ]; do
  line="$(printf '%s' "$line" | tr -d '\r' | sed -E 's/(^|[[:space:]])#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//')"
  [ -z "$line" ] && continue
  k="${line%%=*}"; v="${line#*=}"
  [ "$k" != "$line" ] || fail "site.conf: cannot read line: $line"
  case " $KEYS " in *" $k "*) ;; *) fail "site.conf: unknown key $k" ;; esac
  case "$v" in *[\'\"\`\$\\\&\#\|]*) fail "site.conf: $k contains a character that is not allowed" ;; esac
  eval "V_$k=\$v"
done < "$CONF"
get() { eval "printf '%s' \"\$V_$1\""; }
ip_re='^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$'
check() { [[ "$(get "$1")" =~ $2 ]] || fail "$1='$(get "$1")' is not valid${3:+ ($3)}"; }
check PI_HOST '^[a-z][a-z0-9-]{0,30}$' "lowercase letters, digits, -"
check PI_USER '^[a-z_][a-z0-9_-]{0,30}$' "lowercase"
check PI_IP "$ip_re"; check CLIENT_IP "$ip_re"; check ROUTER_IP "$ip_re"
check LAN_CIDR '^[0-9.]+/(8|9|[12][0-9]|30)$'
check CLIENT_IP_HELD '^(reservation|static)$' "reservation or static"
check ROUTER_NAME '^[A-Za-z0-9][A-Za-z0-9 ._!+()-]{0,39}$' "the name the household uses for the router: letters, digits, spaces, . _ ! + ( ) -"
check ROUTER_KIND '^(fritzbox|other)$' "fritzbox or other"
check ROUTER_CHANGES '^(yes|no)$' "yes or no"
pool_re='^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])-((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$'
[ -z "$V_DHCP_POOL" ] || check DHCP_POOL "$pool_re" "first and last address of the router's DHCP range, like 192.168.178.20-192.168.178.200, or leave it empty"
check MCP_SUBNET '^172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.0/24$' "172.16-31.x.0/24"
check CLAUDE_HA_UID '^[1-9][0-9]{2}$' "three digits"
check TZ '^[A-Za-z_]+/[A-Za-z_]+(/[A-Za-z_]+)?$'
check PC_OS '^(windows|macos)$' "windows or macos"
check PC_USER '^[A-Za-z0-9._-]{1,40}$'
check VAULT '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$' "letters, digits, spaces, . _ -"
check VAULT_PATH '^([A-Za-z]:)?(/[A-Za-z0-9 ._~-]+)+$' "the vault folder's full path with forward slashes, like C:/Users/<name>/<vault> or /Users/<name>/<vault>"
case "/$V_VAULT_PATH/" in */./*|*/../*) fail "VAULT_PATH='$V_VAULT_PATH' is not valid (no . or .. in the path)" ;; esac
[ "${#V_VAULT_PATH}" -le 200 ] || fail "VAULT_PATH is longer than 200 characters"
check OWNER '^[A-Za-z][A-Za-z .-]{0,39}$' "plain letters"
check OP_VAULT '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$'
check HA_BACKUP_TIME '^([01][0-9]|2[0-3]):[0-5][0-9]$' "HH:MM"
check PIHOLE_CONTAINER '^[a-zA-Z0-9][a-zA-Z0-9_.-]{1,62}$' "a container name"
check HA_CONTAINER '^[a-zA-Z0-9][a-zA-Z0-9_.-]{1,62}$' "a container name"
check HA_CONFIG '^(/[A-Za-z0-9._-]+)+$' "an absolute path"
case "/$V_HA_CONFIG/" in */./*|*/../*) fail "HA_CONFIG='$V_HA_CONFIG' is not valid (no . or .. in the path)" ;; esac
[ "${#V_HA_CONFIG}" -le 200 ] || fail "HA_CONFIG is longer than 200 characters"
check MODE '^(new|adopt|docs)$' "new, adopt or docs"
[ "$V_MODE" != docs ] || fail "MODE=docs needs no site.conf and no rendering: docs mode starts in Setup/01 Start, step 1.4a"
# Modules: known names, no duplicates, dependencies met. Same rules and messages as render.ps1.
ALL_MODULES="vault admin pi-base router pihole ha claude-ha reports backups harden-pc"
V_MODULES="$(printf '%s' "$V_MODULES" | tr -s ' ')"
[ -n "$V_MODULES" ] || fail "MODULES is empty"
has_mod() { case " $V_MODULES " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
seen=" "
for m in $V_MODULES; do
  case " $ALL_MODULES " in *" $m "*) ;; *) fail "MODULES: unknown module $m (known: $ALL_MODULES)" ;; esac
  case "$seen" in *" $m "*) fail "MODULES: $m is listed twice" ;; esac
  seen="$seen$m "
done
need() {  # need <module> <required module>
  if has_mod "$1" && ! has_mod "$2"; then fail "MODULES: $1 needs $2"; fi
}
need admin vault; need pi-base admin; need router vault; need pihole pi-base; need ha pi-base
need claude-ha ha; need claude-ha admin; need reports pi-base; need reports admin; need backups pi-base; need harden-pc admin
if has_mod backups && ! has_mod pihole && ! has_mod ha; then fail "MODULES: backups needs pihole or ha"; fi
for m in vault admin pi-base harden-pc; do has_mod "$m" || fail "MODULES: MODE=$V_MODE needs $m"; done
if has_mod router && [ "$V_ROUTER_CHANGES" = no ]; then fail "MODULES: router changes the router's settings, but ROUTER_CHANGES=no (leave the router module out, or set ROUTER_CHANGES=yes)"; fi
[ "$(basename "$VAULT")" = "Home Lab" ] || fail "the kit folder must be called Home Lab, not $(basename "$VAULT")"
[ "$(basename "$(dirname "$VAULT")")" = "$V_VAULT" ] || fail "VAULT=$V_VAULT, but the Home Lab folder is inside $(basename "$(dirname "$VAULT")"): VAULT must be the name of the vault folder that holds Home Lab"
[ "${V_VAULT_PATH##*/}" = "$V_VAULT" ] || fail "VAULT=$V_VAULT, but VAULT_PATH ends in ${V_VAULT_PATH##*/}: VAULT must be the last folder of VAULT_PATH"
if [ "$V_PC_OS" = windows ]; then
  [[ "$V_VAULT_PATH" =~ ^[A-Za-z]:/ ]] || fail "PC_OS=windows needs VAULT_PATH with a drive letter, like C:/Users/$V_PC_USER/$V_VAULT"
else
  case "$V_VAULT_PATH" in /*) ;; *) fail "PC_OS=macos needs VAULT_PATH as a full Mac path, like /Users/$V_PC_USER/$V_VAULT" ;; esac
fi
# The full path can only be compared on the admin computer itself: a Mac here, Windows in render.ps1.
# Rendering for another system (a helper preparing the kit, the tests) skips the comparison and says so.
if [ "$(uname -s)" = Darwin ] && [ "$V_PC_OS" = macos ]; then
  real="$(cd "$(dirname "$VAULT")" && pwd -P)"
  want="$(cd "$V_VAULT_PATH" 2>/dev/null && pwd -P || true)"
  [ -n "$want" ] && [ "$want" = "$real" ] || fail "VAULT_PATH=$V_VAULT_PATH, but the Home Lab folder is in $real: VAULT_PATH must be the folder that holds Home Lab"
  LOC="checked"
else
  LOC="not checked on this system"
fi
[ "$V_CLAUDE_HA_UID" != 999 ] || fail "CLAUDE_HA_UID must not be 999 (mcpuser in the ha-mcp image)"
case "$V_PI_USER" in claude-ha|claude-ro|root|pi) fail "PI_USER must not be $V_PI_USER" ;; esac
case "$V_MCP_SUBNET" in 172.17.*) fail "172.17.0.0/16 is Docker's default bridge" ;; esac
[ "$V_PI_IP" != "$V_CLIENT_IP" ] || fail "PI_IP and CLIENT_IP are the same"
[ "$V_PI_IP" != "$V_ROUTER_IP" ] || fail "PI_IP and ROUTER_IP are the same"
[ "$V_CLIENT_IP" != "$V_ROUTER_IP" ] || fail "CLIENT_IP and ROUTER_IP are the same"
ip2n() { local IFS=.; set -- $1; echo $(( ($1<<24) + ($2<<16) + ($3<<8) + $4 )); }
net="${V_LAN_CIDR%/*}"; bits="${V_LAN_CIDR#*/}"
[[ "$net" =~ $ip_re ]] || fail "LAN_CIDR network address is not valid"
mask=$(( (0xFFFFFFFF << (32-bits)) & 0xFFFFFFFF )); netn=$(( $(ip2n "$net") & mask ))
for k in PI_IP CLIENT_IP ROUTER_IP; do
  [ $(( $(ip2n "$(get $k)") & mask )) -eq "$netn" ] || fail "$k $(get $k) is not inside LAN_CIDR $V_LAN_CIDR"
done
# ADMIN_IPS is optional: fixed addresses of further admin computers. The admin user may log in over SSH
# from CLIENT_IP and from these, nowhere else (AllowUsers in 10-hardening.conf).
V_ADMIN_IPS="$(printf '%s' "$V_ADMIN_IPS" | tr -s ' ')"
ADMIN_ALLOW="$V_PI_USER@$V_CLIENT_IP"; seen=" $V_CLIENT_IP "; n=0
for a in $V_ADMIN_IPS; do
  [[ "$a" =~ $ip_re ]] || fail "ADMIN_IPS: '$a' is not an IPv4 address (the fixed addresses of further admin computers, space-separated, or leave it empty)"
  case "$seen" in *" $a "*) fail "ADMIN_IPS: $a is listed twice or equals CLIENT_IP (CLIENT_IP is always allowed)" ;; esac
  if [ "$a" = "$V_PI_IP" ] || [ "$a" = "$V_ROUTER_IP" ]; then fail "ADMIN_IPS: $a is PI_IP or ROUTER_IP"; fi
  [ $(( $(ip2n "$a") & mask )) -eq "$netn" ] || fail "ADMIN_IPS $a is not inside LAN_CIDR $V_LAN_CIDR"
  seen="$seen$a "; n=$((n+1)); ADMIN_ALLOW="$ADMIN_ALLOW $V_PI_USER@$a"
done
[ "$n" -le 4 ] || fail "ADMIN_IPS: more than 4 addresses"
R_ADMIN_IPS="${V_ADMIN_IPS:-none}"
# Claude's two SSH users are allowed only when their module is chosen: an entry for a user this setup
# does not have would let that name log in the day someone creates it.
CLAUDE_ALLOW=""
if has_mod reports; then CLAUDE_ALLOW="$CLAUDE_ALLOW claude-ro@$V_CLIENT_IP"; fi
if has_mod claude-ha; then CLAUDE_ALLOW="$CLAUDE_ALLOW claude-ha@$V_CLIENT_IP"; fi
# DHCP_POOL is optional: without it the renderer cannot compare the fixed addresses with the pool
POOL_NOTE="DHCP pool: not given, fixed addresses not compared with it"; POOL_WARN=""
if [ -n "$V_DHCP_POOL" ]; then
  p1="${V_DHCP_POOL%-*}"; p2="${V_DHCP_POOL#*-}"; n1="$(ip2n "$p1")"; n2="$(ip2n "$p2")"
  [ "$n1" -le "$n2" ] || fail "DHCP_POOL=$V_DHCP_POOL: the first address is after the last"
  for a in "$p1" "$p2"; do [ $(( $(ip2n "$a") & mask )) -eq "$netn" ] || fail "DHCP_POOL address $a is not inside LAN_CIDR $V_LAN_CIDR"; done
  POOL_NOTE="DHCP pool: $V_DHCP_POOL"
  for k in PI_IP CLIENT_IP; do
    kn="$(ip2n "$(get $k)")"
    if [ "$kn" -ge "$n1" ] && [ "$kn" -le "$n2" ]; then POOL_WARN="$POOL_WARN   WARNING: $k $(get $k) is inside DHCP_POOL $V_DHCP_POOL: a fixed address belongs outside the pool (step 1.5), or record why it stays
"; fi
  done
  for a in $V_ADMIN_IPS; do
    kn="$(ip2n "$a")"
    if [ "$kn" -ge "$n1" ] && [ "$kn" -le "$n2" ]; then POOL_WARN="$POOL_WARN   WARNING: ADMIN_IPS $a is inside DHCP_POOL $V_DHCP_POOL: a fixed address belongs outside the pool (step 1.5), or record why it stays
"; fi
  done
  kn="$(ip2n "$V_ROUTER_IP")"
  if [ "$kn" -ge "$n1" ] && [ "$kn" -le "$n2" ]; then fail "ROUTER_IP $V_ROUTER_IP is inside DHCP_POOL $V_DHCP_POOL"; fi
  R_DHCP_POOL="$V_DHCP_POOL"
else
  R_DHCP_POOL="TODO"
fi
m="${V_MCP_SUBNET%/*}"
[ $(( $(ip2n "$m") & mask )) -ne "$netn" ] || fail "MCP_SUBNET overlaps the home network"
# Containers: MODE=new creates them with the kit's names; adopt describes the existing ones
[ "$V_PIHOLE_CONTAINER" != "$V_HA_CONTAINER" ] || fail "PIHOLE_CONTAINER and HA_CONTAINER are the same"
for k in PIHOLE_CONTAINER HA_CONTAINER; do [ "$(get $k)" != ha-mcp ] || fail "$k must not be ha-mcp (the kit's ha-mcp container)"; done
if [ "$V_MODE" = new ]; then
  [ "$V_PIHOLE_CONTAINER" = pihole ] || fail "MODE=new needs PIHOLE_CONTAINER=pihole (the kit's container name)"
  [ "$V_HA_CONTAINER" = homeassistant ] || fail "MODE=new needs HA_CONTAINER=homeassistant (the kit's container name)"
  [ "$V_HA_CONFIG" = "/home/$V_PI_USER/stacks/homeassistant/config" ] || fail "MODE=new needs HA_CONFIG=/home/$V_PI_USER/stacks/homeassistant/config (the kit's folder)"
fi
# Adopt, this kit version: the Teleporter export, pi-report and the pull scripts still use the kit's names
if [ "$V_MODE" = adopt ]; then
  if has_mod pihole && [ "$V_PIHOLE_CONTAINER" != pihole ]; then fail "MODE=adopt: an adopted Pi-hole container must be named pihole in this kit version (its export script uses that name)"; fi
  if has_mod ha && { has_mod reports || has_mod backups; } && [ "$V_HA_CONFIG" != "/home/$V_PI_USER/stacks/homeassistant/config" ]; then fail "MODE=adopt: HA_CONFIG outside the kit's folder works with reports or backups only in a later kit version (their scripts use the kit's folder)"; fi
fi
TODAY="$(date +%Y-%m-%d)"
KIT_VERSION="$(tr -d ' \r\n' < "$KIT/VERSION" 2>/dev/null || true)"
[[ "$KIT_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]+)?$ ]] || fail "Kit/VERSION missing or not a version: the kit is incomplete (check step 1.2)"
echo "   all values valid; modules: $V_MODULES"
echo "   vault location: $LOC"
echo "   $POOL_NOTE"
printf '%s' "$POOL_WARN"

render_file() {  # render_file <in> <out>
  sed -e "s#{{MODE}}#$V_MODE#g" -e "s#{{MODULES}}#$V_MODULES#g" -e "s#{{PI_HOST}}#$V_PI_HOST#g" -e "s#{{PI_USER}}#$V_PI_USER#g" -e "s#{{PI_IP}}#$V_PI_IP#g" \
      -e "s#{{LAN_CIDR}}#$V_LAN_CIDR#g" -e "s#{{CLIENT_IP}}#$V_CLIENT_IP#g" -e "s#{{ROUTER_IP}}#$V_ROUTER_IP#g" \
      -e "s#{{CLIENT_IP_HELD}}#$V_CLIENT_IP_HELD#g" -e "s#{{ADMIN_IPS}}#$R_ADMIN_IPS#g" -e "s#{{ADMIN_ALLOW}}#$ADMIN_ALLOW#g" -e "s#{{CLAUDE_ALLOW}}#$CLAUDE_ALLOW#g" -e "s#{{ROUTER_NAME}}#$V_ROUTER_NAME#g" -e "s#{{ROUTER_KIND}}#$V_ROUTER_KIND#g" \
      -e "s#{{ROUTER_CHANGES}}#$V_ROUTER_CHANGES#g" -e "s#{{DHCP_POOL}}#$R_DHCP_POOL#g" \
      -e "s#{{MCP_SUBNET}}#$V_MCP_SUBNET#g" -e "s#{{CLAUDE_HA_UID}}#$V_CLAUDE_HA_UID#g" -e "s#{{TZ}}#$V_TZ#g" \
      -e "s#{{PC_OS}}#$V_PC_OS#g" -e "s#{{PC_USER}}#$V_PC_USER#g" -e "s#{{VAULT}}#$V_VAULT#g" -e "s#{{VAULT_PATH}}#$V_VAULT_PATH#g" -e "s#{{OWNER}}#$V_OWNER#g" -e "s#{{OP_VAULT}}#$V_OP_VAULT#g" \
      -e "s#{{HA_BACKUP_TIME}}#$V_HA_BACKUP_TIME#g" -e "s#{{PIHOLE_CONTAINER}}#$V_PIHOLE_CONTAINER#g" -e "s#{{HA_CONTAINER}}#$V_HA_CONTAINER#g" \
      -e "s#{{HA_CONFIG}}#$V_HA_CONFIG#g" -e "s#{{TODAY}}#$TODAY#g" -e "s#{{KIT_VERSION}}#$KIT_VERSION#g" "$1" > "$2"
}
render_tree() {  # render_tree <src dir> <dst dir>
  local f rel
  ( cd "$1" && find . -type f ! -name '.DS_Store' ! -name '._*' | LC_ALL=C sort ) | while IFS= read -r rel; do
    mkdir -p "$2/$(dirname "$rel")"
    render_file "$1/$rel" "$2/$rel"
  done
}
sums() {  # sums <dir>: SHA256SUMS with ./relative paths, LF, sorted
  ( cd "$1" && find . -type f ! -name SHA256SUMS | LC_ALL=C sort | while IFS= read -r f; do printf '%s  %s\n' "$(hash_of "$f")" "$f"; done ) > "$1/SHA256SUMS"
}

echo "== Render Kit/source into Kit/pi and Kit/pc"
rm -rf "$KIT/pi" "$KIT/pc" "$KIT/pi.tgz"
render_tree "$SRC/stacks" "$KIT/pi/stacks"
render_tree "$SRC/windows" "$KIT/pc"
render_tree "$SRC/windows" "$KIT/pi/stacks/windows"
render_tree "$SRC/mac" "$KIT/pc"
render_tree "$SRC/mac" "$KIT/pi/stacks/mac"
chmod 0755 "$KIT/pc/pull-backups.sh"
for s in save.sh host/collect.sh host/setup-base.sh host/check-base.sh host/pi-report pihole/teleporter-backup.sh ha-mcp/setup.sh ha-mcp/rotate-secret.sh; do
  chmod 0755 "$KIT/pi/stacks/$s"
done
sums "$KIT/pi"; sums "$KIT/pc"
( cd "$KIT/pi" && COPYFILE_DISABLE=1 tar --no-xattrs -czf ../pi.tgz stacks SHA256SUMS 2>/dev/null || COPYFILE_DISABLE=1 tar -czf ../pi.tgz stacks SHA256SUMS )
echo "   Kit/pi: $(grep -c '' "$KIT/pi/SHA256SUMS") files, Kit/pc: $(grep -c '' "$KIT/pc/SHA256SUMS") files"

if [ "$KIT_ONLY" = yes ]; then
  echo "== Vault notes: skipped (--kit-only)"
elif [ -f "$KIT/.vault-rendered" ]; then
  echo "== Vault notes: already rendered on $(cat "$KIT/.vault-rendered"), left as they are"
else
  echo "== Render the vault notes in place"
  # Setup/Progress.md is Claude's record of this setup: never rendered, it may quote {{PLACEHOLDERS}} on purpose
  ( cd "$VAULT" && find . -type f -name '*.md' ! -path './Kit/*' ! -path './.obsidian/*' ! -path './Setup/Progress.md' | LC_ALL=C sort ) | while IFS= read -r rel; do
    if grep -qE '\{\{[A-Z_]+\}\}' "$VAULT/$rel"; then
      render_file "$VAULT/$rel" "$VAULT/$rel.tmp" && cat "$VAULT/$rel.tmp" > "$VAULT/$rel" && rm -f "$VAULT/$rel.tmp"
      echo "   $rel"
    fi
  done
  echo "$TODAY" > "$KIT/.vault-rendered"
fi

echo "== Leftover placeholders"
left="$( { grep -rlE '\{\{[A-Z_]+\}\}' "$KIT/pi" "$KIT/pc" || true; [ "$KIT_ONLY" = yes ] || ( cd "$VAULT" && find . -name '*.md' ! -path './Kit/*' ! -path './Setup/Progress.md' -exec grep -lE '\{\{[A-Z_]+\}\}' {} + || true ); } )"
[ -z "$left" ] || { printf '%s\n' "$left"; fail "placeholders left in the files above"; }
echo "   none"

echo
echo "Done. Record these in Setup/Progress:"
echo "   pi.tgz           $(hash_of "$KIT/pi.tgz")"
echo "   pi/SHA256SUMS    $(hash_of "$KIT/pi/SHA256SUMS")"
echo "   pc/SHA256SUMS    $(hash_of "$KIT/pc/SHA256SUMS")"
