#!/usr/local/bin/python3
# Runs audit.sh unmodified against every fixture in a private mount namespace and checks the result.
import hashlib, json, os, re, shutil, subprocess, sys

AUDIT, SRC, WORK = sys.argv[1], sys.argv[2], "/var/tmp/at"
STUB = "/var/tmp/at/stub.py"
ALWAYS = "systemctl dpkg dpkg-query apt-cache findmnt lsblk swapon df hostname ip ss nmcli sshd pgrep crontab".split()
HIDE = ["/usr/sbin/nft", "/usr/sbin/iptables", "/usr/bin/docker", "/usr/bin/pgrep"]
ALLOW = {
    "systemctl": r"show -p (LoadState|ActiveState|UnitFileState) --value \S+|is-active --quiet \S+|get-default|list-units --type=timer --all --no-legend --plain|list-unit-files --no-legend --plain home-assistant\* hass\*",
    "dpkg": r"--print-architecture", "dpkg-query": r"-W -f=\$\{db:Status-Abbrev\} \$\{Version\}\\n \S+",
    "apt-cache": r"policy docker-ce", "findmnt": r"-no SOURCE /", "lsblk": r"-no PKNAME \S+|-e 1,7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT",
    "swapon": r"--noheadings --show=NAME,SIZE", "df": r"-P /", "hostname": r"",
    "ip": r"-br link|-4 -o addr show scope global|route show default|-6 -o addr show scope global|-o addr show|-br link show type wireguard",
    "ss": r"-H -lntup", "nmcli": r"-t -f UUID,TYPE,DEVICE con show --active|-g ipv4\.method con show [0-9a-f-]{36}",
    "sshd": r"-T|-T -C user=[a-z0-9_.-]+,host=localhost,addr=127\.0\.0\.1", "pgrep": r"-x [a-z-]+", "crontab": r"-l -u [a-z0-9_-]+",
    "ufw": r"status|status numbered", "nft": r"list tables", "iptables": r"-S DOCKER-USER",
    "pihole": r"-v", "pihole-FTL": r"--config (dhcp\.active|dns\.upstreams)",
    "docker": r"version --format \{\{\.Server\.Version\}\}|compose version --short|ps -aq|inspect --format .+|image inspect --format \{\{range \.RepoDigests\}\}\{\{\.\}\} \{\{end\}\} \S+|exec \S+ (pihole -v|pihole-FTL --config (dhcp\.active|dns\.upstreams)|sed -n s/\^DHCP_ACTIVE=//p /etc/pihole/setupVars\.conf|sed -n s/\^PIHOLE_DNS_\[0-9\]\*=//p /etc/pihole/setupVars\.conf)|network ls -q|network inspect --format .+",
    "git": r"--no-optional-locks -C \S+ (rev-parse --is-inside-work-tree|rev-parse --show-toplevel|status --porcelain|remote -v|tag -l pre-adopt)",
    "runuser": r"-u [a-z0-9_-]+ -- env HOME=\S+ git --no-optional-locks -C \S+ (rev-parse --is-inside-work-tree|rev-parse --show-toplevel|status --porcelain|remote -v|tag -l pre-adopt)",
}

def manifest(root):
    h = hashlib.sha256()
    for dp, dn, fn in sorted(os.walk(root)):
        dn.sort()
        for f in sorted(fn):
            p = os.path.join(dp, f); st = os.lstat(p)
            h.update(("%s %o %d %d" % (os.path.relpath(p, root), st.st_mode, st.st_uid, st.st_size)).encode())
            if os.path.isfile(p) and not os.path.islink(p): h.update(open(p, "rb").read())
    return h.hexdigest()

def run_fixture(name):
    src = os.path.join(SRC, name); d = os.path.join(WORK, name)
    shutil.rmtree(d, ignore_errors=True); shutil.copytree(src, d, symlinks=True)
    meta = json.load(open(os.path.join(d, "meta.json"))); root = os.path.join(d, "root")
    sb = os.path.join(d, "sbin"); os.makedirs(sb)
    for c in ALWAYS + [h for h in meta["have"] if h not in ("git",)]:
        os.symlink(STUB, os.path.join(sb, c))
    for c, real in [("git", "/usr/bin/git"), ("runuser", "/usr/sbin/runuser")]:
        open(os.path.join(sb, c), "w").write('#!/bin/bash\nprintf \'%%s\\n\' "$(/usr/local/bin/python3 -c \'import json,sys; print(json.dumps(sys.argv[1:]))\' %s "$@")" >> "${FX:-%s}/calls.log"\nexec %s "$@"\n' % (c, d, real))
        os.chmod(os.path.join(sb, c), 0o755)
    hide = os.path.join(d, "hidden"); open(hide, "w").close(); os.chmod(hide, 0o644)
    subprocess.run(["chown", "-R", "1000:1000", os.path.join(root, "home", meta["owner"])], check=True)
    for ro in meta.get("root_owned", []): subprocess.run(["chown", "-R", "0:0", os.path.join(root, ro)], check=True)
    open(os.path.join(d, "calls.log"), "a").close(); os.chmod(os.path.join(d, "calls.log"), 0o666)
    before = manifest(root)
    for p in ["/var/spool/cron", "/usr/share/hassio"]: os.makedirs(p, exist_ok=True)
    mounts = "\n".join([
        "mount --bind %s/etc /etc" % root, "mount --bind %s/home /home" % root, "mount --bind %s/srv /srv" % root,
        "mount --bind %s/root /root" % root, "mount --bind %s/var/spool/cron /var/spool/cron" % root,
        "mount --bind %s/usr/share/hassio /usr/share/hassio" % root, "mount --bind %s/meminfo /proc/meminfo" % d,
        "mount --bind %s /usr/local/sbin" % sb] + ["[ -e %s ] && mount --bind %s %s" % (h, hide, h) for h in HIDE])
    script = "set -e\n%s\nset +e\ncd /\nexec bash %s/audit.sh %s\n" % (mounts, WORK, " ".join(meta.get("args", [])))
    env = {"PATH": "/usr/bin:/bin", "FX": d, "SUDO_USER": meta["owner"], "AUDIT_CANARY_ENV": meta["env_canary"],
           "HOME": "/root", "TERM": "dumb"}
    p = subprocess.run(["unshare", "-m", "--propagation", "private", "bash", "-c", script], env=env,
                       capture_output=True, text=True, timeout=300)
    out = p.stdout + p.stderr
    open(os.path.join(d, "output.txt"), "w").write(out)
    after = manifest(root)
    problems = []
    if p.returncode != 0: problems.append("exit code %d" % p.returncode)
    leaked = [c for c in meta["canaries"] if c in out]
    if leaked: problems.append("CANARY LEAK: " + ", ".join(leaked))
    if before != after: problems.append("fixture tree changed")
    m = re.search(r"\n== Findings\n(.*?)\n\n", out, re.S)
    cats = "RISK|NOTE" if meta.get("docs") else "BLOCKER|REBUILD|DECIDE|INFO"
    got = sorted(re.findall(r"^(%s)\s+(\S+)" % cats, m.group(1), re.M)) if m else []
    if m and len(got) != len([l for l in m.group(1).splitlines() if l.strip()]): problems.append("findings lines outside the expected categories")
    got = sorted("%s|%s" % g for g in got)
    if not m: problems.append("no Findings section")
    missing = sorted(set(meta["expected"]) - set(got)); extra = sorted(set(got) - set(meta["expected"]))
    if missing: problems.append("missing findings: " + ", ".join(missing))
    if extra: problems.append("unexpected findings: " + ", ".join(extra))
    if len(got) != len(set(got)): problems.append("duplicate findings: " + ", ".join(sorted({g for g in got if got.count(g) > 1})))
    if meta["blocker_only"] and re.search(r"^== (?!System|Findings)", out, re.M): problems.append("sections after a BLOCKER")
    if meta["inventory_only"]:
        allowed = r"(System|Inventory only|Listening ports.*|Docker|Containers|Pi-hole|Home Assistant|Other services|Findings)$"
        secs = re.findall(r"^== (.*)$", out, re.M)
        bad = [x for x in secs if not re.match(allowed, x)]
        if bad: problems.append("sections outside the inventory after a BLOCKER: " + ", ".join(bad))
        if "Inventory only" not in secs: problems.append("no Inventory only section")
        if "adopted as" in out: problems.append("adopt wording in an inventory-only run")
        for w in meta["inventory"]:
            if w not in out: problems.append("inventory misses: " + w)
    if meta.get("docs"):
        if not out.startswith("Home Lab Starter Kit audit ") or ", mode docs," not in out.splitlines()[0]: problems.append("first line does not say mode docs")
        bad = [w for w in ["adopt", "the kit", "LAN_PORTS", "setup-base", "ebuild", "Phase", "Claude", "Inventory only", "kept"] if w in out]
        if re.search(r"\bkit\b", out): bad.append("kit")
        if bad: problems.append("adopt or kit wording in docs output: " + ", ".join(bad))
        if not meta["blocker_only"]:
            want = ["System", "Users and login", "sudo", "SSH", "Network", "Listening ports (protocol, address, port, process)", "Firewall", "Docker", "Containers",
                    "Docker networks (name, driver, subnet and gateway, parent interface, internal)", "Pi-hole", "Home Assistant", "Other services",
                    "Timers (unit, state)", "Storage", "Compose folders", "Findings"]
            secs = re.findall(r"^== (.*)$", out, re.M)
            if secs != want: problems.append("docs sections differ: %s" % secs)
        for w in meta.get("docs_expect", []):
            if w not in out: problems.append("docs output misses: " + w)
    for w in meta.get("lines_re", []):
        if not re.search(w, out, re.M): problems.append("output misses a line like: " + w)
    for w in meta.get("lines_absent", []):
        if re.search(w, out, re.M): problems.append("output has a line it must not have: " + w)
    calls = [l for l in open(os.path.join(d, "calls.log")).read().splitlines()] if os.path.exists(os.path.join(d, "calls.log")) else []
    for l in calls:
        if l.startswith("UNKNOWN "): problems.append("stub got an unplanned query: " + l[8:]); continue
        a = json.loads(l); c, k = a[0], " ".join(a[1:])
        if c not in ALLOW or not re.fullmatch(ALLOW[c], k): problems.append("call not on the read-only list: %s %s" % (c, k))
        if meta["no_docker_calls"] and c == "docker": problems.append("docker was called while the daemon was stopped")
    return problems, len(calls), out

def mask_test():
    src = open(AUDIT).read()
    fn = re.search(r"^mask\(\) \{\n.*?^\}\n", src, re.M | re.S).group(0)
    digest = "sha256:" + "ab" * 32
    cases = [
        ("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiI0NTZmNzg5YWJjZGVmMDEyMzQ1Njc4OWFiY2RlZiIsImlhdCI6MTcwMDAwMDAwMH0.Xk3yJZbq8lJmB5Y0w2a4bQ9sS1pN7fH6tD3vR0cK2uE",
         "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.[masked].[masked]"),
        ("token ghp_" + "A1b2C3d4E5" * 4 + " end", "token [masked] end"),
        ("wg PrivateKey = yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=", "wg PrivateKey = [masked]"),
        ("b64 with slash ab+cdEFGHijklmnopqrstuvwxyz0123/456789ABCDEFGHIJKLMNOPQRS=", "b64 with slash ab+cdEFGHijklmnopqrstuvwxyz0123/456789ABCDEFGHIJKLMNOPQRS="),
        ("image ghcr.io/home-assistant/raspberrypi4-64-homeassistant:2026.12.1@" + digest, None),
        ("path /home/someone/stacks/homeassistant/config/custom_components/integration", None),
        ("digest " + digest + " done", None),
        ("hex64 " + "cd" * 32, "hex64 [masked]"),
        ("short " + "x" * 39, None),
    ]
    probs = []
    for i, (inp, exp) in enumerate(cases):
        exp = inp if exp is None else exp
        got = subprocess.run(["bash", "-c", fn + "\nmask"], input=inp + "\n", capture_output=True, text=True).stdout.rstrip("\n")
        if got != exp: probs.append("mask case %d: got %r, expected %r" % (i, got, exp))
    return probs

def nonroot_test():
    p = subprocess.run(["runuser", "-u", "nobody", "--", "bash", AUDIT], capture_output=True, text=True)
    return [] if (p.returncode == 1 and "run with sudo" in p.stderr and not p.stdout) else ["non-root run not refused: rc %d %r" % (p.returncode, p.stdout + p.stderr)]

os.makedirs(WORK, exist_ok=True); shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "stub.py"), STUB); os.chmod(STUB, 0o755); shutil.copy(AUDIT, os.path.join(WORK, "audit.sh")); os.chmod(os.path.join(WORK, "audit.sh"), 0o644)
total = 0
for name in sorted(os.listdir(SRC)):
    probs, n, _ = run_fixture(name)
    print("%-4s %s  (%d stub calls)" % (name, "PASS" if not probs else "FAIL", n))
    for p in probs: print("       - " + p)
    total += len(probs)
for label, f in [("mask", mask_test), ("non-root", nonroot_test)]:
    probs = f(); print("%-8s %s" % (label, "PASS" if not probs else "FAIL"))
    for p in probs: print("       - " + p)
    total += len(probs)
print("problems: %d" % total)
sys.exit(1 if total else 0)
