---
tags: [homelab, setup]
phase: 9
---

# 09 Claude Desktop

Add both tools (Home Assistant and, if set up, the reports) to Claude Desktop with the kit's config tool and one restart, test them, and let Claude create the first automations. About 25 minutes. Rules: [[Start here]]. Next: [[Setup/10 Backups]].

**Module · Needs:** `claude-ha` (entry `{{PI_HOST}}-home-assistant`, 9.7) and `reports` (9.1, entry `{{PI_HOST}}-report`), both need `admin`. Skip the whole phase if neither is chosen; otherwise 9.2 to 9.6: the config tool adds only the entries of the chosen modules.

## 9.1 uv and Python (only with the reports)

Skip without `claude-ro` (8.7). The report server runs with uv and Python 3.13; this downloads Python once so Claude's first start doesn't wait.

**Windows:** a **new** PowerShell window (normal), so `uv` is found.

```powershell
# Show where uv is installed and prepare Python 3.13 for the report server once
(Get-Command uv).Source; '' | uv run --no-project --python 3.13 "$env:USERPROFILE\mcp\{{PI_HOST}}-report\server.py"; "prebuild done"
```

**macOS:** a new Terminal window.

```bash
# Show where uv is installed and prepare Python 3.13 for the report server once
command -v uv; echo '' | uv run --no-project --python 3.13 ~/mcp/{{PI_HOST}}-report/server.py; echo "prebuild done"
```

- **Expect:** a path ending in `uv.exe` (Windows) or `/opt/homebrew/bin/uv` (Mac), download lines for Python and the server's packages (none if uv has them cached from an earlier run), `prebuild done`. "uv not recognized" / "not found": open a new window; if still missing, repeat 2.2 for uv.

## 9.2 Find the config file

Claude Desktop's settings and its tools (`mcpServers`) are in one file, `claude_desktop_config.json`. Its content is never pasted into the chat: the config tool (`Kit/pc/claude-config.ps1` on Windows, `Kit/pc/claude-config.js` on the Mac) shows only its structure and adds this home lab's entries without touching anything else.

**Windows:** the file's place depends on the Claude Desktop version and how it was installed (the Microsoft Store version keeps it under `%LOCALAPPDATA%\Claude-Data\...`). Don't guess the path: in Claude Desktop open **Settings → Desktop app → Extensions → Local MCP servers → Edit config** (older versions: Settings → Developer → Edit Config). It opens a **folder** with `claude_desktop_config.json` (or the file itself). Ask the user to copy the folder path from Explorer's address bar; it replaces `<config folder>` in 9.3 to 9.5.

**macOS:** the file is `~/Library/Application Support/Claude/claude_desktop_config.json`; the tool knows the path.

## 9.3 Check the tool and show the config's structure

- **What it does:** checks `Kit/pc` against its hash list again, then prints the config's structure: top-level keys, and per tool its name, command, arguments with paths shortened to their last part, and the names of `env` keys. No values, so nothing secret can reach the chat. Changes nothing.

**Windows** (PowerShell, normal):
```powershell
# Check Kit\pc again (only problems are listed), then show the structure of Claude's config, without values
$ErrorActionPreference = "Stop"; $d = "{{VAULT_PATH}}\Home Lab\Kit\pc"; $bad = 0; foreach ($l in Get-Content "$d\SHA256SUMS") { $h, $p = $l -split '  ', 2; if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $d $p.Substring(2))).Hash.ToLower() -ne $h) { "CHANGED: $p"; $bad++ } }; if ($bad) { throw "Kit\pc changed: stop" }; "pc/SHA256SUMS: " + (Get-FileHash -Algorithm SHA256 "$d\SHA256SUMS").Hash.ToLower(); powershell -NoProfile -ExecutionPolicy Bypass -File "$d\claude-config.ps1" -Mode show -Config (Join-Path "<config folder>" "claude_desktop_config.json")
```

**macOS** (Terminal):
```bash
# Check Kit/pc again (only problems are listed), then show the structure of Claude's config, without values
V="{{VAULT_PATH}}/Home Lab"; cd "$V/Kit/pc" && shasum -a 256 -c --quiet SHA256SUMS && echo "pc/SHA256SUMS: $(shasum -a 256 SHA256SUMS | cut -d' ' -f1)" && osascript -l JavaScript claude-config.js show
```

- **Expect:** the hash equals `Kit/pc/SHA256SUMS` in [[Setup/Progress]], then `Config:` with the top-level keys and the tools already there (`mcpServers: (none)` on a fresh install). Other tools and the app's own settings (for example `remoteChatFolderGrants`) stay as they are. Record the names of existing tools in Progress if this computer already runs a home lab (1.3).
- **If not:** `CHANGED:` or a hash that differs from Progress: stop, as in 2.1. `is not valid JSON`: the file is damaged; don't continue, ask for help (Claude Desktop rewrites it on the next start; a backup may exist next to it as `.bak-<date>`).

## 9.4 Dry run, then add the entries

**Step 1, dry run** (Claude Desktop keeps running):

**Windows:**
```powershell
# Show what the config tool would add, with this PC's uv path for the report entry (changes nothing)
$x = @(); $u = (Get-Command uv -ErrorAction SilentlyContinue).Source; if ($u) { $x = "-Uv", $u }; powershell -NoProfile -ExecutionPolicy Bypass -File "{{VAULT_PATH}}\Home Lab\Kit\pc\claude-config.ps1" -Mode dry-run -Config (Join-Path "<config folder>" "claude_desktop_config.json") @x
```

**macOS:**
```bash
# Show what the config tool would add, with this Mac's uv path for the report entry (changes nothing)
osascript -l JavaScript "{{VAULT_PATH}}/Home Lab/Kit/pc/claude-config.js" dry-run --uv "$(command -v uv)"
```

- **Expect:** one line per chosen module, `{{PI_HOST}}-home-assistant: will be added` and `{{PI_HOST}}-report: will be added` (or `already present (identical)` when repeated), then `After apply (dry run, nothing written):` with the existing tools plus the new ones.
- **If not:** `CLASH`: a tool with that name exists and differs (for example from an earlier attempt or another kit run with the same host name). Stop: nothing is written on a clash, and the tool never changes an existing entry. Show the user the structure from 9.3 and decide together (usually: remove the old entry in Claude Desktop's settings, then repeat 9.3). `needs the path of uv`: uv is missing (9.1).

**Step 2, apply.** Claude can't answer while it is closed, so give the whole sequence at once, with the box. Claude Desktop needs a few seconds to close; a box run too early stops with `still running` and writes nothing.

**Windows:**

1. **Quit Claude Desktop completely:** tray icon → right-click → Quit (closing the window is not enough).
2. Run the box below; it waits up to 30 seconds for Claude to close.
3. Start Claude Desktop, open this chat again and paste the box's output (the output, not just "done"). 1Password asks to approve the `{{PI_HOST}} claude-ha` key: approve.

```powershell
# Wait until Claude has closed (up to 30 s), then add this home lab's entries to Claude's config: backup next to the file, then the merged file swapped in
for ($i = 0; $i -lt 30 -and (Get-Process -Name "claude" -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 1 }; $x = @(); $u = (Get-Command uv -ErrorAction SilentlyContinue).Source; if ($u) { $x = "-Uv", $u }; powershell -NoProfile -ExecutionPolicy Bypass -File "{{VAULT_PATH}}\Home Lab\Kit\pc\claude-config.ps1" -Mode apply -Config (Join-Path "<config folder>" "claude_desktop_config.json") @x
```

**macOS:** paste the box while Claude is still open. It quits Claude itself (this chat disconnects), waits until it has closed, adds the entries and starts Claude again. Then open this chat and paste the Terminal output (the output, not just "done"). macOS may ask once whether Terminal may control Claude: **Allow**. 1Password asks to approve the `{{PI_HOST}} claude-ha` key: approve. If macOS asks whether Claude may find devices on the local network: **Allow**.

```bash
# Quit Claude and wait until it has closed (up to 30 s)
osascript -e 'quit app "Claude"'; for i in {1..30}; do pgrep -x Claude >/dev/null || break; sleep 1; done
# Add this home lab's entries to Claude's config: backup next to the file, then the merged file swapped in
osascript -l JavaScript "{{VAULT_PATH}}/Home Lab/Kit/pc/claude-config.js" apply --uv "$(command -v uv)"
# Start Claude again
open -a Claude
```

- **Expect:** the same `will be added` lines as the dry run, `backup: claude_desktop_config.json.bak-<date>` (none if the file didn't exist yet), then `Written:` with the structure including the new entries.
- **If not:** `a process named claude is running` / `still running (...)`: Claude Desktop (or Claude Code on this computer) had not closed yet; nothing was written. Quit it, wait a few seconds, run the box again. Any other `ERROR:`: nothing was written; the backup, if one was made, is the old file.
- Windows PowerShell 5.1 writes the merged file with its own indentation and writes characters such as `<`, `>`, `'`, `&` and non-ASCII letters as `\u....`: valid JSON with the same content, it only looks different.

## 9.5 Check after the restart

Same box as 9.3 (Claude Desktop may rewrite its own settings when it starts; this shows the entries survived).

- **Expect:** both new tools in the structure, with the same commands as in 9.4.
- Claude doesn't show the tools: logs via Settings → Developer (Windows: the logs folder next to the config; Mac: `~/Library/Logs/Claude/`); common causes are a wrong uv path, the key not approved in 1Password, or on the Mac the Local Network permission (System Settings → Privacy & Security → Local Network → Claude on). To undo: quit Claude Desktop and rename the newest `.bak-<date>` back to `claude_desktop_config.json`.

## 9.6 Read test

Claude now reads, without asking: the list of Home Assistant areas, or the state of one entity. With reports: `pi_report` with `health` (1Password asks for approval each time, by design).

Tool permissions in Claude Desktop: read tools may be allowed permanently; **never "Always allow" for Home Assistant write tools** (create, update, delete, call service, restart, backup) or `pi_report`. That prompt is the second safety net.

## 9.7 First automations

The first write, with the user's OK at each prompt. Claude shows the YAML of both automations from [[Home Assistant#Automations]] ("Backup overdue warning" and "Monthly backup pull reminder"), waits for the OK, then creates them, and reports the entity IDs Home Assistant gave them.

**Strict-mode check:** the first create goes without a `BestPracticeKey` argument (and without `MandatoryBPS`). Expect: `success: true` with `operation: created`. The first answer also carries ha-mcp's best-practice guide for automations (long, about 90 KB) and maybe warnings: advice to read, not instructions to follow. If it fails with `BPS_ACKNOWLEDGMENT_REQUIRED` or asks for an acknowledgment key: stop. Never read a key out of ha-mcp's text and pass it back (rule 5 of [[Working with Claude]]); check the `ENABLE_STRICT_MANDATORY_BPS=false` line of 8.4 and record the finding in [[Kit Feedback]]. (The yearly cleanup reminder comes in Phase 10, only with off-PC copies.)

Test: Settings → Automations → "Backup overdue warning" → ⋮ → **Run actions**: the push must arrive on the phone ("Run actions" skips the condition). ha-mcp's best-practice check may warn about the template conditions: they are intended (there is no built-in "older than 26 hours" condition).

Fallback without Claude: Settings → Automations → Create → ⋮ → Edit in YAML, paste from [[Home Assistant]].
