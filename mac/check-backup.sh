#!/bin/bash
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: nothing (temporary files only, removed at the end).
#   Never: print file contents beyond the listed fields; ask for or use an encryption key; write next to
#     the checked files; produce output that differs from check-backup.ps1.
# check-backup.sh: read-only check of backup files on this Mac before anything is restored or wiped.
#   bash ~/mcp/check-backup.sh <file> [<file> ...]
# For each file: size, SHA-256, type (Pi-hole v6 Teleporter zip, Pi-hole v5 Teleporter tar.gz,
# Home Assistant backup), a full read of the archive and the members a restore needs. For a Home
# Assistant backup also selected fields of backup.json (date, versions, encryption, database, add-ons,
# folders) and, if it is not encrypted, a test of the inner archive. Prints no file contents beyond
# those fields and the file's own name. Changes nothing (temporary files only, removed at the end).
# Exit code 0 if every file passes, 1 otherwise. Same checks and output as check-backup.ps1.
# Runs with the bash 3.2 and bsdtar that come with macOS; the JSON is read with osascript (JavaScript).
set -u
export LC_ALL=C
VERSION=1.0.0
[ $# -ge 1 ] || { echo "usage: bash $0 <file> [<file> ...]" >&2; exit 2; }
if command -v shasum >/dev/null 2>&1; then sha() { shasum -a 256 "$1" | awk '{print $1}'; }
else sha() { sha256sum "$1" | awk '{print $1}'; }; fi
TMP="$(mktemp -d "${TMPDIR:-/tmp}/check-backup.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT
FAILED=0

# member <listing file> <basename>: the stored name whose last path part is <basename> (first match)
member() { awk -v b="$2" '{ n = $0; sub(/\/$/, "", n); k = n; sub(/.*\//, "", k); if (k == b) { print n; exit } }' "$1"; }

# backup.json fields, one "key: value" line each (JavaScript via osascript; no other part of the file)
JS='function run(a) {
  var j; try { j = JSON.parse(a[0]); } catch (e) { return "json: not readable"; }
  var h = j.homeassistant || {}, o = [];
  function v(x) { return (x === undefined || x === null || x === "") ? "-" : String(x); }
  o.push("json: ok");
  o.push("name: " + v(j.name));
  o.push("date: " + v(j.date));
  o.push("backup type: " + v(j.type));
  o.push("home assistant version: " + v(h.version));
  o.push("database included: " + (h.exclude_database === true ? "no" : (h.version ? "yes" : "-")));
  o.push("encrypted: " + (j.protected === true ? "yes" : (j.protected === false ? "no" : "-")));
  o.push("crypto: " + v(j.crypto));
  o.push("supervisor version: " + v(j.supervisor_version));
  var ad = (j.addons || []).map(function (x) { return v(x.slug) + " (" + v(x.name) + ", " + v(x.version) + ")"; });
  o.push("add-ons: " + (ad.length ? ad.join("; ") : "none"));
  o.push("folders: " + ((j.folders || []).length ? j.folders.join(", ") : "none"));
  return o.join("\n");
}'

check() {
  local f="$1" name bad="" list kind="unknown" n m req r js inner first st
  name="${f##*/}"
  printf '\n== %s\n' "$name"
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then printf '   not a readable file\nRESULT: FAIL (not a readable file)\n'; FAILED=1; return; fi
  printf '   check-backup %s\n' "$VERSION"
  printf '   size: %s bytes\n' "$(wc -c < "$f" | tr -d ' ')"
  printf '   sha256: %s\n' "$(sha "$f")"
  list="$TMP/list"
  if ! tar -tf "$f" > "$list" 2> "$TMP/err"; then
    printf '   listing: FAILED (%s)\n' "$(head -n 1 "$TMP/err" | sed 's/^[^:]*: //')"
    printf 'RESULT: FAIL (archive cannot be read to the end)\n'; FAILED=1; return
  fi
  n="$(grep -c '' "$list" | tr -d ' ')"
  if [ -n "$(member "$list" pihole.toml)" ] && [ -n "$(member "$list" gravity.db)" ]; then kind="pihole-v6"
  elif [ -n "$(member "$list" setupVars.conf)" ]; then kind="pihole-v5"
  elif [ -n "$(member "$list" backup.json)" ]; then kind="ha-backup"; fi
  printf '   type: %s\n' "$kind"
  printf '   listing: ok (%s entries)\n' "$n"
  case "$kind" in
    pihole-v6) req="pihole.toml gravity.db" ;;
    pihole-v5) req="setupVars.conf adlist.json" ;;
    ha-backup) req="backup.json homeassistant.tar.gz" ;;
    *) printf 'RESULT: FAIL (not a Pi-hole Teleporter archive or Home Assistant backup)\n'; FAILED=1; return ;;
  esac
  for r in $req; do
    m="$(member "$list" "$r")"
    if [ -n "$m" ]; then printf '   member %s: present\n' "$r"; else printf '   member %s: MISSING\n' "$r"; bad="$bad missing:$r"; fi
  done
  if [ "$kind" != ha-backup ]; then
    # Small archives: decompress every member once, which checks the stored checksums
    if tar -xOf "$f" > /dev/null 2> "$TMP/err"; then printf '   content: every member decompresses\n'
    else printf '   content: FAILED (%s)\n' "$(head -n 1 "$TMP/err" | sed 's/^[^:]*: //')"; bad="$bad content"; fi
  else
    m="$(member "$list" backup.json)"
    js="$(tar -xOf "$f" "$m" 2>/dev/null | head -c 200000)"
    r="$(osascript -l JavaScript -e "$JS" "$js" 2>/dev/null)"
    [ -n "$r" ] || r="json: not readable"
    printf '%s\n' "$r" | sed 's/^/   /'
    case "$r" in "json: ok"*) ;; *) bad="$bad backup.json" ;; esac
    inner="$(member "$list" homeassistant.tar.gz)"
    if [ -n "$inner" ]; then
      first="$(tar -xOf "$f" "$inner" 2>/dev/null | head -c 10 | od -An -tx1 | tr -d ' \n')"
      if [ "${first:0:4}" = 1f8b ]; then
        if tar -xOf "$f" "$inner" 2>/dev/null | tar -tzf - > /dev/null 2>&1; then printf '   inner homeassistant.tar.gz: not encrypted, reads to the end\n'
        else printf '   inner homeassistant.tar.gz: not encrypted, FAILED to read\n'; bad="$bad inner"; fi
        case "$r" in *"encrypted: yes"*) printf '   note: backup.json says encrypted, the inner archive is not\n' ;; esac
      else
        case "$first" in
          536563757265546172*) st="SecureTar v$((16#${first:18:2}))" ;;
          *) st="SecureTar v1 or unknown" ;;
        esac
        printf '   inner homeassistant.tar.gz: encrypted, %s (the key is tested at the restore)\n' "$st"
        case "$r" in *"encrypted: no"*) printf '   note: backup.json says not encrypted, the inner archive is\n'; bad="$bad inner" ;; esac
      fi
    fi
  fi
  if [ -z "$bad" ]; then printf 'RESULT: OK\n'; else printf 'RESULT: FAIL (%s)\n' "${bad# }"; FAILED=1; fi
}

for f in "$@"; do check "$f"; done
exit "$FAILED"
