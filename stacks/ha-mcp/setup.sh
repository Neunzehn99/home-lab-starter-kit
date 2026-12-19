#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: creates the claude-ha user, the bridge, the secret path, the token file, its sshd drop-in,
#     UFW rules and (with --block-egress) the DOCKER-USER egress block.
#   Never: publish ha-mcp on anything but 127.0.0.1:8086; give claude-ha a shell, a TTY or forwarding
#     (forced command only; logins only from the admin computer through AllowUsers in
#     10-hardening.conf); print the token or the secret path; weaken or remove the egress block.
# ha-mcp on {{PI_HOST}}: tunnel user claude-ha, stdio bridge, secret path, token file,
# sshd and UFW. Run once, after Home Assistant onboarding (it asks for the claude-mcp token):
#   sudo bash ~/stacks/ha-mcp/setup.sh --block-egress
# Needs in ~/stacks: ha-mcp/compose.yml, ha-mcp/rotate-secret.sh, ha-mcp/claude-ha.pub,
# host/ha-mcp-bridge.py, host/21-claude-ha.conf, host/10-hardening.conf (installed again as the live
# sshd drop-in: a change made only in /etc is replaced, and the script says so).
# Safe to run again: existing secret path and token file are kept.
set -euo pipefail

OWNER="${SUDO_USER:-}"
STACKS="/home/{{PI_USER}}/stacks"
SUBNET="{{MCP_SUBNET}}"
HOST_IP="{{PI_IP}}"
HA_UID="{{CLAUDE_HA_UID}}"
BLOCK_EGRESS=no
[ "${1:-}" = "--block-egress" ] && BLOCK_EGRESS=yes

step() { printf '\n== %s\n' "$1"; }
fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "run with sudo"
[ "$OWNER" = "{{PI_USER}}" ] || fail "run as {{PI_USER}} via sudo"
for f in ha-mcp/compose.yml ha-mcp/rotate-secret.sh ha-mcp/claude-ha.pub host/ha-mcp-bridge.py host/21-claude-ha.conf host/10-hardening.conf; do
  [ -f "$STACKS/$f" ] || fail "missing $STACKS/$f"
done
command -v docker >/dev/null || fail "Docker is not installed"
command -v ufw >/dev/null || fail "ufw is not installed"
# Public key downloaded on Windows may have CRLF line endings: strip them
PUBKEY="$(tr -d '\r' < "$STACKS/ha-mcp/claude-ha.pub")"
printf '%s\n' "$PUBKEY" | ssh-keygen -l -f - >/dev/null || fail "claude-ha.pub is not a public key"
# Syntax check without writing __pycache__ (this runs as root)
python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$STACKS/host/ha-mcp-bridge.py" || fail "bridge has a syntax error"
NET="${SUBNET%/*}"; NET="${NET%.*}"
if grep -q "^${NET//./\\.}\\." < <(ip route) && ! docker network inspect ha-mcp >/dev/null 2>&1; then
  fail "$SUBNET is already in use"
fi
[ "$HA_UID" != "999" ] || fail "uid 999 is mcpuser in the ha-mcp image: choose another CLAUDE_HA_UID"

step "User claude-ha"
if id claude-ha >/dev/null 2>&1; then
  echo "exists"
else
  # Fixed uid: must differ from mcpuser (999) in the ha-mcp image, or the
  # host would see the container's processes as claude-ha.
  getent passwd "$HA_UID" >/dev/null && fail "uid $HA_UID already in use"
  useradd --system --uid "$HA_UID" --user-group --shell /bin/bash --home-dir / --no-create-home claude-ha
  echo "created"
fi
[ "$(id -u claude-ha)" != "999" ] || fail "claude-ha has uid 999 (same as mcpuser in the image): run usermod -u $HA_UID claude-ha"
id claude-ha

step "Bridge"
install -o root -g root -m 0755 -D "$STACKS/host/ha-mcp-bridge.py" /usr/local/lib/ha-mcp-bridge/ha-mcp-bridge.py
echo "/usr/local/lib/ha-mcp-bridge/ha-mcp-bridge.py installed"

step "Secret path"
install -d -o root -g claude-ha -m 0750 /etc/ha-mcp-bridge
if [ -s /etc/ha-mcp-bridge/url ]; then
  echo "kept existing /etc/ha-mcp-bridge/url"
  SECRET_PATH="$(sed -E 's#^http://127\.0\.0\.1:8086##' /etc/ha-mcp-bridge/url)"
else
  SECRET_PATH="/private_$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
  ( umask 027; printf 'http://127.0.0.1:8086%s\n' "$SECRET_PATH" > /etc/ha-mcp-bridge/url )
  echo "generated (not shown)"
fi
chown root:claude-ha /etc/ha-mcp-bridge/url
chmod 0640 /etc/ha-mcp-bridge/url

step "Token file"
chmod 0755 "$STACKS/ha-mcp/rotate-secret.sh"
ENV_FILE="$STACKS/ha-mcp/ha-mcp.env"
if [ -s "$ENV_FILE" ]; then
  echo "kept existing ha-mcp.env"
else
  printf 'Paste the HA token for ha-mcp (from 1Password, input hidden), then Enter: '
  read -r -s TOKEN
  echo
  case "$TOKEN" in
    eyJ*) ;;
    *) fail "that does not look like an HA long-lived token" ;;
  esac
  [ "${#TOKEN}" -gt 100 ] || fail "token too short"
  ( umask 077; printf 'HOMEASSISTANT_TOKEN=%s\nMCP_SECRET_PATH=%s\n' "$TOKEN" "$SECRET_PATH" > "$ENV_FILE" )
  unset TOKEN
  chown "$OWNER:$OWNER" "$ENV_FILE"
  echo "ha-mcp.env written (0600)"
fi
grep -q "^MCP_SECRET_PATH=$SECRET_PATH\$" "$ENV_FILE" || fail "secret path in ha-mcp.env and /etc/ha-mcp-bridge/url differ"

step "sshd"
install -d -o root -g root -m 0755 /etc/ssh/authorized_keys
printf 'restrict %s\n' "$PUBKEY" > /etc/ssh/authorized_keys/claude-ha
chown root:root /etc/ssh/authorized_keys/claude-ha
chmod 0644 /etc/ssh/authorized_keys/claude-ha
BACKUP=""; DIFFERED=no
if [ -f /etc/ssh/sshd_config.d/10-hardening.conf ]; then
  BACKUP="/root/10-hardening.conf.bak-$(date +%Y%m%d-%H%M%S)"
  cp -p /etc/ssh/sshd_config.d/10-hardening.conf "$BACKUP"
  cmp -s "$STACKS/host/10-hardening.conf" /etc/ssh/sshd_config.d/10-hardening.conf || DIFFERED=yes
fi
install -o root -g root -m 0644 "$STACKS/host/21-claude-ha.conf" /etc/ssh/sshd_config.d/21-claude-ha.conf
install -o root -g root -m 0644 "$STACKS/host/10-hardening.conf" /etc/ssh/sshd_config.d/10-hardening.conf
if ! sshd -t; then
  if [ -n "$BACKUP" ]; then cp -p "$BACKUP" /etc/ssh/sshd_config.d/10-hardening.conf; else rm -f /etc/ssh/sshd_config.d/10-hardening.conf; fi
  rm -f /etc/ssh/sshd_config.d/21-claude-ha.conf
  fail "sshd config test failed, previous config restored"
fi
systemctl reload ssh
echo "sshd reloaded${BACKUP:+ (old 10-hardening.conf in $BACKUP)}"
# 10-hardening.conf is installed again from ~/stacks: say so when that replaced a different live file
if [ "$DIFFERED" = yes ]; then echo "NOTE: the live 10-hardening.conf differed from ~/stacks/host/10-hardening.conf and was replaced by it"; fi
echo "AllowUsers now:"
sshd -T | awk '$1 == "allowusers" { print "   " $2 }'

step "UFW: HA reachable from the ha-mcp network"
ufw allow from "$SUBNET" to "$HOST_IP" port 8123 proto tcp comment 'HA from ha-mcp container'

if [ "$BLOCK_EGRESS" = yes ]; then
  step "UFW: block ha-mcp egress (DOCKER-USER)"
  if grep -q '^# BEGIN ha-mcp egress block' /etc/ufw/after.rules; then
    echo "already present"
  else
    cp -p /etc/ufw/after.rules "/root/after.rules.bak-$(date +%Y%m%d-%H%M%S)"
    cat >> /etc/ufw/after.rules <<RULES

# BEGIN ha-mcp egress block
*filter
:DOCKER-USER - [0:0]
-A DOCKER-USER -s $SUBNET -j DROP
COMMIT
# END ha-mcp egress block
RULES
    ufw reload
  fi
  iptables -S DOCKER-USER
fi

step "Done"
echo "Next: cd ~/stacks/ha-mcp && docker compose up -d   (image pulled before; startup takes about 30 s)"
