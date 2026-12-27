#!/usr/bin/env python3
"""Admin computer boxes test, macOS side (maintainer tool, not in the zip).

    python3 run.py ../..        # the kit folder; needs zsh and bash; PASS/FAIL per case, exit 1 on any problem

Renders the notes and Kit/pc files with test values (PC_OS=macos), takes the macOS boxes of 1.3, 2.6, 2.7 C,
2.9 and 8.1 (and since part 2c of 2.1, 5.9 timing and 11.4) word for word and runs them under zsh (the Terminal default) and bash, with HOME in a temporary
folder and stubs for the macOS tools (pbpaste, shasum, osascript, sw_vers, ...). Checks the existing-home-lab
cases of fix round F20: nothing existing is replaced, renamed without a backup or overwritten, and a rerun
is safe. Part 2c adds the Pi boxes of 4.6, 5.6 and 10.3 under bash, with sudo as a stub. The Windows boxes of the same steps are parsed by tests/notes and run on Windows (Windows test bundle).
"""
import os, re, shutil, subprocess, sys, tempfile

kit = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", ".."))
W = tempfile.mkdtemp(prefix="bx-")
VAULT = os.path.join(W, "Vault Test")
VALS = {"PI_HOST": "testpi", "PI_USER": "admin", "PI_IP": "192.168.1.2", "CLIENT_IP": "192.168.1.20", "ADMIN_IPS": "192.168.1.21", "ADMIN_ALLOW": "admin@192.168.1.20 admin@192.168.1.21", "OP_VAULT": "Home Lab", "PC_USER": "alex",
        "VAULT": "Vault Test", "VAULT_PATH": VAULT, "MODULES": "vault admin pi-base pihole ha claude-ha reports backups harden-pc"}
PROBLEMS = []

def render(t):
    for k, v in VALS.items(): t = t.replace("{{%s}}" % k, v)
    return t

# Kit/pc with the files the boxes use, plus its SHA256SUMS
PC = os.path.join(VAULT, "Home Lab", "Kit", "pc"); os.makedirs(os.path.join(PC, "pi-report-mcp"))
for src, dst in (("windows/agent.toml", "agent.toml"), ("mac/ssh_config_macos.txt", "ssh_config_macos.txt"), ("mac/pull-backups.sh", "pull-backups.sh"),
                 ("mac/check-backup.sh", "check-backup.sh"), ("windows/pi-report-mcp/server.py", "pi-report-mcp/server.py")):
    open(os.path.join(PC, dst), "w").write(render(open(os.path.join(kit, src)).read()))
subprocess.run("find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs sha256sum > SHA256SUMS", shell=True, cwd=PC, check=True)

KEEP_PC = os.path.join(W, "keep-pc"); shutil.copytree(PC, KEEP_PC)

def box(note, step, label=None):
    t = render(open(os.path.join(kit, "vault", "Home Lab", "Setup", note)).read())
    sec = t[t.index("\n## %s " % step):]
    if "\n## " in sec[5:]: sec = sec[:sec.index("\n## ", 5)]
    if label:
        sec = sec[sec.index(label):]
    m = re.search(r"^```bash\n(.*?)^```", sec, re.M | re.S)
    return m.group(1)

BOXES = {"1.3": box("01 Start.md", "1.3", "**macOS:**").replace("<vault path>", VAULT),
         "2.6": box("02 PC and 1Password.md", "2.6", "**macOS:**"),
         "2.7C": box("02 PC and 1Password.md", "2.7", "**C, macOS:**"),
         "2.9": box("02 PC and 1Password.md", "2.9", "**macOS**"),
         "8.1": box("08 Claude access on the Pi.md", "8.1", "**macOS**"),
         # fix round part 2c
         "2.1": box("02 PC and 1Password.md", "2.1", "**macOS:**"),
         "5.9t": box("05 Pi base.md", "5.9", "**macOS** (Terminal):"),
         "11.4": box("11 Final check and handover.md", "11.4", "**macOS** (Terminal, new window):"),
         # Pi boxes (bash on the Pi)
         "4.6": box("04 Flash and first boot.md", "4.6", "- **Where:** Pi session."),
         "4.6rm": box("04 Flash and first boot.md", "4.6", "- **Separate yes:**"),
         "5.6": box("05 Pi base.md", "5.6"),
         "10.3": box("10 Backups.md", "10.3", "- **Where:** Pi session.")}

STUBS = {
    "pbpaste": '#!/bin/sh\nn=$(cat "$HOME/.clip-n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$HOME/.clip-n"; sed -n "${n}p" "$HOME/.clip"\n',
    "shasum": '#!/bin/sh\n[ "$1" = "-a" ] && shift 2\nexec sha256sum "$@"\n',
    "osascript": '#!/bin/sh\necho "home-assistant, otherpi-report"\n',
    "dseditgroup": '#!/bin/sh\necho "yes alex is a member of admin"\n',
    "sw_vers": '#!/bin/sh\necho 27.3\n',
    "route": '#!/bin/sh\nprintf "  gateway: 192.168.1.1\\n  interface: en0\\n"\n',
    "ipconfig": '#!/bin/sh\n[ "$1" = getifaddr ] && echo 192.168.1.20 || echo 255.255.255.0\n',
    "scutil": '#!/bin/sh\necho "  nameserver[0] : 192.168.1.1"\n',
    "fdesetup": '#!/bin/sh\necho "FileVault is Off."\n',
    # 2c: sudo only reports what it was asked to run; ping and nc follow a script of answers; sleep returns at once
    "sudo": '#!/bin/sh\necho "SUDO $*"\n',
    "sleep": '#!/bin/sh\nexit 0\n',
    "ping": '#!/bin/sh\nn=$(cat "$HOME/.ping-n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$HOME/.ping-n"; [ "$(sed -n 1p "$HOME/.ping")" = always-up ] || [ "$(sed -n "${n}p" "$HOME/.ping")" = up ]\n',
    "nc": '#!/bin/sh\nn=$(cat "$HOME/.nc-n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$HOME/.nc-n"; [ "$n" -ge 3 ]\n',
}
BIN = os.path.join(W, "bin"); os.makedirs(BIN)
for n, c in STUBS.items():
    open(os.path.join(BIN, n), "w").write(c); os.chmod(os.path.join(BIN, n), 0o755)

# three real ed25519 public keys (made here, private halves thrown away): the 2.6 box prints their fingerprints
KEYS = []
for _n in ("admin", "ha", "ro"):
    _f = os.path.join(W, "key-" + _n)
    subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", _n, "-f", _f], check=True)
    KEYS.append(open(_f + ".pub").read().strip()); os.remove(_f)

def home(name):
    h = os.path.join(W, "home-" + name); shutil.rmtree(h, ignore_errors=True); os.makedirs(h); return h

def run(shell, h, step, stdin="", extra=None, suffix=""):
    env = {"HOME": h, "PATH": BIN + ":/usr/bin:/bin", "LC_ALL": "C", "USER": "alex"}
    env.update(extra or {})
    script = BOXES[step] + suffix
    if shell == "zsh":
        cmd = ["zsh", "-f", "-c", script]   # -f: no rc files; the Terminal default options otherwise
    else:
        cmd = ["bash", "-c", script]
    r = subprocess.run(cmd, input=stdin, capture_output=True, text=True, env=env, cwd=h, timeout=60)
    return r.returncode, r.stdout, r.stderr

def check(case, cond, msg):
    if not cond: PROBLEMS.append("%s: %s" % (case, msg))

def ls(d): return sorted(os.listdir(d)) if os.path.isdir(d) else []

for sh in ("zsh", "bash"):
    if not shutil.which(sh): print("%s not installed: skipped" % sh); continue
    def case(name):
        def deco(f):
            before = len(PROBLEMS)
            try: f("%s %s" % (sh, name))
            except Exception as e: PROBLEMS.append("%s %s: exception %r" % (sh, name, e))
            print("%-5s %-38s %s" % (sh, name, "PASS" if len(PROBLEMS) == before else "FAIL"))
            for p in PROBLEMS[before:]: print("      - " + p)
        return deco

    @case("1.3 fresh Mac")
    def _(c):
        h = home(sh + "13a"); os.makedirs(os.path.join(VAULT, "Home Lab", "Kit"), exist_ok=True)
        r, o, e = run(sh, h, "1.3")
        check(c, "SSH config Host blocks: 0" in o and "pub files: \n" in o and "agent.toml vaults: \n" in o and "~/mcp: \n" in o, "fresh: %s" % o)
        check(c, "Claude tools" not in o and "Home Lab folder at %s: yes" % VAULT in o, "fresh: %s" % o)
        check(c, "no matches" not in e and "command not found" not in e, "stderr: %s" % e)

    @case("1.3 existing home lab (names only)")
    def _(c):
        h = home(sh + "13b"); s = os.path.join(h, ".ssh"); os.makedirs(s)
        open(os.path.join(s, "config"), "w").write("Host otherpi\n  HostName 10.0.0.9\nHost *\n  IdentityAgent x\n")
        for f in ("otherpi-admin.pub", "otherpi-claude-ro.pub"): open(os.path.join(s, f), "w").write(KEYS[0] + "\n")
        a = os.path.join(h, ".config", "1Password", "ssh"); os.makedirs(a)
        open(os.path.join(a, "agent.toml"), "w").write('[[ssh-keys]]\nitem = "otherpi admin"\nvault = "Other Lab"\n\n[[ssh-keys]]\nvault = "Private"\n')
        os.makedirs(os.path.join(h, "mcp", "otherpi-report"))
        cf = os.path.join(h, "Library", "Application Support", "Claude"); os.makedirs(cf); open(os.path.join(cf, "claude_desktop_config.json"), "w").write("{}")
        r, o, e = run(sh, h, "1.3")
        check(c, "SSH config Host blocks: 2" in o and "pub files: otherpi-admin.pub,otherpi-claude-ro.pub" in o, o)
        check(c, "agent.toml vaults: Other Lab,Private" in o and "~/mcp: otherpi-report" in o and "Claude tools: home-assistant, otherpi-report" in o, o)
        check(c, "10.0.0.9" not in o and "ssh-ed25519" not in o, "printed a value: %s" % o)

    @case("2.6 fresh, rerun, other key kept as .bak")
    def _(c):
        h = home(sh + "26"); open(os.path.join(h, ".clip"), "w").write("\n".join(KEYS * 3) + "\n")
        r, o, e = run(sh, h, "2.6", "\n\n\n")
        fps = re.findall(r"\.pub written: 256 (SHA256:\S+) \S+ \(ED25519\)", o)
        check(c, len(fps) == 3 and len(set(fps)) == 3, "first (three different fingerprints expected): %s %s" % (o, e))
        r, o, e = run(sh, h, "2.6", "\n\n\n")
        check(c, o.count("unchanged (same key): 256 SHA256:") == 3 and all(f in o for f in fps) and ".bak" not in " ".join(ls(os.path.join(h, ".ssh"))), "rerun: %s" % o)
        open(os.path.join(h, ".ssh", "testpi-admin.pub"), "w").write("ssh-ed25519 AAAAOTHERKEY other\n")
        r, o, e = run(sh, h, "2.6", "\n\n\n")
        baks = [f for f in ls(os.path.join(h, ".ssh")) if f.startswith("testpi-admin.pub.bak-")]
        check(c, len(baks) == 1 and open(os.path.join(h, ".ssh", baks[0])).read() == "ssh-ed25519 AAAAOTHERKEY other\n", "backup: %s" % ls(os.path.join(h, ".ssh")))
        check(c, open(os.path.join(h, ".ssh", "testpi-admin.pub")).read().strip() == KEYS[0] and "old testpi-admin.pub kept as" in o, o)
        check(c, o.count("unchanged (same key)") == 2, o)

    @case("2.7 C keeps blocks, refuses a second run")
    def _(c):
        h = home(sh + "27"); a = os.path.join(h, ".config", "1Password", "ssh"); os.makedirs(a)
        old = '# mine\n[[ssh-keys]]\nitem = "otherpi admin"\nvault = "Other Lab"'   # no newline at the end
        open(os.path.join(a, "agent.toml"), "w").write(old)
        r, o, e = run(sh, h, "2.7C")
        t = open(os.path.join(a, "agent.toml")).read()
        check(c, r == 0 and t.startswith(old + "\n") and t.count("[[ssh-keys]]") == 4 and 'item = "testpi claude-ro"' in t, "after: %r %s" % (t, e))
        check(c, "\nvault = \"Other Lab\"[[" not in t and "# 1Password SSH agent" not in t, "joined or header copied: %r" % t)
        check(c, len([f for f in ls(a) if ".bak-" in f]) == 1, "backup: %s" % ls(a))
        r, o, e = run(sh, h, "2.7C")
        check(c, "already lists" in o and open(os.path.join(a, "agent.toml")).read() == t and len([f for f in ls(a) if ".bak-" in f]) == 1, "second run: %s" % o)

    @case("2.9 newline before the new blocks, once")
    def _(c):
        h = home(sh + "29"); s = os.path.join(h, ".ssh"); os.makedirs(s)
        open(os.path.join(s, "config"), "w").write("Host otherpi\n  User x")   # no newline at the end
        r, o, e = run(sh, h, "2.9")
        t = open(os.path.join(s, "config")).read()
        check(c, "added" in o and t.startswith("Host otherpi\n  User x\n") and "\nHost testpi\n" in t and "  User x#" not in t, "after: %r" % t[:120])
        r, o, e = run(sh, h, "2.9")
        check(c, "already present" in o and open(os.path.join(s, "config")).read() == t, "second run: %s" % o)

    @case("8.1 fresh, then stops before overwriting")
    def _(c):
        h = home(sh + "81")
        r, o, e = run(sh, h, "8.1")
        check(c, sorted(ls(os.path.join(h, "mcp"))) == ["check-backup.sh", "pull-backups.sh", "testpi-report"], "fresh: %s %s %s" % (ls(os.path.join(h, "mcp")), o, e))
        h = home(sh + "81b"); os.makedirs(os.path.join(h, "mcp", "otherpi-report")); open(os.path.join(h, "mcp", "pull-backups.sh"), "w").write("mine\n")
        r, o, e = run(sh, h, "8.1")
        check(c, "already in ~/mcp: pull-backups.sh" in o and ls(os.path.join(h, "mcp")) == ["otherpi-report", "pull-backups.sh"], "existing: %s %s" % (o, ls(os.path.join(h, "mcp"))))
        check(c, open(os.path.join(h, "mcp", "pull-backups.sh")).read() == "mine\n", "overwrote pull-backups.sh")

    # ---------------------------------------------------------------- fix round part 2c
    @case("2.1 and 8.1 leave the window's folder (F33)")
    def _(c):
        h = home(sh + "21")
        r, o, e = run(sh, h, "2.1", suffix='\necho "CWD=$PWD"')
        check(c, "changed: 0" in o and re.search(r"pc/SHA256SUMS: [0-9a-f]{64}\n", o) is not None and "CWD=%s\n" % h in o, "2.1: %s %s" % (o, e))
        r, o, e = run(sh, h, "8.1", suffix='\necho "CWD=$PWD"')
        check(c, "CWD=%s\n" % h in o and "testpi-report" in ls(os.path.join(h, "mcp")), "8.1: %s %s" % (o, e))

    @case("5.9 reboot timing box")
    def _(c):
        h = home(sh + "59"); open(os.path.join(h, ".ping"), "w").write("up\nup\ndown\ndown\ndown\nup\n")
        r, o, e = run(sh, h, "5.9t")
        m = re.fullmatch(r"stopped answering after \d+ s\noffline for \d+ s\nSSH port answers \d+ s after the start\n", o)
        check(c, r == 0 and m is not None and e == "", "output: %r %r" % (o, e))
        check(c, open(os.path.join(h, ".ping-n")).read().strip() == "6" and open(os.path.join(h, ".nc-n")).read().strip() == "3", "ping or nc not asked as often as scripted")
        h = home(sh + "59b"); open(os.path.join(h, ".ping"), "w").write("always-up\n")   # the Pi never goes down: the box must stop by itself (without its limit this case runs into the timeout)
        r, o, e = run(sh, h, "5.9t")
        check(c, r == 0 and o.count("\n") == 3 and open(os.path.join(h, ".ping-n")).read().strip() == "122", "never down: %r, ping asked %s times" % (o, open(os.path.join(h, ".ping-n")).read().strip()))

    @case("11.4 filled-in copies to the Trash, originals stay, zips named, rerun")
    def _(c):
        h = home(sh + "114"); os.makedirs(os.path.join(h, ".Trash")); k = os.path.join(VAULT, "Home Lab", "Kit")
        os.makedirs(os.path.join(k, "pc"), exist_ok=True); os.makedirs(os.path.join(k, "pi"), exist_ok=True); os.makedirs(os.path.join(k, "source"), exist_ok=True)
        for f in ("pi.tgz", "VERSION", "KIT-SHA256SUMS", ".vault-rendered"): open(os.path.join(k, f), "a").write("x")
        for z in (os.path.join(VAULT, "kit.zip"), os.path.join(VAULT, "Home Lab", "old kit.zip")): open(z, "w").write("x")
        r, o, e = run(sh, h, "11.4"); tr = ls(os.path.join(h, ".Trash"))
        check(c, all("moved: Kit/%s\n" % n in o for n in ("pi", "pc", "pi.tgz")) and ls(k) == [".vault-rendered", "KIT-SHA256SUMS", "VERSION", "source"] and len(tr) == 1 and ls(os.path.join(h, ".Trash", tr[0])) == ["pc", "pi", "pi.tgz"], "move: %s %s %s" % (o, e, ls(k)))
        check(c, "ZIP: %s/kit.zip\n" % VAULT in o and "ZIP: %s/Home Lab/old kit.zip\n" % VAULT in o and "vault folder:\nHome Lab\n" in o, "zips: %s" % o)
        for z in (os.path.join(VAULT, "kit.zip"), os.path.join(VAULT, "Home Lab", "old kit.zip")): os.remove(z)
        r, o, e = run(sh, h, "11.4")
        check(c, r == 0 and "nothing to move (already done)\n" in o and "ZIP:" not in o and e == "" and len(ls(os.path.join(h, ".Trash"))) == 1 and ls(k) == [".vault-rendered", "KIT-SHA256SUMS", "VERSION", "source"], "rerun: %r %r" % (o, e))
        shutil.rmtree(k); os.makedirs(os.path.join(k, "pc")); subprocess.run("cp -R '%s'/. '%s'/" % (KEEP_PC, os.path.join(k, "pc")), shell=True, check=True)

    @case("Patterns: check of the kept originals")
    def _(c):
        h = home(sh + "orig"); dv = os.path.join(W, "originals " + sh); k = os.path.join(dv, "Home Lab", "Kit"); src = os.path.join(k, "source")
        os.makedirs(k); shutil.copytree(os.path.join(kit, "stacks"), os.path.join(src, "stacks")); open(os.path.join(k, "VERSION"), "w").write("9.9.9\n")
        subprocess.run("find ./Kit/source -type f | LC_ALL=C sort | xargs -d '\\n' sha256sum > /tmp/ks.$$ && { cat /tmp/ks.$$; echo '%s  ./Pi.md'; } > Kit/KIT-SHA256SUMS; rm /tmp/ks.$$" % ("0" * 64), shell=True, cwd=os.path.join(dv, "Home Lab"), check=True)
        pn = open(os.path.join(kit, "vault", "Home Lab", "Patterns.md")).read(); sec = pn[pn.index("### Checking the kept originals"):]
        BOXES["orig"] = re.search(r"^```bash\n(.*?)^```", sec, re.M | re.S).group(1).replace("<vault path>", dv)
        good = lambda o: "listed files: unchanged\n" in o and "FAILED" not in o and "NOT IN THE LIST" not in o
        r, o, e = run(sh, h, "orig", suffix='\necho "CWD=$PWD"')
        check(c, good(o + e) and "version: 9.9.9\n" in o and re.search(r"KIT-SHA256SUMS: [0-9a-f]{64}\n", o) is not None and "CWD=%s\n" % h in o, "clean: %r %r" % (o, e))
        f = os.path.join(src, "stacks", "save.sh"); t = open(f).read(); open(f, "a").write("changed\n")
        r, o, e = run(sh, h, "orig"); check(c, "save.sh: FAILED" in o + e and "listed files: unchanged" not in o, "changed: %r %r" % (o, e)); open(f, "w").write(t)
        open(os.path.join(src, "stacks", "save"), "w").write("planted, its name is the start of a listed one\n")
        r, o, e = run(sh, h, "orig"); check(c, "NOT IN THE LIST: Kit/source/stacks/save\n" in o, "planted: %r %r" % (o, e)); os.remove(os.path.join(src, "stacks", "save"))
        os.remove(f); r, o, e = run(sh, h, "orig"); check(c, "save.sh: FAILED" in o + e and "listed files: unchanged" not in o, "missing: %r %r" % (o, e))

    @case("D.6 and D.7 move boxes (docs mode), rerun")
    def _(c):
        h = home(sh + "d67"); os.makedirs(os.path.join(h, ".Trash")); dv = os.path.join(W, "docs " + sh); hl = os.path.join(dv, "Home Lab")
        shutil.copytree(os.path.join(kit, "vault", "Home Lab"), hl); os.makedirs(os.path.join(hl, "Kit", "source"))
        dnote = open(os.path.join(hl, "Setup", "D Document an existing setup.md")).read()
        def dbox(step):
            sec = dnote[dnote.index("\n## %s " % step):]; sec = sec[sec.index("**macOS:**"):]
            return re.search(r"^```bash\n(.*?)^```", sec, re.M | re.S).group(1).replace("<vault path>", dv)
        BOXES["D.6"] = dbox("D.6"); BOXES["D.7"] = dbox("D.7")
        r, o, e = run(sh, h, "D.6")
        left = ["Backup and recovery best practices.md", "Claude Setup.md", "Hardening best practices.md", "Kit", "Kit Feedback.md", "Patterns.md", "Setup", "Start here.md", "Templates", "Transfer", "Working with Claude.md"]
        check(c, o.count("moved: ") == 11 and ls(hl) == left and e == "", "D.6: %s %s %s" % (o, e, ls(hl)))
        r, o, e = run(sh, h, "D.6")
        check(c, "moved: " not in o and ls(hl) == left and e == "", "D.6 rerun: %r %r" % (o, e))
        for n in ("Network.md", "Decisions.md"): open(os.path.join(hl, n), "w").write("written by docs mode\n")
        os.makedirs(os.path.join(hl, "Hosts"))
        for n in ("audit-pi4.txt", "audit-nas host.txt", "unifi-export.json"): open(os.path.join(hl, "Transfer", n), "w").write("raw\n")
        r, o, e = run(sh, h, "D.7")
        left = ["Backup and recovery best practices.md", "Claude Setup.md", "Decisions.md", "Hardening best practices.md", "Hosts", "Kit", "Kit Feedback.md", "Network.md", "Patterns.md", "Setup", "Start here.md", "Templates", "Transfer", "Working with Claude.md"]
        check(c, o.count("moved: ") == 3 and "moved: Kit" not in o and "moved: Transfer/audit-nas host.txt\n" in o and e == "", "D.7: %s %s" % (o, e))
        check(c, ls(hl) == left and ls(os.path.join(hl, "Setup")) == ls(os.path.join(kit, "vault", "Home Lab", "Setup")) and ls(os.path.join(hl, "Kit")) == ["source"] and ls(os.path.join(hl, "Transfer")) == ["README.md"], "D.7 left: %s %s %s" % (ls(hl), ls(os.path.join(hl, "Setup")), ls(os.path.join(hl, "Transfer"))))
        r, o, e = run(sh, h, "D.7")
        check(c, "moved: " not in o and e == "" and ls(hl) == left, "D.7 rerun (no audit file left): %r %r" % (o, e))

    if sh == "bash":   # boxes that run in the Pi's SSH session
        @case("5.6 runs the stage only from an allowed address")
        def _(c):
            h = home(sh + "56")
            for addr, ok in (("192.168.1.20", True), ("192.168.1.21", True), ("192.168.1.33", False), ("192.168.1.2", False), ("192.168.1.200", False), ("none", False)):
                r, o, e = run(sh, h, "5.6", extra={"SSH_CONNECTION": "%s 50000 192.168.1.2 22" % addr})
                if ok: check(c, o == "SUDO bash %s/stacks/host/setup-base.sh --stage sshd\n" % h, "%s: %r" % (addr, o))
                else: check(c, "SUDO" not in o and o == "STOP: this session comes from %s, not from 192.168.1.20. Nothing was changed.\n" % addr, "%s: %r" % (addr, o))
            r, o, e = run(sh, h, "5.6")
            check(c, "SUDO" not in o and "an unknown address" in o, "no SSH_CONNECTION: %r" % o)

        def pi_tgz(h, tamper=False):
            src = os.path.join(W, "pisrc"); shutil.rmtree(src, ignore_errors=True)
            for f in ("stacks/save.sh", "stacks/host/setup-base.sh", "stacks/host/pi-report", "stacks/pihole/teleporter-backup.sh", "stacks/ha-mcp/setup.sh", "stacks/mac/x.sh", "stacks/windows/x.ps1", "stacks/homeassistant/compose.yml"):
                os.makedirs(os.path.dirname(os.path.join(src, f)), exist_ok=True); open(os.path.join(src, f), "w").write("# %s\n" % f)
            subprocess.run("find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs sha256sum > SHA256SUMS", shell=True, cwd=src, check=True)
            if tamper: open(os.path.join(src, "stacks/save.sh"), "a").write("changed\n")
            subprocess.run(["tar", "-czf", os.path.join(h, "pi.tgz"), "-C", src, "stacks", "SHA256SUMS"], check=True)

        @case("4.6 unpack, rerun, changed file, delete box")
        def _(c):
            h = home(sh + "46"); t = os.path.join(h, "tmp"); os.makedirs(t); pi_tgz(h)
            r, o, e = run(sh, h, "4.6", extra={"TMPDIR": t})
            st = os.path.join(h, "stacks")
            check(c, re.search(r"^[0-9a-f]{64}  SHA256SUMS$", o, re.M) is not None and "ha-mcp  homeassistant  host  mac  pihole  save.sh  windows" in " ".join(o.split("\n")).replace("\n", " ") or sorted(ls(st)) == ["ha-mcp", "homeassistant", "host", "mac", "pihole", "save.sh", "windows"], "unpack: %s %s" % (o, e))
            check(c, sorted(ls(st)) == ["ha-mcp", "homeassistant", "host", "mac", "pihole", "save.sh", "windows"] and os.access(os.path.join(st, "host", "pi-report"), os.X_OK) and os.access(os.path.join(st, "save.sh"), os.X_OK), "stacks: %s" % ls(st))
            check(c, ls(t) == [] and os.path.exists(os.path.join(h, "pi.tgz")), "temporary folder left behind or pi.tgz gone: %s" % ls(t))
            r, o, e = run(sh, h, "4.6", extra={"TMPDIR": t})
            check(c, o == "~/stacks exists already: nothing done\n" and ls(t) == [], "rerun: %r" % o)
            r, o, e = run(sh, h, "4.6rm")
            check(c, not os.path.exists(os.path.join(h, "pi.tgz")) and "No such file or directory" in o and os.path.isdir(st), "delete box: %r" % o)
            h = home(sh + "46b"); t = os.path.join(h, "tmp"); os.makedirs(t); pi_tgz(h, tamper=True)
            r, o, e = run(sh, h, "4.6", extra={"TMPDIR": t})
            check(c, "FAILED" in o + e and not os.path.exists(os.path.join(h, "stacks")) and ls(t) == [], "changed file: %r %r stacks=%s tmp=%s" % (o, e, os.path.exists(os.path.join(h, "stacks")), ls(t)))

        @case("10.3 restore check, rerun, no bundle")
        def _(c):
            h = home(sh + "103"); t = os.path.join(h, "tmp"); os.makedirs(t); st = os.path.join(h, "stacks"); os.makedirs(st)
            g = lambda *a: subprocess.run(["git", "-C", st] + list(a), check=True, capture_output=True, text=True, env={"HOME": h, "PATH": "/usr/bin:/bin"}).stdout.strip()
            g("init", "-q", "-b", "main"); g("config", "user.name", "t"); g("config", "user.email", "t@t"); open(os.path.join(st, "a"), "w").write("a\n"); g("add", "-A"); g("commit", "-qm", "one")
            head = g("rev-parse", "HEAD"); B = "/tmp/restore-test.bundle"
            if os.path.exists(B): os.remove(B)
            r, o, e = run(sh, h, "10.3", extra={"TMPDIR": t})
            check(c, o == "no bundle in /tmp: run the first box of this step again\n", "no bundle: %r" % o)
            g("bundle", "create", B, "--all")
            for n in (1, 2):
                r, o, e = run(sh, h, "10.3", extra={"TMPDIR": t})
                check(c, "bundle: %s\nlive:   %s\n" % (head, head) in o and "defaultBranch" not in o + e and "hint:" not in o + e, "run %d: %r %r" % (n, o, e))
                check(c, ls(t) == [] and os.path.exists(B), "run %d: temporary clone left or bundle removed" % n)
            os.remove(B)

shutil.rmtree(W, ignore_errors=True)
print("problems: %d" % len(PROBLEMS))
sys.exit(1 if PROBLEMS else 0)
