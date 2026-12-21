#!/usr/bin/env python3
"""Builds the Windows test bundle (maintainer tool, Linux or macOS with bash, unzip, zip):
    python3 build.py <kit dir> <kit zip> <out dir>     # writes <out dir>/ and <out dir>.zip
See README.md."""
import os, re, shutil, subprocess, sys, datetime, json
kit, zipf, out = [os.path.abspath(a) for a in sys.argv[1:4]]
shutil.rmtree(out, ignore_errors=True); os.makedirs(out + "/ref"); os.makedirs(out + "/cases")
shutil.copy(zipf, out + "/kit.zip")
REFVP = "C:/HLKREF/"
today = datetime.date.today().isoformat()
W = "/var/tmp/hlk-winbundle"; shutil.rmtree(W, ignore_errors=True)
def conf(sedx, vault):
    ex = open(kit + "/site.conf.example").read()
    for a, b in sedx:
        ex, n = re.subn(a, b, ex, flags=re.M); assert n, a
    return ex
VP = (r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@")
CASES = [  # name, vault, edits, windows-location-checked
 ("win-full", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@")], True),
 ("win-min", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base pihole harden-pc")], True),
 ("win-space", "My Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^VAULT=\S+", "VAULT=My Notes")], True),
 ("win-adopt", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODE=\S+", "MODE=adopt")], True),
 ("win-reports-only", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base pihole reports backups harden-pc")], True),
 ("mac-icloud", "My Notes", [(r"^PC_OS=\S+", "PC_OS=macos"), (r"^VAULT=\S+", "VAULT=My Notes"), (r"^VAULT_PATH=\S+", "VAULT_PATH=/Users/alex/Library/Mobile Documents/iCloud~md~obsidian/Documents/My Notes")], False),
 ("mac-local", "Notes", [(r"^PC_OS=\S+", "PC_OS=macos"), (r"^VAULT_PATH=\S+", "VAULT_PATH=/Users/alex/Vaults/Notes")], False),
 ("bad-vp-last", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=C:/Users/alex/Other")], None),
 ("bad-vp-form-mac", "Notes", [(r"^PC_OS=\S+", "PC_OS=macos")], None),
 ("bad-vp-form-win", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=/Users/alex/Notes")], None),
 ("bad-vp-dots", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=C:/Users/alex/../Notes")], None),
 ("bad-vp-missing", "Notes", [(r"^VAULT_PATH=.*\n", "")], None),
 ("bad-vault", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^VAULT=\S+", "VAULT=Other")], None),
 ("bad-docs", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODE=\S+", "MODE=docs")], None),
 ("bad-claudeha", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base claude-ha harden-pc")], None),
 ("bad-backups", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base backups harden-pc")], None),
 ("bad-unknown", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base nas harden-pc")], None),
 ("bad-noharden", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODULES=.*", "MODULES=vault admin pi-base pihole")], None),
 ("bad-ctr-new", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^PIHOLE_CONTAINER=\S+", "PIHOLE_CONTAINER=foo")], None),
 ("bad-adopt-guard", "Notes", [(r"^VAULT_PATH=\S+", "VAULT_PATH=@@VP@@"), (r"^MODE=\S+", "MODE=adopt"), (r"^PIHOLE_CONTAINER=\S+", "PIHOLE_CONTAINER=foo")], None),
 # routers (fix round 2b): another router that is not the owner's to change, pool warnings, an empty pool, refusals
 ("win-other-router", "Notes", [VP, (r"^MODULES=.*", "MODULES=vault admin pi-base pihole ha harden-pc"), (r"^ROUTER_NAME=\S+", "ROUTER_NAME=Speedport Smart 4 (2024)"),
   (r"^ROUTER_KIND=\S+", "ROUTER_KIND=other"), (r"^ROUTER_CHANGES=\S+", "ROUTER_CHANGES=no"), (r"^CLIENT_IP_HELD=\S+", "CLIENT_IP_HELD=static"),
   (r"^DHCP_POOL=\S+", "DHCP_POOL=192.168.178.2-192.168.178.200")], True),
 ("win-nopool", "Notes", [VP, (r"^DHCP_POOL=\S+", "DHCP_POOL=")], True),
 ("bad-router-changes", "Notes", [VP, (r"^ROUTER_CHANGES=\S+", "ROUTER_CHANGES=no")], None),
 ("bad-router-kind", "Notes", [VP, (r"^ROUTER_KIND=\S+", "ROUTER_KIND=asus")], None),
 ("bad-router-name", "Notes", [VP, (r"^ROUTER_NAME=\S+", "ROUTER_NAME=Box;rm")], None),
 ("bad-router-name-missing", "Notes", [VP, (r"^ROUTER_NAME=.*\n", "")], None),
 ("bad-held", "Notes", [VP, (r"^CLIENT_IP_HELD=\S+", "CLIENT_IP_HELD=dhcp")], None),
 ("bad-pool-form", "Notes", [VP, (r"^DHCP_POOL=\S+", "DHCP_POOL=192.168.178.50")], None),
 ("bad-pool-order", "Notes", [VP, (r"^DHCP_POOL=\S+", "DHCP_POOL=192.168.178.200-192.168.178.50")], None),
 ("bad-pool-outside", "Notes", [VP, (r"^DHCP_POOL=\S+", "DHCP_POOL=192.168.178.50-192.168.179.200")], None),
 ("bad-pool-router", "Notes", [VP, (r"^DHCP_POOL=\S+", "DHCP_POOL=192.168.178.1-192.168.178.200")], None),
 # admin addresses (fix round 2c): further admin computers in AllowUsers, one of them inside the pool, refusals
 ("win-admin-ips", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.21  192.168.178.60 ")], True),
 ("bad-admin-client", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.20 ")], None),
 ("bad-admin-twice", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.21 192.168.178.21 ")], None),
 ("bad-admin-pi", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.2 ")], None),
 ("bad-admin-router", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.21 192.168.178.1 ")], None),
 ("bad-admin-outside", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=10.0.0.5 ")], None),
 ("bad-admin-form", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=homepc ")], None),
 # beta.2: Claude's users in AllowUsers only with their module (reports: claude-ro, claude-ha: claude-ha; win-min and win-reports-only above cover the other two shapes)
 ("win-claudeha-only", "Notes", [VP, (r"^MODULES=.*", "MODULES=vault admin pi-base pihole ha claude-ha harden-pc")], True),
 ("bad-admin-many", "Notes", [VP, (r"^ADMIN_IPS= *", "ADMIN_IPS=192.168.178.21 192.168.178.22 192.168.178.23 192.168.178.24 192.168.178.25 ")], None),
]
index = []
for name, vault, edits, checked in CASES:
    c = conf(edits, vault)
    open("%s/cases/%s.conf" % (out, name), "w", newline="\n").write(c)
    d = "%s/%s/%s" % (W, name, vault); os.makedirs(d)
    subprocess.run(["unzip", "-q", zipf], cwd=d, check=True)
    h = d + "/Home Lab"
    open(h + "/Transfer/site.conf", "w").write(c.replace("@@VP@@", REFVP + vault))
    open(h + "/Setup/Progress.md", "a").write("\n| x | {{PI_HOST}} |\n")
    r = subprocess.run(["bash", h + "/Kit/source/render.sh"], capture_output=True, text=True)
    if name.startswith("bad-"):
        m = re.search(r"ERROR: (.*)", r.stdout + r.stderr); assert r.returncode and m, (name, r.stdout[-300:])
        index.append(dict(name=name, vault=vault, error=m.group(1).replace(REFVP + vault, "@@VP@@")))
        continue
    assert r.returncode == 0, (name, r.stdout[-400:], r.stderr[-400:])
    ref = "%s/ref/%s" % (out, name); n = 0
    for root, _, files in os.walk(h):
        for f in files:
            p = os.path.join(root, f); rel = os.path.relpath(p, h)
            if rel in ("Kit/pi.tgz", "Kit/.vault-rendered") or rel.startswith("Kit/source/") or rel == "Transfer/site.conf": continue
            b = open(p, "rb").read().replace((REFVP + vault).encode(), b"@@VP@@").replace(today.encode(), b"@@TODAY@@")
            os.makedirs(os.path.dirname(os.path.join(ref, rel)), exist_ok=True); open(os.path.join(ref, rel), "wb").write(b); n += 1
    lines = [l.strip() for l in r.stdout.splitlines() if l.startswith("   DHCP pool:") or l.startswith("   WARNING:")]
    assert lines, name
    index.append(dict(name=name, vault=vault, files=n, checked=checked, lines=lines))
json.dump(index, open(out + "/cases.json", "w"), indent=1)
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "test-windows.ps1"), out)
if os.path.exists(out + ".zip"): os.remove(out + ".zip")
subprocess.run(["zip", "-q", "-r", "-X", os.path.abspath(out) + ".zip", "."], cwd=out, check=True)
print("cases:", len(index), "render:", sum(1 for i in index if "files" in i))
