#!/usr/bin/env python3
"""Test of the examples (maintainer tool, not in the zip).

    python3 tests/examples/run.py [kit folder]      # Linux; needs bash and PyYAML; PASS/FAIL per case, exit 1 on any problem

scheduled-pull.sh runs unmodified except for the values at its top, with stand-ins for the macOS tools (osascript, nc,
mount, diskutil, caffeinate, date -j) and for check-backup.sh. Two sources: a pretend NAS and plain folders. Checked:
first run, second run the same day, --force, a file that fails its check, a copy that differs, an empty source, a source
that is not there, a refused mount, rotation (automatic only, never backups made by hand), deletions at the source are not copied,
an existing file is never overwritten, the source stays untouched, unfilled values are refused.
The YAML files parse, are local_only where they have a webhook, and hold no filled-in webhook ID.
scheduled-pull.ps1 and register-task.ps1 have their own test, tests/examples/win-pull.ps1, written in PowerShell so that it
also runs on Windows. It is started from here when PowerShell 7 (pwsh, or the path in the variable PWSH) is there, with
folder sources only; without it this run says so and the Windows scripts are NOT tested. Its SSH part needs a host and is
started by hand (see the top of that file).
"""
import glob, hashlib, os, re, shutil, subprocess, sys, tempfile, plistlib
import yaml

kit = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = open(os.path.join(kit, "examples", "scheduled-pull", "scheduled-pull.sh")).read()
W = tempfile.mkdtemp(prefix="ex-"); PROBLEMS = []

BIN = os.path.join(W, "bin"); os.makedirs(BIN)
STUBS = {
    "osascript": '#!/bin/sh\ncase "$2" in\n*"mount volume"*) s=$(printf %s "$2" | sed "s|.*/||; s|\\"||"); [ -e "$FAKE/refuse" ] && exit 1; echo "$s" >> "$FAKE/mounted" ;;\n*) echo "$2" >> "$FAKE/notes" ;;\nesac\n',
    "nc": '#!/bin/sh\necho "$*" >> "$FAKE/nc"\n[ ! -e "$FAKE/away" ]\n',
    "mount": '#!/bin/sh\n[ -e "$FAKE/mounted" ] || exit 0\nwhile read -r s; do echo "//reader@10.9.8.7/$s on $FAKE/nas/$s (smbfs, nodev, nosuid)"; done < "$FAKE/mounted"\n',
    "diskutil": '#!/bin/sh\necho "$*" >> "$FAKE/unmounted"\n',
    "caffeinate": '#!/bin/sh\nexit 0\n',
    "date": '#!/bin/sh\nif [ "$1" = -j ]; then exec /bin/date -d "$4" +%s; fi\nif [ "$1" = +%F ] && [ -e "$FAKE/today" ]; then cat "$FAKE/today"; exit 0; fi\nexec /bin/date "$@"\n',
}
for n, c in STUBS.items():
    open(os.path.join(BIN, n), "w").write(c); os.chmod(os.path.join(BIN, n), 0o755)
CHECK = '#!/bin/bash\nif grep -q DAMAGED "$1"; then echo "RESULT: PROBLEM"; exit 1; fi\necho "RESULT: OK"\n'


class Case:
    def __init__(self, name, nas):
        self.d = os.path.join(W, name); self.home = os.path.join(self.d, "home dir"); self.fake = os.path.join(self.d, "fake")
        self.ha = os.path.join(self.fake, "nas", "ha"); self.tp = os.path.join(self.fake, "nas", "tp", "exports"); self.dest = os.path.join(self.d, "target dir")
        for p in (self.home, self.ha, self.tp): os.makedirs(p)
        self.check = os.path.join(self.d, "check.sh"); open(self.check, "w").write(CHECK)
        v = {"NAS": "10.9.8.7" if nas else "", "NAS_USER": "reader" if nas else "", "HA_SRC": "ha" if nas else self.ha, "TP_SRC": "tp" if nas else os.path.dirname(self.tp), "TP_SUB": "exports", "DEST": self.dest, "CHECK": self.check, "KEEP_HA": "3", "KEEP_TP": "2"}
        t = SRC
        for k, x in v.items():
            t, n = re.subn(r"(?m)^%s=(\"[^\"\n]*\"|\d+)" % k, lambda m: '%s="%s"' % (k, x), t, count=1)
            assert n == 1, k
        self.sh = os.path.join(self.d, "scheduled-pull.sh"); open(self.sh, "w").write(t)
        for i in range(1, 6): self.put(self.ha, "Automatic_backup_%d.tar" % i, "auto %d" % i, i)
        self.put(self.ha, "before update.tar", "by hand", 0)
        for i in range(1, 4): self.put(self.tp, "pi-hole_%d.zip" % i, "tp %d" % i, i)

    def put(self, d, n, text, day):
        p = os.path.join(d, n); open(p, "w").write(text + "\n"); t = 1700000000 + day * 86400; os.utime(p, (t, t))

    def run(self, *a):
        for f in ("notes", "mounted", "unmounted"):
            if os.path.exists(os.path.join(self.fake, f)): os.remove(os.path.join(self.fake, f))
        r = subprocess.run(["bash", self.sh] + list(a), capture_output=True, text=True, timeout=60, env={"HOME": self.home, "FAKE": self.fake, "PATH": BIN + ":/usr/bin:/bin"})
        return r.returncode, r.stdout + r.stderr

    def ls(self, sub): p = os.path.join(self.dest, sub); return sorted(os.listdir(p)) if os.path.isdir(p) else []
    def notes(self): p = os.path.join(self.fake, "notes"); return open(p).read() if os.path.exists(p) else ""
    def state(self, n): p = os.path.join(self.home, "Library", "Application Support", "home-lab-pull", n); return open(p).read().strip() if os.path.exists(p) else None
    def tree(self):
        o = {}
        for r, _, fs in os.walk(os.path.join(self.fake, "nas")):
            for f in fs: p = os.path.join(r, f); o[p] = (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.stat(p).st_mtime)
        return o


def check(c, ok, msg):
    if not ok: PROBLEMS.append("%s: %s" % (c, msg))

def case(name):
    def deco(f):
        b = len(PROBLEMS)
        try: f(name)
        except Exception as e: PROBLEMS.append("%s: exception %r" % (name, e))
        print("%-62s %s" % (name, "PASS" if len(PROBLEMS) == b else "FAIL"))
        for p in PROBLEMS[b:]: print("      - " + p)
    return deco

AUTO = ["Automatic_backup_3.tar", "Automatic_backup_4.tar", "Automatic_backup_5.tar"]
for nas in (True, False):
    kind = "NAS" if nas else "folder"

    @case("%s: first run, rotation, source untouched" % kind)
    def _(c):
        k = Case(kind + "1", nas); before = k.tree(); r, o = k.run()
        check(c, r == 0 and "== done: 9 new" in o, "%s %s" % (r, o))
        check(c, k.ls("ha-backups") == AUTO + ["before update.tar"] and k.ls("pihole-teleporter") == ["pi-hole_2.zip", "pi-hole_3.zip"], "%s %s" % (k.ls("ha-backups"), k.ls("pihole-teleporter")))
        check(c, k.tree() == before, "the source changed")
        un = os.path.join(k.fake, "unmounted")
        check(c, (open(un).read().count("unmount") == 2) if nas else not os.path.exists(un), "unmounted wrongly")
        r, o = k.run(); check(c, r == 0 and o == "", "second run the same day did something: %s" % o)

    @case("%s: deletions are not copied, nothing is overwritten" % kind)
    def _(c):
        k = Case(kind + "2", nas); k.run(); os.remove(os.path.join(k.ha, "before update.tar")); k.put(k.ha, "Automatic_backup_5.tar", "changed at the source", 9)
        r, o = k.run("--force")
        check(c, r == 0 and "before update.tar" in k.ls("ha-backups") and open(os.path.join(k.dest, "ha-backups", "Automatic_backup_5.tar")).read() == "auto 5\n", "%s %s" % (o, k.ls("ha-backups")))

    @case("%s: a damaged file is refused, reported and stops the rotation" % kind)
    def _(c):
        k = Case(kind + "3", nas); k.put(k.ha, "Automatic_backup_6.tar", "DAMAGED", 6); r, o = k.run()
        check(c, r == 1 and "check failed: Automatic_backup_6.tar" in o and "Pull failed" in k.notes(), "%s %s %s" % (r, o, k.notes()))
        check(c, len(k.ls("ha-backups")) == 6 and not any("6" in f or f.startswith(".partial") for f in k.ls("ha-backups")) and k.state("last-success") is None, "%s" % k.ls("ha-backups"))
        r, o = k.run(); check(c, r == 0 and o == "", "a failed day was tried again without --force")

    @case("%s: an empty source is a failure" % kind)
    def _(c):
        k = Case(kind + "4", nas)
        for f in os.listdir(k.ha): os.remove(os.path.join(k.ha, f))
        r, o = k.run(); check(c, r == 1 and "no Home Assistant backup at the source" in o and "Pull failed" in k.notes(), o)

    @case("%s: not there: quiet at first, a message after a week" % kind)
    def _(c):
        k = Case(kind + "5", nas); k.run(); away = os.path.join(k.fake, "away")
        if nas: open(away, "w").close()
        else: os.rename(k.ha, k.ha + "-gone")
        for days, loud in ((3, False), (8, True)):
            open(os.path.join(k.fake, "today"), "w").write("2030-01-10\n")
            st = os.path.join(k.home, "Library", "Application Support", "home-lab-pull")
            # last-success is compared with the real clock
            import datetime; open(os.path.join(st, "last-success"), "w").write((datetime.date.today() - datetime.timedelta(days=days)).isoformat())
            r, o = k.run(); check(c, r == 0 and "nothing done" in o and (("No pull for more than" in k.notes()) == loud), "%d days: %s %s %s" % (days, r, o, k.notes()))
        check(c, k.state("last-attempt") != "2030-01-10", "an unreachable source used up the day's attempt")

@case("NAS: a refused mount is a failure; one address, one port")
def _(c):
    k = Case("NAS6", True); open(os.path.join(k.fake, "refuse"), "w").close(); r, o = k.run()
    check(c, r == 1 and "cannot mount ha" in o and "password" not in k.notes().replace("password in the Keychain", ""), o)
    check(c, set(open(os.path.join(k.fake, "nc")).read().split("\n")) == {"-z -G 3 10.9.8.7 445", ""}, "other connections")

@case("only one kind of backup")
def _(c):
    k = Case("one", False); t = open(k.sh).read(); open(k.sh, "w").write(re.sub(r'(?m)^HA_SRC="[^"]*"', 'HA_SRC=""', t)); r, o = k.run()
    check(c, r == 0 and "== done: 3 new" in o and k.ls("ha-backups") == [], o)

@case("unfilled values are refused, nothing is created")
def _(c):
    h = os.path.join(W, "raw"); os.makedirs(h); p = os.path.join(h, "s.sh"); open(p, "w").write(SRC)
    r = subprocess.run(["bash", p], capture_output=True, text=True, env={"HOME": h, "PATH": BIN + ":/usr/bin:/bin", "FAKE": h})
    check(c, r.returncode == 2 and "fill in the values" in r.stderr and os.listdir(h) == ["s.sh"], "%s %s" % (r, os.listdir(h)))

@case("Home Assistant examples and the launchd file")
def _(c):
    fs = sorted(glob.glob(os.path.join(kit, "examples", "home-assistant", "*.yaml"))); check(c, len(fs) == 3, "%s" % fs)
    for f in fs:
        y = yaml.safe_load(open(f)); check(c, {"alias", "mode", "triggers", "actions"} <= set(y), f)
        for t in y["triggers"]:
            if t["trigger"] == "webhook": check(c, t.get("local_only") is True and t["webhook_id"].startswith("<"), "%s: webhook reachable from outside or with an ID" % f)
    p = plistlib.load(open(os.path.join(kit, "examples", "scheduled-pull", "local.home-lab-pull.plist"), "rb")); check(c, p["StartCalendarInterval"] == {"Hour": 6, "Minute": 30} and "applet" in p["ProgramArguments"][0], "%s" % p)

pw = os.environ.get("PWSH") or shutil.which("pwsh")
if pw:
    r = subprocess.run([pw, "-NoProfile", "-File", os.path.join(kit, "tests", "examples", "win-pull.ps1"), "-Kit", kit], capture_output=True, text=True, timeout=900,
                       env=dict(os.environ, POWERSHELL_TELEMETRY_OPTOUT="1"))
    print(r.stdout.rstrip())
    if r.returncode != 0 or "failures: 0" not in r.stdout: PROBLEMS.append("win-pull.ps1: %s" % (r.stderr.strip()[-300:] or "see above"))
else:
    print("win-pull.ps1: NOT RUN (no pwsh): scheduled-pull.ps1 and register-task.ps1 are untested in this run")

shutil.rmtree(W, ignore_errors=True)
print("problems: %d" % len(PROBLEMS)); sys.exit(1 if PROBLEMS else 0)
