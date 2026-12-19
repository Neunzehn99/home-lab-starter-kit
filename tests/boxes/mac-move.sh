#!/bin/bash
# Move boxes for real on a Mac (maintainer tool, not in the zip).
#   bash tests/boxes/mac-move.sh [kit zip]      # default: the unreleased zip in dist/
# Takes the macOS boxes of D.6, D.7 and 11.4 word for word from the kit zip, and runs them under zsh
# (the Terminal default; bash if zsh is missing) on a copy of the kit in a temporary folder whose name
# has a space. The folder is the only thing that is redirected: what the boxes move lands in the real
# Trash of this user (folders "Home Lab kit notes <time>", "Home Lab kit <time>", "Kit-<time>"; safe to
# empty; the script does not list the Trash, which Terminal may not be allowed to read). Prints PASS or FAIL per check, then "failures: N". Works with bash 3.2.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
ZIP="${1:-$(ls "$here"/../../dist/home-lab-starter-kit-*-unreleased.zip 2>/dev/null | head -n 1)}"
[ -f "$ZIP" ] || { echo "kit zip not found: run ./pack.sh --unreleased first, or give the zip as the first argument"; exit 1; }
if command -v zsh >/dev/null 2>&1; then SH="zsh -f"; else SH="bash"; fi
W="$(mktemp -d)"; V="$W/HLK test vault"; mkdir -p "$V" && ( cd "$V" && unzip -q "$ZIP" ) || { echo "unzip failed"; exit 1; }
H="$V/Home Lab"; fails=0
res() { if [ "$1" = ok ]; then echo "PASS $2"; else echo "FAIL $2: $3"; fails=$((fails+1)); fi; }
box() {  # box <note> <step> <label>: the first bash box after <label> in the step's section
  awk -v step="## $2 " -v label="$3" '
    index($0, "## ") == 1 { insec = (index($0, step) == 1); seen = 0 }
    insec && index($0, label) > 0 { seen = 1 }
    insec && seen && !done && $0 == "```bash" { inbox = 1; next }
    inbox && $0 == "```" { inbox = 0; done = 1 }
    inbox { print }' "$1"
}
names() { ( cd "$1" && LC_ALL=C ls -1 | tr '\n' '|' ); }
count() { printf '%s\n' "$1" | grep -c '^moved: '; }
D="$H/Setup/D Document an existing setup.md"
echo "shell: $SH; test folder: $W; Trash: $HOME/.Trash"

b="$(box "$D" D.6 '**macOS:**' | sed "s#<vault path>#$V#g")"
[ -n "$b" ] || { echo "FAIL the D.6 box was not found"; exit 1; }
o="$($SH -c "$b" 2>&1)"; left="$(names "$H")"
want="Claude Setup.md|Kit|Kit Feedback.md|Patterns.md|Setup|Start here.md|Templates|Transfer|Working with Claude.md|"
if [ "$(count "$o")" = 11 ] && [ "$left" = "$want" ]; then res ok "D.6 moves the eleven kit notes to the Trash"; else res no "D.6" "moved $(count "$o"), left: $left"; fi
o="$($SH -c "$b" 2>&1)"
if [ "$(count "$o")" = 0 ] && [ "$(names "$H")" = "$want" ] && ! printf '%s' "$o" | grep -qi 'no matches\|error\|No such'; then res ok "D.6 again moves nothing"; else res no "D.6 again" "$o"; fi

printf 'written by docs mode\n' > "$H/Network.md"; printf 'written by docs mode\n' > "$H/Decisions.md"; mkdir -p "$H/Hosts"
for n in "audit-pi4.txt" "audit-nas host.txt" "unifi-export.json"; do printf 'raw\n' > "$H/Transfer/$n"; done
b="$(box "$D" D.7 '**macOS:**' | sed "s#<vault path>#$V#g")"
[ -n "$b" ] || { echo "FAIL the D.7 box was not found"; exit 1; }
o="$($SH -c "$b" 2>&1)"
want="Claude Setup.md|Decisions.md|Hosts|Kit Feedback.md|Network.md|Patterns.md|Setup|Start here.md|Templates|Transfer|Working with Claude.md|"
if [ "$(count "$o")" = 18 ] && [ "$(names "$H")" = "$want" ] && [ "$(names "$H/Setup")" = "01 Start.md|D Document an existing setup.md|Progress.md|" ] && [ "$(names "$H/Transfer")" = "README.md|" ]; then
  res ok "D.7 moves the phase notes, the raw files and Kit to the Trash"
else res no "D.7" "moved $(count "$o"); left: $(names "$H"); Setup: $(names "$H/Setup"); Transfer: $(names "$H/Transfer")"; fi
o="$($SH -c "$b" 2>&1)"
if [ "$(count "$o")" = 0 ] && [ "$(names "$H")" = "$want" ] && ! printf '%s' "$o" | grep -qi 'no matches\|error'; then res ok "D.7 again moves nothing and prints no error"; else res no "D.7 again" "$o"; fi

# 11.4 needs the kit folder again and the vault path filled in (the renderer does that in a real setup)
V2="$W/HLK second vault"; mkdir -p "$V2" && ( cd "$V2" && unzip -q "$ZIP" ); printf 'x' > "$V2/home-lab-starter-kit-test.zip"
b="$(box "$V2/Home Lab/Setup/11 Final check and handover.md" 11.4 '**macOS** (Terminal, new window):' | sed "s#{{VAULT_PATH}}#$V2#g")"
[ -n "$b" ] || { echo "FAIL the 11.4 box was not found"; exit 1; }
o="$($SH -c "$b" 2>&1)"
if printf '%s\n' "$o" | grep -qx 'moved: Kit' && [ ! -e "$V2/Home Lab/Kit" ] && printf '%s\n' "$o" | grep -qxF "ZIP: $V2/home-lab-starter-kit-test.zip" && printf '%s\n' "$o" | grep -qx 'vault folder:'; then
  res ok "11.4 moves Kit to the Trash and names the zip in the vault folder"
else res no "11.4" "$o"; fi
o="$($SH -c "$b" 2>&1)"
if printf '%s\n' "$o" | grep -qxF 'Kit is not there (already moved)'; then res ok "11.4 again says the kit is already moved"; else res no "11.4 again" "$o"; fi

echo "failures: $fails"
echo "The test folder $W can go to the Trash too; nothing in it is needed."
