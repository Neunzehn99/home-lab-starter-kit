#!/usr/local/bin/python3
# Runs setup-base.sh (and check-base.sh) against fake Pis in a private mount namespace.
#   sudo python3 run.py <kit folder> [baseline setup-base.sh]
# Linux only, as root. Prints PASS/FAIL per case, exit 1 on any problem.
import hashlib, json, os, re, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build as B  # noqa: E402

KIT = os.path.abspath(sys.argv[1])
BASELINE = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "baseline", "setup-base-before-adopt.sh")
WORK = "/var/tmp/ad"
STUB = os.path.join(WORK, "stub.py")
OWNER = B.OWNER
SB = "/home/%s/stacks/host/setup-base.sh" % OWNER
PROBLEMS = []

def manifest(root):
    m = {}
    for dp, dn, fn in os.walk(root):
        if "/.git" in dp or dp.endswith("/.git"): continue
        for f in fn:
            p = os.path.join(dp, f)
            if os.path.islink(p) or not os.path.isfile(p): continue
            m[os.path.relpath(p, root)] = hashlib.sha256(open(p, "rb").read()).hexdigest()
    return m

def prepare(fx, name):
    d = os.path.join(WORK, name); fx.write(KIT, d); return d

def clone(src, name):
    d = os.path.join(WORK, name); shutil.rmtree(d, ignore_errors=True); shutil.copytree(src, d, symlinks=True)
    subprocess.run(["chown", "-R", "1000:1000", os.path.join(d, "root", "home", OWNER)], check=True)
    for f in ["calls.log", "out.txt"]:
        p = os.path.join(d, f)
        if os.path.exists(p): os.remove(p)
    return d

def setconf(d, **kw):
    p = os.path.join(d, "root/home/%s/stacks/host/setup.conf" % OWNER); t = open(p).read()
    for k, v in kw.items(): t = re.sub(r"^%s=.*$" % k, "%s=%s" % (k, v), t, flags=re.M)
    open(p, "w").write(t)

def run(d, args, tty="ok\n", script=SB, shell=None):
    meta = json.load(open(os.path.join(d, "meta.json"))); root = os.path.join(d, "root")
    sb = os.path.join(d, "sbin"); shutil.rmtree(sb, ignore_errors=True); os.makedirs(sb)
    for c in meta["stubs"] + meta.get("extra_stubs", []): os.symlink(STUB, os.path.join(sb, c))
    w = os.path.join(sb, "runuser")
    open(w, "w").write('#!/bin/bash\nprintf \'%s\\n\' "$(/usr/local/bin/python3 -c \'import json,sys; print(json.dumps(sys.argv[1:]))\' runuser "$@")" >> "$FX/calls.log"\nexec /usr/sbin/runuser "$@"\n')
    os.chmod(w, 0o755)
    open(os.path.join(d, "tty"), "w").write(tty)
    log = os.path.join(d, "calls.log"); open(log, "a").close(); os.chmod(log, 0o666); os.chmod(os.path.join(d, "state.json"), 0o666)
    os.makedirs("/var/lib/home-lab-kit", exist_ok=True); os.makedirs("/var/backups/home-lab-kit", exist_ok=True)
    compat = meta["compat"].replace("\0", "\\0")
    mounts = "\n".join([
        "mount --bind %s/etc /etc" % root, "mount --bind %s/home /home" % root, "mount --bind %s/boot /boot" % root,
        "mount --bind %s/var/lib/home-lab-kit /var/lib/home-lab-kit" % root, "mount --bind %s/var/backups/home-lab-kit /var/backups/home-lab-kit" % root,
        "mount --bind %s /usr/local/sbin" % sb, "mount -t tmpfs tmpfs /tmp", "mkdir -p /var/cache/apt/archives", "mount -t tmpfs tmpfs /var/cache/apt/archives", "mount -t tmpfs tmpfs /sys/firmware",
        "mkdir -p /sys/firmware/devicetree/base", "printf '%s' > /sys/firmware/devicetree/base/compatible" % compat,
        "mount --bind %s/tty /dev/tty" % d])
    cmdline = shell or "exec bash %s %s" % (script, " ".join("'%s'" % a for a in args))
    scr = "set -e\n%s\nset +e\ncd /\n%s\n" % (mounts, cmdline)
    env = {"PATH": "/usr/local/sbin:/usr/bin:/bin", "FX": d, "SUDO_USER": OWNER, "HOME": "/root", "TERM": "dumb", "LC_ALL": "C"}
    p = subprocess.run(["unshare", "-m", "--propagation", "private", "bash", "-c", scr], env=env, capture_output=True, text=True, timeout=300)
    out = p.stdout + p.stderr
    open(os.path.join(d, "out.txt"), "a").write("$ %s\n%s\n" % (" ".join(args), out))
    return p.returncode, out

def ncalls(d): return [norm(json.dumps(c)) for c in calls(d)]

def calls(d):
    r = []
    for l in open(os.path.join(d, "calls.log")).read().splitlines():
        if l.startswith("UNKNOWN "): r.append(["UNKNOWN"] + json.loads(l[8:])); continue
        r.append(json.loads(l))
    return r

def mutating(c):
    n, a = c[0], [x for x in c[1:] if x not in ("-q", "-y", "--quiet")]
    if n == "systemctl": return a[:1] and a[0] in ("mask", "disable", "enable", "restart", "stop", "reload", "daemon-reload")
    if n in ("systemd-run", "usermod"): return True
    if n == "nmcli": return a[:2] in (["con", "mod"], ["con", "up"])
    if n == "apt-get": return a[:1] in (["install"], ["full-upgrade"], ["purge"], ["remove"]) and "--download-only" not in a
    if n == "docker": return a[:1] in (["pull"], ["restart"], ["rm"], ["stop"])
    if n == "ufw": return not (a[:1] in (["status"], ["show"]) or a == ["status", "verbose"])
    if n == "udevadm": return True
    return False

def muts(d): return [" ".join(x for x in c if x not in ("-q", "-y", "--quiet")) for c in calls(d) if mutating(c)]

def check(case, cond, msg):
    if not cond: PROBLEMS.append("%s: %s" % (case, msg))
    return cond

def held(out): return sorted(set(re.findall(r"^   HELD (\S+):", out, re.M)))

def norm(s):
    s = re.sub(r"/tmp/tmp\.[A-Za-z0-9]+", "/tmp/TMP", s)
    s = re.sub(r"\t\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(\.\d+)? [+-]\d{4}", "\tTIME", s)
    s = re.sub(r"\.\d{8}-\d{6}", ".STAMP", s)
    s = re.sub(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d", "ISO", s)
    return s

def unknown(case, d):
    u = [" ".join(c) for c in calls(d) if c[0] == "UNKNOWN"]
    check(case, not u, "unplanned stub calls: %s" % u)

def case(name):
    def deco(f):
        before = len(PROBLEMS)
        try: f(name)
        except Exception as e: PROBLEMS.append("%s: exception %r" % (name, e))
        print("%-26s %s" % (name, "PASS" if len(PROBLEMS) == before else "FAIL"))
        for p in PROBLEMS[before:]: print("     - " + p)
        return f
    return deco

# ================================================================ setup
shutil.rmtree(WORK, ignore_errors=True); os.makedirs(WORK)
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "stub.py"), STUB); os.chmod(STUB, 0o755)
STAGES = ["base", "sshd", "sudo", "ufw"]

# ---------------------------------------------------------------- N0: MODE=new behaves exactly as before
@case("N0 new = before (dry)")
def _(c):
    old = prepare(B.fresh(), "n0-old-dry"); new = prepare(B.fresh(), "n0-new-dry")
    p = os.path.join(old, "root", SB.lstrip("/")); open(p, "w").write(B.render(open(BASELINE).read(), "new"))
    for st in STAGES:
        r1, o1 = run(old, ["--stage", st, "--dry-run"]); r2, o2 = run(new, ["--stage", st, "--dry-run"])
        check(c, r1 == r2, "%s: exit %d before, %d now" % (st, r1, r2))
        check(c, norm(o1) == norm(o2), "%s: output differs" % st)
    check(c, ncalls(old) == ncalls(new), "call logs differ")
    unknown(c, new)

N0_NEW = None
@case("N0 new = before (real)")
def _(c):
    global N0_NEW
    old = prepare(B.fresh(), "n0-old"); new = prepare(B.fresh(), "n0-new")
    p = os.path.join(old, "root", SB.lstrip("/")); open(p, "w").write(B.render(open(BASELINE).read(), "new"))
    for st in STAGES:
        r1, o1 = run(old, ["--stage", st]); r2, o2 = run(new, ["--stage", st])
        check(c, r1 == 0 and r2 == 0, "%s: exit %d before, %d now" % (st, r1, r2))
        if norm(o1) != norm(o2):
            a, b = norm(o1).splitlines(), norm(o2).splitlines()
            i = next((i for i in range(min(len(a), len(b))) if a[i] != b[i]), min(len(a), len(b)))
            check(c, False, "%s: output differs at line %d: %r / %r" % (st, i, a[i] if i < len(a) else None, b[i] if i < len(b) else None))
    check(c, ncalls(old) == ncalls(new), "call logs differ")
    m1, m2 = manifest(os.path.join(old, "root")), manifest(os.path.join(new, "root"))
    m1.pop("home/%s/stacks/host/setup-base.sh" % OWNER); m2.pop("home/%s/stacks/host/setup-base.sh" % OWNER)
    st1 = norm(open(os.path.join(old, "root/var/lib/home-lab-kit/state")).read()); st2 = norm(open(os.path.join(new, "root/var/lib/home-lab-kit/state")).read())
    for m in (m1, m2):
        m.pop("var/lib/home-lab-kit/state", None)
        for k in [k for k in m if k.startswith("var/backups/")]: m[re.sub(r"\.\d{8}-\d{6}", ".STAMP", k)] = m.pop(k)
    check(c, m1 == m2, "final trees differ: %s" % sorted(k for k in set(m1) | set(m2) if m1.get(k) != m2.get(k)))
    check(c, st1 == st2, "state files differ")
    check(c, json.load(open(os.path.join(old, "state.json"))) == json.load(open(os.path.join(new, "state.json"))), "stub states differ")
    unknown(c, new)
    N0_NEW = new

@case("EEPROM Pi 3 (no EEPROM)")
def _(c):
    d = prepare(B.fresh("pi3", compat=B.PI3), "pi3")
    r, o = run(d, ["--stage", "base", "--only", "eeprom"])
    check(c, r == 0, "exit %d" % r)
    check(c, "no bootloader EEPROM on this board" in o, "message missing")
    check(c, not any(x[0] == "rpi-eeprom-update" for x in calls(d)), "rpi-eeprom-update was called")

@case("SD smartd off (new, F18)")
def _(c):
    x = B.fresh("pi3sd", compat=B.PI3)
    x.conf(STORAGE="sd", USB_ID="", UAS_QUIRK="no", TRIM="none", TRIM_LIMIT="")
    x.state["rootsrc"], x.state["rootdisk"] = "/dev/mmcblk0p2", "mmcblk0"
    x.state["packages"]["smartmontools"] = "7.4"
    x.state["units"]["smartmontools.service"] = dict(enabled="enabled", active="failed")
    d = prepare(x, "pi3sd")
    r, o = run(d, ["--stage", "base", "--only", "packages"])
    check(c, r == 0, "exit %d" % r)
    check(c, "smartd has no disk to watch on an SD card" in o, "SD message missing")
    check(c, ["systemctl", "disable", "--now", "smartmontools.service"] in calls(d), "smartmontools.service not disabled")
    r, o = run(d, ["--stage", "base", "--only", "packages"])
    check(c, "smartmontools.service already disabled" in o, "second run not idempotent")
    unknown(c, d)

# ---------------------------------------------------------------- config and option checks
@case("CFG refusals")
def _(c):
    d = prepare(B.fresh(), "cfg-new")
    setconf(d, KEEP="svc.avahi"); r, o = run(d, ["--stage", "base", "--dry-run"])
    check(c, r == 1 and "KEEP is for MODE=adopt only" in o, "KEEP in MODE=new not refused")
    setconf(d, KEEP="", LAN_PORTS="1883/tcp"); r, o = run(d, ["--stage", "base", "--dry-run"])
    check(c, r == 1 and "LAN_PORTS is for MODE=adopt only" in o, "LAN_PORTS in MODE=new not refused")
    setconf(d, LAN_PORTS=""); r, o = run(d, ["--stage", "base", "--accept", "svc.avahi"])
    check(c, r == 1 and "--accept is for MODE=adopt only" in o, "--accept in MODE=new not refused")
    r, o = run(d, ["--snapshot"])
    check(c, r == 1 and "--snapshot is for MODE=adopt only" in o, "--snapshot in MODE=new not refused")
    a = prepare(B.messy("cfg-adopt"), "cfg-adopt")
    for kw, msg in [({"KEEP": "bogus"}, "KEEP=bogus is not a known item"), ({"LAN_PORTS": "abc"}, "LAN_PORTS entry 'abc'"),
                    ({"LAN_PORTS": "70000/tcp"}, "out of range"), ({"LAN_PORTS": "1883/tcp closed:1883/tcp"}, "more than once")]:
        setconf(a, KEEP="", LAN_PORTS=""); setconf(a, **kw); r, o = run(a, ["--stage", "base", "--dry-run"])
        check(c, r == 1 and msg in o, "%s not refused with '%s'" % (kw, msg))
    setconf(a, KEEP="", LAN_PORTS="")
    for args, msg in [(["--stage", "base", "--accept", "ssh.password"], "belongs to stage sshd"),
                      (["--stage", "base", "--accept", "nothing.here"], "unknown item"),
                      (["--stage", "ufw", "--accept", "fw.nft"], "can only be kept knowingly"),
                      (["--stage", "sshd", "--accept", "dns-group=abcdef"], "belongs to stage base"),
                      (["--stage", "base", "--accept", "dns-group=xyz"], "six characters")]:
        r, o = run(a, args + ["--dry-run"]); check(c, r == 1 and msg in o, "%s not refused with '%s'" % (args, msg))
    setconf(a, KEEP="svc.avahi"); r, o = run(a, ["--stage", "base", "--accept", "svc.avahi", "--dry-run"])
    check(c, r == 1 and "remove it from KEEP first" in o, "KEEP + --accept not refused")
    check(c, not muts(a), "changes during refused runs: %s" % muts(a))

# ---------------------------------------------------------------- snapshot
SNAP = None
@case("SN snapshot")
def _(c):
    global SNAP
    d = prepare(B.messy(), "messy")
    r, o = run(d, ["--stage", "base"])
    check(c, r == 1 and "run sudo bash ~/stacks/host/setup-base.sh --snapshot first" in o, "stage without snapshot not refused")
    r, o = run(d, ["--stage", "base", "--dry-run"])
    check(c, r == 0 and "No snapshot yet" in o, "dry run without snapshot should work (exit %d)" % r)
    check(c, not muts(d), "changes before the snapshot: %s" % muts(d))
    r, o = run(d, ["--snapshot"])
    check(c, r == 0, "snapshot exit %d: %s" % (r, o[-400:]))
    st = os.path.join(d, "root/home/%s/stacks" % OWNER); pa = os.path.join(st, "host/pre-adopt")
    for f in ["units.txt", "packages.txt", "groups.txt", "sshd-T.txt", "ufw.txt", "ports.txt", "nm-dns.txt", "docker.txt", "README.txt",
              "files/etc_docker_daemon.json", "files/etc_sudoers.d_010_pi-nopasswd", "files/boot_firmware_cmdline.txt", "files/etc_apt_sources.list.d_docker.list"]:
        check(c, os.path.exists(os.path.join(pa, f)), "pre-adopt/%s missing" % f)
    allp = "".join(open(os.path.join(dp, f), errors="replace").read() for dp, _, fn in os.walk(pa) for f in fn)
    leaked = [s for s in json.load(open(os.path.join(d, "meta.json")))["secrets"] if s in allp]
    check(c, not leaked, "secrets in pre-adopt: %s" % leaked)
    g = lambda *a: subprocess.run(["git", "-c", "safe.directory=*", "-C", st] + list(a), capture_output=True, text=True).stdout
    check(c, g("tag").split() == ["kit-templates", "pre-adopt"], "tags: %r" % g("tag"))
    t1 = g("ls-tree", "-r", "--name-only", "kit-templates").split()
    check(c, "host/setup.conf" not in t1 and not any(x.startswith("host/pre-adopt") for x in t1) and "host/setup-base.sh" in t1, "kit-templates commit content wrong")
    check(c, "host/setup.conf" in g("ls-tree", "-r", "--name-only", "pre-adopt").split(), "pre-adopt commit lacks setup.conf")
    check(c, g("status", "--porcelain").strip() == "", "tree not clean after snapshot: %r" % g("status", "--porcelain"))
    check(c, not os.path.exists(os.path.join(st, "host/fstab")), "collect.sh ran (host/fstab exists)")
    check(c, os.stat(os.path.join(st, ".git")).st_uid == 1000, ".git not owned by the admin user")
    r, o = run(d, ["--snapshot"])
    check(c, r == 1 and "taken once" in o, "second snapshot not refused")
    check(c, not muts(d), "changing calls: %s" % muts(d))
    unknown(c, d)
    SNAP = d

# ---------------------------------------------------------------- A1 messy adopt, base stage
EXPECT_HELD = sorted(["apt.upgrade", "boot.cmdline", "boot.radios", "dns.host", "docker.daemonjson", "docker.repo",
                      "/etc/systemd/journald.conf.d/size.conf", "remote.rpi-connect-lite", "svc.avahi", "svc.serial", "svc.wpa", "trim.timer"])
CODE = None
@case("A1 base: held, additive only")
def _(c):
    global CODE
    d = clone(SNAP, "a1-base"); root = os.path.join(d, "root")
    m0 = manifest(root)
    r, o = run(d, ["--stage", "base"])
    check(c, r == 0, "exit %d: %s" % (r, o[-500:]))
    check(c, held(o) == EXPECT_HELD, "held: %s" % held(o))
    m = re.search(r"--accept dns-group=([0-9a-f]{6})", o); CODE = m.group(1) if m else None
    check(c, CODE is not None, "no DNS group code")
    grp = re.search(r"== DNS group.*?\n((?:   \S+ .*\n)+)", o)
    check(c, grp and sorted(re.findall(r"^   ([a-z]+\.[a-z.-]+) {2,}", grp.group(1), re.M)) == ["apt.upgrade", "dns.host", "docker.daemonjson", "svc.avahi"], "DNS group items wrong")
    mm = muts(d)
    allowed = re.compile(r"^(apt-get install unattended-upgrades smartmontools sg3-utils|systemctl restart systemd-journald|docker pull \S+|usermod -aG docker %s)$" % OWNER)
    check(c, all(allowed.match(x) for x in mm), "non-additive calls: %s" % [x for x in mm if not allowed.match(x)])
    m1 = manifest(root); ch = sorted(k for k in set(m0) | set(m1) if m0.get(k) != m1.get(k))
    want = ["etc/apt/apt.conf.d/20auto-upgrades", "etc/group", "etc/systemd/journald.conf.d/persistent.conf", "var/lib/home-lab-kit/state"]
    check(c, ch == want, "changed files: %s" % ch)
    check(c, "base-partial" in open(os.path.join(root, "var/lib/home-lab-kit/state")).read(), "stage not marked partial")
    r, o2 = run(d, ["--stage", "base"])
    check(c, r == 0 and held(o2) == EXPECT_HELD and "changed: 0" in o2, "second run not idempotent")
    unknown(c, d)

@case("A1 base: single accepts")
def _(c):
    d = clone(SNAP, "a1-single")
    r, o = run(d, ["--stage", "base", "--accept", "svc.avahi"])
    check(c, r == 1 and "part of the DNS group" in o, "single accept of a DNS item not refused")
    check(c, not muts(d), "changes after refusal: %s" % muts(d))
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "base", "--accept", "remote.rpi-connect-lite", "--accept", "/etc/systemd/journald.conf.d/size.conf"])
    check(c, r == 0, "exit %d" % r)
    mm = muts(d)
    check(c, "apt-get purge rpi-connect-lite" in mm, "rpi-connect-lite not purged")
    check(c, not any("mask" in x or "nmcli" in x or "full-upgrade" in x or "restart docker" in x for x in mm), "other held items ran: %s" % mm)
    t = open(os.path.join(d, "root/etc/systemd/journald.conf.d/size.conf")).read()
    check(c, "200M" in t, "size.conf not replaced")
    check(c, any(f.startswith("size.conf.") for f in os.listdir(os.path.join(d, "root/var/backups/home-lab-kit"))), "no backup of size.conf")
    check(c, held(o) == sorted(set(EXPECT_HELD) - {"remote.rpi-connect-lite", "/etc/systemd/journald.conf.d/size.conf"}), "held: %s" % held(o))
    check(c, "accept remote.rpi-connect-lite" in open(os.path.join(d, "root/var/lib/home-lab-kit/state")).read(), "accept not recorded")

@case("A1 base: DNS group")
def _(c):
    d = clone(SNAP, "a1-dns")
    r, o = run(d, ["--stage", "base", "--accept", "dns-group=000000"])
    check(c, r == 1 and "the DNS group is now %s" % CODE in o, "wrong code not refused")
    check(c, not muts(d), "changes after a wrong code: %s" % muts(d))
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "base", "--accept", "dns-group=%s" % CODE])
    check(c, r == 0, "exit %d: %s" % (r, o[-400:]))
    mm = muts(d)
    order = [next((i for i, x in enumerate(mm) if x.startswith(p)), -1) for p in
             ["nmcli con mod", "apt-get full-upgrade", "systemctl mask --now avahi-daemon.service", "systemctl restart docker"]]
    check(c, all(i >= 0 for i in order) and order == sorted(order), "DNS items missing or out of order: %s" % mm)
    check(c, "ok: pihole healthy" in o, "Pi-hole health not checked")
    check(c, open(os.path.join(d, "root/etc/resolv.conf")).read().split() == ["nameserver", "9.9.9.9", "nameserver", "149.112.112.112"], "host DNS not Quad9")
    check(c, held(o) == sorted(set(EXPECT_HELD) - {"apt.upgrade", "dns.host", "docker.daemonjson", "svc.avahi"}), "held: %s" % held(o))
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "base", "--accept", "dns-group=%s" % CODE])
    check(c, r == 1 and "no DNS group is pending" in o, "stale group accept not refused")
    unknown(c, d)

@case("A1 base: KEEP")
def _(c):
    d = clone(SNAP, "a1-keep")
    setconf(d, KEEP="svc.avahi /etc/docker/daemon.json trim.timer")
    r, o = run(d, ["--stage", "base"])
    check(c, r == 0, "exit %d" % r)
    check(c, held(o) == sorted(set(EXPECT_HELD) - {"svc.avahi", "docker.daemonjson", "trim.timer"}), "held: %s" % held(o))
    kept = re.search(r"kept: 3\n((?:     - .*\n){3})", o)
    check(c, kept and sorted(re.findall(r"- (\S+)", kept.group(1))) == ["docker.daemonjson", "svc.avahi", "trim.timer"], "kept list wrong")
    m = re.search(r"--accept dns-group=([0-9a-f]{6})", o)
    check(c, m and m.group(1) != CODE, "DNS code did not change with KEEP")

@case("A1 base: docker.repo")
def _(c):
    d = clone(SNAP, "a1-repo")
    r, o = run(d, ["--stage", "base", "--only", "docker", "--accept", "docker.repo", "--accept", "/etc/apt/keyrings/docker.asc"])
    check(c, r == 0, "exit %d: %s" % (r, o[-400:]))
    root = os.path.join(d, "root")
    check(c, not os.path.exists(os.path.join(root, "etc/apt/sources.list.d/docker.list")), "docker.list still there")
    check(c, os.path.exists(os.path.join(root, "etc/apt/sources.list.d/docker.sources")), "docker.sources missing")
    check(c, "systemctl restart docker" not in muts(d), "Docker restarted although daemon.json was not accepted")
    check(c, "docker.daemonjson" in held(o), "daemon.json not held")

# ---------------------------------------------------------------- A1 sshd and sudo
@case("A1 sshd: held, then accepted")
def _(c):
    d = clone(SNAP, "a1-sshd"); dst = os.path.join(d, "root/etc/ssh/sshd_config.d/10-hardening.conf")
    r, o = run(d, ["--stage", "sshd"])
    check(c, r == 0, "exit %d" % r)
    check(c, held(o) == ["ssh.allowusers", "ssh.hardening", "ssh.password", "ssh.rootlogin"], "held: %s" % held(o))
    check(c, re.search(r"HELD ssh.allowusers: .*can no longer log in over SSH: bob\)", o) is not None, "bob not named as the only one shut out (the admin user has a user@address entry and must not be listed): %s" % re.findall(r"HELD ssh.allowusers.*", o))
    check(c, re.search(r"HELD ssh.allowusers: first AllowUsers: %s@192.168.1.20 %s@192.168.1.21 claude-ro@" % (OWNER, OWNER), o) is not None, "held text does not show the admin user's addresses")
    check(c, not os.path.exists(dst) and not muts(d), "something was written although everything is held")
    r, o = run(d, ["--stage", "sshd", "--accept", "ssh.password"])
    check(c, r == 0, "exit %d: %s" % (r, o[-300:]))
    t = open(dst).read()
    check(c, "PasswordAuthentication no" in t and "KbdInteractiveAuthentication no" in t and "AllowUsers" not in t and "PermitRootLogin" not in t, "drop-in content wrong:\n" + t)
    check(c, "systemctl reload ssh" in muts(d), "sshd not reloaded")
    check(c, held(o) == ["ssh.allowusers", "ssh.hardening", "ssh.rootlogin"], "held: %s" % held(o))
    r, o = run(d, ["--stage", "sshd", "--accept", "ssh.allowusers"])
    t = open(dst).read()
    check(c, r == 0 and "AllowUsers %s@192.168.1.20 %s@192.168.1.21 claude-ro@192.168.1.20 claude-ha@192.168.1.20" % (OWNER, OWNER) in t and "PasswordAuthentication no" in t and "PermitRootLogin" not in t, "second accept: drop-in wrong:\n" + t)

@case("A1 sshd: earlier drop-in wins")
def _(c):
    d = clone(SNAP, "a1-sshd-early")
    open(os.path.join(d, "root/etc/ssh/sshd_config.d/05-legacy.conf"), "w").write("PasswordAuthentication yes\n")
    r, o = run(d, ["--stage", "sshd", "--accept", "ssh.password"])
    check(c, r == 1 and "05-legacy.conf" in o and "Previous state restored" in o, "override not detected: %s" % o[-400:])
    check(c, not os.path.exists(os.path.join(d, "root/etc/ssh/sshd_config.d/10-hardening.conf")), "drop-in not removed again")
    check(c, "systemctl reload ssh" not in muts(d), "sshd reloaded although the check failed")

@case("A1 sshd: existing AllowUsers kept")
def _(c):
    d = clone(SNAP, "a1-sshd-allow")
    open(os.path.join(d, "root/etc/ssh/sshd_config.d/50-local.conf"), "w").write("AllowUsers %s bob\n" % OWNER)
    r, o = run(d, ["--stage", "sshd"])
    t = open(os.path.join(d, "root/etc/ssh/sshd_config.d/10-hardening.conf")).read()
    check(c, r == 0 and "ssh.allowusers" not in held(o), "existing AllowUsers: item held although additive")
    check(c, re.search(r"^AllowUsers %s@192.168.1.20 %s@192.168.1.21 claude-ro@\S+ claude-ha@\S+ %s bob$" % (OWNER, OWNER, OWNER), t, re.M) is not None, "merged AllowUsers wrong:\n" + t)
    check(c, o.count("AllowUsers: the existing entry %s stays, so %s may still log in from any address" % (OWNER, OWNER)) == 1, "no note that the existing plain entry keeps the admin user open: %s" % o[-600:])

@case("A1 sudo: held, then accepted")
def _(c):
    d = clone(SNAP, "a1-sudo"); rule = os.path.join(d, "root/etc/sudoers.d/010_pi-nopasswd")
    r, o = run(d, ["--stage", "sudo"])
    check(c, r == 0 and held(o) == ["sudo.nopasswd.owner"] and os.path.exists(rule), "NOPASSWD rule not held")
    check(c, os.path.exists(os.path.join(d, "root/etc/sudoers.d/90-timestamp-tty")), "tty rule (additive) not added")
    r, o = run(d, ["--stage", "sudo", "--accept", "sudo.nopasswd.owner"])
    check(c, r == 0 and not os.path.exists(rule), "NOPASSWD rule not removed after accept")

# ---------------------------------------------------------------- A1 ufw
@case("A1 ufw: ports decided first")
def _(c):
    d = clone(SNAP, "a1-ufw")
    r, o = run(d, ["--stage", "ufw"])
    check(c, r == 1 and "ports not decided yet" in o, "undecided ports not refused")
    check(c, "LAN_PORTS=DECIDE:1883/tcp DECIDE:445/tcp DECIDE:80/tcp" in o, "ready line missing:\n" + o[-600:])
    check(c, not muts(d), "ufw changed before the ports were decided: %s" % muts(d))
    setconf(d, LAN_PORTS="53/tcp 80/tcp"); r, o = run(d, ["--stage", "ufw"])
    check(c, r == 1 and "handled by the kit already" in o, "kit port in LAN_PORTS not refused")
    setconf(d, LAN_PORTS="80/tcp 1883/tcp closed:445/tcp")
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "ufw"])
    check(c, r == 0, "exit %d: %s" % (r, o[-500:]))
    rules = json.load(open(os.path.join(d, "state.json")))["ufw"]["rules"]
    check(c, "allow 445/tcp" not in rules, "closed:445/tcp did not remove the rule")
    check(c, any("port 1883 proto tcp" in x for x in rules) and any("port 80 proto tcp" in x for x in rules), "LAN_PORTS rules missing: %s" % rules)
    check(c, not any("enable" in x for x in muts(d)) and "ufw logging off" not in muts(d), "UFW re-enabled or logging changed although already active")

@case("A1 ufw: Docker port closed")
def _(c):
    d = clone(SNAP, "a1-ufw-docker")
    s = json.load(open(os.path.join(d, "state.json")))
    s["docker"]["containers"].append({"name": "web", "image": "nginx", "running": True, "ports": ["0.0.0.0:8443->443/tcp", "[::]:8443->443/tcp", "127.0.0.1:9000->9000/tcp"]})
    json.dump(s, open(os.path.join(d, "state.json"), "w"))
    setconf(d, LAN_PORTS="80/tcp 1883/tcp closed:445/tcp closed:8443/tcp")
    r, o = run(d, ["--stage", "ufw"])
    check(c, r == 1 and "published by Docker and UFW cannot filter it" in o, "closed: on a Docker port not refused")
    setconf(d, LAN_PORTS="80/tcp 1883/tcp closed:445/tcp")
    r, o = run(d, ["--stage", "ufw"])
    check(c, r == 1 and "DECIDE:8443/tcp" in o and "9000" not in o.split("Undecided")[-1], "Docker port not listed as undecided (or 127.0.0.1 port listed)")

@case("A1 ufw: second firewall")
def _(c):
    d = clone(SNAP, "a1-ufw-fw")
    s = json.load(open(os.path.join(d, "state.json"))); s["packages"]["netfilter-persistent"] = "1.0"; json.dump(s, open(os.path.join(d, "state.json"), "w"))
    setconf(d, LAN_PORTS="80/tcp 1883/tcp closed:445/tcp")
    r, o = run(d, ["--stage", "ufw"])
    check(c, r == 1 and "KEEP=fw.netfilter-persistent" in o and not muts(d), "second firewall not refused")
    setconf(d, KEEP="fw.netfilter-persistent"); r, o = run(d, ["--stage", "ufw"])
    check(c, r == 0 and "kept next to UFW" in o, "KEEP=fw.netfilter-persistent not honoured")

# ---------------------------------------------------------------- A2 Wi-Fi guard, A3 Docker stopped, A0 kit-built Pi
@case("A2 Wi-Fi guard")
def _(c):
    d = prepare(B.wifi(), "wifi")
    run(d, ["--snapshot"])
    r, o = run(d, ["--stage", "base", "--only", "services", "--accept", "svc.wpa"])
    r2, o2 = run(d, ["--stage", "base", "--only", "boot", "--accept", "boot.radios"])
    check(c, r == 0 and "wpa_supplicant stays" in o, "wpa guard missing")
    check(c, r2 == 0 and "radio overlays not written" in o2, "radio guard missing")
    check(c, not any("wpa_supplicant" in x for x in muts(d)), "wpa_supplicant masked")
    check(c, "disable-wifi" not in open(os.path.join(d, "root/boot/firmware/config.txt")).read(), "Wi-Fi overlay written")

@case("A3 Docker stopped")
def _(c):
    d = prepare(B.docker_stopped(), "dstop")
    run(d, ["--snapshot"])
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "base", "--accept", "/etc/docker/daemon.json"])
    check(c, r == 0, "exit %d: %s" % (r, o[-300:]))
    check(c, "Docker is installed but not running" in o, "warning missing")
    check(c, not any(x[0] == "docker" for x in calls(d)), "docker CLI called while the daemon is stopped")
    check(c, not any("docker" in x and "restart" in x for x in muts(d)), "Docker started")

@case("A0 kit-built Pi adopted")
def _(c):
    d = clone(N0_NEW, "a0")
    p = os.path.join(d, "root", SB.lstrip("/"))
    open(p, "w").write(B.render(open(os.path.join(KIT, "stacks/host/setup-base.sh")).read(), "adopt"))
    m = json.load(open(os.path.join(d, "meta.json"))); m["mode"] = "adopt"; json.dump(m, open(os.path.join(d, "meta.json"), "w"))
    r, o = run(d, ["--snapshot"]); check(c, r == 0, "snapshot exit %d" % r)
    open(os.path.join(d, "calls.log"), "w").close()
    s0 = json.load(open(os.path.join(d, "state.json"))); r0 = s0.pop("restarts", []); m0 = manifest(os.path.join(d, "root"))
    for st in STAGES:
        r, o = run(d, ["--stage", st])
        check(c, r == 0, "%s exit %d: %s" % (st, r, o[-300:]))
        check(c, not held(o), "%s: held %s" % (st, held(o)))
    s1 = json.load(open(os.path.join(d, "state.json"))); r1 = s1.pop("restarts", []); m1 = manifest(os.path.join(d, "root"))
    check(c, s0 == s1, "system state changed on a kit-built Pi")
    check(c, r1 == r0, "restarts on a kit-built Pi: %s" % r1[len(r0):])
    ch = sorted(k for k in set(m0) | set(m1) if m0.get(k) != m1.get(k) and k != "var/lib/home-lab-kit/state")
    check(c, not ch, "files changed on a kit-built Pi: %s" % ch)
    bad = [x for x in muts(d) if not x.startswith("ufw ")]
    check(c, not bad, "changing calls on a kit-built Pi: %s" % bad)
    unknown(c, d)

# ---------------------------------------------------------------- Debian 13 with Debian's docker.io (Pi 3 run A, 2026-12-20)
TRX = None; TRX_CODE = None
FAMILY = ["containerd", "docker-buildx", "docker-cli", "docker-compose", "docker.io", "runc"]
def idx(mm, prefix): return next((i for i, x in enumerate(mm) if x.startswith(prefix)), -1)
@case("A5 docker.io: held")
def _(c):
    global TRX, TRX_CODE
    d = prepare(B.trixie_dio(), "trx"); run(d, ["--snapshot"]); TRX = d
    open(os.path.join(d, "calls.log"), "w").close()
    for extra in ([], ["--dry-run"]):
        r, o = run(d, ["--stage", "base", "--only", "docker"] + extra)
        check(c, r == 0, "exit %d: %s" % (r, o[-300:]))
        check(c, "docker.repo" in held(o), "docker.repo not held: %s" % held(o))
        m = re.search(r"Debian packages that go: (.*)", o)
        check(c, m and m.group(1).split() == FAMILY, "packages that go: %s" % (m and m.group(1)))
        check(c, "The standalone command docker-compose goes with them" in o, "docker-compose command not named")
        check(c, re.search(r"^     pihole  restart: unless-stopped$", o, re.M) and re.search(r"^     oneshot  restart: no$", o, re.M), "restart policies not listed")
        check(c, "STAGE FAILED" not in o, "failure block on a run that did not fail")
    m = re.search(r"--accept dns-group=([0-9a-f]{6})", o); TRX_CODE = m.group(1) if m else None
    check(c, TRX_CODE is not None, "docker.repo is not in the DNS group")
    check(c, not [x for x in muts(d) if not x.startswith("usermod")], "changing calls while held: %s" % muts(d))
    unknown(c, d)

@case("A5 docker.io: replaced")
def _(c):
    d = clone(TRX, "trx-ok")
    r, o = run(d, ["--stage", "base", "--only", "docker", "--accept", "dns-group=%s" % TRX_CODE])
    check(c, r == 0, "exit %d: %s" % (r, o[-600:]))
    cl = [" ".join(x for x in k if x not in ("-q", "-y")) for k in calls(d)]
    dl, rm, ins = idx(cl, "apt-get install --download-only"), idx(cl, "apt-get remove"), idx(cl, "apt-get install docker-ce")
    check(c, 0 <= dl < rm < ins, "order download %d, remove %d, install %d" % (dl, rm, ins))
    check(c, rm >= 0 and sorted(cl[rm].split()[2:]) == FAMILY, "removed: %s" % (cl[rm] if rm >= 0 else None))
    st = json.load(open(os.path.join(d, "state.json")))
    check(c, all(p in st["packages"] for p in ["docker-ce", "docker-ce-cli", "containerd.io", "docker-buildx-plugin", "docker-compose-plugin"]), "new packages missing")
    check(c, not any(p in st["packages"] for p in FAMILY), "Debian packages left")
    check(c, st["units"]["docker.service"]["active"] == "active", "Docker not running at the end")
    check(c, "file check: no installed package other than" in o, "file check line missing")
    check(c, "STAGE FAILED" not in o and "ok: pihole healthy" in o, "failure block, or Pi-hole not checked")
    unknown(c, d)

@case("A5 docker.io: foreign owner")
def _(c):
    d = clone(TRX, "trx-foreign")
    st = json.load(open(os.path.join(d, "state.json"))); st["packages"]["othertool"] = "1.0"; st["owns"]["/usr/bin/ctr"] = "othertool"
    json.dump(st, open(os.path.join(d, "state.json"), "w"))
    r, o = run(d, ["--stage", "base", "--only", "docker", "--accept", "dns-group=%s" % TRX_CODE])
    check(c, r == 1 and "own files that the new Docker packages ship: othertool" in o, "foreign owner not refused (exit %d)" % r)
    check(c, not [x for x in muts(d) if x.startswith("apt-get")], "packages changed: %s" % muts(d))
    s1 = json.load(open(os.path.join(d, "state.json")))
    check(c, s1["units"]["docker.service"]["active"] == "active" and "docker.io" in s1["packages"], "Docker touched")
    check(c, "== STAGE FAILED at: Docker from Docker's apt repository" in o and "stopped with the ERROR above" in o, "failure block missing")
    check(c, "is NOT running now" not in o, "claims Docker is down although it runs")
    check(c, o.index("STAGE FAILED") < o.index("== Summary"), "failure block not above the summary")
    for mode in ("download", "missing"):
        d = clone(TRX, "trx-" + mode); st = json.load(open(os.path.join(d, "state.json")))
        if mode == "download": st["apt_fail"] = "download"
        else: st["deb_missing"] = ["docker-buildx-plugin"]
        json.dump(st, open(os.path.join(d, "state.json"), "w"))
        r, o = run(d, ["--stage", "base", "--only", "docker", "--accept", "dns-group=%s" % TRX_CODE])
        check(c, r == 1 and "could not list the files of the new Docker packages" in o, "%s: not stopped (exit %d)" % (mode, r))
        check(c, not [x for x in muts(d) if x.startswith("apt-get")], "%s: packages changed: %s" % (mode, muts(d)))

@case("A5 failed stage says so")
def _(c):
    d = clone(TRX, "trx-fail"); st = json.load(open(os.path.join(d, "state.json"))); st["apt_fail"] = "install-docker"
    json.dump(st, open(os.path.join(d, "state.json"), "w"))
    r, o = run(d, ["--stage", "base", "--accept", "dns-group=%s" % TRX_CODE, "--accept", "boot.cmdline", "--accept", "boot.radios", "--accept", "svc.wpa", "--accept", "svc.serial", "--accept", "trim.timer"])
    check(c, r == 100, "exit %d" % r)
    check(c, "== STAGE FAILED at: Docker from Docker's apt repository (key fingerprint checked) (exit 100)" in o, "no STAGE FAILED line: %s" % o[-700:])
    check(c, "stopped because a command failed" in o, "cause line missing")
    m = re.search(r"accepted, NOT run: (.*)", o)
    check(c, m and m.group(1).split() == ["boot.cmdline", "boot.radios", "docker.daemonjson"], "not-run list: %s" % (m and m.group(1)))
    m = re.search(r"accepted and started \(the last one may be half done\): (.*)", o)
    check(c, m and m.group(1).split()[-1] == "docker.repo", "started list: %s" % (m and m.group(1)))
    check(c, "Docker ran before this stage and is NOT running now" in o, "Docker-down line missing")
    check(c, o.index("STAGE FAILED") < o.index("== Summary"), "failure block not above the summary")
    check(c, "base-partial" not in open(os.path.join(d, "root/var/lib/home-lab-kit/state")).read().split("accept")[-1], "stage marked after a failure")
    # MODE=new: the same block, without the adopt lines
    n = prepare(B.fresh("new-fail"), "new-fail"); st = json.load(open(os.path.join(n, "state.json"))); st["apt_fail"] = "install"
    json.dump(st, open(os.path.join(n, "state.json"), "w"))
    r, o = run(n, ["--stage", "base"])
    check(c, r == 100 and "== STAGE FAILED at:" in o and "accepted" not in o.split("== Summary")[0].split("STAGE FAILED")[1], "MODE=new failure block wrong (exit %d)" % r)
    # a refused option is not a failed stage
    r, o = run(d, ["--stage", "base", "--accept", "nothing.here"])
    check(c, r == 1 and "STAGE FAILED" not in o, "refused option reported as a failed stage")

# ---------------------------------------------------------------- run A shape: UFW active with rules from anywhere, no ha (2026-12-20)
RA = None; WIDE = {}
def ufw_state(d): return json.load(open(os.path.join(d, "state.json")))["ufw"]
@case("A6 ufw: wide rules held")
def _(c):
    global RA
    d = prepare(B.run_a(), "run-a"); run(d, ["--snapshot"]); RA = d
    setconf(d, LAN_PORTS="1883/tcp 445/tcp closed:5353/udp")
    open(os.path.join(d, "calls.log"), "w").close()
    r, o = run(d, ["--stage", "ufw", "--dry-run"])
    check(c, r == 0, "dry run exit %d: %s" % (r, o[-500:]))
    check(c, "kit ports (by module): 22/tcp 53/tcp 53/udp 80/tcp" in o, "kit ports: %s" % re.findall(r"kit ports.*", o))
    check(c, "publishes it on 80, so the rule uses that (not 8080)" in o, "adopted web port not taken from Docker")
    for rule in ("allow 22/tcp", "allow 445/tcp", "allow from 10.9.0.0/24 to any port 9100 proto tcp"):
        m = re.search(r"HELD (fw\.rule\.[0-9a-f]{6}): existing rule 'ufw %s' lets traffic in from (.*?), not only from 192\.168\.1\.0/24\. Accept removes the rule: (.*)" % re.escape(rule), o)
        if check(c, m is not None, "not held: %s" % rule): WIDE[rule] = (m.group(1), m.group(2), m.group(3))
    check(c, len(held(o)) == 3, "held: %s" % held(o))
    if len(WIDE) == 3:
        check(c, WIDE["allow 22/tcp"][1] == "anywhere (IPv4 and IPv6)" and "still reaches it through the rule" in WIDE["allow 22/tcp"][2], "22: %s" % (WIDE["allow 22/tcp"],))
        check(c, "still reaches it" in WIDE["allow 445/tcp"][2], "445 is in LAN_PORTS but not named as covered")
        check(c, WIDE["allow from 10.9.0.0/24 to any port 9100 proto tcp"][1] == "10.9.0.0/24" and "closed for everyone afterwards" in WIDE["allow from 10.9.0.0/24 to any port 9100 proto tcp"][2], "9100 text wrong")
    check(c, "existing UFW rules: 5, wider than the home network and not decided by a closed: entry: 3" in o, "count line: %s" % re.findall(r"existing UFW rules.*", o))
    check(c, not muts(d), "changes in a dry run: %s" % muts(d))
    # a real run without a decision: LAN rules are added, the wide ones stay and are held, no pause
    r, o = run(d, ["--stage", "ufw"], tty="")
    check(c, r == 0 and len(held(o)) == 3, "exit %d, held %s" % (r, held(o)))
    rules = ufw_state(d)["rules"]
    check(c, "allow 22/tcp" in rules and "allow 445/tcp" in rules, "a held rule was removed: %s" % rules)
    check(c, not any(re.search(r"port (8123|5353|8080)\b", x) for x in rules), "rule for a module that was not chosen: %s" % rules)
    check(c, any("port 80 proto tcp comment 'Pi-hole UI" in x for x in rules) and any("port 22 proto tcp" in x and "from 192.168.1.0/24" in x for x in rules), "kit rules missing: %s" % rules)
    check(c, "there is no pause for a login test" in o and not any(x.startswith("systemd-run") for x in muts(d)), "pause or safety net although nothing was removed")
    check(c, "ufw-partial" in open(os.path.join(d, "root/var/lib/home-lab-kit/state")).read(), "stage not marked partial with held rules")
    unknown(c, d)

@case("A6 ufw: wide rules removed")
def _(c):
    d = clone(RA, "run-a-acc")
    acc = []
    for rule in ("allow 22/tcp", "allow 445/tcp"): acc += ["--accept", WIDE[rule][0]]
    setconf(d, LAN_PORTS="1883/tcp 445/tcp closed:5353/udp", KEEP=WIDE["allow from 10.9.0.0/24 to any port 9100 proto tcp"][0])
    r, o = run(d, ["--stage", "ufw"] + acc)
    check(c, r == 0, "exit %d: %s" % (r, o[-600:]))
    mm = muts(d); rules = ufw_state(d)["rules"]
    check(c, "allow 22/tcp" not in rules and "allow 445/tcp" not in rules, "wide rules still there: %s" % rules)
    check(c, "allow from 10.9.0.0/24 to any port 9100 proto tcp" in rules and "stays open wider than the home network" in o, "KEEP rule removed or not reported")
    check(c, "deny 23/tcp" in rules and "allow from 192.168.1.0/24 to any port 1883 proto tcp" in rules, "a rule that is not wide was touched")
    net, dele, add = idx(mm, "systemd-run --on-active=5min --unit=ufw-rollback"), idx(mm, "ufw --force delete allow 22/tcp"), max(i for i, x in enumerate(mm) if x.startswith("ufw allow from"))
    check(c, 0 <= net < dele and add < dele, "order: safety net %d, last LAN rule %d, first removal %d" % (net, add, dele))
    check(c, "Safety net: 2 rule(s) are removed from a running firewall" in o and "rollback timer stopped" in o, "safety net lines missing")
    check(c, "systemctl stop ufw-rollback.timer" in mm and not any(x in ("ufw enable", "ufw disable") for x in mm), "timer not stopped, or UFW toggled: %s" % mm)
    check(c, not held(o) and ufw_state(d)["active"], "held %s" % held(o))
    st = open(os.path.join(d, "root/var/lib/home-lab-kit/state")).read().splitlines()
    check(c, st[-1].startswith("ufw ") , "stage not marked done: %s" % st[-1:])
    unknown(c, d)

@case("A6 ufw: failed test puts rules back")
def _(c):
    d = clone(RA, "run-a-fail")
    setconf(d, LAN_PORTS="1883/tcp 445/tcp closed:5353/udp")
    r, o = run(d, ["--stage", "ufw", "--accept", WIDE["allow 22/tcp"][0]], tty="fail\n")
    check(c, r == 1 and "login test failed: the removed rule(s) are back (allow 22/tcp), UFW stays active as before" in o, "exit %d: %s" % (r, o[-400:]))
    check(c, "allow 22/tcp" in ufw_state(d)["rules"] and ufw_state(d)["active"], "rule not back, or UFW off")
    check(c, "== STAGE FAILED at: Firewall (UFW): rules (exit 1)" in o, "no failure block")
    r, o = run(d, ["--stage", "ufw", "--accept", "fw.rule.000000"])
    check(c, r == 1 and "fw.rule.000000: no such rule now" in o, "stale rule ID not refused")
    setconf(d, LAN_PORTS="1883/tcp closed:445/tcp closed:5353/udp")
    r, o = run(d, ["--stage", "ufw", "--accept", WIDE["allow 445/tcp"][0], "--dry-run"])
    check(c, r == 1 and "no such rule now" in o and "closed:445/tcp removes the rule: ufw allow 445/tcp" in o, "a rule decided by closed: was also held")

@case("A6 ufw: rules from Docker networks on the Pi stay")
def _(c):
    # The real rule set of a kit-style Pi (2026-12-21), in the test's addresses: five LAN rules and the kit's own ha-mcp rule,
    # whose source is the ha-mcp Docker network (MCP_SUBNET 172.30.50.0/24 in the test values). Plus a rule from
    # another Docker network of this host and one from a network that is not on the Pi.
    d = clone(RA, "run-a-local")
    st = json.load(open(os.path.join(d, "state.json")))
    st["ufw"]["rules"] = ["allow from 192.168.1.0/24 to any port 22 proto tcp comment 'SSH LAN'",
                          "allow from 192.168.1.0/24 to any port 8123 proto tcp comment 'Home Assistant'",
                          "allow from 192.168.1.0/24 to any port 53 comment 'Pi-hole DNS (Docker, informational)'",
                          "allow from 192.168.1.0/24 to any port 8080 proto tcp comment 'Pi-hole UI (Docker, informational)'",
                          "allow from 192.168.1.0/24 to any port 5353 proto udp comment 'mDNS for HA discovery'",
                          "allow from 172.30.50.0/24 to 192.168.1.10 port 8123 proto tcp comment 'HA from ha-mcp container'",
                          "allow from 172.18.5.0/24 to any port 9000 proto tcp comment 'own app network'",
                          "allow from 10.9.0.0/24 to any port 9100 proto tcp"]
    st["docker"]["networks"] = [{"id": "b0b0b0b0b0b0", "subnet": "172.17.0.0/16"}, {"id": "o1o1o1o1o1o1", "subnet": "172.18.0.0/16"}, {"id": "v6v6v6v6v6v6", "subnet": "fd00:1::/64"}]
    json.dump(st, open(os.path.join(d, "state.json"), "w"))
    setconf(d, LAN_PORTS="1883/tcp 445/tcp closed:5353/udp")
    r, o = run(d, ["--stage", "ufw", "--dry-run"])
    check(c, r == 0, "exit %d: %s" % (r, o[-400:]))
    check(c, "from a Docker network on this Pi (172.30.50.0/24), not wider than the home network, stays: 'ufw allow from 172.30.50.0/24 to 192.168.1.10 port 8123 proto tcp'" in o, "ha-mcp rule not recognised (MCP_SUBNET, network not running)")
    check(c, "from a Docker network on this Pi (172.18.0.0/16)" in o, "rule from a Docker network of the host not recognised")
    h = held(o)
    check(c, len(h) == 1 and "10.9.0.0/24" in o.split("HELD " + h[0])[1].split("\n")[0], "held: %s" % h)
    check(c, "existing UFW rules: 8, wider than the home network and not decided by a closed: entry: 1" in o, "count: %s" % re.findall(r"existing UFW rules.*", o))
    # Docker down: the kit's ha-mcp network still counts through MCP_SUBNET; the other network is unknown now and held
    st["units"]["docker.service"]["active"] = "inactive"; json.dump(st, open(os.path.join(d, "state.json"), "w"))
    r, o = run(d, ["--stage", "ufw", "--dry-run"])
    check(c, "Docker network on this Pi (172.30.50.0/24)" in o and len(held(o)) == 2, "Docker down: %s" % held(o))
    unknown(c, d)

@case("A6 sshd and new: users and ports by module")
def _(c):
    d = clone(RA, "run-a-sshd")
    r, o = run(d, ["--stage", "sshd", "--dry-run"])
    m = re.search(r"HELD ssh\.allowusers: first AllowUsers: (.*?) \(a user@address", o)
    check(c, m and m.group(1).split() == ["kitadmin@192.168.1.20", "kitadmin@192.168.1.21", "claude-ro@192.168.1.20"], "AllowUsers: %s" % (m and m.group(1)))
    n = prepare(B.fresh("new-min", modules="vault admin pi-base pihole harden-pc"), "new-min")
    for st in STAGES:
        r, o = run(n, ["--stage", st]); check(c, r == 0, "%s exit %d: %s" % (st, r, o[-300:]))
    rules = ufw_state(n)["rules"]
    check(c, [re.search(r"port (\d+)", x).group(1) for x in rules] == ["22", "53", "8080"], "MODE=new rules without ha: %s" % rules)
    al = re.findall(r"^AllowUsers (.*)$", open(os.path.join(n, "root/etc/ssh/sshd_config.d/10-hardening.conf")).read(), re.M)
    check(c, al == ["kitadmin@192.168.1.20 kitadmin@192.168.1.21"], "MODE=new AllowUsers without Claude modules: %s" % al)
    pulls = [x[-1] for x in calls(n) if x[0] == "docker" and x[1:2] == ["pull"]]
    check(c, len(pulls) == 1 and pulls[0].startswith("pihole/pihole:"), "MODE=new without ha pulls only the Pi-hole image: %s" % pulls)
    unknown(c, n)

@case("N1 new: pull follows MODULES")
def _(c):
    for name, mods, want in (("new-none", "vault admin pi-base harden-pc", []),
                             ("new-ha", "vault admin pi-base ha harden-pc", ["ghcr.io/home-assistant/home-assistant"]),
                             ("new-all", None, ["pihole/pihole", "ghcr.io/home-assistant/home-assistant", "ghcr.io/homeassistant-ai/ha-mcp"])):
        d = prepare(B.fresh(name, modules=mods), name)
        r, o = run(d, ["--stage", "base", "--only", "docker"])
        check(c, r == 0, "%s: docker step exit %d: %s" % (name, r, o[-300:]))
        r, o = run(d, ["--stage", "base", "--only", "pull"])
        check(c, r == 0, "%s: exit %d: %s" % (name, r, o[-300:]))
        got = [re.sub(r"[:@].*", "", x[-1]) for x in calls(d) if x[0] == "docker" and x[1:2] == ["pull"]]
        check(c, got == want, "%s: pulled %s, expected %s" % (name, got, want))
        if not want: check(c, "nothing to pull (no module with a container chosen)" in o, "%s: no message: %s" % (name, o[-200:]))
        unknown(c, d)

@case("A7 base: wpa_supplicant without the unit")
def _(c):
    x = B.messy("messy-nowpa"); x.state["units"].pop("wpa_supplicant.service")
    d = prepare(x, "messy-nowpa"); run(d, ["--snapshot"])
    r, o = run(d, ["--stage", "base", "--dry-run"])
    check(c, r == 0, "exit %d: %s" % (r, o[-300:]))
    check(c, "svc.wpa" not in held(o) and held(o) == sorted(set(EXPECT_HELD) - {"svc.wpa"}), "held: %s" % held(o))
    check(c, "ok: wpa_supplicant.service not installed" in o, "no line for the missing unit")
    check(c, not any("mask" in " ".join(k) and "wpa_supplicant" in " ".join(k) for k in calls(d)), "a mask call for a unit that does not exist")
    unknown(c, d)

# ---------------------------------------------------------------- check-base.sh with KEEP
@case("check-base KEEP")
def _(c):
    d = clone(SNAP, "cb-keep")
    ck = "/home/%s/stacks/host/check-base.sh" % OWNER
    m = json.load(open(os.path.join(d, "meta.json"))); m["extra_stubs"] = ["vcgencmd", "dmesg", "lsusb", "timedatectl", "journalctl"]
    json.dump(m, open(os.path.join(d, "meta.json"), "w"))
    _, o0 = run(d, [], script=ck)
    setconf(d, KEEP="dns.host svc.avahi ssh.password ssh.rootlogin sudo.nopasswd.owner /etc/docker/daemon.json")
    _, o1 = run(d, [], script=ck)
    unknown(c, d)
    for label in ["host DNS", "avahi-daemon.service", "sshd passwordauthentication", "sshd permitrootlogin", "NOPASSWD rules"]:
        check(c, re.search(r"^FAIL  %s" % re.escape(label), o0, re.M) is not None, "without KEEP: %s not FAIL" % label)
        check(c, re.search(r"^INFO  %s.*\(kept: KEEP=" % re.escape(label), o1, re.M) is not None, "with KEEP: %s not INFO kept" % label)

@case("check-base: rules from anywhere")
def _(c):
    ck = "/home/%s/stacks/host/check-base.sh" % OWNER
    for name, src, want in (("cb-wide", RA, r"^FAIL  UFW rules open to any source, not only the home network: allow 22/tcp;allow 445/tcp$"),
                            ("cb-lan", "/var/tmp/ad/run-a-acc", None)):
        d = clone(src, name)
        m = json.load(open(os.path.join(d, "meta.json"))); m["extra_stubs"] = ["vcgencmd", "dmesg", "lsusb", "timedatectl", "journalctl"]
        json.dump(m, open(os.path.join(d, "meta.json"), "w"))
        _, o = run(d, [], script=ck)
        if want: check(c, re.search(want, o, re.M) is not None, "%s: %s" % (name, re.findall(r".*UFW.*", o)))
        else:
            check(c, re.search(r"^INFO  UFW rules open to any source \(kept: KEEP=fw\.rule\.<code> in setup\.conf\): allow from any|^OK    UFW: no rule lets traffic in from anywhere$", o, re.M) is not None, "%s: %s" % (name, re.findall(r".*UFW.*", o)))
        unknown(c, d)

print("problems: %d" % len(PROBLEMS))
sys.exit(1 if PROBLEMS else 0)
