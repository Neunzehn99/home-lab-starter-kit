#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: a new secret path in ha-mcp.env and /etc/ha-mcp-bridge/url, then recreates the container.
#   Never: print the secret; end with the two values different without failing.
# Rotate the ha-mcp secret path: new value in ha-mcp.env and /etc/ha-mcp-bridge/url,
# recreate the container, wait until it listens, check both match. Prints no secret.
#   sudo bash ~/stacks/ha-mcp/rotate-secret.sh
set -euo pipefail
fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || fail "run with sudo"
OWNER="${SUDO_USER:-}"
[ "$OWNER" = "{{PI_USER}}" ] || fail "run as {{PI_USER}} via sudo"
STACK="/home/{{PI_USER}}/stacks/ha-mcp"
ENV_FILE="$STACK/ha-mcp.env"
URL_FILE=/etc/ha-mcp-bridge/url
[ -s "$ENV_FILE" ] && [ -s "$URL_FILE" ] || fail "run setup.sh first"

NEW="/private_$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
sed -i "s#^MCP_SECRET_PATH=.*#MCP_SECRET_PATH=$NEW#" "$ENV_FILE"
printf 'http://127.0.0.1:8086%s\n' "$NEW" > "$URL_FILE"
chown root:claude-ha "$URL_FILE"
chmod 0640 "$URL_FILE"
chown "$OWNER:$OWNER" "$ENV_FILE"
chmod 0600 "$ENV_FILE"
unset NEW

A="$(sed -n 's/^MCP_SECRET_PATH=//p' "$ENV_FILE")"
B="$(sed 's#^http://127\.0\.0\.1:8086##' "$URL_FILE")"
[ -n "$A" ] && [ "$A" = "$B" ] || fail "ha-mcp.env and $URL_FILE differ"
echo "secret path rotated, both files match"

cd "$STACK"
sudo -u "$OWNER" docker compose up -d --force-recreate
for i in $(seq 1 30); do
  if grep -q "Uvicorn running" < <(docker logs ha-mcp 2>&1); then
    echo "listening after about $((i * 2)) s"
    exit 0
  fi
  sleep 2
done
fail "ha-mcp not listening after 60 s, see docker logs"
