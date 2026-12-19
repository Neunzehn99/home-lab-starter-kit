#!/usr/local/bin/python3
# Runs mac/check-backup.sh, windows/check-backup.ps1 and stacks/host/ha-restore-manual.py against the
# fixtures from build.py. Linux, as root (creates the user rtest for the restore helper).
# Usage: run.py <kit folder> <fixture dir> <venv python with securetar> [<pwsh>]
import json, os, pwd, re, shutil, subprocess, sys

KIT, FX, VPY = (os.path.abspath(a) for a in sys.argv[1:4])
PWSH = sys.argv[4] if len(sys.argv) > 4 else shutil.which("pwsh")
META = json.load(open(os.path.join(FX, "meta.json")))
W = "/var/tmp/rs-run"
problems = []


def bad(case, msg):
    problems.append("%s: %s" % (case, msg)); print("  FAIL %s: %s" % (case, msg))


def shims():
    d = os.path.join(W, "bin"); os.makedirs(d, exist_ok=True)
    os.symlink(shutil.which("bsdtar"), os.path.join(d, "tar"))
    # osascript -l JavaScript -e <js> <arg>: run the same JavaScript with node, print the return value like osascript
    open(os.path.join(d, "osascript"), "w").write(
        "#!/bin/bash\n[ \"$1\" = -l ] && [ \"$2\" = JavaScript ] && [ \"$3\" = -e ] || exit 9\n"
        "js=\"$4\"; shift 4\nexec node -e \"$js\"'\n;process.stdout.write(String(run(process.argv.slice(1))) + \"\\n\")' \"$@\"\n")
    os.chmod(os.path.join(d, "osascript"), 0o755)
    sr = os.path.join(W, "winroot", "System32"); os.makedirs(sr, exist_ok=True)
    os.symlink(shutil.which("bsdtar"), os.path.join(sr, "tar.exe"))
    return d


# file -> (expected RESULT line prefix, lines that must appear)
CHECKS = {
    "pi-hole_testpi_teleporter_2026-12-16_05-50-00_CET.zip": ("RESULT: OK", ["type: pihole-v6", "member pihole.toml: present", "content: every member decompresses"]),
    "pi-hole-testpi-teleporter_2026-12-16_05-50-00.tar.gz": ("RESULT: OK", ["type: pihole-v5", "member adlist.json: present"]),
    "damaged.zip": ("RESULT: FAIL (content)", ["listing: ok", "content: FAILED"]),
    "Automatic backup 2026.12.2 v3.tar": ("RESULT: OK", ["type: ha-backup", "home assistant version: 2026.12.2", "encrypted: yes",
                                                        "database included: yes", "add-ons: none", "encrypted, SecureTar v3"]),
    "ha-v2.tar": ("RESULT: OK", ["encrypted, SecureTar v2"]),
    "ha-plain.tar": ("RESULT: OK", ["encrypted: no", "not encrypted, reads to the end"]),
    "ha-os.tar": ("RESULT: OK", ["backup type: full", "supervisor version: 2026.12.1",
                                 "add-ons: core_mosquitto (Mosquitto broker, 6.5.1); a0d7b954_nodered (Node-RED, 19.0.2)", "folders: share, ssl, media"]),
    "truncated.tar": ("RESULT: FAIL (archive cannot be read to the end)", ["listing: FAILED"]),
    "badjson.tar": ("RESULT: FAIL (backup.json)", ["json: not readable"]),
    "mismatch.tar": ("RESULT: FAIL (inner)", ["note: backup.json says not encrypted, the inner archive is"]),
    "notes.txt": ("RESULT: FAIL (archive cannot be read to the end)", []),
    "other.zip": ("RESULT: FAIL (not a Pi-hole", ["type: unknown"]),
    "missing-file.tar": ("RESULT: FAIL (not a readable file)", []),
}


def run_check(kind, bindir, files):
    env = dict(os.environ, PATH=bindir + ":" + os.environ["PATH"], LC_ALL="C")
    if kind == "mac":
        cmd = ["bash", os.path.join(KIT, "mac/check-backup.sh")] + files
    else:
        env["SystemRoot"] = os.path.join(W, "winroot")
        cmd = [PWSH, "-NoProfile", "-File", os.path.join(KIT, "windows/check-backup.ps1")] + files
    p = subprocess.run(cmd, capture_output=True, text=True, env=env, cwd=FX, timeout=300)
    return p.returncode, p.stdout, p.stderr


def blocks(out):
    r = {}
    for b in re.split(r"\n(?=== )", "\n" + out):
        b = b.strip("\n")
        if b.startswith("== "): r[b.split("\n", 1)[0][3:]] = b
    return r


def test_check(bindir):
    files = list(CHECKS)
    outs = {}
    for kind in ["mac"] + (["ps"] if PWSH else []):
        rc, out, err = run_check(kind, bindir, files)
        outs[kind] = out
        print("check-backup (%s): exit %d" % (kind, rc))
        if rc != 1: bad("check-" + kind, "exit code %d, expected 1 (some files fail)" % rc)
        if err.strip(): bad("check-" + kind, "stderr: " + err.strip()[:300])
        bl = blocks(out)
        for f, (res, need) in CHECKS.items():
            b = bl.get(f)
            if b is None: bad("check-%s %s" % (kind, f), "no block"); continue
            last = b.rstrip().split("\n")[-1]
            if not last.startswith(res): bad("check-%s %s" % (kind, f), "got %r, expected %r" % (last, res))
            for n in need:
                if n not in b: bad("check-%s %s" % (kind, f), "missing line: " + n)
        for c in META["canaries"]:
            if c in out: bad("check-" + kind, "CANARY LEAK " + c)
        if FX in out or "/var/tmp" in out: bad("check-" + kind, "full path printed")
        # single good files pass with exit 0
        rc, out, _ = run_check(kind, bindir, ["ha-plain.tar", "pi-hole_testpi_teleporter_2026-12-16_05-50-00_CET.zip"])
        if rc != 0: bad("check-" + kind, "good files: exit %d" % rc)
    if "ps" in outs and outs["ps"] != outs["mac"]:
        import difflib
        bad("check", "mac and ps outputs differ:\n" + "\n".join(difflib.unified_diff(outs["mac"].splitlines(), outs["ps"].splitlines(), "mac", "ps", lineterm="", n=1)))
    if "ps" not in outs: print("  (pwsh not found: PowerShell version not run)")
    open(os.path.join(W, "check-mac.txt"), "w").write(outs["mac"])


def as_rtest(args, stdin="", cwd=None):
    return subprocess.run(["runuser", "-u", "rtest", "--"] + args, input=stdin, capture_output=True, text=True, cwd=cwd or "/tmp", timeout=300)


def tree(d):
    r = {}
    for root, dirs, fs in os.walk(d):
        for f in fs:
            p = os.path.join(root, f); r[os.path.relpath(p, d)] = open(p, "rb").read()
    return r


def test_restore():
    try: pwd.getpwnam("rtest")
    except KeyError: subprocess.run(["useradd", "-m", "rtest"], check=True)
    H = os.path.join(W, "r"); shutil.rmtree(H, ignore_errors=True); os.makedirs(H)
    for f in os.listdir(FX): shutil.copy(os.path.join(FX, f), H)
    subprocess.run(["chown", "-R", "rtest:rtest", H], check=True); os.chmod(W, 0o755)
    script = os.path.join(W, "ha-restore-manual.py"); shutil.copy(os.path.join(KIT, "stacks/host/ha-restore-manual.py"), script); os.chmod(script, 0o755)
    key = META["key"] + "\n"
    # reference: the config files with data/ stripped, from the plain backup
    import tarfile, io
    with tarfile.open(os.path.join(FX, "ha-plain.tar")) as o:
        inner = o.extractfile("./homeassistant.tar.gz").read()
    with tarfile.open(fileobj=io.BytesIO(inner), mode="r:gz") as t:
        ref = {m.name[len("./data/"):]: t.extractfile(m).read() for m in t if m.isfile() and m.name.startswith("./data/")}

    def target(name, extra=None):
        d = os.path.join(H, name); os.makedirs(os.path.join(d, "backups"))
        if extra: open(os.path.join(d, extra), "w").write("x")
        subprocess.run(["chown", "-R", "rtest:rtest", d], check=True); return d

    def case(name, args, stdin, want_rc, want=(), tgt=None, want_tree=None, empty=False):
        p = as_rtest([VPY, script] + args, stdin, cwd=H)
        out = p.stdout + p.stderr
        ok = True
        if p.returncode != want_rc: bad("restore " + name, "exit %d, expected %d: %s" % (p.returncode, want_rc, out.strip()[-300:])); ok = False
        for w in want:
            if w not in out: bad("restore " + name, "missing: %s (output: %s)" % (w, out.strip()[-300:])); ok = False
        for c in META["canaries"]:
            if c in out: bad("restore " + name, "CANARY LEAK " + c); ok = False
        if META["key"] in out: bad("restore " + name, "key echoed"); ok = False
        if tgt and want_tree is not None:
            got = tree(tgt)
            if got != want_tree: bad("restore " + name, "tree differs: missing %s, extra %s" % (sorted(set(want_tree) - set(got))[:5], sorted(set(got) - set(want_tree))[:5])); ok = False
        if tgt and empty:
            got = tree(tgt)
            if got: bad("restore " + name, "target not empty after a refusal: %s" % sorted(got)[:5]); ok = False
        print("restore %-28s %s" % (name, "PASS" if ok else "FAIL"))

    case("v3 key check", ["--check-key", "Automatic backup 2026.12.2 v3.tar"], key, 0, ["key: opens the backup", "Home Assistant 2026.12.2, encrypted yes"])
    case("v3 wrong key check", ["--check-key", "Automatic backup 2026.12.2 v3.tar"], "AAAA-BBBB-CCCC-DDDD-EEEE-FFFF-GGGG\n", 1, ["the key does not open this backup"])
    t = target("t-v3"); case("v3 restore", ["Automatic backup 2026.12.2 v3.tar", t], key, 0,
                             ["key: opens the backup", "restored: 8 files", "1 entries skipped", ".HA_VERSION: 2026.12.2", ".storage/core.config_entries: present"], t, ref)
    t = target("t-v2"); case("v2 restore", ["ha-v2.tar", t], key, 0, ["restored: 8 files"], t, ref)
    t = target("t-plain"); case("plain restore", ["ha-plain.tar", t], "", 0, ["encrypted no", "restored: 8 files"], t, ref)
    t = target("t-os"); case("HA OS backup restore", ["ha-os.tar", t], key, 0, ["restored: 8 files"], t, ref)
    t = target("t-wrong"); case("wrong key restore", ["ha-v2.tar", t], "AAAA-BBBB-CCCC-DDDD-EEEE-FFFF-GGGG\n", 1, ["does not open"], t, empty=True)
    t = target("t-full", "configuration.yaml"); case("target not empty", ["ha-plain.tar", t], "", 1, ["config folder is not empty"])
    case("target missing", ["ha-plain.tar", os.path.join(H, "nope")], "", 1, ["does not exist"])
    t = target("t-evil"); case("traversal refused", ["evil.tar", t], "", 1, ["extraction stopped"])
    for p in [os.path.join(H, "evil.txt"), os.path.join(W, "evil.txt"), "/var/tmp/evil.txt"]:
        if os.path.exists(p): bad("restore traversal", "file written outside the target: " + p)
    t = target("t-trunc"); case("truncated backup", ["truncated.tar", t], "", 1, ["not a readable backup file"], t, empty=True)
    case("not a backup", ["notes.txt", target("t-notes")], "", 1, ["not a readable backup file"])
    case("usage", ["ha-plain.tar"], "", 2, ["--check-key"])
    p = subprocess.run([VPY, script, "--check-key", os.path.join(H, "ha-plain.tar")], capture_output=True, text=True)
    print("restore %-28s %s" % ("root refused", "PASS" if p.returncode == 1 and "not with sudo" in p.stderr else "FAIL"))
    if not (p.returncode == 1 and "not with sudo" in p.stderr): bad("restore root", p.stderr)


def main():
    shutil.rmtree(W, ignore_errors=True); os.makedirs(W)
    bindir = shims()
    test_check(bindir)
    test_restore()
    print("problems: %d" % len(problems))
    sys.exit(1 if problems else 0)


main()
