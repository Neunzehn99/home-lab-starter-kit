#!/usr/bin/env python3
"""Claude Desktop config tools test (maintainer tool, not in the zip).

    python3 run.py ../..                 # both: windows/claude-config.ps1 (needs pwsh) and mac/claude-config.js (needs node)
    python3 run.py ../.. --impl ps1|js   # one of them

Linux, as root for the ps1 part (pwsh runs in its own PID namespace via unshare). Renders the tool and its template with test values, then runs show, dry-run and apply against config files
in a temporary folder. The JXA script's logic runs under node with a stand-in for its I/O object (IO_SHIM);
its JXA I/O layer (Foundation, AppKit) can only be tested on a Mac (see README).
Checks: missing and empty file, other settings and deep nesting kept unchanged, other entries kept, clash
stops without writing, identical entry left alone, modules decide the entries, uv required for the report
entry, invalid JSON and non-object mcpServers refused, apply refused while Claude runs, show and dry-run
never print values (canaries), backup made before a write. Exit 1 on any problem.
"""
import json, os, shutil, subprocess, sys, tempfile

kit = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else os.path.join(os.path.dirname(__file__), "..", ".."))
impls = ["ps1", "js"]
if "--impl" in sys.argv: impls = [sys.argv[sys.argv.index("--impl") + 1]]
W = tempfile.mkdtemp(prefix="cc-")
PROBLEMS = []
CANARY = "CANARY-7f3a"
UV = os.path.join(W, "uv-bin", "uv"); os.makedirs(os.path.dirname(UV)); open(UV, "w").write("#!/bin/sh\n"); os.chmod(UV, 0o755)

def render(src, dst, modules):
    t = open(src, encoding="utf-8").read()
    for k, v in {"PI_HOST": "testpi", "PC_USER": "alex", "MODULES": modules}.items():
        t = t.replace("{{%s}}" % k, v)
    assert "{{" not in t, src
    open(dst, "w", encoding="utf-8").write(t)

def setup(impl, modules):
    d = tempfile.mkdtemp(dir=W)
    if impl == "ps1":
        render(os.path.join(kit, "windows", "claude-config.ps1"), os.path.join(d, "claude-config.ps1"), modules)
        render(os.path.join(kit, "windows", "claude_desktop_config.json"), os.path.join(d, "claude_desktop_config.json"), modules)
    else:
        render(os.path.join(kit, "mac", "claude-config.js"), os.path.join(d, "claude-config.js"), modules)
        render(os.path.join(kit, "mac", "claude_desktop_config_macos.json"), os.path.join(d, "claude_desktop_config_macos.json"), modules)
    return d

SHIM = r"""
const fs = require('fs'), vm = require('vm');
const [script, dir, running, ...argv] = process.argv.slice(2);
let code = 0;
global.IO_SHIM = {
  out: s => process.stdout.write(s + "\n"),
  exit: c => { code = c; },
  home: () => dir,
  scriptDir: () => dir,
  exists: p => fs.existsSync(p),
  read: p => { try { return fs.readFileSync(p, 'utf8'); } catch (e) { return null; } },
  copy: (a, b) => { fs.copyFileSync(a, b); return true; },
  writeAtomic: (p, s) => { const t = p + '.tmp-test'; fs.writeFileSync(t, s); fs.renameSync(t, p); return true; },
  claudeRunning: () => running === 'yes' ? 'Claude (com.anthropic.claudefordesktop)' : '',
  stamp: () => '20261219-120000'
};
vm.runInThisContext(fs.readFileSync(script, 'utf8'));
try { run(argv); } catch (e) { if (e.message !== 'exit') { console.error(e.stack); code = 2; } }
process.exit(code);
"""
SHIMF = os.path.join(W, "shim.js"); open(SHIMF, "w").write(SHIM)

def tool(impl, d, mode, cfg, uv=True, running=False):
    if impl == "ps1":
        # own PID namespace: the test machine may run processes named claude itself (Claude Code)
        cmd = ["unshare", "-fp", "--mount-proc", "pwsh", "-NoProfile", "-NonInteractive", "-File", os.path.join(d, "claude-config.ps1"), "-Mode", mode, "-Config", cfg]
        if uv: cmd += ["-Uv", UV]
        env = dict(os.environ, NO_COLOR="1")
        fake = None
        if running:   # a process named "claude", like Claude Desktop's
            fake_bin = os.path.join(W, "claude"); shutil.copy("/bin/sleep", fake_bin)
            cmd = cmd[:3] + ["bash", "-c", '"$0" 30 & sleep 0.3; "$@"', fake_bin] + cmd[3:]
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=60)
        finally:
            if fake: fake.kill(); fake.wait()
    else:
        cmd = ["node", SHIMF, os.path.join(d, "claude-config.js"), d, "yes" if running else "no", mode, "--config", cfg]
        if uv: cmd += ["--uv", UV]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr

def check(case, cond, msg):
    if not cond: PROBLEMS.append("%s: %s" % (case, msg))

RICH = {
    "preferences": {"theme": "dark", "quickEntry": {"shortcut": ["Alt", "Space"], "nested": {"a": {"b": {"c": {"d": {"e": "deep"}}}}}}},
    "remoteChatFolderGrants": {"chat-1": [{"path": "/x/" + CANARY, "mode": "read"}], "chat-2": []},
    "mcpServers": {
        "home-assistant": {"command": "/usr/bin/ssh", "args": ["-T", "otherpi-mcp"]},
        "otherpi-report": {"command": "/opt/homebrew/bin/uv", "args": ["run", "/Users/alex/mcp/otherpi-report/server.py"],
                           "env": {"TOKEN": CANARY}},
        "web": {"url": "https://mcp.example.net/private_" + CANARY + "/mcp"}},
    "text": "äöü <tag> & 'quote' \u2603",
    "one": [1], "empty": [], "n": 1.5, "flag": True, "nothing": None}

def files(cfg):
    return sorted(f for f in os.listdir(os.path.dirname(cfg)) if f.startswith(os.path.basename(cfg)))

for impl in impls:
    if impl == "ps1" and not shutil.which("pwsh"): print("ps1: pwsh not installed, skipped"); continue
    if impl == "js" and not shutil.which("node"): print("js: node not installed, skipped"); continue
    def case(name, modules="vault admin pi-base pihole ha claude-ha reports backups harden-pc"):
        def deco(f):
            before = len(PROBLEMS)
            d = setup(impl, modules)
            try: f("%s %s" % (impl, name), d)
            except Exception as e: PROBLEMS.append("%s %s: exception %r" % (impl, name, e))
            print("%-4s %-34s %s" % (impl, name, "PASS" if len(PROBLEMS) == before else "FAIL"))
            for p in PROBLEMS[before:]: print("     - " + p)
        return deco

    @case("missing file: dry-run, apply")
    def _(c, d):
        cfg = os.path.join(d, "cfg", "claude_desktop_config.json"); os.makedirs(os.path.dirname(cfg))
        r, o = tool(impl, d, "dry-run", cfg)
        check(c, r == 0 and "testpi-home-assistant: will be added" in o and "testpi-report: will be added" in o, "dry-run: %d %s" % (r, o))
        check(c, not os.path.exists(cfg), "dry-run wrote a file")
        r, o = tool(impl, d, "apply", cfg)
        check(c, r == 0, "apply exit %d: %s" % (r, o))
        j = json.load(open(cfg, encoding="utf-8"))
        check(c, set(j) == {"mcpServers"} and set(j["mcpServers"]) == {"testpi-home-assistant", "testpi-report"}, "result %s" % j)
        check(c, j["mcpServers"]["testpi-report"]["command"] == UV, "uv path not filled in")
        check(c, j["mcpServers"]["testpi-report"]["args"][-1] == ("C:\\Users\\alex\\mcp\\testpi-report\\server.py" if impl == "ps1" else "/Users/alex/mcp/testpi-report/server.py"), "server path")
        check(c, files(cfg) == ["claude_desktop_config.json"], "no backup expected for a new file, leftovers: %s" % files(cfg))

    @case("empty file")
    def _(c, d):
        cfg = os.path.join(d, "claude_desktop_config.json.cfg"); open(cfg, "w").write("\n")
        r, o = tool(impl, d, "apply", cfg)
        check(c, r == 0 and set(json.load(open(cfg))["mcpServers"]) == {"testpi-home-assistant", "testpi-report"}, "%d %s" % (r, o))
        check(c, any(".bak-" in f for f in files(cfg)), "no backup of the empty file")

    @case("other settings and entries kept")
    def _(c, d):
        cfg = os.path.join(d, "c.json"); json.dump(RICH, open(cfg, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
        before = open(cfg, encoding="utf-8").read()
        r, o = tool(impl, d, "show", cfg)
        check(c, r == 0 and CANARY not in o, "show printed a value: %s" % o)
        check(c, "otherpi-report: command .../uv" in o and "env keys TOKEN" in o and "url https://mcp.example.net/..." in o, "structure: %s" % o)
        r, o = tool(impl, d, "dry-run", cfg)
        check(c, r == 0 and CANARY not in o, "dry-run printed a value or failed: %s" % o)
        check(c, open(cfg, encoding="utf-8").read() == before, "dry-run changed the file")
        r, o = tool(impl, d, "apply", cfg)
        check(c, r == 0 and CANARY not in o, "apply: %d %s" % (r, o))
        j = json.load(open(cfg, encoding="utf-8"))
        exp = json.loads(json.dumps(RICH))
        new = {k: j["mcpServers"].pop(k, None) for k in ("testpi-home-assistant", "testpi-report")}
        check(c, all(new.values()), "entries missing")
        check(c, j == exp, "other settings changed: %s" % sorted(k for k in set(j) | set(exp) if j.get(k) != exp.get(k)))
        check(c, list(json.load(open(cfg, encoding="utf-8"))["mcpServers"])[:3] == ["home-assistant", "otherpi-report", "web"], "order of existing entries changed")
        baks = [f for f in files(cfg) if ".bak-" in f]
        check(c, len(baks) == 1 and open(os.path.join(d, baks[0]), encoding="utf-8").read() == before, "backup missing or not the old file")
        check(c, not [f for f in os.listdir(d) if ".tmp" in f], "temporary file left")

    @case("clash stops, nothing written")
    def _(c, d):
        cfg = os.path.join(d, "c.json")
        json.dump({"mcpServers": {"testpi-report": {"command": "x", "args": []}}, "k": 1}, open(cfg, "w")); before = open(cfg).read()
        for mode in ("dry-run", "apply"):
            r, o = tool(impl, d, mode, cfg)
            check(c, r == 1 and "testpi-report: CLASH" in o and "name clash" in o, "%s: %d %s" % (mode, r, o))
        check(c, open(cfg).read() == before and files(cfg) == ["c.json"], "file changed or backup made")

    @case("identical entry left alone")
    def _(c, d):
        cfg = os.path.join(d, "c.json")
        r, o = tool(impl, d, "apply", cfg); first = open(cfg).read()
        r, o = tool(impl, d, "apply", cfg)
        check(c, r == 0 and o.count("already present (identical)") == 2 and "Nothing to add" in o, "%d %s" % (r, o))
        check(c, open(cfg).read() == first and files(cfg) == ["c.json"], "second apply wrote or backed up")

    @case("only claude-ha: one entry, no uv", "vault admin pi-base ha claude-ha harden-pc")
    def _(c, d):
        cfg = os.path.join(d, "c.json")
        r, o = tool(impl, d, "apply", cfg, uv=False)
        check(c, r == 0 and set(json.load(open(cfg))["mcpServers"]) == {"testpi-home-assistant"}, "%d %s" % (r, o))

    @case("reports without uv refused")
    def _(c, d):
        cfg = os.path.join(d, "c.json")
        r, o = tool(impl, d, "dry-run", cfg, uv=False)
        check(c, r == 1 and "needs the path of uv" in o and not os.path.exists(cfg), "%d %s" % (r, o))

    @case("no module: refused", "vault admin pi-base pihole harden-pc")
    def _(c, d):
        r, o = tool(impl, d, "dry-run", os.path.join(d, "c.json"))
        check(c, r == 1 and "neither claude-ha nor reports" in o, "%d %s" % (r, o))

    @case("invalid JSON and bad mcpServers")
    def _(c, d):
        for content, msg in (('{"a": 1,', "is not valid JSON"), ('[1, 2]', "does not hold a JSON object"), ('{"mcpServers": [1]}', "mcpServers in")):
            cfg = os.path.join(d, "c.json"); open(cfg, "w").write(content)
            r, o = tool(impl, d, "apply", cfg)
            check(c, r == 1 and msg in o and open(cfg).read() == content, "%s: %d %s" % (content, r, o))
        check(c, files(os.path.join(d, "c.json")) == ["c.json"], "backup made for a refused file")

    @case("apply refused while Claude runs")
    def _(c, d):
        cfg = os.path.join(d, "c.json"); open(cfg, "w").write('{"x": 1}')
        r, o = tool(impl, d, "apply", cfg, running=True)
        check(c, r == 1 and ("still running" in o or "process named claude is running" in o) and open(cfg).read() == '{"x": 1}' and files(cfg) == ["c.json"], "%d %s" % (r, o))
        r, o = tool(impl, d, "dry-run", cfg, running=True)
        check(c, r == 0, "dry-run should work while Claude runs: %s" % o)

shutil.rmtree(W, ignore_errors=True)
print("problems: %d" % len(PROBLEMS))
sys.exit(1 if PROBLEMS else 0)
