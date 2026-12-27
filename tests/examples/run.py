#!/usr/bin/env python3
"""Test of the examples (maintainer tool, not in the zip).

    python3 tests/examples/run.py [kit folder]      # Linux; needs bash and PyYAML; PASS/FAIL per case, exit 1 on any problem

scheduled-pull.sh runs unmodified except for the values at its top, with stand-ins for the macOS tools (osascript, nc,
mount, diskutil, caffeinate, date -j) and for check-backup.sh. Two sources: a pretend NAS and plain folders. Checked:
first run, second run the same day, --force, a file that fails its check, a copy that differs, an empty source, a source
that is not there, a refused mount, rotation (automatic only, never backups made by hand), deletions at the source are not copied,
an existing file is never overwritten, the source stays untouched, unfilled values are refused.
The AFTER value of scheduled-pull.sh: the script it names starts on every way out and never changes the pull's exit code.
timemachine-after-pull.sh runs unmodified except for the values at its top and its PATH line, with stand-ins for tmutil,
defaults, plutil, pmset, curl and sleep. Checked: a completed backup counts and sends one heartbeat, the webhook ID is in
no output, a cancelled backup with exit 0 is a failure, as is another exit code or a missing destination, quiet skips on
battery, away from home and while a backup runs (none of them uses up the day's attempt), one attempt a day, --force,
--check starts nothing, no ID file or no Home Assistant address sends nothing, unfilled values are refused.
The YAML files parse, are local_only where they have a webhook, and hold no filled-in webhook ID.
examples/netboot-reinstall has its own test, tests/examples/netboot.py, started from here.
scheduled-pull.ps1 and register-task.ps1 have their own test, tests/examples/win-pull.ps1, written in PowerShell so that it
also runs on Windows. It is started from here when PowerShell 7 (pwsh, or the path in the variable PWSH) is there, with
folder sources only; without it this run says so and the Windows scripts are NOT tested. Its SSH part needs a host and is
started by hand (see the top of that file). register-task.ps1 with a real scheduled task: tests/examples/win-task.ps1, on
Windows only, by hand.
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
    "date": '#!/bin/sh\nif [ "$1" = -j ] && [ "$2" = -u ]; then exec /bin/date -u -d "$5" +%s; fi\nif [ "$1" = -j ]; then exec /bin/date -d "$4" +%s; fi\nif [ "$1" = +%F ] && [ -e "$FAKE/today" ]; then cat "$FAKE/today"; exit 0; fi\nexec /bin/date "$@"\n',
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

@case("AFTER: started on every way out, the pull's exit code stays")
def _(c):
    k = Case("after", False); mark = os.path.join(k.d, "after ran"); a = os.path.join(k.d, "after script.sh")
    open(a, "w").write('#!/bin/bash\necho x >> "%s"\nexit 3\n' % mark)
    t = open(k.sh).read(); t, n = re.subn(r'(?m)^AFTER=""', lambda m: 'AFTER="%s"' % a, t); assert n == 1; open(k.sh, "w").write(t)
    count = lambda: open(mark).read().count("x") if os.path.exists(mark) else 0
    r, o = k.run(); check(c, r == 0 and "== done: 9 new" in o and count() == 1 and "AFTER ended with an error" in o, "%s %s %s" % (r, o, count()))
    r, o = k.run(); check(c, r == 0 and count() == 2, "not started on the quiet exit of a second run: %s %s" % (r, count()))
    k.put(k.ha, "Automatic_backup_6.tar", "DAMAGED", 6); r, o = k.run("--force"); check(c, r == 1 and count() == 3, "after a failed pull: %s %s" % (r, count()))
    os.rename(k.ha, k.ha + "-gone"); r, o = k.run("--force"); check(c, r == 0 and "nothing done" in o and count() == 4, "source not there: %s %s" % (r, count()))

TM_SRC = open(os.path.join(kit, "examples", "mac-backup", "timemachine-after-pull.sh")).read()
TMBIN = os.path.join(W, "tmbin"); os.makedirs(TMBIN)
DEST = "11111111-2222-3333-4444-555555555555"; SECRET = "s3cr3t-webhook-id-0123456789"
TM_STUBS = {
    # tmutil: the pretend Time Machine. $FAKE/tm.json is what its settings file would hold; $FAKE/mode says how a backup ends
    "tmutil": """#!/usr/bin/env python3
import json, os, sys, time
F = os.environ["FAKE"]; a = sys.argv[1:]; open(F + "/tmutil", "a").write(" ".join(a) + "\\n")
if a[0] == "status": print("    Running = %d;" % os.path.exists(F + "/running")); sys.exit(0)
if a[0] == "destinationinfo":
    if not os.path.exists(F + "/nodest"): print("Name          : backup\\nKind          : Network\\nID            : %s" % json.load(open(F + "/tm.json"))[1]["id"])
    sys.exit(0)
if a[0] == "startbackup":
    mode = open(F + "/mode").read().strip(); d = json.load(open(F + "/tm.json"))
    if mode == "rc": sys.exit(1)
    if mode == "ok": d[1]["result"] = 0; d[1]["dates"].append(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 2)))
    if mode == "cancel": d[1]["result"] = 99
    json.dump(d, open(F + "/tm.json", "w")); sys.exit(0)
sys.exit(64)
""",
    "defaults": """#!/usr/bin/env python3
import datetime, json, os, plistlib, sys
if sys.argv[1:] != ["export", "/Library/Preferences/com.apple.TimeMachine", "-"]: sys.exit(1)
d = json.load(open(os.environ["FAKE"] + "/tm.json"))
out = {"Destinations": [dict({"DestinationID": x["id"], "SnapshotDates": [datetime.datetime.strptime(t, "%Y-%m-%dT%H:%M:%SZ") for t in x["dates"]]}, **({} if x["result"] is None else {"RESULT": x["result"]})) for x in d]}
sys.stdout.buffer.write(plistlib.dumps(out))
""",
    "plutil": """#!/usr/bin/env python3
import plistlib, sys
a = sys.argv[1:]
if len(a) != 6 or a[0] != "-extract" or a[3:] != ["-o", "-", "-"]: sys.exit(64)
v = plistlib.loads(sys.stdin.buffer.read())
try:
    for k in a[1].split("."): v = v[int(k)] if isinstance(v, list) else v[k]
except (KeyError, IndexError, ValueError): sys.exit(1)
if a[2] == "raw": print(v)
elif a[2] == "xml1": sys.stdout.buffer.write(plistlib.dumps(v))
else: sys.exit(64)
""",
    "pmset": '#!/bin/sh\n[ -e "$FAKE/battery" ] && echo "Now drawing from \'Battery Power\'" || echo "Now drawing from \'AC Power\'"\n',
    "curl": '#!/bin/sh\necho "$*" >> "$FAKE/curl"\n[ ! -e "$FAKE/hafail" ]\n',
    "sleep": '#!/bin/sh\nexit 0\n',
}
for n, x in TM_STUBS.items():
    open(os.path.join(TMBIN, n), "w").write(x.replace("\\\\n", "\\n")); os.chmod(os.path.join(TMBIN, n), 0o755)


class TM:
    def __init__(self, name, mode="ok", ha="http://10.9.8.6:8123", idfile=True):
        import json
        self.d = os.path.join(W, name); self.home = os.path.join(self.d, "home dir"); self.fake = os.path.join(self.d, "fake")
        os.makedirs(self.home); os.makedirs(self.fake); self.st = os.path.join(self.home, "Library", "Application Support", "mac-backup")
        json.dump([{"id": "AAAAAAAA-0000-0000-0000-000000000000", "result": 0, "dates": ["2030-01-01T00:00:00Z"]},
                   {"id": DEST, "result": None, "dates": ["2020-01-01T05:00:00Z"]}], open(os.path.join(self.fake, "tm.json"), "w"))
        self.mode(mode); t = TM_SRC
        for k, x in {"DEST_ID": DEST, "NAS": "10.9.8.7", "HA": ha}.items():
            t, n = re.subn(r'(?m)^%s="[^"\n]*"' % k, lambda m: '%s="%s"' % (k, x), t, count=1); assert n == 1, k
        t, n = re.subn(r"(?m)^PATH=.*$", lambda m: 'PATH="%s:%s:/usr/bin:/bin"' % (TMBIN, BIN), t, count=1); assert n == 1
        self.sh = os.path.join(self.d, "tm.sh"); open(self.sh, "w").write(t)
        if idfile: os.makedirs(self.st); open(os.path.join(self.st, "ha-webhook-id"), "w").write(SECRET + "\n")
    def mode(self, m): open(os.path.join(self.fake, "mode"), "w").write(m)
    def flag(self, n, on=True):
        p = os.path.join(self.fake, n)
        if on: open(p, "w").close()
        elif os.path.exists(p): os.remove(p)
    def run(self, *a):
        for f in ("notes", "curl", "tmutil"): self.flag(f, False)
        r = subprocess.run(["bash", self.sh] + list(a), capture_output=True, text=True, timeout=60, env={"HOME": self.home, "FAKE": self.fake, "PATH": "/usr/bin:/bin"})
        return r.returncode, r.stdout + r.stderr
    def read(self, n): p = os.path.join(self.fake, n); return open(p).read() if os.path.exists(p) else ""
    def log(self): p = os.path.join(self.home, "Library", "Logs", "mac-backup.log"); return open(p).read() if os.path.exists(p) else ""
    def state(self, n): p = os.path.join(self.st, n); return open(p).read().strip() if os.path.exists(p) else None
    def started(self): return self.read("tmutil").count("startbackup")

@case("Mac backup: a completed backup counts, one heartbeat, the ID is in no output")
def _(c):
    k = TM("tm1"); r, o = k.run()
    check(c, r == 0 and o == "" and "completed backup: 20" in k.log() and "heartbeat sent" in k.log(), "%s %s %s" % (r, o, k.log()))
    check(c, "startbackup --auto --block --destination " + DEST in k.read("tmutil") and k.started() == 1, k.read("tmutil"))
    check(c, k.read("curl").strip().endswith("-X POST http://10.9.8.6:8123/api/webhook/" + SECRET) and k.read("curl").count("\n") == 1, "heartbeat: %s" % k.read("curl").replace(SECRET, "<id>"))
    check(c, SECRET not in o + k.log() + k.read("notes"), "the webhook ID was printed")
    check(c, k.state("last-success") == k.state("last-attempt") and k.state("last-success") is not None and k.read("notes") == "", "%s" % k.read("notes"))
    check(c, oct(os.stat(k.st).st_mode & 0o777) == "0o700", "state folder open to others")
    r, o = k.run(); check(c, r == 0 and k.started() == 0, "a second run the same day started a backup")
    r, o = k.run("--force"); check(c, r == 0 and k.started() == 1, "--force did not run")

@case("Mac backup: a cancelled backup with exit 0 is a failure")
def _(c):
    k = TM("tm2", "cancel"); r, o = k.run()
    check(c, r == 1 and "FAIL: no completed backup" in k.log() and "Time Machine result: 99" in k.log() and "newest backup: 2020-01-01T05:00:00Z" in k.log(), "%s %s" % (r, k.log()))
    check(c, "Time Machine backup failed" in k.read("notes") and k.read("curl") == "" and k.state("last-success") is None, "%s %s" % (k.read("notes"), k.read("curl")))
    r, o = k.run(); check(c, r == 0 and k.started() == 0, "a failed day was tried again without --force")

@case("Mac backup: another exit code, a missing destination")
def _(c):
    k = TM("tm3", "rc"); r, o = k.run(); check(c, r == 1 and "tmutil ended with exit code 1" in k.log() and k.read("curl") == "", k.log())
    k = TM("tm4"); k.flag("nodest"); r, o = k.run(); check(c, r == 1 and "is not configured in Time Machine" in k.log() and k.started() == 0, k.log())

@case("Mac backup: quiet on battery, away from home, while a backup runs")
def _(c):
    for f, text in (("battery", "on battery"), ("away", "NAS not reachable"), ("running", "already running")):
        k = TM("tm5" + f); k.flag(f); r, o = k.run()
        check(c, r == 0 and text in k.log() and k.started() == 0 and k.state("last-attempt") is None and k.read("curl") == "", "%s: %s %s" % (f, r, k.log()))
        check(c, ("No Time Machine backup for more than" in k.read("notes")) == (f == "away"), "%s: %s" % (f, k.read("notes")))   # never a success yet: away is worth a message
        k.flag(f, False); r, o = k.run(); check(c, r == 0 and k.started() == 1, "%s: the day's attempt was used up" % f)
    k = TM("tm6"); k.run(); k.flag("away"); import datetime
    for days, loud in ((2, False), (5, True)):
        open(os.path.join(k.st, "last-success"), "w").write((datetime.date.today() - datetime.timedelta(days=days)).isoformat())
        if os.path.exists(os.path.join(k.st, "last-attempt")): os.remove(os.path.join(k.st, "last-attempt"))
        r, o = k.run(); check(c, r == 0 and (("No Time Machine backup" in k.read("notes")) == loud), "%d days: %s" % (days, k.read("notes")))
    check(c, set(k.read("nc").split("\n")) == {"-z -G 3 10.9.8.7 445", ""}, "other connections: %s" % k.read("nc"))

@case("Mac backup: --check starts nothing; no heartbeat without ID file or address, or when it fails")
def _(c):
    k = TM("tm7"); r, o = k.run("--check"); check(c, r == 0 and o.strip() == "none 1577854800 2020-01-01T05:00:00Z" and k.started() == 0 and k.state("last-attempt") is None, "%s %s" % (r, o))
    k = TM("tm8", idfile=False); r, o = k.run(); check(c, r == 0 and k.read("curl") == "" and "heartbeat not sent" in k.log() and k.state("last-success"), k.log())
    k = TM("tm9", ha=""); r, o = k.run(); check(c, r == 0 and k.read("curl") == "" and "heartbeat not sent" in k.log(), k.log())
    k = TM("tm10"); k.flag("hafail"); r, o = k.run(); check(c, r == 0 and "heartbeat NOT sent" in k.log() and "expect an overdue alert" in k.read("notes") and k.state("last-success") and SECRET not in k.log() + k.read("notes"), k.log().replace(SECRET, "<id>"))

@case("Mac backup: unfilled values are refused, nothing is created")
def _(c):
    h = os.path.join(W, "tmraw"); os.makedirs(h); p = os.path.join(h, "s.sh"); open(p, "w").write(TM_SRC)
    r = subprocess.run(["bash", p], capture_output=True, text=True, env={"HOME": h, "PATH": "/usr/bin:/bin", "FAKE": h})
    check(c, r.returncode == 2 and "fill in the values" in r.stderr and os.listdir(h) == ["s.sh"], "%s %s" % (r, os.listdir(h)))

@case("Home Assistant examples and the launchd file")
def _(c):
    fs = sorted(glob.glob(os.path.join(kit, "examples", "home-assistant", "*.yaml"))); check(c, len(fs) == 3, "%s" % fs)
    for f in fs:
        y = yaml.safe_load(open(f)); check(c, {"alias", "mode", "triggers", "actions"} <= set(y), f)
        for t in y["triggers"]:
            if t["trigger"] == "webhook": check(c, t.get("local_only") is True and t["webhook_id"].startswith("<"), "%s: webhook reachable from outside or with an ID" % f)
    p = plistlib.load(open(os.path.join(kit, "examples", "scheduled-pull", "local.home-lab-pull.plist"), "rb")); check(c, p["StartCalendarInterval"] == {"Hour": 6, "Minute": 30} and "applet" in p["ProgramArguments"][0], "%s" % p)

r = subprocess.run([sys.executable, os.path.join(kit, "tests", "examples", "netboot.py"), kit], capture_output=True, text=True, timeout=600)
print(r.stdout.rstrip())
if r.returncode != 0 or "problems: 0" not in r.stdout: PROBLEMS.append("netboot.py: %s" % (r.stderr.strip()[-300:] or "see above"))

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
