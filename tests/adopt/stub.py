#!/usr/local/bin/python3
# Stateful stub for the setup-base.sh tests. One file, linked under every command name it stands in for.
# State lives in $FX/state.json; changing calls update it, so a second run sees the result of the first.
# Every call is logged to $FX/calls.log; an unplanned call is logged as UNKNOWN and fails.
import fnmatch, glob, json, os, re, sys

cmd = os.path.basename(sys.argv[0]); args = sys.argv[1:]; key = " ".join(args)
FX = os.environ["FX"]
SP = os.path.join(FX, "state.json")
S = json.load(open(SP))
with open(os.path.join(FX, "calls.log"), "a") as log:
    log.write(json.dumps([cmd] + args) + "\n")

def save(): json.dump(S, open(SP, "w"), indent=1)
def out(s="", rc=0, err=""):
    sys.stdout.write(s); sys.stderr.write(err); sys.exit(rc)
def unknown():
    with open(os.path.join(FX, "calls.log"), "a") as log:
        log.write("UNKNOWN " + json.dumps([cmd] + args) + "\n")
    out("", 99, "stub: unplanned call %s %s\n" % (cmd, key))

U = S.setdefault("units", {}); P = S.setdefault("packages", {})
def unit(n): return U.get(n)
def docker_installed(): return "docker-ce" in P or "docker.io" in P
def docker_up(): return (unit("docker.service") or {}).get("active") == "active"

# ---------------------------------------------------------------- systemctl
if cmd == "systemctl":
    a = [x for x in args if x != "--quiet"]
    q = "--quiet" in args
    if a[:1] == ["is-enabled"]:
        u = unit(a[1])
        if not u: out("", 1, "Failed to get unit file state for %s: No such file or directory\n" % a[1])
        st = u["enabled"]; out("" if q else st + "\n", 0 if st in ("enabled", "static", "alias") else 1)
    if a[:1] == ["is-active"]:
        n = a[1] if "." in a[1] else a[1] + ".service"
        st = (unit(n) or {}).get("active", "inactive"); out("" if q else st + "\n", 0 if st == "active" else 3)
    if a[:2] == ["mask", "--now"]:
        U.setdefault(a[2], {}); U[a[2]].update(enabled="masked", active="inactive"); save(); out("")
    if a[:1] == ["disable"]:
        n = a[-1]; U.setdefault(n, {"active": "inactive"})["enabled"] = "disabled"
        if "--now" in a: U[n]["active"] = "inactive"
        save(); out("")
    if a[:1] == ["enable"]:
        U.setdefault(a[1], {"active": "inactive"})["enabled"] = "enabled"; save(); out("")
    if a[:1] == ["restart"]:
        S.setdefault("restarts", []).append(a[1]); U.setdefault(a[1], {"enabled": "enabled"})["active"] = "active"; save(); out("")
    if a[:1] == ["stop"]:
        U.setdefault(a[1], {"enabled": "static"})["active"] = "inactive"; save(); out("")
    if a == ["reload", "ssh"]: S.setdefault("restarts", []).append("ssh-reload"); save(); out("")
    if a == ["daemon-reload"]: out("")
    if a == ["--failed", "--no-legend", "--plain"]: out("")
    if a[:4] == ["list-units", "--all", "--no-legend", "--plain"]:
        pat = a[4]; out("".join("%s loaded %s running x\n" % (n, U[n].get("active", "inactive")) for n in sorted(U) if fnmatch.fnmatch(n, pat)))
    unknown()
if cmd == "systemd-run":
    m = [x for x in args if x.startswith("--unit=")]
    if m: U[m[0][7:] + ".timer"] = {"enabled": "static", "active": "active"}; save(); out("")
    unknown()

# ---------------------------------------------------------------- NetworkManager
if cmd == "nmcli":
    C = S["nm"]
    def con(x): return next((c for c in C if x in (c["name"], c["uuid"])), None)
    if args == ["-t", "-f", "NAME,TYPE", "con", "show", "--active"]: out("".join("%s:%s\n" % (c["name"], c["type"]) for c in C))
    if args == ["-t", "-f", "UUID,TYPE,DEVICE", "con", "show", "--active"]: out("".join("%s:%s:%s\n" % (c["uuid"], c["type"], c["device"]) for c in C))
    if args == ["-t", "-f", "NAME,DEVICE,TYPE", "con", "show", "--active"]: out("".join("%s:%s:%s\n" % (c["name"], c["device"], c["type"]) for c in C))
    if len(args) == 5 and args[0] == "-g" and args[2:4] == ["con", "show"]:
        c = con(args[4])
        if not c: out("", 10, "no such connection\n")
        vals = {"GENERAL.DEVICES": c["device"], "ipv4.dns": ",".join(c["dns"]), "ipv4.ignore-auto-dns": c["ignore"], "ipv4.method": c.get("method", "auto")}
        out("".join(vals[f] + "\n" for f in args[1].split(",")))
    if args[:2] == ["con", "mod"]:
        c = con(args[2]); rest = args[3:]
        for i in range(0, len(rest), 2):
            if rest[i] == "ipv4.dns": c["dns"] = rest[i + 1].split()
            if rest[i] == "ipv4.ignore-auto-dns": c["ignore"] = rest[i + 1]
        save(); out("")
    if args[:2] == ["con", "up"]:
        c = con(args[2])
        if c["ignore"] == "yes" and c["dns"]: open("/etc/resolv.conf", "w").write("".join("nameserver %s\n" % d for d in c["dns"]))
        out("Connection successfully activated\n")
    unknown()

# ---------------------------------------------------------------- apt and dpkg
OWN = S.setdefault("owns", {})        # path -> package that ships it (Debian's packages on the fake Pi)
DEB = S.setdefault("debfiles", {})    # package -> paths its downloadable .deb ships
ARCH = "/var/cache/apt/archives"
def owners(paths): return sorted({(pa, OWN[pa]) for pa in paths if pa in OWN and OWN[pa] in P})
if cmd == "apt-get":
    a = [x for x in args if x not in ("-q", "-y")]
    if a == ["update"]: out("")
    if a == ["-s", "full-upgrade"]: out("".join("Inst %s [1.0] (2.0 stub)\n" % p for p in S.get("upgradable", [])))
    if a == ["full-upgrade"]:
        for p in S.get("upgradable", []): P[p] = "2.0"
        S["upgradable"] = []; save(); out("")
    if a[:2] == ["-s", "install"]:
        want = [p for p in a[2:] if p not in P]
        if "docker-ce" in want and "docker-ce-rootless-extras" not in P: want.append("docker-ce-rootless-extras")   # Recommends
        out("".join("Inst %s (1.0 stub)\n" % p for p in want))
    if a[:2] == ["install", "--download-only"]:
        if S.get("apt_fail") == "download": out("", 100, "E: Failed to fetch (stub)\n")
        want = [p for p in a[2:] if p not in P]
        if "docker-ce" in want: want.append("docker-ce-rootless-extras")
        for p in want:
            if p in S.get("deb_missing", []): continue
            json.dump(DEB.get(p, ["/usr/share/doc/%s/copyright" % p]), open(os.path.join(ARCH, "%s_1.0_arm64.deb" % p), "w"))
        out("")
    if a[:1] == ["install"]:
        if S.get("apt_fail") == "install" or (S.get("apt_fail") == "install-docker" and "docker-ce" in a): out("", 100, "E: Sub-process /usr/bin/dpkg returned an error code (1)\n")
        # dpkg refuses to overwrite a file that another installed package owns (Pi 3 run A, docker-buildx on Debian 13)
        want = list(a[1:]) + (["docker-ce-rootless-extras"] if "docker-ce" in a[1:] else [])
        for p in want:
            for pa, o in owners(DEB.get(p, [])):
                if o not in want:
                    for q in want:
                        if q != p and q != "docker-buildx-plugin": S.setdefault("unpacked", []).append(q)
                    save()
                    out("", 100, "dpkg: error processing archive %s (--unpack):\n trying to overwrite '%s', which is also in package %s 1.0\nE: Sub-process /usr/bin/dpkg returned an error code (1)\n" % (p, pa, o))
        for p in want:
            P[p] = "1.0"
            if p == "docker-ce": U["docker.service"] = {"enabled": "enabled", "active": "active"}
        save(); out("")
    if a[:2] == ["-s", "purge"]: out("".join("Purg %s [1.0]\n" % p for p in a[2:]))
    if a[:1] in (["purge"], ["remove"]):
        for p in a[1:]:
            P.pop(p, None)
            if p == "docker.io": U["docker.service"] = {"enabled": "disabled", "active": "inactive"}     # Debian's daemon goes with its package
        save(); out("")
    unknown()
if cmd == "dpkg-query":
    if args and args[0] == "-W" and args[1].startswith("-f="):
        fmt = args[1][3:].replace("\\n", "\n"); names = args[2:] or sorted(P); rc = 0; o = ""
        for n in names:
            if n in P: o += fmt.replace("${db:Status-Abbrev}", "ii ").replace("${Package}", n).replace("${Version}", P[n])
            else: rc = 1
        out(o, rc, "" if rc == 0 else "dpkg-query: no packages found matching some\n")
    if args and args[0] == "-S":
        found = owners(args[1:]); miss = len(found) < len(args[1:])
        out("".join("%s: %s\n" % (o, pa) for pa, o in found), 1 if miss else 0, "dpkg-query: no path found matching pattern (stub)\n" if miss else "")
    unknown()
if cmd == "dpkg-deb":
    if len(args) == 2 and args[0] == "-c" and args[1].startswith(ARCH + "/"):
        fl = json.load(open(args[1]))
        out("drwxr-xr-x root/root         0 2026-01-01 00:00 ./\n" + "".join("-rwxr-xr-x root/root      1234 2026-01-01 00:00 .%s\n" % f for f in fl))
    unknown()
if cmd == "dpkg":
    if args == ["--print-architecture"]: out("arm64\n")
    unknown()

# ---------------------------------------------------------------- docker
if cmd == "docker":
    if not docker_installed(): out("", 127, "docker: command not found (stub)\n")
    D = S.setdefault("docker", {"containers": [], "images": []}); cs = D["containers"]
    if args[:2] == ["version", "--format"]: out(args[2].replace("{{.Server.Version}}", "29.1.2") + "\n")
    if not docker_up(): out("", 1, "Cannot connect to the Docker daemon (stub)\n")
    def ctr(n): return next((c for c in cs if c["name"] == n), None)
    NETS = D.get("networks", [{"id": "b0b0b0b0b0b0", "subnet": "172.17.0.0/16"}, {"id": "h0h0h0h0h0h0", "subnet": ""}, {"id": "n0n0n0n0n0n0", "subnet": ""}])
    if args == ["network", "ls", "-q"]: out("".join(n["id"] + "\n" for n in NETS))
    if args[:4] == ["network", "inspect", "-f", "{{range .IPAM.Config}}{{.Subnet}} {{end}}"]:
        o = ""
        for i in args[4:]:
            n = next((n for n in NETS if n["id"] == i), None)
            if not n: out("", 1, "Error: No such network: %s\n" % i)
            o += (n["subnet"] + " " if n["subnet"] else "") + "\n"
        out(o)
    if len(args) == 2 and args[0] == "port":
        c = ctr(args[1])
        if not c: out("", 1, "Error: No such container\n")
        o = ""
        for pm in c.get("ports", []):
            m = re.match(r"(.*):(\d+)->(\d+)/(tcp|udp)$", pm)
            if m: o += "%s/%s -> %s:%s\n" % (m.group(3), m.group(4), m.group(1), m.group(2))
        out(o)
    if args == ["ps", "-aq"]: out("".join(c["name"][:12] + "\n" for c in cs))
    if args == ["ps", "--format", "{{.Ports}}"]: out("".join(", ".join(c.get("ports", [])) + "\n" for c in cs if c.get("running", True)))
    if args == ["ps", "-a", "--format", "{{.Names}} {{.Image}} {{.Status}}"]: out("".join("%s %s Up\n" % (c["name"], c.get("image", "x")) for c in cs))
    if args[:1] == ["inspect"]:
        if len(args) == 2:
            c = ctr(args[1]); out("[{}]\n" if c else "[]\n", 0 if c else 1, "" if c else "Error: No such object\n")
        if len(args) == 4 and args[1] == "-f":
            c = ctr(args[3])
            if not c: out("", 1, "Error: No such object\n")
            if args[2] == "{{.State.Running}}": out(("true" if c.get("running", True) else "false") + "\n")
            if args[2].startswith("{{if .State.Health}}"): out(c.get("health", "none") + "\n")
            if args[2] == "     {{.Name}}  restart: {{.HostConfig.RestartPolicy.Name}}": out("     /%s  restart: %s\n" % (c["name"], c.get("restart", "unless-stopped")))
    if args == ["info", "--format", "{{.LoggingDriver}}"]:
        out("json-file\n" if os.path.exists("/etc/docker/daemon.json") and "json-file" in open("/etc/docker/daemon.json").read() else "journald\n")
    if args == ["info"]: out("Server Version: 29.1.2\n")
    if args == ["images", "--format", "{{.Repository}}"]: out("".join(i.split("@")[0].split(":")[0] + "\n" for i in D["images"]))
    if args[:2] == ["image", "inspect"]: out("[{}]\n" if args[2] in D["images"] else "[]\n", 0 if args[2] in D["images"] else 1)
    if args[:2] == ["pull", "-q"]: D["images"].append(args[2]); save(); out(args[2] + "\n")
    unknown()

# ---------------------------------------------------------------- ufw
if cmd == "ufw":
    F = S.setdefault("ufw", {"active": False, "rules": [], "defaults": {}, "logging": "low"})
    a = [x for x in args if x != "--force"]
    def norm(r): return re.sub(r" comment '[^']*'$", "", r)
    if a == ["status"]: out("Status: %s\n" % ("active" if F["active"] else "inactive"))
    if a == ["status", "verbose"]: out("Status: %s\n" % ("active" if F["active"] else "inactive") + "".join("  %s\n" % r for r in F["rules"]))
    if a == ["show", "added"]: out("Added user rules (see 'ufw status' for running firewall):\n" + ("".join("ufw %s\n" % r for r in F["rules"]) or "(None)\n"))
    if a[:1] == ["default"]: F["defaults"][a[2]] = a[1]; save(); out("Default changed\n")
    if a[:1] == ["logging"]: F["logging"] = a[1]; save(); out("Logging disabled\n")
    if a[:1] == ["allow"]:
        parts = a[:]
        if "comment" in parts:
            i = parts.index("comment"); parts = parts[:i] + ["comment", "'%s'" % parts[i + 1]]
        r = " ".join(parts)
        if any(norm(x) == norm(r) for x in F["rules"]): out("Skipping adding existing rule\n")
        F["rules"].append(r); save(); out("Rule added\n")
    if a[:1] == ["delete"]:
        r = " ".join(a[1:]); m = [x for x in F["rules"] if norm(x) == r]
        if not m: out("", 1, "Could not delete non-existent rule\n")
        F["rules"].remove(m[0]); save(); out("Rule deleted\n")
    if a == ["enable"]: F["active"] = True; save(); out("Firewall is active and enabled on system startup\n")
    if a == ["disable"]: F["active"] = False; save(); out("Firewall stopped and disabled on system startup\n")
    unknown()

# ---------------------------------------------------------------- sshd: effective config from the files
if cmd == "sshd":
    if args == ["-t"]: out("")
    if args == ["-T"]:
        val = {}; allow = []; seen_allow = [False]; ports = []
        def read(path):
            try: lines = open(path).read().splitlines()
            except OSError: return
            for l in lines:
                l = l.strip()
                if not l or l.startswith("#"): continue
                k, _, v = l.partition(" "); k = k.lower(); v = v.strip()
                if k == "match": return
                if k == "include":
                    for g in v.split():
                        for f in sorted(glob.glob(g)): read(f)
                    continue
                if k == "port": ports.append(v); continue
                if k == "allowusers":
                    if not seen_allow[0]: allow.extend(v.split()); seen_allow[0] = True   # stub assumption: the first AllowUsers wins
                    continue
                val.setdefault(k, v.lower() if k != "authorizedkeysfile" else v)
        read("/etc/ssh/sshd_config")
        d = {"permitrootlogin": "without-password", "passwordauthentication": "yes", "kbdinteractiveauthentication": "yes",
             "pubkeyauthentication": "yes", "x11forwarding": "no", "maxauthtries": "6", "allowagentforwarding": "yes"}
        d.update(val)
        o = "".join("port %s\n" % p for p in (ports or ["22"])) + "".join("%s %s\n" % kv for kv in sorted(d.items()))
        o += "".join("allowusers %s\n" % u for u in allow)
        out(o)
    unknown()

# ---------------------------------------------------------------- the rest
if cmd == "visudo" and args == ["-c"]: out("/etc/sudoers: parsed OK\n")
if cmd == "usermod" and args[:1] == ["-aG"]:
    g, user = args[1], args[2]; p = "/etc/group"; t = open(p).read().splitlines()
    t = [l + ("," if not l.endswith(":") else "") + user if l.split(":")[0] == g else l for l in t]
    open(p, "w").write("\n".join(t) + "\n"); out("")
if cmd == "curl" and "-o" in args:
    open(args[args.index("-o") + 1], "w").write(S.get("docker_key", "-----BEGIN PGP PUBLIC KEY BLOCK-----\nstub\n")); out("")
if cmd == "gpg" and args[:2] == ["--show-keys", "--with-colons"]:
    out("pub:-:4096:1:8D81803C0EBFCD88:1487788800:::-:::scESA::::::23::0:\nfpr:::::::::9DC858229FC7DD38854AE2D88D81803C0EBFCD88:\n")
if cmd == "rpi-eeprom-update": out("BOOTLOADER: up to date\n   CURRENT: Mon 01 Dec 2025\n")
if cmd == "udevadm" and args == ["control", "--reload"]: out("")
if cmd == "findmnt" and args == ["-no", "SOURCE", "/"]: out(S["rootsrc"] + "\n")
if cmd == "lsblk" and args[:2] == ["-no", "PKNAME"]: out(S["rootdisk"] + "\n")
if cmd == "ss" and args == ["-H", "-lntu"]: out("".join(l + "\n" for l in S.get("ss", [])))
if cmd == "ip" and args == ["-br", "link"]: out("lo UNKNOWN 00:00:00:00:00:00\neth0 UP aa:bb:cc:dd:ee:ff\n" + ("wlan0 UP aa:bb:cc:dd:ee:00\n" if S.get("route_dev") == "wlan0" else ""))
if cmd == "ip" and args == ["route", "show", "default"]: out("default via 192.168.1.1 dev %s proto dhcp src 192.168.1.2 metric 100\n" % S.get("route_dev", "eth0"))
if cmd == "nft" and args == ["list", "tables"]: out("".join("table %s\n" % t for t in S.get("nft", [])))
if cmd == "snap" and args == ["list", "docker"]: out("docker 28.0 x\n" if S.get("snap_docker") else "", 0 if S.get("snap_docker") else 1)
# check-base.sh
if cmd == "vcgencmd": out({"get_throttled": "throttled=0x0\n", "measure_temp": "temp=41.0'C\n"}.get(key, ""))
if cmd == "dmesg" and not args: out("")
if cmd == "lsusb": out("")
if cmd == "timedatectl" and args == ["show", "-p", "NTPSynchronized", "--value"]: out("yes\n")
if cmd == "journalctl" and args == ["--list-boots", "--no-pager"]: out(" 0 abc Mon 2026-12-14 10:00:00 UTC\n")
unknown()
