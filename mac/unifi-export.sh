#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: writes one JSON file and refuses an existing one.
#   Never: send anything but GET to the fixed path list; request clients, RADIUS profiles, vouchers, WiFi
#     broadcast details or single objects other than network, device and traffic matching list details; take the key from an argument, file or environment variable, or write it anywhere;
#     drop the secret-field removal, the masking or the certificate pin; produce JSON that differs from
#     unifi-export.ps1.
# unifi-export.sh: read-only export of a UniFi console's network setup for the Home Lab Starter Kit
# (docs mode). Mac and Linux; the Windows twin is unifi-export.ps1 and writes the same JSON.
#
#   bash unifi-export.sh <console address[:port]> <output file>
#
# Asks for an API key at a hidden prompt (or reads one line from stdin when stdin is not a terminal).
# The key is never an argument, file or environment variable; curl reads its header from stdin.
# GET only, against a fixed list of UniFi Network Integration API paths (/proxy/network/integration/v1):
# info, sites, and per site devices, networks, wifi/broadcasts, firewall/zones, firewall/policies,
# dns/policies, acl-rules, wans, vpn/servers, vpn/site-to-site-tunnels, traffic-matching-lists, switching/lags,
# switching/switch-stacks, switching/mc-lag-domains (every page), then the details of each network, device and
# traffic matching list (one GET per id taken from those lists, at most 500 per list).
# Clients, RADIUS profiles, vouchers, WiFi broadcast details and other single-object paths are never requested.
# Removes every field named like passphrase, password, psk, presharedKeys, secret, token, privateKey,
# credential, certificate or code (names of removed fields are listed), then masks runs of 40 or more
# token-like characters. The console's self-signed certificate is accepted for this run only:
# its public key is pinned at the first connection and its SHA-256 fingerprint goes into the output.
# Needs bash, curl, openssl and jq (/usr/bin/jq on macOS 15 and later).
# shellcheck disable=SC2016  # jq programs in single quotes
set -euo pipefail
export LC_ALL=C
umask 077
VERSION=1.1.0
BASE=/proxy/network/integration
SITE_PATHS="devices networks wifi/broadcasts firewall/zones firewall/policies dns/policies acl-rules wans vpn/servers vpn/site-to-site-tunnels traffic-matching-lists switching/lags switching/switch-stacks switching/mc-lag-domains"
DETAIL_PATHS="networks devices traffic-matching-lists"
FIELDS='^(psk|presharedkeys?|code|certificates?|credentials?)$|secret|token|password|passphrase|privatekey'
TOKEN='[A-Za-z0-9+=_-]{40,}'
PAGE=200
MAXPAGES=50
MAXDETAILS=500
UUID='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

case "${1:-}" in -h|--help) sed -n '2,19p' "$0"; exit 0 ;; esac
[ "$#" -eq 2 ] || { echo "usage: bash $0 <console address[:port]> <output file>" >&2; exit 2; }
HOST="$1"; OUT="$2"
[[ "$HOST" =~ ^[A-Za-z0-9.-]+(:[0-9]{1,5})?$ ]] || { echo "not an address: $HOST" >&2; exit 2; }
JQ="$(command -v jq || true)"; [ -n "$JQ" ] || { echo "jq is missing (macOS 15 and later have /usr/bin/jq)" >&2; exit 2; }
for t in curl openssl; do command -v "$t" >/dev/null || { echo "$t is missing" >&2; exit 2; }; done
[ ! -e "$OUT" ] || { echo "output file exists already: $OUT (move it away first)" >&2; exit 2; }
WORK="$(mktemp -d)"; KEY=""
cleanup() { KEY=""; rm -rf "$WORK"; }
trap cleanup EXIT

# ---- certificate: fingerprint and public-key pin from the first connection
HN="${HOST%:*}"; PORT=443; [ "$HN" = "$HOST" ] || PORT="${HOST##*:}"
openssl s_client -connect "$HN:$PORT" -servername "$HN" </dev/null 2>/dev/null | openssl x509 -outform PEM >"$WORK/cert.pem" 2>/dev/null \
  || { echo "no TLS connection to $HN:$PORT" >&2; exit 1; }
FP="$(openssl x509 -in "$WORK/cert.pem" -noout -fingerprint -sha256 | sed 's/^.*=//; s/://g' | tr 'A-F' 'a-f')"
PIN="sha256//$(openssl x509 -in "$WORK/cert.pem" -noout -pubkey | openssl pkey -pubin -outform DER | openssl dgst -sha256 -binary | openssl enc -base64)"
echo "Console $HOST, certificate SHA-256 $FP"

# ---- key: hidden prompt, or one line from stdin when it is not a terminal
if [ -t 0 ]; then read -rs -p "API key (input hidden): " KEY; echo; else IFS= read -r KEY || true; fi
[[ "$KEY" =~ ^[A-Za-z0-9._~+/=-]{16,512}$ ]] || { echo "that does not look like an API key" >&2; exit 2; }

# get <path> <query> <body file> -> prints the HTTP status. The only request in this script: GET.
get() {
  printf 'header = "X-API-KEY: %s"\n' "$KEY" | curl --config - -sS -X GET --noproxy '*' --proto =https --max-redirs 0 --max-time 30 \
    -k --pinnedpubkey "$PIN" -H 'Accept: application/json' -o "$3" -w '%{http_code}' \
    "https://$HOST$BASE$1${2:+?$2}" 2>"$WORK/curl.err" || true
}

# ok <HTTP status> <out file>: true for 200; otherwise writes {status} to the file (or stops the run) and is false
ok() {
  case "$1" in
    200) return 0 ;;
    401) echo "the console rejected the API key (HTTP 401)" >&2; exit 1 ;;
    403) "$JQ" -n '{status:"no permission (HTTP 403)"}' >"$2" ;;
    404) "$JQ" -n '{status:"not available on this version"}' >"$2" ;;
    000) echo "connection failed: $(head -c 200 "$WORK/curl.err")" >&2; exit 1 ;;
    *) "$JQ" -n --arg s "$1" '{status:("error HTTP " + $s)}' >"$2" ;;
  esac
  return 1
}

# list <path> <out file>: all pages into one {status,totalCount,items} object
list() {
  local p="$1" f="$2" off=0 n=0 st total=0
  echo '[]' >"$WORK/items"
  while :; do
    st="$(get "$p" "offset=$off&limit=$PAGE" "$WORK/page")"
    ok "$st" "$f" || return 0
    "$JQ" -e 'type == "object" and (.data | type) == "array" and (.totalCount | type) == "number"' "$WORK/page" >/dev/null \
      || { "$JQ" -n '{status:"unexpected answer (not a page)"}' >"$f"; return 0; }
    "$JQ" -s '.[0] + .[1].data' "$WORK/items" "$WORK/page" >"$WORK/items.new" && mv "$WORK/items.new" "$WORK/items"
    total="$("$JQ" '.totalCount' "$WORK/page")"
    off=$((off + $("$JQ" '.data | length' "$WORK/page"))); n=$((n + 1))
    { [ "$off" -ge "$total" ] || [ "$("$JQ" '.data | length' "$WORK/page")" -eq 0 ] || [ "$n" -ge "$MAXPAGES" ]; } && break
  done
  "$JQ" --argjson t "$total" '{status:"ok", totalCount:$t, items:.}' "$WORK/items" >"$f"
}

# details <path> <list file> <out file>: one GET per id of an ok list, into one {status,totalCount,items} object
details() {
  local p="$1" lf="$2" f="$3" id st n=0
  "$JQ" -e '.status == "ok"' "$lf" >/dev/null || { "$JQ" -n '{status:"list not available"}' >"$f"; return 0; }
  [ "$("$JQ" '.items | length' "$lf")" -le "$MAXDETAILS" ] || { "$JQ" -n --arg m "$MAXDETAILS" '{status:("more than " + $m + " items, details skipped")}' >"$f"; return 0; }
  echo '[]' >"$WORK/ditems"
  while IFS= read -r id; do
    [[ "$id" =~ $UUID ]] || { "$JQ" -n '{status:"unexpected id in the list"}' >"$f"; return 0; }
    st="$(get "$p/$id" "" "$WORK/detail")"
    ok "$st" "$f" || return 0
    "$JQ" -e 'type == "object"' "$WORK/detail" >/dev/null 2>&1 || { "$JQ" -n '{status:"unexpected answer (not an object)"}' >"$f"; return 0; }
    "$JQ" -s '.[0] + [.[1]]' "$WORK/ditems" "$WORK/detail" >"$WORK/ditems.new" && mv "$WORK/ditems.new" "$WORK/ditems"
    n=$((n + 1))
  done < <("$JQ" -r '.items[] | .id | tostring' "$lf")
  "$JQ" --argjson t "$n" '{status:"ok", totalCount:$t, items:.}' "$WORK/ditems" >"$f"
}

# ---- info
st="$(get /v1/info "" "$WORK/info")"
case "$st" in
  200) ;;
  401) echo "the console rejected the API key (HTTP 401)" >&2; exit 1 ;;
  000) echo "connection failed: $(head -c 200 "$WORK/curl.err")" >&2; exit 1 ;;
  *) echo "/v1/info answered HTTP $st: is this a UniFi console with Network 9.4 or later?" >&2; exit 1 ;;
esac
"$JQ" -e 'type == "object"' "$WORK/info" >/dev/null || { echo "/v1/info is not JSON" >&2; exit 1; }

# ---- sites and per-site lists
list /v1/sites "$WORK/sites"
"$JQ" -e '.status == "ok"' "$WORK/sites" >/dev/null || { echo "could not list sites: $("$JQ" -r .status "$WORK/sites")" >&2; exit 1; }
# add_ep <name>: adds $WORK/ep to this site's endpoints and prints its status line
add_ep() {
  "$JQ" --arg k "$1" --slurpfile e "$WORK/ep" '. + {($k): $e[0]}' "$WORK/eps" >"$WORK/eps.new" && mv "$WORK/eps.new" "$WORK/eps"
  printf '   site %s  %-27s %s\n' "${sid:0:8}" "$1" "$("$JQ" -r 'if .status == "ok" then "ok, \(.totalCount) item(s)" else .status end' "$WORK/ep")"
}
echo '[]' >"$WORK/all"
while IFS= read -r sid; do
  [[ "$sid" =~ $UUID ]] || { echo "skipping a site with an unexpected id" >&2; continue; }
  echo '{}' >"$WORK/eps"
  for p in $SITE_PATHS; do
    list "/v1/sites/$sid/$p" "$WORK/ep"; cp "$WORK/ep" "$WORK/l-${p//\//_}"; add_ep "$p"
  done
  for p in $DETAIL_PATHS; do
    details "/v1/sites/$sid/$p" "$WORK/l-${p//\//_}" "$WORK/ep"; add_ep "$p/{id}"
  done
  rm -f "$WORK"/l-*
  "$JQ" --arg id "$sid" --slurpfile s "$WORK/sites" --slurpfile e "$WORK/eps" \
    '. + [{site: ($s[0].items[] | select(.id == $id)), endpoints: $e[0]}]' "$WORK/all" >"$WORK/all.new" && mv "$WORK/all.new" "$WORK/all"
done < <("$JQ" -r '.items[].id | strings' "$WORK/sites")
KEY=""

# ---- assemble, remove secret fields (names listed), mask long tokens
"$JQ" -n --arg v "$VERSION" --arg h "$HOST" --arg fp "$FP" --arg fr "$FIELDS" --arg tk "$TOKEN" \
  --arg gen "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --slurpfile info "$WORK/info" --slurpfile all "$WORK/all" '
  {info: $info[0], sites: $all[0]}
  | [paths | select((.[-1] | type) == "string" and (.[-1] | test($fr; "i")))] as $rm
  | delpaths($rm)
  | walk(if type == "string" then gsub($tk; "[masked]") else . end)
  | {tool: "unifi-export", version: $v, generated: $gen,
     console: {address: $h, certificateSha256: $fp, applicationVersion: (.info.applicationVersion // null)},
     info: .info, sites: .sites,
     removedFields: ($rm | map(. as $p | select(any($rm[]; length < ($p | length) and . == $p[0:length]) | not))
                         | map(map(if type == "number" then "[]" else . end) | join(".") | gsub("\\.\\[\\]"; "[]")) | unique)}' >"$WORK/out.json"
mv "$WORK/out.json" "$OUT"
echo "Written: $OUT ($("$JQ" '[.sites[].endpoints[] | select(.status == "ok") | .totalCount] | add // 0' "$OUT") items, $("$JQ" '.removedFields | length' "$OUT") secret field name(s) removed)"
echo "Nothing was changed on the console. Delete the API key in the UniFi console now."
