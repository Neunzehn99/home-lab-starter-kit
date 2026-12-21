#!/usr/local/bin/python3
# Fail-loud stub for audit.sh tests. Answers only the exact queries audit.sh makes; anything
# else prints every canary of the fixture (so the canary check fails) and is logged as UNKNOWN.
import fnmatch, json, os, sys

cmd = os.path.basename(sys.argv[0]); args = sys.argv[1:]; key = " ".join(args)
FX = os.environ["FX"]
spec = json.load(open(os.path.join(FX, "spec.json")))
with open(os.path.join(FX, "calls.log"), "a") as log:
    log.write(json.dumps([cmd] + args) + "\n")

def out(s="", rc=0, err=""):
    sys.stdout.write(s); sys.stderr.write(err); sys.exit(rc)

def unknown():
    with open(os.path.join(FX, "calls.log"), "a") as log:
        log.write("UNKNOWN " + json.dumps([cmd] + args) + "\n")
    out(spec["dump"] + "\n")

def generic():
    table = spec.get("cmds", {}).get(cmd, {})
    if key in table:
        v = table[key]
        if isinstance(v, list): out(v[0], v[1])
        out(v)
    unknown()

units = spec.get("units", {})
SHA_ID = lambda n: __import__("hashlib").sha256(("net" + n).encode()).hexdigest()[:12]

if cmd == "dpkg-query":
    p = args[-1]; pk = spec.get("packages", {})
    if args[:2] == ["-W", "-f=${db:Status-Abbrev} ${Version}\\n"] and p in pk:
        out("ii  %s\n" % pk[p])
    if args[:2] == ["-W", "-f=${db:Status-Abbrev} ${Version}\\n"]:
        out("", 1, "dpkg-query: no packages found matching %s\n" % p)
    unknown()
if cmd == "dpkg":
    if args == ["--print-architecture"]: out(spec["arch"] + "\n")
    unknown()
if cmd == "systemctl":
    if len(args) == 5 and args[0] == "show" and args[1] == "-p" and args[3] == "--value":
        u = units.get(args[4])
        prop = args[2]
        if prop == "LoadState": out(("loaded" if u else "not-found") + "\n")
        if prop == "ActiveState": out(((u or ["inactive"])[0]) + "\n")
        if prop == "UnitFileState": out(((u or ["", ""])[1]) + "\n")
    if len(args) == 3 and args[:2] == ["is-active", "--quiet"]:
        n = args[2] if "." in args[2] else args[2] + ".service"
        out("", 0 if units.get(n, ["inactive"])[0] == "active" else 3)
    if args == ["get-default"]: out(spec.get("default_target", "multi-user.target") + "\n")
    if args == ["list-units", "--type=timer", "--all", "--no-legend", "--plain"]:
        out("".join("%s loaded %s waiting %s\n" % (t, "active", t) for t in spec.get("timers", [])))
    if args[:3] == ["list-unit-files", "--no-legend", "--plain"]:
        hits = [u for u in units if any(fnmatch.fnmatch(u, p) for p in args[3:])]
        out("".join("%s %s %s\n" % (u, units[u][1], "enabled") for u in hits))
    unknown()
if cmd == "crontab":
    if len(args) == 3 and args[:2] == ["-l", "-u"]:
        c = spec.get("crontabs", {}).get(args[2])
        if c is None: out("", 1, "no crontab for %s\n" % args[2])
        out(c)
    unknown()
if cmd == "pgrep":
    if len(args) == 2 and args[0] == "-x":
        out("", 0 if args[1] in spec.get("procs", []) else 1)
    unknown()
if cmd == "docker":
    D = spec["docker"]; cs = D["containers"]
    if args == ["version", "--format", "{{.Server.Version}}"]: out(D["version"] + "\n")
    if args == ["compose", "version", "--short"]: out(D["compose"] + "\n")
    if args == ["ps", "-aq"]: out("".join(c["id"] + "\n" for c in cs))
    if args[:2] == ["inspect", "--format"] and args[2] == spec["inspect_fmt"]:
        lines = []
        for i in args[3:]:
            c = next(c for c in cs if c["id"] == i)
            lab = c.get("labels", {})
            ports = "".join("%s%s->%s " % ((h + ":") if h else "", hp, p) for p, h, hp in c.get("ports", []))
            lines.append("|".join([
                "/" + c["name"], c["image"], c["iid"], c.get("state", "running"), c.get("restart", "unless-stopped"),
                c.get("net", "bridge"), "true" if c.get("priv") else "false",
                lab.get("com.docker.compose.project", "<no value>"), lab.get("com.docker.compose.project.working_dir", "<no value>"),
                ports, "yes" if c.get("sock") else "", c.get("config", "")]))
        out("\n".join(lines) + "\n")
    if args[:2] == ["inspect", "--format"] and args[2] == spec.get("inspect_fmt2"):
        lines = []
        for i in args[3:]:
            c = next(c for c in cs if c["id"] == i)
            mounts = "".join("%s %s:%s%s, " % (t, src, dst, ":ro" if ro else "") for t, src, dst, ro in c.get("mounts", []))
            if c.get("sock"): mounts += "bind /var/run/docker.sock:/var/run/docker.sock, "
            nets = "".join(n + " " for n in c.get("networks", [c.get("net", "bridge")]))
            cf = c.get("labels", {}).get("com.docker.compose.project.config_files", "<no value>" if c.get("labels") else "")
            lines.append("|".join(["/" + c["name"], mounts, nets, cf]))
        out("\n".join(lines) + "\n")
    if args[:2] == ["inspect", "--format"] and args[2] == "{{range .Config.Env}}{{println .}}{{end}}" and len(args) == 4:
        c = next((c for c in cs if c["name"] == args[3]), None)
        if c: out("".join(e + "\n" for e in c.get("env", [])) + "\n")     # with their values: the audit must print names only
    NW = D.get("networks", [{"name": "bridge", "driver": "bridge", "ipam": [("172.17.0.0/16", "172.17.0.1")]},
                            {"name": "host", "driver": "host"}, {"name": "none", "driver": "null"}])
    if args == ["network", "ls", "-q"]: out("".join(SHA_ID(n["name"]) + "\n" for n in NW))
    if args[:3] == ["network", "inspect", "--format"] and args[3] == spec.get("net_fmt"):
        lines = []
        for i in args[4:]:
            n = next(n for n in NW if SHA_ID(n["name"]) == i)
            ipam = "".join("%s%s; " % (sn, (" gw " + gw) if gw else "") for sn, gw in n.get("ipam", []))
            lines.append("|".join([n["name"], n["driver"], ipam, n.get("parent", "<no value>"), "true" if n.get("internal") else "false"]))
        out("\n".join(lines) + "\n")
    if args[:3] == ["image", "inspect", "--format"] and args[3] == "{{range .RepoDigests}}{{.}} {{end}}":
        c = next((c for c in cs if c["iid"] == args[4]), None)
        if c: out(" ".join(c.get("digests", [])) + " \n")
    if args[0] == "exec" and len(args) >= 3:
        c = next((c for c in cs if c["name"] == args[1]), None)
        ex = (c or {}).get("exec", {})
        k = " ".join(args[2:])
        if k in ex: out(ex[k])
        if k in ("pihole -v", "pihole-FTL --config dhcp.active", "sed -n s/^DHCP_ACTIVE=//p /etc/pihole/setupVars.conf",
                 "pihole-FTL --config dns.upstreams", "sed -n s/^PIHOLE_DNS_[0-9]*=//p /etc/pihole/setupVars.conf"):
            out("", 127, "OCI runtime exec failed\n")
    unknown()
generic()
