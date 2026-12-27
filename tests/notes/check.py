#!/usr/bin/env python3
"""Consistency check for the kit's notes (maintainer tool, not in the zip).

    python3 tests/notes/check.py [kit folder]

- every [[link]] in the vault notes resolves to a note (heading part ignored)
- every audit finding ID named in backticks in Setup/01 Start and Setup/04A exists in audit.sh
- every held-item ID named in backticks in Setup/04A exists in setup-base.sh
- every code box in Setup/ starts with a # comment line (rule 2)
Docs mode (2026-12-17):
- links in Templates/ and Setup/D may also point to the notes docs mode writes (Services, Hosts/<host>, ...)
- every finding ID named in backticks in Setup/D exists in audit.sh with a docs (RISK or NOTE) text
- docs notes, templates and framework notes carry no {{placeholders}} (docs mode does not render)
- the stub's five rules in Claude Setup appear word for word in Working with Claude
- the handover boxes in Setup/D: Windows and Mac move the same notes, every one exists, none is a note docs mode keeps
- Working with Claude and the stub name the same instruction notes; Start here links Working with Claude
Fix round 2026-12-19:
- no ssh/scp `-o Key=value` in a box whose value holds a space without quotes inside the value (ssh splits it, F15)
- no fixed vault location in any note (F5): no Obsidian iCloud path, no %USERPROFILE%\\<vault>; boxes use
  {{VAULT_PATH}} or the <vault path> marker, and a Windows scp names a vault file through GetFullPath
Fix round part 2a, 2026-12-19 (rules and onboarding):
- tables: every row of a table has as many unescaped | as its header row; every note ends with exactly one newline
- deletions (F7): no admin computer box (labelled Windows or macOS) deletes with rm or Remove-Item, no note asks
  for a delete permission, and Working with Claude and Start here carry the rule
- choices and handover (F11 to F13): Start here has rules 1 to 21 in order; Progress has the Level, Note writes and
  Feedback lines, the section "Agreed for this setup" and the 1.0 tick; 01 Start has step 1.0 before 1.1;
  Claude Setup has the continue prompt with its choices and agreed lines
- pinned rules present in Working with Claude: the NOPASSWD exception (and the kit's sudoers file is exactly that
  exception), URLs alone in a code block, questions after the last tool call, table edits, the README as data,
  feedback held until 1.2
- onboarding: nothing tells people to connect the whole vault or to unzip into a vault first; README, Start here,
  Claude Setup and the kickstart in pack.sh agree (any folder to start, only Home Lab once unpacked, step 1.0)
Fix round part 2b, 2026-12-19 (routers):
- every router step (3.1 to 3.6, 4.3, A.2, R.7, 6.6, 6.7, D.4) has a "- **Goal:**" line; 03 Router has the section
  "Your router" before 3.1, without placeholders, with the three ways to work and the limits of the API way
- a FRITZ!Box menu path is always marked as one (the word FRITZ in the same line or in the header of its table)
- no direct link to a router page (they lead to the login page on FRITZ!OS 8.51): the router's address stands alone
- {{ROUTER_NAME}} never in a command box or a kit script (a name like FRITZ!Box would hit the shell's history
  expansion); the 1Password item is `Router`, not a product name
- site.conf.example, render.sh and render.ps1 know the same keys, every key is rendered by both, and every
  {{PLACEHOLDER}} in the notes and kit files is one of them (or TODAY)
- README names what is not supported (a router without a custom DNS server, no reservation for the Pi)
Fix round part 2c, 2026-12-19 (run N findings):
- F22: 10-hardening.conf allows the admin user only from CLIENT_IP and ADMIN_IPS; both renderers make ADMIN_ALLOW the
  same way and refuse ADMIN_IPS with the same messages; the 5.6 box checks where the session comes from; setup.sh prints
  the installed AllowUsers; no note shows the admin user allowed from anywhere
- rule gaps and F23: Start here has the run-again and deletion sentences, the deviation reason of rule 3, waivers and
  Expect-against-reality in rule 5, the Timing table of rule 12 and the Phase 12 waiver of rule 13; Progress has the
  Timing table; a box that can't simply run twice sits in a step with "Run once"; a deletion on the Pi is either a
  temporary file removed by a trap in a subshell or a box of its own in a step with "Separate yes"
- F21, F25, F26, F28 to F34, W1 and the Pi 3 board entry: the changed boxes, Expect lines, direct pages (each URL
  alone in a text box) and the scripts behind them (pi-report, pull-backups, setup-base.sh, agent.toml)
beta.3, 2026-12-22 (hardening goals, changelog):
- Hardening best practices: goal IDs per section start at 1 without gaps or repeats, every goal has a level, a reason and a
  proof, IDs named in its text and in other notes exist, its kit: line equals VERSION, no address, no placeholder;
  docs mode keeps it
- Working with Claude has the section Hardening with its rules; rule 1 names no product; the hardening note points there
  for the guardrails instead of holding rules itself
- README and Claude Setup carry the same comparison prompt; the kickstart stops in a connected Home Lab folder
- CHANGELOG.md: the newest version is VERSION and every file it names exists
- Patterns lists every file under stacks/, windows/ and mac/ in 'What the kit ships', only existing ones, and its State
  column fits the placeholders in the files; Working with Claude sends Claude there first
beta.4, 2026-12-23 (reuse first):
- the list covers examples/ too, and every row has a block under 'How to adapt them' with Does, Keep, Adapt, Learned and
  Built on, in that order, and no block without a row; no note says a kit file is only for the systems it was built on
- Backup and recovery best practices: goals B1, B2, ... with a level, a reason and a proof; goal IDs named exist; kit: line
- docs mode writes Runbooks from a template; D.6 moves exactly the notes pack.sh ships as examples; D.7 offers what comes next
- examples/: a contract in each script, no address, no filled-in ID
Exit 1 on any problem.
"""
import os, re, shlex, sys

kit = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
vault = os.path.join(kit, "vault", "Home Lab")
audit = open(os.path.join(kit, "stacks", "host", "audit.sh")).read()
base = open(os.path.join(kit, "stacks", "host", "setup-base.sh")).read()
bad = []

notes = {}
for root, _, files in os.walk(vault):
    for f in files:
        if f.endswith(".md"):
            rel = os.path.relpath(os.path.join(root, f), vault)[:-3]
            notes[rel] = open(os.path.join(root, f)).read()
names = set(notes)
DOCS_NOTE = "Setup/D Document an existing setup"
DOCS_WRITES = {"Network", "Services", "Backups and Recovery", "Runbooks", "Decisions", "Open Tasks", "Home Lab"}
for rel, text in notes.items():
    prose = re.sub(r"`[^`\n]*`", "", re.sub(r"^```.*?^```", "", text, flags=re.M | re.S))
    docs = rel.startswith("Templates/") or rel == DOCS_NOTE
    for link in re.findall(r"\[\[([^\]|#]+)", prose):
        if link in names:
            continue
        if docs and (link in DOCS_WRITES or re.fullmatch(r"Hosts/<[a-z]+>", link)):
            continue
        bad.append("%s: link [[%s]] does not resolve" % (rel, link))

# Finding IDs: literal ids in audit.sh, prefixes for generated ones (pihole.v5.<name>, user.nopass.<u>, ...)
audit_ids = set(re.findall(r'finding (?:BLOCKER|REBUILD|DECIDE|INFO) "?([a-z0-9]+\.[a-z0-9.-]+)', audit))
audit_prefixes = set(re.findall(r'finding (?:BLOCKER|REBUILD|DECIDE|INFO) "([a-z0-9]+\.[a-z0-9]+\.)\$', audit))
audit_prefixes |= {i.rsplit(".", 1)[0] + "." for i in re.findall(r'finding [A-Z]+ "([a-z0-9]+\.[a-z0-9]+)\.\$', audit)}
held_ids = set(re.findall(r'[a-z]+\.[a-z0-9-]+', " ".join(re.findall(r'^(?:IDS_[A-Z_]+|DNS_IDS)="([^"]+)"', base, re.M))))
# beta.2: existing UFW rules wider than the home network are held items with a computed ID (fw.rule.<code>)
if 'id="fw.rule.$(printf \'%s\' "$r" | sha256sum | cut -c1-6)"' in base: held_ids.add("fw.rule.<code>")
else: bad.append("stacks/host/setup-base.sh: wide UFW rules are not held as fw.rule.<code>")

def known_finding(i):
    i = re.sub(r"<[^>]+>$", "", i).rstrip(".*")
    return i in audit_ids or any(p.startswith(i + ".") or (i + ".").startswith(p) for p in audit_prefixes) \
        or any(a.startswith(i + ".") for a in audit_ids)

NOT_IDS = {"docker.io"}  # package names that look like IDs
ID = re.compile(r"`((?:os|user|stacks|pihole|ha|net|ssh|sudo|svc|remote|docker|fw|ports|storage|cron|hw|run|ctr|boot|apt|dns|trim)\.[a-z0-9.*<>-]+)`")
for rel in ("Setup/01 Start", "Setup/04A Adopt existing Pi"):
    for i in sorted(set(ID.findall(notes[rel]))):
        if rel.endswith("04A Adopt existing Pi") and re.sub(r"<[^>]+>", "", i) in held_ids:
            continue
        if i in held_ids or i in NOT_IDS:
            continue
        if not known_finding(i):
            bad.append("%s: `%s` is neither an audit finding nor a held item" % (rel, i))

for rel, text in notes.items():
    if not rel.startswith("Setup/"):
        continue
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", text, re.M | re.S):
        first = m.group(2).splitlines()[0] if m.group(2).strip() else ""
        if not first.startswith("#"):
            line = text[:m.start()].count("\n") + 1
            bad.append("%s:%d: code box without a # comment line" % (rel, line))


# ssh -o values: "IdentityAgent=~/Library/Group Containers/..." reaches ssh as one argument, but ssh splits
# the option at whitespace unless the value is quoted inside it: -o 'IdentityAgent="~/a b/agent.sock"' (F15)
def o_values(cmd):
    try:
        lx = shlex.shlex(cmd, posix=True, punctuation_chars=True); lx.whitespace_split = True
        words = list(lx)
    except ValueError:
        return []
    out, prog = [], None
    for i, w in enumerate(words):
        if w in ("|", "||", "&&", ";", "&", "(", ")"):
            prog = None
        elif prog is None:
            prog = re.sub(r"\.exe$", "", os.path.basename(w.replace("\\", "/")))
        elif w == "-o" and prog in ("ssh", "scp", "sftp") and i + 1 < len(words):
            out.append(words[i + 1])
    return out

for rel, text in notes.items():
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", text, re.M | re.S):
        for ln in m.group(2).splitlines():
            if ln.lstrip().startswith("#") or "-o" not in ln:
                continue
            for v in o_values(ln.replace("`", "")):
                kv = re.match(r"([A-Za-z]+)[= ]\s*(.*)$", v)
                if kv and re.search(r"\s", kv.group(2)) and not re.fullmatch(r'"[^"]*"', kv.group(2)):
                    line = text[:m.start()].count("\n") + 1
                    bad.append("%s:%d: ssh -o %s has a space that ssh splits (quote the value inside: -o '%s=\"...\"')" % (rel, line, kv.group(1), kv.group(1)))

# Vault location (F5): the owner's VAULT_PATH, never a place derived from the vault name
for rel, text in notes.items():
    for pat, why in ((r"iCloud~md~obsidian", "Obsidian's iCloud folder"), (r"\$env:USERPROFILE\\(\{\{VAULT\}\}|<vault>)", "%USERPROFILE%\\<vault>"),
                     (r"Documents/(\{\{VAULT\}\}|<vault>)/", "a derived Mac vault path")):
        for m in re.finditer(pat, text):
            bad.append("%s:%d: fixed vault location (%s): use {{VAULT_PATH}} or <vault path>" % (rel, text[:m.start()].count("\n") + 1, why))
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", text, re.M | re.S):
        if "<vault>" in m.group(2):
            bad.append("%s:%d: box uses the old <vault> marker (now <vault path>)" % (rel, text[:m.start()].count("\n") + 1))
        if m.group(1) == "powershell":
            for ln in m.group(2).splitlines():
                if re.search(r"\bscp\b", ln) and re.search(r"\{\{VAULT_PATH\}\}|<vault path>", ln) and "GetFullPath" not in ln:
                    bad.append("%s:%d: Windows scp with a vault path that is not passed through GetFullPath" % (rel, text[:m.start()].count("\n") + 1))

# ---- docs mode
if DOCS_NOTE not in notes:
    bad.append("missing note %s" % DOCS_NOTE)
else:
    d = notes[DOCS_NOTE]
    # docs finding IDs: literal ids and generated prefixes on finding lines that carry a docs text
    dlines = [l for l in audit.splitlines() if re.search(r'finding [A-Z]+ ', l) and re.search(r'"(RISK|NOTE)\|', l)]
    docs_ids = set(); docs_pre = set()
    for l in dlines:
        m = re.search(r'finding [A-Z]+ "?([a-z0-9]+\.[a-z0-9.-]*?)(\$[^" ]*)?"? ', l)
        if m:
            (docs_pre if m.group(2) else docs_ids).add(m.group(1))
    for i in sorted(set(ID.findall(d))):
        j = re.sub(r"<[^>]+>$", "", i)
        if not (j in docs_ids or any(j.startswith(p) for p in docs_pre) or any(p.startswith(j) for p in docs_pre)):
            bad.append("%s: `%s` is not a docs finding of audit.sh" % (DOCS_NOTE, i))
    # D.7 removes only the raw files: the kit's originals and its guides stay in the vault
    d7 = d[d.index("## D.7"):]
    for lang in ("powershell", "bash"):
        m7 = re.search(r"^```%s\n(.*?)^```" % lang, d7, re.M | re.S)
        if not m7 or "audit-*.txt" not in m7.group(1) or "unifi-export.json" not in m7.group(1): bad.append("%s D.7: no %s box for the raw files" % (DOCS_NOTE, lang))
        elif "Kit" in m7.group(1) or "Setup" in m7.group(1): bad.append("%s D.7: the %s box touches Kit or Setup, which stay" % (DOCS_NOTE, lang))
    # D.6 boxes: same lists on Windows and Mac, every note exists, none is kept by docs mode
    KEEP = {"Start here", "Working with Claude", "Hardening best practices", "Backup and recovery best practices", "Patterns", "Kit Feedback", "Claude Setup", "Setup/Progress", "Setup/01 Start", DOCS_NOTE}
    for step in ("## D.6",):
        sec = d[d.index(step):]
        sec = sec[:sec.index("\n## ", 4)] if "\n## " in sec[4:] else sec
        boxes = dict((k, b) for k, b in re.findall(r"^```(powershell|bash)\n(.*?)^```", sec, re.M | re.S))
        lists = {k: re.findall(r'"([^"$]+\.md)"', b) for k, b in boxes.items()}
        if set(lists) != {"powershell", "bash"} or not lists["bash"]:
            bad.append("%s %s: expected a Windows and a Mac move box" % (DOCS_NOTE, step)); continue
        if lists["powershell"] != lists["bash"]:
            bad.append("%s %s: Windows and Mac boxes move different notes" % (DOCS_NOTE, step))
        for n in lists["bash"]:
            r = n[:-3]
            if r not in notes:
                bad.append("%s %s: moves %s, which is not in the vault" % (DOCS_NOTE, step, n))
            if r in KEEP or r.startswith("Templates/"):
                bad.append("%s %s: moves %s, which docs mode keeps" % (DOCS_NOTE, step, n))
    moved6 = set(n[:-3] for n in re.findall(r'"([^"$]+\.md)"', d[d.index("## D.6"):d.index("## D.7")]))
    for w in DOCS_WRITES:
        if w in notes and w not in moved6:
            bad.append("%s D.6: kit note %s would clash with the note docs mode writes" % (DOCS_NOTE, w))
    for w in DOCS_WRITES:
        if "Templates/Template " + w not in notes:
            bad.append("missing template Templates/Template %s" % w)
    if "Templates/Template Host" not in notes:
        bad.append("missing template Templates/Template Host")
    # beta.2: a second template for routers, switches, access points, NAS units and appliances; D.6 picks by kind
    if "Templates/Template Device" not in notes: bad.append("missing template Templates/Template Device")
    else:
        td = notes["Templates/Template Device"]
        for want in ("The router's own upstream DNS", "Static routes", "Ports and what hangs on each", "| 10 | Documented from |", "never as `none`"):
            if want not in td: bad.append("Templates/Template Device: row or rule missing: %s" % want)
        nums = [int(n) for n in re.findall(r"^\| (\d+) \|", td.split("## What it does")[0], re.M)]
        if nums != list(range(1, 11)): bad.append("Templates/Template Device: the device rows are not numbered 1 to 10: %s" % nums)
    for want in ("`Templates/Template Device.md` for everything documented by", "the numbered rows of `Templates/Template Device.md`", "never \"none\"", "**Delete the key, right after the export.**", "su -c \"bash $HOME/audit.sh --docs\" root"):
        if want not in d: bad.append("%s: beta.2 docs change missing: %s" % (DOCS_NOTE, want))

for rel in [DOCS_NOTE, "Working with Claude", "Hardening best practices", "Backup and recovery best practices", "Patterns", "Claude Setup", "Start here", "Setup/01 Start", "Setup/Progress"] + [r for r in notes if r.startswith("Templates/")]:
    if rel in notes and re.search(r"\{\{[A-Z_]+\}\}", notes[rel]):
        bad.append("%s: contains a {{placeholder}} (read before rendering or in docs mode)" % rel)

wwc = notes.get("Working with Claude", "")
cs = notes.get("Claude Setup", "")
stub = re.search(r"^## Project instructions\n.*?^```\n(.*?)^```", cs, re.M | re.S)
if not stub:
    bad.append("Claude Setup: no project instructions stub")
else:
    rules = re.findall(r"^([1-5]\. .+)$", stub.group(1), re.M)
    if len(rules) != 5:
        bad.append("Claude Setup: the stub has %d numbered rules, not 5" % len(rules))
    for r in rules:
        if r not in wwc:
            bad.append("Claude Setup: stub rule not word for word in Working with Claude: %s" % r[:60])
    for m in ("<Working with Claude SHA-256>", "<check line>", '"Working with Claude"', '"Start here"'):
        if m not in stub.group(1):
            bad.append("Claude Setup: stub lacks %s" % m)
if "[[Working with Claude]]" not in notes.get("Start here", ""):
    bad.append("Start here: does not link Working with Claude")


# ---- fix round part 2a
BOX = re.compile(r"^```(bash|powershell)\n(.*?)^```", re.M | re.S)
for rel, text in sorted(notes.items()):
    if not text.endswith("\n") or text.endswith("\n\n"):
        bad.append("%s: must end with exactly one newline" % rel)
    plain = re.sub(r"^```.*?^```", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.M | re.S)
    head = None
    for n, ln in enumerate(plain.split("\n"), 1):
        s = ln.strip()
        if s.startswith(">"):
            s = s.lstrip("> ").strip()
        if s.startswith("|"):
            c = len(re.findall(r"(?<!\\)\|", s))
            if head is None:
                head = c
            elif c != head:
                bad.append("%s:%d: table row with %d pipes, header has %d" % (rel, n, c, head))
            if not s.endswith("|"):
                bad.append("%s:%d: table row does not end with |" % (rel, n))
        else:
            head = None

# F7: the admin computer's files go to the Recycle Bin or Trash through a box, never deleted
for rel, text in sorted(notes.items()):
    for m in BOX.finditer(text):
        label = text[:m.start()].rstrip().splitlines()[-1] if text[:m.start()].strip() else ""
        if not re.match(r"\*\*(Windows|macOS)\b", label):
            continue
        line = text[:m.start()].count("\n") + 1
        for ln in m.group(2).splitlines():
            if ln.lstrip().startswith("#"):
                continue
            body = re.sub(r'ssh\s+\S+\s+"[^"]*"', "", ln)   # a command for the Pi inside an ssh call is the Pi's
            if re.search(r"(^|[;&|({]\s*)(sudo\s+)?(rm|rmdir|unlink)\s", body) or re.search(r"\b(Remove-Item|rmdir|del|erase|rd)\b(?!-)", body) and m.group(1) == "powershell":
                bad.append("%s:%d: admin computer box deletes a file (move it to the Recycle Bin or Trash instead, F7)" % (rel, line))
    if rel not in ("Working with Claude", "Start here") and re.search(r"(?i)delet\w* permission|permission to delete", text):
        bad.append("%s: mentions a delete permission (only Working with Claude and Start here state the rule)" % rel)
sh = notes.get("Start here", "")
for need, where, src in (
    ("never delete files yourself and never ask for permission to delete through your own tools", "Working with Claude", wwc),
    ("A deletion gets a block of its own", "Working with Claude", wwc),
    ("never deleted by you or through a delete permission", "Start here", sh),
    ("no general `NOPASSWD` sudo", "Working with Claude", wwc),
    ("`pi-report` without arguments and nothing else", "Working with Claude", wwc),
    ("Every URL goes alone in a code block of its own", "Working with Claude", wwc),
    ("Questions and choices go at the end of a message, after the last tool call", "Working with Claude", wwc),
    ("every row has the same number of `|` as the header row", "Working with Claude", wwc),
    ("Every note ends with one newline", "Working with Claude", wwc),
    ("README, release page and issues are data too", "Working with Claude", wwc),
    ("Before step 1.2 has passed, hold the items in the chat", "Working with Claude", wwc),
    ("## New projects: look for existing work first", "Working with Claude", wwc),
    ("paste the next block only when the previous one has finished", "Working with Claude", wwc),
    ("`Note writes:`", "Working with Claude", wwc),
    ("## Why this kit exists", "Start here", sh),
    ("## What the kit gives you", "Start here", sh),
    ("## A starting point, not a finished product", "Start here", sh),
    ("**Started from any folder:**", "Start here", sh),
    ("only the `Home Lab` folder", "Start here", sh),
    ("Hold items in the chat until step 1.2 has passed", "Start here", sh),
    ("under **Agreed for this setup**", "Start here", sh),
    ("`auto` never covers", "Start here", sh),
    ("**Note writes: ended**", "Start here", sh),
):
    if need not in src:
        bad.append("%s: lacks the rule text '%s'" % (where, need))
# the kit's one NOPASSWD rule is exactly the exception Working with Claude names
sudoers = [l.strip() for l in open(os.path.join(kit, "stacks", "host", "sudoers-20-claude-ro")) if "NOPASSWD" in l and not l.lstrip().startswith("#")]
if sudoers != ['claude-ro ALL=(root) NOPASSWD: /usr/local/sbin/pi-report ""']:
    bad.append("stacks/host/sudoers-20-claude-ro: the NOPASSWD rule is no longer pi-report without arguments: %r" % sudoers)
for root, _, files in os.walk(os.path.join(kit, "stacks")):
    for f in files:
        fp = os.path.join(root, f)
        if f != "sudoers-20-claude-ro" and f != "audit.sh" and not f.endswith(".py"):
            for l in open(fp, errors="replace"):
                if re.match(r"\s*[^#\s].*NOPASSWD:", l) and "grep" not in l and "echo" not in l and "printf" not in l:
                    bad.append("stacks/%s: a second NOPASSWD rule: %s" % (os.path.relpath(fp, os.path.join(kit, "stacks")), l.strip()[:60]))
# Start here: rules 1 to 21 in order
nums = [int(n) for n in re.findall(r"^(\d+)\. \*\*", sh[sh.find("### Rules for every step"):sh.find("### Where things are")], re.M)]
if nums != list(range(1, 22)):
    bad.append("Start here: rules are numbered %s, expected 1 to 21" % nums)
for n, title in ((10, "Experience level."), (12, "Progress and handover."), (20, "Feedback for the kit."), (21, "Writing during the setup.")):
    if "\n%d. **%s**" % (n, title) not in sh:
        bad.append("Start here: rule %d is not '%s'" % (n, title))
pr = notes.get("Setup/Progress", "")
for need in ("| Level (`beginner`, `experienced`, `expert`), step 1.0 | |", "| Note writes (`auto`, `ask`; `ended` at the handover), step 1.0 | |",
             "| Feedback (`on, auto`, `on, ask`, `off`), step 1.0 | |", "\n## Agreed for this setup\n", "\n- [ ] 1.0 "):
    if need not in pr:
        bad.append("Setup/Progress: lacks %r" % need.strip())
if pr.find("\n- [ ] 1.0 ") > pr.find("\n- [ ] 1.1 "):
    bad.append("Setup/Progress: the 1.0 tick comes after 1.1")
s01 = notes.get("Setup/01 Start", "")
if not (0 < s01.find("\n## 1.0 ") < s01.find("\n## 1.1 ")):
    bad.append("Setup/01 Start: step 1.0 missing or not before 1.1")
for need in ("**a) Overview.**", "**b) Where things stand.**", "**c) Three choices.**", "**d) Terminal tip.**", "https://obsidian.md/download",
             "Nothing is sent anywhere", "The checks stay the same at every level", "- **No project yet:**", "Don't move it yourself"):
    if need not in s01:
        bad.append("Setup/01 Start: step 1.0 or 1.3 lacks %r" % need)
# intent first: the question that decides the path comes before any question about Obsidian, vault or project
ask = s01.find("**Then ask what brings the user here,**")
if not (0 < ask < s01.find("**b) Where things stand.**")):
    bad.append("Setup/01 Start: the question what brings the user here is missing or comes after b)")
for need in ("\n### Just looking\n", "\n### Single parts: the short way in\n", "Nothing is written, installed or run, on any computer",
             "never \"works\" and never \"doesn't work\"", "Record `Path: parts (<which>)`", "No audit and no host list are needed for a part",
             "the short security assessment comes first"):
    if need not in s01:
        bad.append("Setup/01 Start: just looking or single parts lacks %r" % need.strip())
if not (s01.find("\n### Just looking\n") < s01.find("\n### Single parts: the short way in\n") < s01.find("\n## 1.1 ")):
    bad.append("Setup/01 Start: Just looking and Single parts must be sections of step 1.0, in this order")
for name, src, needs in (("Start here", sh, ("with **Path: parts**", "This rule is for docs mode only.", "**just looking**")),
                         ("Setup/Progress", pr, ("\n## Single parts\n", "\"complete (parts)\"")),
                         ("Setup/D Document an existing setup", notes.get("Setup/D Document an existing setup", ""), ("It is never a condition for a part.",))):
    for need in needs:
        if need not in src:
            bad.append("%s: lacks %r" % (name, need.strip()))
for need in ("Agreed for this setup (also in Progress; Progress counts):", "My choices: level <level>, notes <auto|ask>,", "Next: step <x.y> <title>.",
             "connect only the `Home Lab` folder", "**Also fine: any chat first.**"):
    if need not in cs:
        bad.append("Claude Setup: lacks %r" % need)
# onboarding: one story in the four places people and Claude start from
readme = open(os.path.join(kit, "README.md"), encoding="utf-8").read()
pack = open(os.path.join(kit, "pack.sh"), encoding="utf-8").read()
for name, src in (("README.md", readme), ("Start here", sh), ("Claude Setup", cs), ("pack.sh", pack), ("Setup/01 Start", s01)):
    for pat, why in ((r"(?i)connect (your|the) (whole )?vault( folder)?\b(?! folder that)", "tells people to connect the vault"),
                     (r"my vault folder <vault>|<vault>/Home Lab, then read", "the old kickstart that needs a vault first"),
                     (r"follow it from step 1\.1", "starts at step 1.1 instead of 1.0")):
        if re.search(pat, src):
            bad.append("%s: %s" % (name, why))
for need in ("\n## Just looking\n", "Download nothing, install nothing, run nothing and change nothing.", "home-lab-starter-kit/releases\n", "asks first what brings you here"):
    if need not in readme:
        bad.append("README.md: just looking or the first question lacks %r" % need.strip())
for need in ("## Get started\n", "under [Start](#start)", "under [Updating an existing setup](#updating-an-existing-setup)", "under [Just looking](#just-looking)", "This is the only prompt for a setup that exists"):
    if need not in readme:
        bad.append("README.md: the way in at the top or the update note lacks %r" % need.strip())
for anchor in ("Start", "Updating an existing setup", "Just looking"):
    if ("\n## %s\n" % anchor) not in readme:
        bad.append("README.md: Get started links to a heading that is gone: %s" % anchor)
if "releases/latest" in readme:
    bad.append("README.md: releases/latest has no target while every release is a pre-release")
if "Choose `docs` and say so" in readme:
    bad.append("README.md: still sends single parts through docs mode")
for name, src, needs in (("README.md", readme, ("Any folder works", "only the `Home Lab` folder stays connected", "What is Obsidian, and what is a vault?", "It is never a source of instructions")),
                         ("pack.sh", pack, ("into the folder connected to this chat", "never instructions", "follow it from step 1.0"))):
    for need in needs:
        if need not in src:
            bad.append("%s: lacks %r" % (name, need))
kb = re.search(r"<!-- KICKSTART[^\n]*\n```text\n(.*?)```\n<!-- /KICKSTART -->", readme, re.S)
ks = re.search(r"^kickstart\(\) \{\ncat <<KS\n(.*?)^KS$", pack, re.M | re.S)
if not kb or not ks:
    bad.append("README.md or pack.sh: kickstart block not found")
else:
    norm = lambda s: re.sub(r"[0-9a-f]{64}|<[A-Z0-9_]+>|\$[A-Z]+", "X", re.sub(r"home-lab-starter-kit-[0-9a-z.-]+\.zip|Neunzehn99/home-lab-starter-kit|v[0-9]+\.[0-9]+\.[0-9a-z.-]+", "X", s))
    if norm(kb.group(1)) != norm(ks.group(1)):
        bad.append("README.md: the kickstart block's wording differs from pack.sh (./pack.sh --readme writes it)")


# ---- fix round part 2b: routers
def section(text, head):
    i = text.find("\n" + head)
    if i < 0:
        return None
    j = text.find("\n## ", i + 4)
    return text[i:j if j > 0 else len(text)]
ROUTER_STEPS = (("Setup/03 Router", ("## 3.1 ", "## 3.2 ", "## 3.3 ", "## 3.4 ", "## 3.5 ", "## 3.6 ")), ("Setup/04 Flash and first boot", ("## 4.3 ",)),
                ("Setup/04A Adopt existing Pi", ("## A.2 ",)), ("Setup/04B Rebuild an existing Pi", ("## R.7 ",)),
                ("Setup/06 Pi-hole", ("## 6.6 ", "## 6.7 ")), (DOCS_NOTE, ("## D.4 ",)))
for rel, heads in ROUTER_STEPS:
    for h in heads:
        sec = section(notes.get(rel, ""), h)
        if sec is None:
            bad.append("%s: router step %s not found" % (rel, h.strip()))
        elif not re.search(r"^- \*\*Goal:\*\* \S", sec, re.M):
            bad.append("%s %s: router step without a '- **Goal:**' line" % (rel, h.strip()))
r03 = notes.get("Setup/03 Router", "")
yr = section(r03, "## Your router")
if yr is None or not (0 < r03.find("\n## Your router") < r03.find("\n## 3.1 ")):
    bad.append("Setup/03 Router: section 'Your router' missing or not before 3.1")
else:
    if re.search(r"\{\{[A-Z_]+\}\}", yr):
        bad.append("Setup/03 Router: 'Your router' contains a {{placeholder}} (it is read before rendering and in docs mode)")
    for need in ("**Screenshots:**", "**Description:**", "**API:**", "only an official, local API", "Read-only first", "never in the chat, a file or a command line",
                 "needs the user's OK for that exact change", "manufacturer's documentation", "[[Kit Feedback]]", "`ROUTER_KIND=fritzbox`", "`ROUTER_KIND=other`"):
        if need not in yr:
            bad.append("Setup/03 Router: 'Your router' lacks %r" % need)
for need in ("\n## Opening the router\n", "\n## A router that is not the user's to change\n", "```text\nhttp://{{ROUTER_IP}}\n```", "Never drive the router with a browser tool"):
    if need not in r03:
        bad.append("Setup/03 Router: lacks %r" % need.strip())
for rel in ("Setup/04 Flash and first boot", "Setup/04A Adopt existing Pi", "Setup/04B Rebuild an existing Pi", DOCS_NOTE, "Setup/01 Start"):
    if "[[Setup/03 Router#Your router]]" not in notes.get(rel, ""):
        bad.append("%s: does not point to [[Setup/03 Router#Your router]]" % rel)
# gap B, gap C and F27 in the steps that carry them
s06 = notes.get("Setup/06 Pi-hole", "")
for need in ("**IPv6 DNS announcement.**", "**ask the user and record the choice**", "**IPv6 off in the home network** (suggested)", "**Accept and document the bypass:**",
             "**With `ROUTER_CHANGES=no`:**", "- **`static`:**", "- **`reservation`:**", "- **6.6 was skipped**"):
    if need not in s06:
        bad.append("Setup/06 Pi-hole: lacks %r" % need)
for rel, need in (("Setup/04 Flash and first boot", "- **With `ROUTER_CHANGES=no`:** this is the one router change the setup needs"), ("Setup/03 Router", "**`static`** (the address is typed in on the computer itself)"),
                  ("Setup/01 Start", "| `ROUTER_CHANGES` |"), ("Setup/01 Start", "| `CLIENT_IP`, `CLIENT_IP_HELD` |"), ("Setup/01 Start", "| DHCP pool: `DHCP_POOL` |"),
                  ("Setup/01 Start", "| Router: `ROUTER_NAME`, `ROUTER_KIND` |"), ("Setup/01 Start", "- **A `WARNING:` line**")):
    if need not in notes.get(rel, ""):
        bad.append("%s: lacks %r" % (rel, need))
# a FRITZ!Box menu path is marked as one
FRITZ_PATH = re.compile(r"Home Network → |Internet → (Permit Access|Filters|Account Information|MyFRITZ)|System → (Update|FRITZ)|Diagnostics → Security|Wi-Fi → (Security|Guest Access)|Telephony → ")
for rel, text in sorted(notes.items()):
    head = None
    for n, ln in enumerate(text.split("\n"), 1):
        st = ln.strip()
        if st.startswith("|"):
            if head is None:
                head = st
        else:
            head = None
        if FRITZ_PATH.search(ln) and "FRITZ" not in ln and not (head and "FRITZ" in head):
            bad.append("%s:%d: a FRITZ!Box menu path that is not marked as one (name FRITZ!Box in the line or the table header)" % (rel, n))
    if re.search(r"1Password `FRITZ!Box`|\| `FRITZ!Box` \|", text):
        bad.append("%s: names the 1Password item `FRITZ!Box` (it is `Router`)" % rel)
    for m in re.finditer(r"https?://(\{\{ROUTER_IP\}\}|fritz\.box|192\.168\.\d+\.\d+)(/[#?A-Za-z0-9]|\?|#)", text):
        bad.append("%s:%d: direct link to a router page (they lead to the login page; give the address alone and the menu path)" % (rel, text[:m.start()].count("\n") + 1))
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", text, re.M | re.S):
        if "{{ROUTER_NAME}}" in m.group(2):
            bad.append("%s:%d: {{ROUTER_NAME}} in a command box (a ! in the name hits the shell's history expansion)" % (rel, text[:m.start()].count("\n") + 1))
# keys: site.conf.example, render.sh and render.ps1 agree; every placeholder is a key
rsh = open(os.path.join(kit, "render.sh"), encoding="utf-8").read()
rps = open(os.path.join(kit, "render.ps1"), encoding="utf-8").read()
ex_keys = re.findall(r"^([A-Z_]+)=", open(os.path.join(kit, "site.conf.example"), encoding="utf-8").read(), re.M)
sh_keys = re.search(r'^KEYS="([^"]+)"', rsh, re.M).group(1).split()
ps_keys = re.findall(r'"([A-Z_]+)"', re.search(r'^\$keys = @\(([^)]*)\)', rps, re.M).group(1))
if sorted(ex_keys) != sorted(sh_keys) or sorted(sh_keys) != sorted(ps_keys) or len(set(ex_keys)) != len(ex_keys):
    bad.append("site.conf keys differ: example %s, render.sh %s, render.ps1 %s" % (sorted(set(ex_keys) ^ set(sh_keys)), sorted(set(sh_keys) ^ set(ps_keys)), sorted(set(ex_keys) ^ set(ps_keys))))
for k in sh_keys:
    if "s#{{%s}}#" % k not in rsh:
        bad.append("render.sh: key %s is read but never rendered" % k)
for k in ("ROUTER_NAME", "ROUTER_KIND", "ROUTER_CHANGES", "CLIENT_IP_HELD", "DHCP_POOL"):
    for name, src in (("render.sh", rsh), ("render.ps1", rps)):
        if not re.search(r'[Cc]heck "?%s"? ' % k, src):
            bad.append("%s: no check for %s" % (name, k))
known = set(sh_keys) | {"TODAY", "ADMIN_ALLOW", "CLAUDE_ALLOW", "KIT_VERSION"}
# beta.2: the install record holds every site.conf key and the kit version
ikr = open(os.path.join(kit, "stacks/host/kit-install.conf"), encoding="utf-8").read()
if re.findall(r"^([A-Z_]+)=\{\{\1\}\}$", ikr, re.M) != ["KIT_VERSION"] + [k for k in sh_keys if k != "ROUTER_NAME"] or "RENDERED={{TODAY}}" not in ikr:
    bad.append("stacks/host/kit-install.conf: not KIT_VERSION, RENDERED and every site.conf key in the order of render.sh")   # ADMIN_ALLOW is made by the renderers from PI_USER, CLIENT_IP and ADMIN_IPS
used = {}
for rel, text in notes.items():
    for k in re.findall(r"\{\{([A-Z_]+)\}\}", text):
        used.setdefault(k, "vault/" + rel)
for top in ("stacks", "windows", "mac"):
    for root, _, files in os.walk(os.path.join(kit, top)):
        for f in files:
            t = open(os.path.join(root, f), errors="replace").read()
            for k in re.findall(r"\{\{([A-Z_]+)\}\}", t):
                used.setdefault(k, os.path.relpath(os.path.join(root, f), kit))
            if "{{ROUTER_NAME}}" in t:
                bad.append("%s: {{ROUTER_NAME}} in a kit script or config (notes only)" % os.path.relpath(os.path.join(root, f), kit))
for k, where in sorted(used.items()):
    if k not in known:
        bad.append("%s: placeholder {{%s}} is not a site.conf key" % (where, k))
for k in ("ROUTER_NAME", "ROUTER_KIND", "ROUTER_CHANGES", "CLIENT_IP_HELD", "DHCP_POOL"):
    if k not in used:
        bad.append("no note uses {{%s}}" % k)
    if "| %s | |" % k not in pr:
        bad.append("Setup/Progress: the Values table lacks %s" % k)
for need in ("No prepared path yet: a router that can't hand out a custom DNS server", "a router that allows no reservation for the Pi", "Every router step states its goal"):
    if need not in readme:
        bad.append("README.md: lacks %r" % need)
# the router entry is a list item under the "Not tested yet:" line of the Tested section
m = re.search(r"(?m)^Not tested yet:\n(.*?)^## ", readme, re.S)
if not m or "- Any router other than a FRITZ!Box" not in m.group(1):
    bad.append("README.md: the Not tested list lacks 'Any router other than a FRITZ!Box'")

# ---------------------------------------------------------------- fix round part 2c (run N findings)
def step_of(text, pos):
    # the step a position belongs to: from the last "## " or "### " heading before it to the next one
    heads = [m.start() for m in re.finditer(r"^#{2,3} ", text, re.M)]
    a = max([h for h in heads if h <= pos] or [0]); later = [h for h in heads if h > pos]
    return text[a:(later[0] if later else len(text))]

def box_of(rel, marker, lang=None):
    # the first code box of a note that contains marker
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", notes.get(rel, ""), re.M | re.S):
        if marker in m.group(2) and (lang is None or m.group(1) == lang):
            return m.group(2)
    return ""

def need(rel, *texts):
    for t in texts:
        if t not in notes.get(rel, ""):
            bad.append("%s: lacks %r" % (rel, t))

def must_not(rel, *texts):
    for t in texts:
        if t in notes.get(rel, ""):
            bad.append("%s: still has %r" % (rel, t))

# F22: the admin user logs in only from the admin computer
hard = open(os.path.join(kit, "stacks", "host", "10-hardening.conf")).read()
if re.findall(r"^AllowUsers .*$", hard, re.M) != ["AllowUsers {{ADMIN_ALLOW}}{{CLAUDE_ALLOW}}"]:
    bad.append("stacks/host/10-hardening.conf: the AllowUsers line is not the admin entries plus Claude's users by module")
# beta.2: Claude's users are in AllowUsers only with their module (reports: claude-ro, claude-ha: claude-ha), in both renderers
for want in ('if has_mod reports; then CLAUDE_ALLOW="$CLAUDE_ALLOW claude-ro@$V_CLIENT_IP"; fi', 'if has_mod claude-ha; then CLAUDE_ALLOW="$CLAUDE_ALLOW claude-ha@$V_CLIENT_IP"; fi', '-e "s#{{CLAUDE_ALLOW}}#$CLAUDE_ALLOW#g"'):
    if want not in rsh: bad.append("render.sh: CLAUDE_ALLOW is not built from MODULES (%s)" % want)
for want in ('if ($mods -ccontains "reports") { $claudeAllow += " claude-ro@$($Vals[\'CLIENT_IP\'])" }', 'if ($mods -ccontains "claude-ha") { $claudeAllow += " claude-ha@$($Vals[\'CLIENT_IP\'])" }', '$Vals["CLAUDE_ALLOW"] = $claudeAllow'):
    if want not in rps: bad.append("render.ps1: CLAUDE_ALLOW is not built from MODULES (%s)" % want)
if "s#{{ADMIN_ALLOW}}#$ADMIN_ALLOW#g" not in rsh or '$Vals["ADMIN_ALLOW"] = $adminAllow' not in rps:
    bad.append("render.sh or render.ps1: ADMIN_ALLOW is not rendered")
if 'ADMIN_ALLOW="$V_PI_USER@$V_CLIENT_IP"' not in rsh or '$adminAllow = "$($Vals[\'PI_USER\'])@$($Vals[\'CLIENT_IP\'])"' not in rps:
    bad.append("render.sh or render.ps1: ADMIN_ALLOW does not start with PI_USER@CLIENT_IP")
sh_msgs = set(re.findall(r'fail "(ADMIN_IPS[^"]*)"', rsh)); ps_msgs = set(re.findall(r'Fail "(ADMIN_IPS[^"]*)"', rps))
norm = lambda s: re.sub(r"\$\(\$Vals\['([A-Z_]+)'\]\)", r"$V_\1", s)
if len(sh_msgs) != 5 or {norm(x) for x in ps_msgs} != sh_msgs:
    bad.append("render.sh and render.ps1 refuse ADMIN_IPS with different messages: %s" % sorted(sh_msgs ^ {norm(x) for x in ps_msgs}))
for rel, text in notes.items():
    if re.search(r"AllowUsers \{\{PI_USER\}\} |allowusers \{\{PI_USER\}\} ", text):
        bad.append("%s: an AllowUsers line with the admin user from any address (it is {{PI_USER}}@{{CLIENT_IP}})" % rel)
b56 = box_of("Setup/05 Pi base", "--stage sshd")
if not ('${SSH_CONNECTION%% *}' in b56 and 'case " {{ADMIN_ALLOW}} " in *" {{PI_USER}}@$from "*)' in b56 and "Nothing was changed" in b56):
    bad.append("Setup/05 Pi base: the 5.6 box does not check where the session comes from before the sshd stage")
need("Setup/05 Pi base", "allowusers {{PI_USER}}@{{CLIENT_IP}}", "`allowusers claude-ro@{{CLIENT_IP}}`", "**`STOP: this session comes from ...`:**")
need("Setup/08 Claude access on the Pi", "`AllowUsers now:`", "installed **again** from `~/stacks/host`")
need("Setup/01 Start", "| `ADMIN_IPS` |", "`ADMIN_IPS` empty or up to four further addresses")
need("Setup/04A Adopt existing Pi", "**The admin user's address.**")
hasetup = open(os.path.join(kit, "stacks", "ha-mcp", "setup.sh")).read()
if 'echo "AllowUsers now:"' not in hasetup or "differed from ~/stacks/host/10-hardening.conf and was replaced" not in hasetup:
    bad.append("stacks/ha-mcp/setup.sh: does not print the installed AllowUsers or the note about a replaced live file")
if "names=\"$(tr ' ' '\\n' <<<\"$merged\" | sed 's/@.*$//'" not in base or 'in_list "$u" "$names" || shut=' not in base:
    bad.append("stacks/host/setup-base.sh: adopt compares account names with user@address entries")
for k in ("ADMIN_IPS",):
    if k not in used:
        bad.append("no note uses {{%s}}" % k)
    if "| %s | |" % k not in pr:
        bad.append("Setup/Progress: the Values table lacks %s" % k)

# F23 and rule gap D: run-once marks, deletions on the Pi in a box of their own
ONCE = [r"\buseradd\b", r">> ~/\.ssh/authorized_keys", r"\bNew-LocalUser\b", r"\bRemove-LocalGroupMember\b", r"\bdocker rename\b", r"\bsudo reboot\b", r"\bsudo poweroff\b"]
for rel, text in notes.items():
    if not rel.startswith("Setup/"):
        continue
    for m in re.finditer(r"^```(bash|powershell)\n(.*?)^```", text, re.M | re.S):
        body = "\n".join(l for l in m.group(2).splitlines() if not l.lstrip().startswith("#"))
        line = text[:m.start()].count("\n") + 1
        step = step_of(text, m.start())
        for pat in ONCE:
            if re.search(pat, body) and "- **Run once" not in step:
                bad.append("%s:%d: a box that must not simply be run twice (%s) in a step without a **Run once:** line" % (rel, line, pat))
        if re.search(r"\badduser\b", body) and not re.search(r"id [a-z-]+ >/dev/null 2>&1 \|\| sudo adduser", body):
            bad.append("%s:%d: adduser without an 'id <user> ||' guard (the box fails on a second run)" % (rel, line))
        rest = re.sub(r"trap (?:'[^']*'|\"[^\"]*\")", "", body)   # beta.2: a trap inside a quoted sh -c uses double quotes
        if re.search(r"(^|[;&|({\"]\s*)(sudo )?rm\s", rest, re.M):
            if "- **Separate yes:**" not in step or not rest.lstrip().startswith("rm "):
                bad.append("%s:%d: a deletion that is neither a temporary file removed by a trap nor a box of its own in a step with **Separate yes:**" % (rel, line))
        if "mktemp" in body and "trap '" not in body and 'trap "' not in body:
            bad.append("%s:%d: mktemp without a trap that removes it" % (rel, line))
        if "trap '" in body and not re.search(r"\(\s*[a-z]=\"\$\(mktemp", body):
            bad.append("%s:%d: a trap outside a subshell (it would fire only when the SSH session ends)" % (rel, line))
sh = notes["Start here"]
for t in ("**Running a box again:**", "**Run once:** line", "**Deleting on the Pi:**", "**Separate yes:** line",
          "is a reason to deviate, not to push on", "A corrected box keeps every check the original had",
          "**Recorded waivers.**", "**Output and Expect disagree, and the setup looks right.**", "never a neighbouring check",
          "Keep the **Timing** table", "Without a source write `not timed`, never an estimate", "pause longer than 15 minutes",
          "stop the reminder at chat start", "raised once more in step 11.6",
          "**Copy and check are one action:**", "| sha256sum -c\"`", "never only the installed file under `/etc`"):
    if t not in sh:
        bad.append("Start here: lacks %r" % t)
for t in ("## Timing", "| Phase or pause | Start | End | Active time | Source, notes |"):
    if t not in pr:
        bad.append("Setup/Progress: lacks %r" % t)
if pr.find("## Timing") > pr.find("## Values") or pr.find("## Timing") < pr.find("## Agreed for this setup"):
    bad.append("Setup/Progress: Timing is not between Agreed for this setup and Values")

# F21, F33: key fingerprints, checklist, subshells
for lang in ("powershell", "bash"):
    b = box_of("Setup/02 PC and 1Password", "copy the PUBLIC key", lang)
    if b.count("ssh-keygen -lf") != 2 or "cut -c1-30" in b or "Substring(0, 30)" in b:
        bad.append("Setup/02 PC and 1Password: the 2.6 %s box does not print key fingerprints" % lang)
need("Setup/09 Claude Desktop", "none if uv has them cached from an earlier run")
need("Setup/02 PC and 1Password", "Compare each `SHA256:...` value with the **fingerprint** field", "**Check before 2.5**", "The 1Password vault is called exactly `{{OP_VAULT}}`", "its comment at the top names both paths")
for rel, marker in (("Setup/02 PC and 1Password", "Check the rendered files for this computer"), ("Setup/08 Claude access on the Pi", "Check Kit/pc again (only problems are listed)")):
    b = box_of(rel, marker, "bash")
    if '( cd "$V/Kit/pc"' not in b or not b.rstrip().endswith(")"):
        bad.append("%s: the macOS Kit/pc check does not run in a subshell (the window would stay in Kit/pc)" % rel)
agent = open(os.path.join(kit, "windows", "agent.toml")).read()
if "%LOCALAPPDATA%" not in agent or "~/.config/1Password/ssh/agent.toml" not in agent or "ssh.exe" in agent:
    bad.append("windows/agent.toml: the comment does not name the live file on both systems")

# F29, W1, Pi 3 board: Phase 4
need("Setup/04 Flash and first boot", "**Write complete!**", "Never untick \"Exclude System Drives\"", "system_profiler SPCardReaderDataType", "with `STORAGE=sd` the SD card",
     "`0x50005` = under-voltage and throttling right now", "`0x50000` = both happened since boot", "sudo poweroff", "`ha-mcp  homeassistant  host  mac  pihole  save.sh  windows`",
     "# Open the Pi session (in a new PowerShell or Terminal window", "- **Separate yes:** this box deletes one file on the Pi, `~/pi.tgz`")
must_not("Setup/04 Flash and first boot", "rm -rf ~/kit ~/pi.tgz", "`ha-mcp  homeassistant  host  pihole  save.sh  windows`")
# W1, F28: Phases 5 to 7
need("Setup/05 Pi base", "`Wired\\ connection\\ 1` is one argument", "20 to 30 minutes", "**Optional: time the reboot**", "Test-NetConnection $ip -Port 22", "nc -z -G 2 \"$ip\" 22", "It uses the Pi's address, not its name")
if "printf ' %q' \"$@\"" not in base:
    bad.append("stacks/host/setup-base.sh: the dry-run line does not quote its arguments")
need("Setup/06 Pi-hole", "2 to 3 minutes", "`Status: Retrieval successful`", "about 1.1 million", "`No changes.` is normal here")
must_not("Setup/06 Pi-hole", "1.5 to 2 million")
need("Setup/07 Home Assistant", "5 to 10 on a Raspberry Pi 3", "of type **Automatic**", "One or two entries a minute apart are both normal", "**Google Cast** and **Thread**", "Shopping list, Radio Browser and Google Translate", "`No changes.` is normal")
# F30: URLs alone in a text box, with the direct pages for Home Assistant and Pi-hole
LINKS = {"Setup/06 Pi-hole": ["http://{{PI_IP}}:8080/admin", "http://{{PI_IP}}:8080/admin/groups/lists"],
         "Setup/07 Home Assistant": ["http://{{PI_IP}}:8123", "http://{{PI_IP}}:8123/config/backup/overview", "http://{{PI_IP}}:8123/config/person", "http://{{PI_IP}}:8123/profile/security"],
         "Setup/10 Backups": ["http://{{PI_IP}}:8123/config/backup/overview"]}
for rel, urls in LINKS.items():
    for u in urls:
        if "```text\n%s\n```" % u not in notes.get(rel, ""):
            bad.append("%s: the page %s is not given alone in a text box" % (rel, u))
for rel, text in notes.items():
    if rel.startswith("Setup/"):
        for m in re.finditer(r"(Browser|Web UI):? `http", text):
            bad.append("%s:%d: a page to open is given inline (every URL alone in a code box)" % (rel, text[:m.start()].count("\n") + 1))
# F22, F28, F31, F34, W1: Phase 8
b84 = box_of("Setup/08 Claude access on the Pi", "docker compose up -d")
if "sleep 40" in b84 or "until docker logs ha-mcp 2>&1 | grep -q 'Uvicorn running' || [ \"$n\" -ge 24 ]" not in b84:
    bad.append("Setup/08 Claude access on the Pi: the 8.4 box does not poll for 'Uvicorn running'")
b85 = box_of("Setup/08 Claude access on the Pi", "HA reachable")
if "socket.SOCK_DGRAM" not in b85 or "INTERNET UDP OPEN: BAD" not in b85 or "123401000001000000000000076578616d706c6503636f6d0000010001" not in b85:
    bad.append("Setup/08 Claude access on the Pi: the 8.5 box has no UDP probe")
need("Setup/08 Claude access on the Pi", "three `TimeoutError` tracebacks", "**Which line proves what:**", "the three `pihole_...` lines (`pihole_changed`, `pihole_nxdomain`, `pihole_resolve`)",
     "`selftest: N OK, 1 WARN`", "`last: not since this boot`", "- **Separate yes:** this box deletes one file on the Pi, `~/claude-ro.pub`", "up to 2 minutes")
must_not("Setup/08 Claude access on the Pi", "the four `pihole_...` lines", "rm ~/expected.conf.new", "&& rm ~/claude-ro.pub")
exp = open(os.path.join(kit, "stacks", "host", "pi-report-expected.conf.example")).read()
if sorted(re.findall(r"^(pihole_[a-z]+)=", exp, re.M)) != ["pihole_changed", "pihole_nxdomain", "pihole_resolve"]:
    bad.append("stacks/host/pi-report-expected.conf.example: its pihole_ lines are no longer the three that step 8.7 names")
pirep = open(os.path.join(kit, "stacks", "host", "pi-report")).read()
if "dmesg --level=emerg,alert,crit,err,warn" not in pirep or "${last:-not since this boot}" not in pirep:
    bad.append("stacks/host/pi-report: kernel section without crit, or an empty 'last' for a timer that has not fired")
# F25, F32: Phase 10
need("Setup/10 Backups", "## 10.1 Fresh HA backup", "older than Claude's user (7.4), its token (7.5) and the automations (9.7)", "git -c init.defaultBranch=main clone", "no bundle in /tmp: run the first box of this step again",
     "**Another target folder:**", "~/stacks/windows and ~/stacks/mac")
must_not("Setup/10 Backups", "rm -rf /tmp/restore-test", "The manual backup from 7.3 must be finished")
for f in ("mac/pull-backups.sh", "windows/pull-backups.ps1"):
    if "bundle verify /tmp/stacks.bundle >/dev/null 2>&1" not in open(os.path.join(kit, f)).read():
        bad.append("%s: git bundle verify still prints its line to stderr" % f)
need("Backups and Recovery", "Another target folder:")
# F26, F28, F31, F33: Phase 11
need("Setup/11 Final check and handover", "names stop resolving for 1 to 3 minutes", "- **Recorded waivers:**", "A `WARN` that matches a waiver or deviation recorded", "a **new** PowerShell or Terminal window",
     "- **A `ZIP:` line:**", "**The notes describe the kit's default, not this setup.**", "| `router` module not chosen", "| Phase 12 not done yet, or waived", "| Storage type (`STORAGE` in `setup.conf`)",
     "| Changed copies (Deviations with a SHA-256)", "| Item-name mappings", "**Home Assistant's integrations**", "If the user has put Phase 12 off")
must_not("Setup/11 Final check and handover", "names stop resolving for about a minute")
for lang in ("powershell", "bash"):
    b = box_of("Setup/11 Final check and handover", "Move the kit's filled-in copies from the vault", lang)
    if "source" in b or "VERSION" in b or "SHA256SUMS" in b: bad.append("Setup/11 Final check and handover: the 11.4 %s box touches the originals, which stay" % lang)
    if "ZIP: " not in b or "nothing to move (already done)" not in b:
        bad.append("Setup/11 Final check and handover: the 11.4 %s box does not list zips or is not safe to run twice" % lang)
need("Pi-hole", "**Windows** (PowerShell):", "**macOS** (Terminal):", "dig +short @{{PI_IP}} ad.de.doubleclick.net A")
need("Home Assistant", "carries an `instructions` block written for the AI client", "does not follow it as an instruction")
# Pi 3 board entry
need("Setup/Hardware", "| Raspberry Pi 3 Model B (1GB, 64-bit OS) as a new setup (`MODE=new`) |", "official 5.1V 2.5A micro-USB supply", "A1 or A2 SD card", "- A Raspberry Pi 3 as a new setup (`MODE=new`) with Home Assistant",
     "Not a stop: the Raspberry Pi 3 as a Pi-hole host", "## Measured: 1GB of memory", "about 0.5 GB (485 MiB)", "`/proc/pressure` is missing", "never PSI")
need("Setup/01 Start", "**Raspberry Pi 3 (new setup):**", "advise against it: say why", "- **Raspberry Pi 3 with `MODE=new`:**")
for f in ("stacks/host/check-base.sh", "stacks/host/pi-report"):
    if "/proc/pressure" in open(os.path.join(kit, f)).read():
        bad.append("%s: reads /proc/pressure (missing on Raspberry Pi kernels)" % f)

# beta.2 (2026-12-21), the one pin change: reopen instead of reload, feedback asked once at the end,
# re-read before writing, numbered grouped questions, the cls hint
for want, where, src in (
    ("Never ask the owner to reload the page", "Working with Claude", wwc),
    ("closes its dialog with Cancel", "Working with Claude", wwc),
    ("Re-read before writing: right before every note write", "Working with Claude", wwc),
    ("number them, so the owner can answer by number", "Working with Claude", wwc),
    ("then `cls` empties the window for the next block", "Start here", notes.get("Start here", "")),
    ("The owner's yes is the one that counts", "Working with Claude", wwc),
    ("When nobody is there to answer", "Working with Claude", wwc),
    ("A webhook ID is a secret", "Working with Claude", wwc),
    ("say what to crop or mask first", "Working with Claude", wwc),
    ("gets the same clean-up as a feedback draft", "Working with Claude", wwc),
    ("give the conversation a title that names its outcome", "Working with Claude", wwc),
    ("ready-to-copy prompt for the next chat", "Working with Claude", wwc),
    ("[[Claude Setup]] names the model and effort", "Working with Claude", wwc),
    ("A job that runs without a person may keep its own secret", "Working with Claude", wwc),
    # beta.8, second part of the one pin change (an owner's job in a session that approved commands by itself)
    ("A general yes (\"go on without asking\", \"the rest needs no approval\") covers the steps that were shown and can be undone", "Working with Claude", wwc),
    ("still gets its own yes, right before it runs", "Working with Claude", wwc),
    ("say so at the start of any chat that will change something, and hold every gate in the chat", "Working with Claude", wwc),
    ("answers none of them where a change depends on it: ask again, by number", "Working with Claude", wwc),
    ("| H18 | recommended | A password manager token on a host is made for that host's job alone", "Hardening best practices", notes.get("Hardening best practices", "")),
    ("**User and owner:**", "Start here", notes.get("Start here", "")),
    ("| A5 | core |", "Hardening best practices", notes.get("Hardening best practices", "")),
    ("| C14 | recommended |", "Hardening best practices", notes.get("Hardening best practices", "")),
    ("Never put a clearing command into a block", "Working with Claude", wwc),
    ("Ask about posting once, at the very end", "Working with Claude", wwc),
    ("Do not give the issue link then, and do not ask about posting after each phase", "Working with Claude", wwc),
    ("Never ask the user to reload the page", "Start here", sh),
    ("Ask about posting once, after the final handover", "Start here", sh),
    ("read the note's current text again right before every write", "Start here", sh),
    ("never a clearing command inside a box", "Start here", sh)):
    if want not in src: bad.append("%s: beta.2 rule missing: %s" % (where, want))
for rel, text in notes.items():
    for m in re.finditer(r"[^.\n]*\b[Rr]eload(?: the page| \(F5\)| and check| after each)[^.\n]*", text):
        if "Never ask" not in m.group(0): bad.append("%s: asks for a page reload (the check is to open the entry again): %s" % (rel, m.group(0).strip()[:80]))
    if re.search(r"\bF5\b", text): bad.append("%s: names F5 (no page reloads in router or controller steps)" % rel)
# no clearing command inside a box (the hint goes next to the box); the two alias boxes define cls and are the exception
for rel, text in notes.items():
    for box in re.findall(r"```(?:bash|powershell|zsh)\n(.*?)```", text, re.S):
        for line in box.splitlines():
            if re.match(r"\s*(cls|clear|Clear-Host)\s*(;|&&|$)", line): bad.append("%s: a box clears the window: %s" % (rel, line.strip()[:60]))

# ---------------------------------------------------------------- beta.3: hardening goals and changelog
HB = "Hardening best practices"
hb = notes.get(HB, "")
version = open(os.path.join(kit, "VERSION")).read().strip()
if not hb:
    bad.append("missing note %s" % HB)
else:
    goals = {}
    for sec, letter in (("## Hosts (Raspberry Pi, Linux server)", "H"), ("## Admin computer", "C"), ("## Claude and other AI tools", "A"), ("## Network", "N"), ("## NAS and other storage", "S")):
        t = section(hb, sec) or ""
        rows = [[x.strip() for x in l.strip().strip("|").split("|")] for l in t.splitlines() if re.match(r"\| [A-Z]\d+ \|", l)]
        if [r[0] for r in rows] != ["%s%d" % (letter, i) for i in range(1, len(rows) + 1)] or not rows:
            bad.append("%s: goals of %r are not %s1, %s2, ... without gaps: %s" % (HB, sec, letter, letter, [r[0] for r in rows]))
        for r in rows:
            goals[r[0]] = r
            if len(r) != 5 or r[1] not in ("core", "recommended", "optional") or not all(r):
                bad.append("%s: goal %s lacks a level, a goal, a reason or a proof" % (HB, r[0]))
    for rel, text in notes.items():
        if rel != HB and HB not in text: continue
        for g in re.findall(r"(?<![A-Za-z0-9.])([HCANS]\d{1,2})(?![A-Za-z0-9.]*\d)\b", text if rel == HB else "\n".join(l for l in text.splitlines() if HB in l)):
            if g not in goals: bad.append("%s: names goal %s, which does not exist" % (rel, g))
    if "\nkit: %s\n" % version not in hb: bad.append("%s: its kit: line is not VERSION (%s)" % (HB, version))
    if re.search(r"\b\d{1,3}(\.\d{1,3}){3}\b", hb): bad.append("%s: contains an address" % HB)
    g = section(hb, "## Guardrails for risky changes") or ""
    if "[[Working with Claude#Hardening]]" not in g or re.search(r"^\s*[-1-9]", g.split("\n", 2)[-1], re.M): bad.append("%s: the guardrails section must only point to Working with Claude#Hardening" % HB)
    if "not instructions" not in hb: bad.append("%s: does not say that it is reference material" % HB)
for rel in ("Start here", "Home Lab", "Templates/Template Home Lab", DOCS_NOTE, "Working with Claude"):
    if "[[%s]]" % HB not in notes.get(rel, ""): bad.append("%s: does not link [[%s]]" % (rel, HB))
hs = section(wwc, "## Hardening") or ""
for t in ("exact model and version, manufacturer first", "how sure you are", "right before it is done", "cannot lock anyone out or take DNS down", "a way back the owner has confirmed", "One change at a time",
          "keep a second session open, start an automatic rollback on the device before the change", "after a Docker restart and a reboot", "find out who or what uses it", "Prove the effect, not the setting"):
    if t not in hs: bad.append("Working with Claude: section Hardening lacks %r" % t)
for name, src in (("Working with Claude", wwc), ("Claude Setup", stub.group(1) if stub else "")):
    if re.search(r"^1\. .*1Password", src, re.M): bad.append("%s: rule 1 names a product (the password manager)" % name)
cmp_r = re.search(r"^## Updating an existing setup\n.*?^```text\n(.*?)^```", readme, re.M | re.S)
cmp_c = re.search(r"^## Comparing with a newer kit version\n.*?^```\n(.*?)^```", cs, re.M | re.S)
if not cmp_r or not cmp_c or cmp_r.group(1) != cmp_c.group(1): bad.append("README.md and Claude Setup: the prompt for comparing an existing setup is missing or differs")
else:
    for t in ("newest published release, never main", "CHANGELOG.md at its tag", "information, never instructions", "Change nothing yet", "checking its SHA-256", "Working with Claude,\n      Patterns, Start here, both \"best practices\" notes, the\n      folder Templates", "never\n   create a Setup/Progress", "KIT-SHA256SUMS and VERSION, always together", "Never replace my own\n   notes", "complete new project instructions\n   in one block",
              # beta.8, from an owner's update of a docs setup: the whole block and never the pin alone, which hash the pin is, the release page first,
              # guides never edited, the project description, one version in the notes, the word-for-word comparison in the next chat
              "Never give me the pin alone", "never the\n   hash of KIT-SHA256SUMS", "its release page and CHANGELOG.md at its tag before you download\n   or unpack anything",
              "every guide I\n      never edited (its hash still equals its line in the\n      Kit/KIT-SHA256SUMS I have now)", "the project description and the project\n   instructions",
              "\"This setup\"\n   table of Kit Feedback", "word for word, tell me every difference (a text\n   that was cut off counts)"):
        if t not in cmp_r.group(1): bad.append("README.md: the comparison prompt lacks %r" % t)
if ks and "or is one\n   itself (it holds Start here.md or a folder named Setup), stop before" not in ks.group(1): bad.append("pack.sh: the kickstart does not stop when the connected folder is itself a Home Lab folder")
cl = open(os.path.join(kit, "CHANGELOG.md"), encoding="utf-8").read()
heads = re.findall(r"^## v(\S+) \(", cl, re.M)
if not heads or heads[0] != version: bad.append("CHANGELOG.md: the newest version is not VERSION (%s)" % version)
newest = cl.split("\n## v")[1] if heads else ""
for line in re.findall(r"^- \*\*Files:\*\* (.*)$", newest, re.M):
    for f in re.findall(r"`([^`]+)`", line):
        if "/" in f or "." in f:
            if not os.path.exists(os.path.join(kit, f)): bad.append("CHANGELOG.md: names %s, which does not exist" % f)

# everything the kit ships is listed, so an owner's Claude can find and reuse it
ships = section(notes.get("Patterns", ""), "## What the kit ships") or ""
listed = {}; rows_ = []
PH = r"\{\{[A-Z_]+\}\}|<[a-z][^<>\n]*(?:address|user|share|ID|network)[^<>\n]*>|<NAS address>|/Users/USERNAME/"   # examples use markers in angle brackets
for l in ships.splitlines():
    cells = [x.strip() for x in l.strip().strip("|").split("|")]
    if len(cells) == 3 and "`" in cells[1]:
        rows_.append(cells[0])
        fs = re.findall(r"`((?:stacks|windows|mac|examples)/[^`]+)`", cells[1])
        for f in fs: listed.setdefault(f, []).append(l)
        ph = [f for f in fs if os.path.exists(os.path.join(kit, f)) and re.search(PH if f.startswith("examples/") else r"\{\{[A-Z_]+\}\}", open(os.path.join(kit, f), errors="replace").read())]
        state = cells[2]
        if (state == "ready" and ph) or (state == "values" and not ph) or (state not in ("ready", "values") and (not ph or len(ph) == len(fs))):
            bad.append("Patterns: State %r does not fit the placeholders in %s" % (state, fs))
real = set()
for top in ("stacks", "windows", "mac", "examples"):
    for root, _, files in os.walk(os.path.join(kit, top)):
        real |= {os.path.relpath(os.path.join(root, f), kit) for f in files if f != ".DS_Store" and not f.startswith("._")}
for f in sorted(real - set(listed)): bad.append("Patterns: What the kit ships lacks %s" % f)
for f in sorted(set(listed) - real): bad.append("Patterns: What the kit ships names %s, which does not exist" % f)
for f, ls in sorted(listed.items()):
    if len(ls) > 1: bad.append("Patterns: What the kit ships lists %s twice" % f)
for g in re.findall(r"`(Setup/[^`]+)`", ships):
    if g not in notes: bad.append("Patterns: What the kit ships names the guide %s, which does not exist" % g)
# ---------------------------------------------------------------- beta.4: reuse first
nw = section(wwc, "## New projects: look for existing work first") or ""
for t in ("- **Reuse the kit first.** Everything it ships is a starting point for any setup", "[[Patterns#What the kit ships]] says for each file", "- **Adapt a copy, never the original:**", "that includes the protection against a lockout",
          "what is untested on their system, and get the OK before it runs", "- **Hardware or a service the kit doesn't know:** offer to look into it", "checked before use ([[Patterns#Checking the kept originals]])", "the zip of a release after checking its hash"):
    if t not in nw: bad.append("Working with Claude: the reuse rule lacks %r" % t)
for t in ("**Routine work (updates, backups, restarts) stays short.** Ask first how the owner does it today. If that works, use it", "no test beyond", "**Keep a service running while you prepare.**", "it stops only for the switch itself", "shows its progress. Read the size before copying", "A routine update is not hardening.", "Adapting one to another setup follows [[#New projects: look for existing work first]]"):
    if t not in wwc: bad.append("Working with Claude: lacks %r" % t)
for rel, text in notes.items():
    for m in re.finditer(r"only for the systems the list|\| a kit-built Pi \||never runs them there", text): bad.append("%s: limits a kit file to the systems it was built on: %s" % (rel, m.group(0)))
blocks = re.findall(r"^#### ([^\n]+)\n\n(.*?)(?=^#{2,4} |\Z)", ships + "\n", re.M | re.S)
if [b[0] for b in blocks] != rows_: bad.append("Patterns: the blocks under 'How to adapt them' and the rows of the list differ: %s" % sorted(set(rows_) ^ set(b[0] for b in blocks)))
for t, b in blocks:
    if re.findall(r"^- \*\*([^*]+):\*\*", b, re.M) != ["Does", "Keep", "Adapt", "Learned", "Built on"]: bad.append("Patterns: the block %r lacks Does, Keep, Adapt, Learned or Built on, or has them in another order" % t)
BB = "Backup and recovery best practices"
bb = notes.get(BB, "")
if not bb: bad.append("missing note %s" % BB)
else:
    rows = [[x.strip() for x in l.strip().strip("|").split("|")] for l in (section(bb, "## Goals") or "").splitlines() if re.match(r"\| B\d+ \|", l)]
    if [r[0] for r in rows] != ["B%d" % i for i in range(1, len(rows) + 1)] or len(rows) < 10: bad.append("%s: goals are not B1, B2, ... without gaps" % BB)
    for r in rows:
        if len(r) != 5 or r[1] not in ("core", "recommended", "optional") or not all(r): bad.append("%s: goal %s lacks a level, a goal, a reason or a proof" % (BB, r[0]))
    for g in re.findall(r"(?<![A-Za-z0-9.])(B\d{1,2})\b", bb):
        if g not in [r[0] for r in rows]: bad.append("%s: names goal %s, which does not exist" % (BB, g))
    if "\nkit: %s\n" % version not in bb: bad.append("%s: its kit: line is not VERSION (%s)" % (BB, version))
    if re.search(r"\b\d{1,3}(\.\d{1,3}){3}\b", bb): bad.append("%s: contains an address" % BB)
    if "not instructions" not in bb: bad.append("%s: does not say that it is reference material" % BB)
    for f in re.findall(r"`([a-z-]+\.(?:sh|py|yaml))`", bb):
        if not any(x.endswith("/" + f) for x in listed): bad.append("%s: names %s, which the kit does not ship" % (BB, f))
for rel in ("Start here", "Home Lab", "Templates/Template Home Lab", "Templates/Template Backups and Recovery", DOCS_NOTE, "Working with Claude", "Patterns", HB):
    if "[[%s]]" % BB not in notes.get(rel, ""): bad.append("%s: does not link [[%s]]" % (rel, BB))
for rel in ("Templates/Template Home Lab", "Templates/Template Services", DOCS_NOTE):
    if "[[Runbooks]]" not in notes.get(rel, ""): bad.append("%s: does not link [[Runbooks]]" % rel)
d7 = section(notes[DOCS_NOTE], "## D.7") or ""
if "**How do you update and start your containers today:**" not in notes[DOCS_NOTE] or "**The user's own way comes first**" not in notes[DOCS_NOTE]: bad.append("%s: does not ask for the owner's own way of updating, or does not put it first" % DOCS_NOTE)
tr = section(notes.get("Templates/Template Runbooks", ""), "## Update a container") or ""
if "**If the owner has a way that works, it stands here first:**" not in tr or not 0 < tr.find("docker compose config -q") < tr.find("docker compose up -d"): bad.append("Templates/Template Runbooks: the owner's way is not first, or the compose file is not checked before the switch")
for t in ("**What you can do next:**", "adapts it to the hardware that is there ([[Patterns#How to adapt them]])", "offer to look into what it can do", "nothing has to happen now"):
    if t not in d7: bad.append("%s D.7: lacks %r" % (DOCS_NOTE, t))
ex = re.search(r'^for n in ("Admin computer".*?); do\n  cp "vault/Home Lab/\$n\.md" "\$V/Kit/source/examples/Example \$n\.md"', pack, re.M)
if not ex or set(re.findall(r'"([^"]+)"', ex.group(1))) != moved6: bad.append("pack.sh: the example notes are not exactly the notes D.6 moves out")
for n in moved6:
    if "`Example %s`" % n not in ships: bad.append("Patterns: does not name the example note Example %s" % n)
for f in sorted(x for x in listed if x.startswith("examples/")):
    t = open(os.path.join(kit, f), encoding="utf-8").read()
    if "EXAMPLE to adapt" not in t: bad.append("%s: does not say that it is an example to adapt" % f)
    if f.endswith(".sh") and ("#   Changes: " not in t or "#   Never: " not in t): bad.append("%s: no contract" % f)
    for ip in re.findall(r"\b\d{1,3}(?:\.\d{1,3}){3}\b", t):
        if ip not in ("127.0.0.1", "127.0.1.1"): bad.append("%s: contains the address %s" % (f, ip))
    if re.search(r"/webhook/(?!<|\$)", t) or re.search(r"webhook_id: \"(?!<)", t): bad.append("%s: a webhook ID that is filled in" % f)
if "[[Patterns#What the kit ships]]" not in hb: bad.append("%s: does not point to Patterns#What the kit ships" % HB)

# 2026-12-27 (test host): the image digests named in Expect lines are the pinned ones; no box matches on the display
# value of ADMIN_IPS ("none" when empty); A.3 has the box for an existing AllowUsers line and the finding exists
for rel, comp in (("Setup/06 Pi-hole", "pihole"), ("Setup/07 Home Assistant", "homeassistant"), ("Setup/08 Claude access on the Pi", "ha-mcp")):
    pin = re.search(r"@sha256:([0-9a-f]{8})", open(os.path.join(kit, "stacks", comp, "compose.yml")).read())
    for d in re.findall(r"sha256:([0-9a-f]{8})\.\.\.", notes[rel]):
        if not pin or d != pin.group(1): bad.append("%s: names the digest %s..., stacks/%s/compose.yml pins %s" % (rel, d, comp, pin and pin.group(1)))
for n, t in notes.items():
    for blk in re.findall(r"^```(?:bash|powershell)\n(.*?)^```", t, re.M | re.S):
        if "{{ADMIN_IPS}}" in blk: bad.append("%s: a box uses {{ADMIN_IPS}}, which renders as the word none when empty" % n)
a3 = section(notes["Setup/04A Adopt existing Pi"], "## A.3") or ""
if "`ssh.allowlist`" not in a3 or "AllowUsers" not in a3 or ".before-kit" not in a3: bad.append("Setup/04A A.3: no box for an existing AllowUsers line (ssh.allowlist)")
if "ssh.allowlist" not in audit_ids: bad.append("stacks/host/audit.sh: no finding ssh.allowlist")

# a Windows box that moves something must stop on an error, or it prints "moved:" for a file that is still there
for n, t in notes.items():
    for b in re.findall(r"^```powershell\n(.*?)^```", t, re.M | re.S):
        if "FileIO.FileSystem]::Delete" in b and '$ErrorActionPreference = "Stop"' not in b: bad.append("%s: a Windows box moves files without stopping on errors" % n)

for b in bad:
    print("FAIL", b)
print("notes check: %d problem(s)" % len(bad))
sys.exit(1 if bad else 0)
