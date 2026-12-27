---
tags: [homelab, setup]
phase: 1
---

# 01 Start

Check the kit, learn about the PC and the home, decide together what to set up and how, and render the kit with those values. About 1 hour. In docs mode (notes only, 1.4a) only 1.0 to 1.4a run here, without rendering. Someone who is only looking stays in 1.0, and single parts of the kit take the short way described there. Rules: [[Start here]]. Next: [[Setup/02 PC and 1Password]].

This note has no `{{…}}` placeholders on purpose: it runs before rendering. Its boxes contain the marker `<vault path>` instead: replace it with the vault's full path from 1.1 (exactly, including capitals and spaces, with forward slashes also on Windows) before giving the box. Do not write to [[Setup/Progress]] before step 1.2 has passed (the check covers that note too).

**Windows or Mac:** the tested admin computers are a Windows 10/11 PC and an Apple Silicon Mac. Steps that differ have a **Windows** box (PowerShell) and a **macOS** box (Terminal, zsh); use the one for this computer. Until step 1.3 has shown which it is, ask.

## 1.0 Before the first step

Start with the overview and the one question at its end: what brings the user here. The answer decides how much of the rest is needed, so it comes before any question about Obsidian, a vault or a project. For a new Pi, a Pi to take over and docs mode the other three parts follow in this order, each in a message of its own: where things stand, three choices, terminal tip. Nothing is written to the vault here, because 1.2 has not run yet: keep the answers in the chat and record them in the **Then** of 1.2. If the chat has to change before 1.2 (another folder, a new project), give the kickstart prompt of rule 12 with the answers so far and the line "Progress is not written yet".

**a) Overview.** Before any question, give a short overview in your own words (at most two short paragraphs, no table): the purpose from "Why this kit exists" in [[Start here]], the three modes, the rules and why they exist, and that the kit is a starting point. Then what the run looks like: the phases for the mode the user has in mind (with times only at level `beginner`, as rule 10 of [[Start here]] says; before the level is known, give none), one step per message, Progress keeps the state so the user can stop at any phase boundary.

**Then ask what brings the user here,** as one question with these five answers. If the kickstart prompt or the first message has said it already, confirm it in one line and don't ask:

| Answer | What 1.0 still needs | Then |
|---|---|---|
| Just looking: what does the kit have, and would it fit my setup? | Nothing of b, c and d | [[#Just looking]] below. Nothing is installed, written or run |
| One or a few parts for a setup that exists (for example the backup pull or the alerts) | Only what [[#Single parts: the short way in]] below lists | The hash check, the pin, then the part itself |
| Notes for a setup that exists (docs mode) | b, c, d | 1.1 to 1.4a, then [[Setup/D Document an existing setup]] |
| Take over a Pi that already runs | b, c, d | 1.1 onwards |
| A new Pi from scratch | b, c, d | 1.1 onwards |

Someone who is not sure is looking: take the first row. The answer can change at any time, and a later one counts. Step 1.4a records it and does not ask it again.

**b) Where things stand.** The kit may have been unpacked into any folder. Find out, one question at a time, skipping what this chat already shows. What the kickstart prompt or the user's first message has answered already (here and in c and d) is confirmed in one line, not asked again:

1. **Obsidian.** Is it installed? If the user doesn't know it, explain: a free notes app that keeps notes as plain text files (Markdown) in a normal folder on the computer. Such a folder is called a **vault**; Obsidian adds a hidden `.obsidian` folder with its settings and nothing else. The notes stay readable without Obsidian and without Claude. Claude reads and writes the files directly, so the app is for the user: to read the notes during the setup and to use them afterwards. If it is missing, the user installs it now from the address below, or at the latest before Phase 2.
2. **The vault.** Is the folder that holds `Home Lab` already an Obsidian vault (with a shell, look for `.obsidian` next to `Home Lab`; read-only), should it become one, or should the vault live somewhere else? Any place works, and the user decides. Say once what the kit suggests: on a Mac Obsidian's iCloud folder, on Windows a local folder in the user folder (not under Documents or OneDrive, which may move or sync it) with the off-PC copy of 10.5. The location decides the backup questions in 10.4.
3. **The Claude project.** Is this chat in a Claude project? A project with the texts from [[Claude Setup]] is recommended now. The kit calls it `Home Lab`; any name works, and an account that already has a project of that name (another home lab) takes a different one. If the user prefers to go on in this chat, that is fine: the project comes at the end of 1.3. If the project exists but has no description or instructions yet, give the description from [[Claude Setup]] in a code box now. The instructions are pasted once, in 1.3, as the filled stub with its pin; until then nothing is missing, because this chat follows [[Start here]] and [[Working with Claude]] as read from the kit. Only if the user wants instructions in the project right away: the unfilled stub now, replaced in 1.3.

```text
https://obsidian.md/download
```

Then guide only what is missing, at the user's pace, one action per message:

- **Folder is the vault already:** nothing moves.
- **Folder should become the vault:** Obsidian → **Open folder as vault** → choose the folder that holds `Home Lab`.
- **Vault somewhere else:** Obsidian → **Create new vault** (a short name, for example the user's first name; on a Mac the kit suggests **Store in iCloud**) or open the existing vault. Then the user moves the `Home Lab` folder into the vault folder with Explorer or Finder. Don't move it yourself. If the user asks you outright to do it: copy the folder into the vault, never move it. The copy is then the kit (1.2 checks every file of it), and the original stays where it was until the user removes it with a Recycle Bin or Trash box, as for every deletion. The zip file can stay where it is or go to the Recycle Bin or Trash; when the start folder itself became the vault, the zip stays in the vault root, outside `Home Lab`, where you can no longer see it once only `Home Lab` is connected (11.4 then gives the user a box for it).
- **Connected folder:** from here on only `Home Lab` is connected. If this chat has a wider folder (the start folder, the whole vault), the user removes it and connects `<vault>/Home Lab`; where the app doesn't allow that in a running chat, continue in a new chat (in the project, if there is one) with only that folder, using the prompt of rule 12.
- **After a move or a new connection:** check that you can read `Start here.md` in the connected folder before going on. Menu labels can differ between versions; if a label isn't there, ask what the user sees.

**c) Three choices.** Say this in the user's language, in your own words but with every point:

> Before we start, three choices. Each can be changed at any time, and "defaults" is a fine answer.
>
> 1. **Your experience:** beginner (I explain every step and term), experienced (short explanations, independent steps together) or expert (I only speak up when something deviates). The checks stay the same at every level; only the talking changes.
> 2. **Notes during the setup:** I write the setup notes as we go and tell you in one line what I changed (default), or I ask before every write. This applies only until the handover; afterwards I always ask before changing a note.
> 3. **Feedback for the kit:** the kit's author would appreciate it a lot if I may keep a feedback list during the setup: steps that were unclear, wrong or slow, and which hardware and software worked. It is written only into your vault, on your computer. Nothing is sent anywhere. Whether you share it later (by sending it to the author or posting an issue on GitHub) is entirely your decision. Options: on, written as we go (default); on, I ask before each entry; or off.

The answers become **Level:**, **Note writes:** and **Feedback:** in [[Setup/Progress]] (rules 10, 20 and 21 of [[Start here]]).

**d) Terminal tip.** Give it in full to a beginner; to others one line ("terminal tip available, say if you want it").

> **Tip for sending output to Claude:** after a box has run, copy the whole window, then clear it, so the next output starts clean and nothing old ends up in the chat.
>
> - **Windows (PowerShell):** Ctrl+Shift+A (select all), Ctrl+C (copy), then type `cls` and Enter. Paste into Claude with Ctrl+V. If Ctrl+Shift+A does nothing (the older console window): right-click the window's title bar → Edit → Select All, then Enter to copy.
> - **Mac (Terminal):** Cmd+A (select all), Cmd+C (copy), then Cmd+K (clears the screen and the scrollback). Paste into Claude with Cmd+V. The `clear` command alone leaves the scrollback; I can give you a one-time box that adds `cls` to your Terminal, so the same word works as on Windows.
> - **On the Pi (SSH session):** the same keys as on your computer to copy; Linux's own `clear` empties the window. Once your admin session on the Pi exists I offer a one-time box that adds `cls` there too, so one word works in all three places.
>
> I repeat the short version next to each box: copy the output first, then `cls`. No box clears the window by itself, because that would wipe the output before you have copied it.
>
> Paste the next box only when the last one has finished and the prompt is back, and never while a box waits for a password or pauses for a test. Before pasting output to me, glance over it: if anything looks like a password, key or token, don't paste it and tell me.

Offer the `cls` command on the Mac once, and give the box only on the user's yes (it changes `~/.zshrc`, so **Note writes: auto** never covers it; `clear` itself stays as it is). On a Mac without it, the hint next to each box says Cmd+K instead of `cls`:

**macOS:**
```bash
# Add a cls command that clears the screen and the scrollback (like cls on Windows), unless one exists
grep -q "^alias cls=" ~/.zshrc 2>/dev/null || printf '%s\n' "alias cls='clear && printf \"\\e[3J\"'" >> ~/.zshrc
# Load it into this window and show it
source ~/.zshrc; type cls
```

- **Expect:** `cls is an alias for clear && printf "\e[3J"`

Then ask whether to begin, and go to 1.1.

### Just looking

For someone who wants to know what the kit has before deciding anything. Nothing is written, installed or run, on any computer, and none of b, c and d is asked. This is a conversation, not a step of a setup.

1. **Ask about the setup,** at most five things in one numbered message, leaving out what the user has said already: what runs today and on what (hosts and their systems), the router or controller, the computer the user works from, whether Home Assistant runs somewhere, and what they hoped to find here, including how backups are made today.
2. **Answer with one table** built from [[Patterns#What the kit ships]] and the blocks under [[Patterns#How to adapt them]]. Only the rows that could matter for this setup, at most eight, the most useful first:

   | Part | What it does | On your setup | Has run on | What it needs from you |
   |---|---|---|---|---|

   **On your setup** is one of three: fits as it is, needs adapting (say what, from the block's Adapt line), or no prepared path (say what is missing). **Has run on** is the block's Built on line. The State column's `ready` means the file runs as it is where it was built, not that it fits here. Anywhere else the part is untried: say "untried on your hardware", never "works" and never "doesn't work". Add in two lines what the three modes would do for this setup, and say plainly what the user asked about that the kit has nothing for.
3. **No times** beyond the ones the notes state, and no promise about hardware nobody has tried.
4. **Then one question:** start one of these parts, document the setup, take over or set up a Pi, or stop here. Stopping is a fine answer. Nothing has to be undone; the unpacked folder and the zip are the user's to keep or to move to the Recycle Bin or Trash.
5. **If the user goes on,** continue with the row of the table in a) that fits the new answer. What was said here is not asked again.

### Single parts: the short way in

For an owner who wants one or a few of the kit's parts on a setup that exists, on any hardware. The part is the goal, so nothing comes before it except what protects the owner: the hash check and the pinned rules. Hosts are not documented first; what the part touches is written down when it works, and the docs run is offered afterwards.

| Step | For single parts |
|---|---|
| 1.0 b | Two things only: that the connected folder is `Home Lab` or holds it (it can sit anywhere and does not have to be in an Obsidian vault: say once what Obsidian is and that the notes are plain text files either way), and whether this chat is in a Claude project |
| 1.0 c | No questions. Say in one line that explanations start at `beginner` and that a feedback list for the kit is kept in the vault and never sent anywhere, and that either changes on a word from the user. **Note writes** is not asked: the few entries in [[Setup/Progress]] up to 1.4a are written as they come and reported in one line each, and after 1.4a every note is proposed first and written after the OK |
| 1.0 d | One line: the terminal tip is there if wanted |
| 1.1 | Only the full path of the folder that holds `Home Lab`, and the language if the chat has not shown it. The owner is the user |
| 1.2 | As written |
| 1.3 | Without the PC facts box: ask whether the computer runs Windows or macOS, if the chat has not shown it. **Then: pin the rules** and **No project yet** as written: the rules are what stays after the part |
| 1.4a | Not asked again. Record `Path: parts (<which>)` and the date in [[Setup/Progress]] (Single parts) and tick 1.4b to 1.8 as `- [-] x.y skipped (single parts)` |

**After 1.4a** record **Note writes: ended** in [[Setup/Progress]] and write the handover. The status stays `incomplete` until the wanted parts run, so the six steps below stay in force; step 6 sets it to `complete (parts)`. For everything the steps do not say, [[Working with Claude]] leads, as after any setup. Rule 19 of [[Start here]] does not apply, because this is not docs mode: a part changes something, with the owner's OK for each change. Rule 7 does not apply either: it is for kit files of a kit-built Pi. An adapted copy follows [[Working with Claude#New projects: look for existing work first]]: the copy, what changed, what is untested, the OK, one line for [[Decisions]]. Phase 12 is offered at the end, not required, as in docs mode.

Then the parts, one at a time, in the same chat unless it has become long:

1. **Read the part's block** under [[Patterns#How to adapt them]] and its file under `Kit/source/`. In the chat that ran step 1.2, the originals are checked already; in a later chat [[Patterns#Checking the kept originals]] comes first. Tell the owner in a few lines what it does, what stays whatever the setup (Keep), where it has run (Built on) and that it is untried anywhere else.
2. **Ask only what the copy needs.** The block's Adapt line is the list. Start with how the owner does this today, then the values, numbered in one message so they can be answered by number. A fact about a host comes from the owner, or from a read-only command the owner runs and pastes, one per fact at most (say what it prints; nothing that shows a secret or a file's contents). No audit and no host list are needed for a part.
3. **Write the copy** as [[Working with Claude#New projects: look for existing work first]] says, into `Transfer/`: the owner reads it there and copies it to where it runs, because nothing runs from the vault. A copy built from two originals keeps what both blocks list under Keep. When the part needs a new login or key, or anything else that opens a way in or out, the short security assessment comes first.
4. **The owner installs it and runs the test** that the block or the file's own comments name. Check the resulting state, not a success message.
5. **Write it down,** each note shown first and written after the OK. Before the first one, the box of step 1 in [[Setup/D Document an existing setup#D.6 Write the notes]] moves the kit's notes for a new Pi out of the folder (its date goes into the Single parts table, not the Docs mode one). Then: the note the part belongs in (`Backups and Recovery` for a backup, `Services` for something inside a service such as an automation, `Runbooks` for something that is run by hand, a host note only if the owner wants one), from its template in `Templates/`, holding only what was set up; one line in [[Decisions]]; in [[Open Tasks]] one line under "Later" that the rest of the home lab is not documented; a row in [[Kit Feedback]] for the adapted file. Record the part in [[Setup/Progress]] (Single parts).
6. **When the wanted parts run,** set the status in [[Setup/Progress]] to `complete (parts)`. Then **offer once, in one sentence each:** the short docs run for the hosts the parts touch ([[Setup/D Document an existing setup#Short run (single parts only)]]) or the full one, and hardening of the admin computer ([[Hardening best practices]], C1 to C13). Nothing has to happen now.

## 1.1 Who is here

Ask, one at a time unless the kickstart prompt already answered: who owns the home lab, who helps, which language to use. If 1.0 has not said it yet, explain in a few sentences what the day looks like: 12 phases, roughly 7 hours, the Pi part in the middle, hardening of the admin computer at the end, and that progress is saved in the vault so a break or a new chat is fine. If the user only wants notes for a setup that already exists, it is much shorter (docs mode, decided in 1.4a: about 2 to 4 hours, depending on the number of hosts). Check that the kickstart prompt carried both hashes (zip and `KIT-SHA256SUMS`); if it didn't, ask whether the user has the message with the kit's hashes (sent separately from the zip).

Ask for the full path of the Obsidian vault folder that holds the `Home Lab` folder and record it as `VAULT_PATH`, with forward slashes (Windows `C:/Users/<name>/<vault>`, Mac `/Users/<name>/.../<vault>`); its last folder is the vault name, `VAULT`. To find it: in Obsidian's file list, right-click the `Home Lab` folder → **Show in system explorer** (Windows) or **Reveal in Finder** (Mac); the window shows the vault folder. Windows: click into Explorer's address bar and copy the path. Mac: Finder → View → **Show Path Bar** → right-click the vault folder in the path bar → **Copy … as Pathname**. Menu labels can differ between versions. If this chat has the vault connected, compare the path with the one you see. The vault can hold other folders next to `Home Lab` later (for example recipes or finances), each with its own Claude project. Where the vault lives was settled in 1.0 b; if the user still wants to move it, now is the last easy moment: they move the folder in Finder or Explorer before 1.2 and the new path is used. Allowed in the path: letters, digits, spaces, `.`, `_`, `-`, `~`, and the drive letter's `:` on Windows; in the vault name letters, digits, spaces, `.`, `_`, `-`.

## 1.2 Kit hash check

- **Where:** Windows: PowerShell (normal); explain how to open it: Start → type "PowerShell" → Windows PowerShell. Mac: Terminal (Applications → Utilities → Terminal).
- **What it does:** computes the SHA-256 of `Kit/KIT-SHA256SUMS` and checks every file of the kit against it. Changes nothing.

**Windows:**

```powershell
# Hash of the list of all kit files, to compare with the message sent separately
$ErrorActionPreference = "Stop"; $v = "<vault path>\Home Lab"; "KIT-SHA256SUMS: " + (Get-FileHash -Algorithm SHA256 "$v\Kit\KIT-SHA256SUMS").Hash.ToLower()
# Check every file of the kit against that list
$bad = 0; foreach ($l in Get-Content "$v\Kit\KIT-SHA256SUMS") { $h, $p = $l -split '  ', 2; $f = Join-Path $v $p.Substring(2); if (-not (Test-Path -LiteralPath $f) -or (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower() -ne $h) { "CHANGED OR MISSING: $p"; $bad++ } }; "files changed or missing: $bad"
```

**macOS:**
```bash
# Hash of the list of all kit files, then check every file against it (only problems are listed)
V="<vault path>/Home Lab"; cd "$V" && echo "KIT-SHA256SUMS: $(shasum -a 256 Kit/KIT-SHA256SUMS | cut -d' ' -f1)" && shasum -a 256 -c --quiet Kit/KIT-SHA256SUMS && echo "files changed or missing: 0"
```

- **Expect:** the `KIT-SHA256SUMS` hash equals the Kit/KIT-SHA256SUMS hash in the kickstart prompt (the same value is in the release notes and in the message sent separately; compare all 64 characters with the user), and `files changed or missing: 0`.
- **If not:** stop. Don't continue with this copy of the kit; the person who sent it must send it again. If the box can't find the folder, ask where the user unzipped it: the `Home Lab` folder must sit directly inside the vault folder, at the place shown in 1.1. Move it there in the file manager (Explorer or Finder) rather than changing the box.
- **Then:** record the published hash in [[Setup/Progress]] (Hashes table) along with owner, helper, language and today's date, the three choices from 1.0 (**Level:**, **Note writes:**, **Feedback:**) and, if 1.0 moved anything, where the vault is. Kit Feedback items held in the chat so far go into [[Kit Feedback]] now, as the Feedback choice says. This was the first output the user copied back: remind them of the terminal tip from 1.0 in one line.

## 1.3 PC facts

- **Where:** Windows: PowerShell (normal). Mac: Terminal. **Changes nothing.**

**Windows:**
```powershell
# Read-only overview of this PC for the setup: account, Windows edition, network, installed apps
$ErrorActionPreference = "Continue"; $c = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1; $os = Get-CimInstance Win32_OperatingSystem; [pscustomobject]@{ User = $env:USERNAME; Account = (whoami); IsAdmin = [bool](whoami /groups | Select-String 'S-1-5-32-544'); Edition = $os.Caption; Build = $os.BuildNumber; Adapter = $c.InterfaceAlias; IPv4 = ($c.IPv4Address.IPAddress -join ','); Prefix = ($c.IPv4Address.PrefixLength -join ','); Gateway = $c.IPv4DefaultGateway.NextHop; DNS = ($c.DNSServer.ServerAddresses -join ','); OneDrive = [bool]$env:OneDrive; VaultPath = "<vault path>\Home Lab"; VaultFound = (Test-Path "<vault path>\Home Lab\Kit"); WinGet = [bool](Get-Command winget -ErrorAction SilentlyContinue); OnePassword = (Test-Path "$env:LOCALAPPDATA\1Password"); Obsidian = (Test-Path "$env:LOCALAPPDATA\Programs\Obsidian"); SshHostBlocks = @(if (Test-Path -LiteralPath "$env:USERPROFILE\.ssh\config") { Select-String -Path "$env:USERPROFILE\.ssh\config" -Pattern '^\s*Host\s' }).Count; PubFiles = (@(Get-ChildItem "$env:USERPROFILE\.ssh\*.pub" -ErrorAction SilentlyContinue).Name -join ', '); AgentTomlVaults = (@(if (Test-Path -LiteralPath "$env:LOCALAPPDATA\1Password\config\ssh\agent.toml") { Select-String -Path "$env:LOCALAPPDATA\1Password\config\ssh\agent.toml" -Pattern '^\s*vault\s*=\s*"([^"]*)"' | ForEach-Object { $_.Matches[0].Groups[1].Value } | Sort-Object -Unique }) -join ', '); McpFolder = (@(Get-ChildItem "$env:USERPROFILE\mcp" -ErrorAction SilentlyContinue).Name -join ', ') } | Format-List
```

**macOS:**
```bash
# Read-only overview of this Mac for the setup: account, macOS version, chip, network, installed apps
echo "User: $USER"; echo "Admin: $(dseditgroup -o checkmember -m "$USER" admin | cut -d' ' -f1)"; echo "macOS: $(sw_vers -productVersion), chip: $(uname -m)"; IF=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}'); echo "Interface: $IF, IPv4: $(ipconfig getifaddr "$IF"), mask: $(ipconfig getoption "$IF" subnet_mask), gateway: $(route -n get default 2>/dev/null | awk '/gateway:/{print $2}')"; echo "DNS: $(scutil --dns | awk '/nameserver\[/{print $3}' | sort -u | tr '\n' ' ')"; echo "FileVault: $(fdesetup status)"; for a in 1Password Obsidian Claude "Raspberry Pi Imager"; do [ -d "/Applications/$a.app" ] && echo "App installed: $a"; done; command -v brew >/dev/null && echo "Homebrew: $(brew --version | head -1)" || echo "Homebrew: not installed"; echo "Home Lab folder at <vault path>: $([ -d "<vault path>/Home Lab/Kit" ] && echo yes || echo no)"; n=$(grep -cE '^[[:space:]]*Host[[:space:]]' ~/.ssh/config 2>/dev/null); echo "SSH config Host blocks: ${n:-0}"; echo "pub files: $(ls -1 ~/.ssh 2>/dev/null | grep '\.pub$' | paste -sd, -)"; echo "agent.toml vaults: $(sed -nE 's/^[[:space:]]*vault[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p' ~/.config/1Password/ssh/agent.toml 2>/dev/null | sort -u | paste -sd, -)"; echo "~/mcp: $(ls -1 ~/mcp 2>/dev/null | paste -sd, -)"; F="$HOME/Library/Application Support/Claude/claude_desktop_config.json"; [ -s "$F" ] && echo "Claude tools: $(osascript -l JavaScript -e 'ObjC.import("Foundation"); var p = $.NSHomeDirectory().js + "/Library/Application Support/Claude/claude_desktop_config.json"; Object.keys(JSON.parse($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null).js).mcpServers || {}).join(", ")' 2>&1)"
```

- **Expect and use:**
  - Which system it is: record `PC_OS` (`windows` or `macos`) and the user folder name (`PC_USER`: `User` on Windows, `$USER` on the Mac).
  - Mac: `arm64` is Apple Silicon, the tested case. On an Intel Mac (`x86_64`) docs mode goes on unchanged; for a new or adopt setup see [[Setup/Hardware#No prepared path: decide with the owner]] and decide with the owner before 1.4d. `Admin: yes` is normal now. `FileVault` is handled in Phase 12.
  - `Gateway` is usually the router (for example `192.168.178.1` on a FRITZ!Box, `192.168.1.1` or `192.168.0.1` on many others); `IPv4` and `Prefix` give the home network (`/24` = 255.255.255.0) and the PC's current address.
  - `IsAdmin True` is normal now; Phase 12 changes it. `Account` shows whether it's a Microsoft account (`MicrosoftAccount\...` later in Phase 12) or a local one.
  - `Edition`: Home or Pro (Phase 12 differs slightly).
  - `OneDrive True`: check the vault is not under a OneDrive folder. `VaultFound` (Windows) or the last line (Mac) must be true / yes.
  - `WinGet False`: install "App Installer" from the Microsoft Store before Phase 2.
  - **Existing home lab on this computer:** SSH `Host` blocks, `.pub` files, vaults in `agent.toml` other than the ones 1Password writes by default (`Personal`, `Private`), files in `mcp`, or Claude tools (Mac; on Windows 9.3 shows them) mean this computer already reaches another home lab. Ask the user, and record `Existing home lab on this computer: yes` or `no` in [[Setup/Progress]] (Hardware profile). With yes: nothing existing is replaced or renamed; 2.6 keeps old `.pub` files, 2.7 uses box **C**, 2.9 only adds blocks, 8.1 stops before overwriting, and 9.4 stops on a name clash. Choose a `PI_HOST` in 1.5 that none of the existing names uses, and a 1Password vault name (`OP_VAULT`) that none of the vaults in `agent.toml` has: two home labs in one vault mix their keys.
- Record the useful facts in [[Setup/Progress]] (Hardware profile).
- **Then: pin the rules.** Read the line for `./Working with Claude.md` in `Kit/KIT-SHA256SUMS` (the list checked in 1.2) and record its hash in [[Setup/Progress]] (Hashes table, pin). Take the project instructions stub from [[Claude Setup]], fill in `<Working with Claude SHA-256>` with that hash and `<check line>` with the check line for this computer (Windows or Mac, `<vault path>` replaced), and give the whole filled stub to the user in one code block: Claude Desktop → the project → Instructions → replace everything with it → Save. From now on, check the pin as the stub says.
- **No project yet:** if this chat is not in a Claude project, create it with the user now, following [[Claude Setup]]: project `Home Lab`, the description, the filled stub as its instructions, only the `Home Lab` folder connected, the model. Then end this chat as rule 12 says: the handover in [[Setup/Progress]] and the kickstart prompt for the first chat in the project, which continues at 1.4.

## 1.4 What to set up

Four parts in order: a) the starting point, b) the audit (existing Pi only), c) the path, d) the modules. Docs mode ends after a). Ask **one question at a time**, say in a sentence what each part gives the household and what it costs (time, one more thing to maintain), and recommend the default. Record every answer under "Decisions on site" in [[Setup/Progress]]; they become `MODE` and `MODULES` in 1.6.

### 1.4a Starting point

Step 1.0 a has asked what brings the user here: record that answer here and don't ask again. Only if it is still open (a chat that started at 1.1 with an older prompt): a new Pi set up from scratch, an existing Pi to take over, only notes for a setup that already exists, or only single parts of the kit for a setup that already exists (for example the backup pull or the alerts). Default `new`.

- **New Pi:** `MODE=new`; go to 1.4d.
- **Notes only (docs mode):** the existing setup is documented and nothing is changed: no `site.conf`, no rendering, no modules. Explain what it gives (notes for every host, the network, services and backups, with the risks the read-only checks find listed as open tasks) and what it doesn't (no Claude access to Home Assistant or the hosts during the run, and no hardening during the run: both can follow right after it, on any hardware, from the kit's files adapted to this setup, [[Patterns]] and [[Hardening best practices]]). Record `Path: docs` and the date in [[Setup/Progress]] (Docs mode), tick 1.4b to 1.8 as `- [-] x.y skipped (docs mode)`, and continue with [[Setup/D Document an existing setup]].
- **Single parts only:** the owner wants one or a few of the kit's parts on a setup that exists, on any hardware, and not the documentation of the whole home lab. Follow [[#Single parts: the short way in]] in step 1.0: record `Path: parts (<which>)`, and the part itself comes next. Say once what this leaves out (no host and no network is documented, so risks there are not found) and that a docs run can follow at any time. An owner who wants the touched hosts documented before anything changes gets the short run instead: `Path: docs (parts: <which>)`, then [[Setup/D Document an existing setup#Short run (single parts only)]].
- **Existing Pi:** ask what runs on it (Pi-hole, Home Assistant, anything else the user knows of) and its address. If Home Assistant runs there, the user reads its installation type: Settings → System → Repairs → ⋮ (top right) → **System information** → `Installation Type`. **Home Assistant OS** has no Raspberry Pi OS to audit: skip 1.4b and take the `os.haos` row in 1.4c. Otherwise give the notice below, then 1.4b.

**Adopt notice.** Before the audit, say this in the user's language, in your own words but with every point, and ask for an explicit yes:

> Taking over an existing Pi is the newest and least tested part of this kit: it has been tested on simulated systems and a test board, not yet on a household Pi like yours. That Pi probably answers your home's name lookups (DNS), so a mistake can take the internet away for everyone until it is undone. To keep that risk small: nothing changes before backups of Pi-hole and Home Assistant are on this computer and checked, every change that replaces something is shown and needs your yes, and a rollback point is taken first. The safer alternative is a rebuild on a new SD card or SSD, with the old one kept as the way back. Do you want to continue with the read-only check of the old Pi?

Record the answer (`Adopt notice: yes` and the date) in [[Setup/Progress]] (Existing Pi). No: offer the rebuild (1.4c) or a new Pi.

### 1.4b Audit of the existing Pi

`audit.sh` reads the old Pi and changes nothing: no installs, no network use, no values (names, states, versions and ports only). It is the unrendered file from `Kit/source`, already checked in 1.2. It travels over the user's own SSH access to the old Pi (user name and address as the user knows them; a password or an existing key both work); the kit's keys don't exist yet. Its output comes back as a file that you read. Four steps, one at a time. Replace `<old user>` and `<old address>` with the user's answers.

1. **Copy the script.** Where: Windows: PowerShell (normal). Mac: Terminal. The first connection asks to confirm the old Pi's fingerprint (`yes`), then for the old Pi's password if it uses one. Optional, for a user who wants to be sure it is their Pi before saying yes: on the Pi's own screen and keyboard, or in a session they already trust, `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` prints the fingerprint to compare.

**Windows:**
```powershell
# Show the audit script's hash, then copy it to the old Pi's home folder
$ErrorActionPreference = "Stop"; $a = [IO.Path]::GetFullPath("<vault path>\Home Lab\Kit\source\stacks\host\audit.sh"); "audit.sh: " + (Get-FileHash -Algorithm SHA256 $a).Hash.ToLower(); scp $a "<old user>@<old address>:audit.sh"
```

**macOS:**
```bash
# Show the audit script's hash, then copy it to the old Pi's home folder
V="<vault path>/Home Lab"; echo "audit.sh: $(shasum -a 256 "$V/Kit/source/stacks/host/audit.sh" | cut -d' ' -f1)" && scp "$V/Kit/source/stacks/host/audit.sh" "<old user>@<old address>:audit.sh"
```

- **Expect:** the hash line, then no error. Keep the hash for step 2.

2. **Run it.** Where: a second window with a session on the old Pi: `ssh <old user>@<old address>` (Windows: PowerShell; Mac: Terminal). Interactive: sudo asks for the old Pi's password.

```bash
# Hash of the copied script, then the read-only audit with its output into ~/audit.txt
sha256sum ~/audit.sh && sudo bash ~/audit.sh > ~/audit.txt
```

- **Expect:** a hash equal to the one from step 1 (all 64 characters), then no output after the password; it takes up to a minute. Different hash: stop (as in 1.2). `sudo: command not found` or "not in the sudoers file": the user logged in as an account without sudo; ask which account administers the Pi.

3. **Bring the output back.** Where: the window from step 1.

**Windows:**
```powershell
# Copy the audit output into Transfer in the vault
scp "<old user>@<old address>:audit.txt" ([IO.Path]::GetFullPath("<vault path>\Home Lab\Transfer\audit-before.txt"))
```

**macOS:**
```bash
# Copy the audit output into Transfer in the vault
scp "<old user>@<old address>:audit.txt" "<vault path>/Home Lab/Transfer/audit-before.txt"
```

- **Then:** read `Transfer/audit-before.txt` (all of it). It ends with the Findings list and the counts per category. It holds no secrets, but names, addresses and ports: it stays in `Transfer/` and is deleted in 11.4.

4. **Clean up.** Where: the old Pi session from step 2.

- **Separate yes:** this box deletes two files on the old Pi, `~/audit.sh` and `~/audit.txt`, both put there by this step. Give it only after `Transfer/audit-before.txt` has been read.

```bash
# Remove the audit script and its output from the old Pi and show that both are gone
rm -f ~/audit.sh ~/audit.txt; ls ~/audit.sh ~/audit.txt 2>&1
```

- **Expect:** two lines ending in `No such file or directory`. Tick 1.4b only after this output: the files describe the system in detail, and nothing later removes them (a later audit reports them as `run.leftover`).

- **If the user has no SSH access** (keyboard and screen only): copy `audit.sh` with a USB stick, run step 2 on the Pi's console without `> ~/audit.txt`, and let the user paste the output from `Home Lab Starter Kit audit` to the counts line into the chat.
- **`run.owner` in the findings:** the audit ran as root directly; repeat steps 2 to 4 logged in as the admin user, with sudo.
- **Record** in [[Setup/Progress]] (Existing Pi): audit version and time from the first line, board, system, and the counts line.

### 1.4c The path

Decide from the findings. Explain each BLOCKER and REBUILD in plain words. One question with the options of the first matching row; recommend as shown.

| Findings | Options | Recommend |
|---|---|---|
| No BLOCKER, no REBUILD | adopt: `MODE=adopt` | |
| BLOCKER `os.haos`, `os.notdebian` (Alpine), `os.arch` or `os.release`; or REBUILD `pihole.native`, `ha.core` or `ha.supervised` | **rebuild** (`MODE=new` and `Rebuild: yes` in [[Setup/Progress]]; [[Setup/04B Rebuild an existing Pi]] comes before Phase 4), or notes only (docs mode, [[Setup/D Document an existing setup]]) | rebuild |
| Only REBUILD `pihole.v5.<name>`, nothing else in the rows above | **container swap** (`MODE=adopt`: the old container is stopped and kept, the kit's Pi-hole restores its export in 6.2a), rebuild, or notes only | container swap |
| BLOCKER `os.board` or `os.notdebian` (other systems) | notes only (docs mode), or single parts of the kit adapted to this host (step 1.0) | notes only |

Then, before 1.4d, settle these DECIDE findings; they stop adopt until settled:

| Finding | What to decide |
|---|---|
| `user.pi` | The admin user is `pi`, which the kit doesn't accept. Adopt creates a new admin user in [[Setup/04A Adopt existing Pi]] (A.3) and keeps `pi` until the new one works; or rebuild |
| `stacks.foreign.used` | A foreign `~/stacks` is in use. It must be moved, together with what uses it, before adopt; explain what the audit lists as its users. Otherwise rebuild |
| `os.bookworm`, `os.rpios` | Adopt is untested there: continue knowingly (record under Deviations), or rebuild |
| `pihole.envpassword.<name>` | The Pi-hole container gets its web password from its environment, so it stands in plain text in the compose file or run command, and `pihole setpassword` is refused while the key is set. Two questions for now, nothing is changed yet: is that password in 1Password (if not, R.1 in A.1 has a way to put it there without showing it), and should it stay in the environment or become a hash (the key is taken out and the container recreated in Phase 6, after the backups of A.1)? Record both answers |

Two INFO findings to talk through here as well, because they shape A.12: `fw.ufw.wide` names the ports UFW lets in from anywhere, over IPv4 and IPv6 (each such rule becomes a held item in the firewall stage; say so now, so the question does not come as a surprise), and `run.leftover` names audit files left in another account's home (removed in a deletion box of their own at the end of 1.4b).

A third INFO finding ends this path: `stacks.kit` means `~/stacks` has the kit's layout, so an earlier kit version set this Pi up. Adopt does not take it over a second time (the rollback point of A.8 refuses a `~/stacks` that is already a repository), and that is no reason for a rebuild. The usual way: leave this new setup, and bring the existing one up to date in its own project with the prompt in [[Claude Setup#Comparing with a newer kit version]]. Only if that vault and project are gone: notes only (docs mode), or a rebuild if the owner wants a fresh start.

Every other DECIDE finding is decided later at its own step (1.5 or [[Setup/04A Adopt existing Pi]]); list them under Open questions in [[Setup/Progress]]. Record the path under Existing Pi.

### 1.4d Modules

| Question | Module | Needs | Default and guidance |
|---|---|---|---|
| Network-wide blocking of ads, trackers and known malicious sites (Pi-hole becomes the home's DNS) | `pihole` | `pi-base` | yes. Adopt: yes if Pi-hole runs there (adopted or swapped) |
| Home Assistant on the Pi | `ha` | `pi-base` | yes. Adopt: yes if it runs there (adopted) |
| Claude reads Home Assistant and changes it with the user's OK | `claude-ha` | `ha`, `admin` | yes, if `ha` |
| Claude gets read-only health reports about the Pi (each call needs the user's approval) | `reports` | `pi-base`, `admin` | yes |
| Router updates, hardening and the optional extras (Phase 3) | `router` | `vault` | yes. No if the router is not the user's to change (a shared household, a landlord's router: `ROUTER_CHANGES=no` in 1.5; the renderer refuses the two together) or provider-managed and locked; then explain what stays unchecked |
| Copies of the Pi's backups on the admin computer | `backups` | `pi-base`, and `pihole` or `ha` | yes |

Always part of `MODE=new` and `MODE=adopt`, explain them briefly: `vault` (these notes), `admin` (1Password, SSH keys and Claude Desktop on the admin computer), `pi-base` (the Pi's system, hardening and fixed addresses) and `harden-pc` (Phase 12: the everyday account becomes a standard user). `harden-pc` is not optional, because the admin computer holds the only access path to the home lab ([[Decisions]]).

**Raspberry Pi 3 (new setup):** a Pi 3 with 1GB is accepted for `MODE=new` only as a Pi-hole host ([[Setup/Hardware]]). If the board is a Pi 3 (ask now if it is not known yet; 1.7 checks it again), don't offer `ha` and `claude-ha` by yourself. If the user asks for them, advise against it: say why (Home Assistant alone took about half of the memory in the kit's test run) and that a Pi 4 or 5 is the better way to Home Assistant. A user who still wants it decides: record the waiver, with the reason, under Agreed for this setup in [[Setup/Progress]]. `reports` and `backups` stay available.

**Adopt, this kit version:** an adopted Pi-hole container must be named `pihole`, and an adopted Home Assistant whose config folder is not `/home/<PI_USER>/stacks/homeassistant/config` can't be combined with `reports` or `backups` yet (their scripts still use the kit's names; the renderer refuses it). Tell the user before asking about those two modules, and offer them without that container or later.

Write the chosen modules as `MODULES` in this order, leaving out the ones not chosen: `vault admin pi-base router pihole ha claude-ha reports backups harden-pc`. The renderer refuses a list whose dependencies are missing.

## 1.5 Design conversation

Decide these together, **one question at a time**, explaining why each matters. Offer a sensible default for each; the user may redesign (for example new address ranges), and that's fine. Keys that only modules not chosen in 1.4 use (for example `MCP_SUBNET` and `CLAUDE_HA_UID` without `claude-ha`, `HA_BACKUP_TIME` without `ha`) keep their defaults: don't ask about them. Record every answer under "Decisions on site" in [[Setup/Progress]].

| Topic | What to decide | Default and guidance |
|---|---|---|
| Router: `ROUTER_NAME`, `ROUTER_KIND` | What the household calls the router (used in the notes, for example `FRITZ!Box` or `Speedport`), whether it is a FRITZ!Box (`fritzbox`) or not (`other`), and its model and firmware version | Ask for a screenshot of the router's overview page with the public IP address and serial numbers cropped or blacked out, rather than a typed model (3.1 records it). FRITZ!Box: the tested menu paths apply. Any other router works too: every router step states its goal, and you research the menu paths and agree how to work ([[Setup/03 Router#Your router]]); say that the router steps then take longer |
| `ROUTER_CHANGES` | Is the router the user's to change? | `yes` for the user's own router. `no` for a shared household, a landlord's or a locked provider router: then no `router` module, nothing in the router is changed except the Pi's reservation (its owner must agree, 4.3), and Pi-hole serves only devices set to it by hand (6.6). Explain that before the user decides |
| Home network | Keep the router's network (`LAN_CIDR`, `ROUTER_IP`) or change it | Keep unless there is a reason. Changing the router's own network re-addresses every device: only now, before the Pi exists, and only if the user wants it |
| DHCP pool: `DHCP_POOL` | Which addresses the router hands out automatically, as first and last address (`192.168.178.50-192.168.178.200`) | FRITZ!Box: Home Network → Network → Network Settings → IPv4 settings (ask for the range or a screenshot); other router: its LAN or DHCP page. Fixed addresses should be outside the pool, for example pool `.50`–`.200`, fixed addresses below `.50`. The key is optional: with it the renderer warns when `PI_IP` or `CLIENT_IP` is inside the pool; unknown: leave the value empty |
| `PI_IP` | The Pi's fixed address | Outside the pool, not in use (check the router's device list; no scan needed) |
| `CLIENT_IP`, `CLIENT_IP_HELD` | The admin computer's fixed address, and how it keeps it | Its current address if outside the pool (no change needed), otherwise a free one outside the pool. Claude's SSH users only accept this address. Ask how the computer gets its address today: from the router (`reservation`, made or checked in 3.4; the default) or typed in on the computer itself (`static`; then its DNS server is set by hand too, 6.7). With `ROUTER_CHANGES=no` and no existing reservation: `static` |
| `ADMIN_IPS` | Is there a second computer that must log in to the Pi as the admin user? | Usually no: leave the value empty. The Pi's admin user may log in over SSH only from the admin computer (`CLIENT_IP`), like Claude's two users, so a leaked key is of no use from another device in the home. Cost to say out loud: no SSH as the admin user from a phone, a second laptop or any other device. A second admin computer needs a fixed address of its own (reservation or static) and is listed here, several separated by spaces, at most four. A replacement for the admin computer later simply takes over `CLIENT_IP` |
| `PI_HOST`, `PI_USER` | Pi name and admin user | Lowercase; user not `pi`, `root`, `claude-ha` or `claude-ro` |
| `PC_OS`, `PC_USER` | Admin computer system and user folder name | From 1.3: `windows` or `macos`; the user name exactly as shown |
| `OWNER` | First name for the household page | Plain letters (Joerg, not Jörg) |
| `OP_VAULT` | 1Password vault for the home lab items | A vault named `Home Lab`. Ask whether the Personal vault already has SSH keys the user needs (decides the agent.toml box in Phase 2) |
| `TZ` | Time zone | `Europe/Berlin` for Germany |
| `MCP_SUBNET`, `CLAUDE_HA_UID` | Docker network for ha-mcp, uid of `claude-ha` | `172.30.50.0/24` and `950`; change only if the home network uses `172.30.x.x` |
| `HA_BACKUP_TIME` | Daily Home Assistant backup | `05:00`, before the Pi-hole export at 05:50 |
| Hardware | Board and RAM, boot disk (SSD + adapter model, NVMe, SD), power supply, case | Compare with [[Setup/Hardware]] in step 1.7 |
| Network for the Pi | Ethernet cable to the router or switch | Strongly preferred; Wi-Fi only if no cable is possible |
| Bluetooth | Devices Home Assistant should use over Bluetooth | Usually none: Bluetooth off |
| Phone | iPhone or Android, for the Home Assistant app | One phone for the push messages |
| Optional extras | Router as time server for the Pi; off-PC copy of notes and backups to iCloud Drive or OneDrive (Windows: recommended; with it the encryption choice of 10.5); guest Wi-Fi for cloud-only devices; block outgoing calls (only if no landline phone is used) | Each one yes or no; they come up in Phases 3, 5 and 10 |

**Existing Pi (adopt or rebuild).** Additions to the table above, decided from `Transfer/audit-before.txt` and recorded under Existing Pi in [[Setup/Progress]]:

| Topic | Rule |
|---|---|
| `PI_IP` | The old Pi's current address, so devices, the Home Assistant app and anything with the address typed in keep working. Inside the DHCP pool: the pool shrinks in 3.3. Fixed on the Pi itself (`net.static.*`): that setting stays, the reservation is added anyway |
| `PI_HOST`, `PI_USER` | Adopt: the hostname and admin user the audit shows (a new admin user with `user.pi`, 1.4c). Renaming the host is not part of adopt. Rebuild: free choice |
| `PIHOLE_CONTAINER`, `HA_CONTAINER`, `HA_CONFIG` | Adopt: the names and folder from the findings `pihole.container.*` and `ha.container.*`. Swapped, rebuilt or not present: the kit's defaults (`pihole`, `homeassistant`, `/home/<PI_USER>/stacks/homeassistant/config`) |
| `MCP_SUBNET`, `CLAUDE_HA_UID` | Not used by an existing Docker network (Docker section) or account (`user.uid950`, `user.claude-ha`) |
| Port 8123 | With `claude-ha` and an adopted Home Assistant: the Ports section must show 8123 on the Pi's address (host network or published); otherwise explain and decide |
| Add-ons and other services | Each one: rebuilt later as a container, kept outside the kit (adopt only), or dropped. Say before the decision that add-ons don't exist in Home Assistant in a container. Kept services: their ports go into `LAN_PORTS` in 04A |
| DHCP | `pihole.dhcp`: DHCP moves to the router in 3.3 (adopt, swap and rebuild alike) |
| Other DECIDE findings | Each with its answer under Decisions on site: remote access (kept only with an accepted-risk line; advise against it), second firewall, other login users and their keys, cron entries (ask what they do), web servers. Findings tied to a stage (held items, ports) are decided there |
| Credentials | Adopt: the existing sudo password, Pi-hole web password and Home Assistant owner login go into the 1Password items in Phase 2 (2.4) |

## 1.6 Write `Transfer/site.conf`

Write `Transfer/site.conf` in the vault from `Kit/source/site.conf.example` (read it; same keys, same order, one `KEY=value` per line, no quotes) with the agreed values, `MODE` and `MODULES` from 1.4 first. Show the file to the user, explain each line in a few words, and wait for an explicit OK. Rules the renderer enforces: `MODE=new` or `adopt`, known module names with their dependencies (1.4), `VAULT_PATH` the full path of the folder that holds `Home Lab` (forward slashes; Windows with a drive letter, Mac starting with `/`; on the admin computer itself the renderer compares it with where the kit really is), `VAULT` its last folder, addresses inside `LAN_CIDR`, `PI_IP`, `CLIENT_IP` and `ROUTER_IP` all different, `CLIENT_IP_HELD` `reservation` or `static`, `ADMIN_IPS` empty or up to four further addresses inside `LAN_CIDR` (none of them `CLIENT_IP`, `PI_IP` or `ROUTER_IP`), `ROUTER_KIND` `fritzbox` or `other`, `ROUTER_CHANGES` `yes` or `no` and never `no` together with the `router` module, `ROUTER_NAME` in plain characters, `DHCP_POOL` empty or two addresses inside `LAN_CIDR` (a fixed address inside it gives a WARNING line, which is shown to the user and decided, not ignored), `MCP_SUBNET` in `172.16`–`172.31` but not `172.17`, uid three digits and not `999`, the kit's container names and config folder with `MODE=new` (adopt: see 1.4d), no quotes, `$`, `#`, `&`, `|` or backslashes in values.

## 1.7 Hardware check

Compare the hardware from 1.5 with [[Setup/Hardware]] (adopt: also the board and boot disk from the audit; Hardware lists what adopt supports):
- **Tested:** say so; nothing changes.
- **Supported through detection:** tell the user this is a first run on that hardware: Phase 5 takes longer, and some steps are decided only after the detection. Record it under Deviations.
- **No prepared path:** say so clearly, agree with the owner how to go on as [[Setup/Hardware]] says for that line, and record it under Deviations. Don't continue past Phase 3 until that is settled.
- **Raspberry Pi 3 with `MODE=new`:** recommended with `MODULES` that hold neither `ha` nor `claude-ha` (1.4d), and only with an A1 or A2 SD card and the official supply. Check `MODULES` in `site.conf` now: with `ha` or `claude-ha`, render only when the owner's waiver from 1.4d is recorded under Agreed for this setup. The renderer does not know the board.

## 1.8 Render the kit

- **Where:** Windows: PowerShell (normal). Mac: Terminal.
- **What it does:** checks the kit templates again, checks `site.conf`, fills the values into `Kit/pi` (for the Pi), `Kit/pc` (for this computer) and into the notes of this vault, and prints three hashes. It changes the notes in place (once).

**Windows:**
```powershell
# Fill this home's values into the kit and the notes
powershell -ExecutionPolicy Bypass -File "<vault path>\Home Lab\Kit\source\render.ps1"
```

**macOS:**
```bash
# Fill this home's values into the kit and the notes
bash "<vault path>/Home Lab/Kit/source/render.sh"
```

- **Expect:** `files OK` with the same `KIT-SHA256SUMS` hash as in 1.2, `all values valid; modules: ...` with the list from 1.4, a `vault location:` line, a `DHCP pool:` line (the range from `site.conf`, or `not given`), a list of rendered notes, `Leftover placeholders` → `none`, then `Done` with three hashes.
- **A `WARNING:` line** after the `DHCP pool:` line means `PI_IP`, `CLIENT_IP` or an address from `ADMIN_IPS` is inside the pool. Rendering still finishes. Show the line to the user and decide together: another address (fix `site.conf` and render again as described below), a smaller pool in 3.3, or keeping it with the reason recorded under Deviations.
- **If not:** an `ERROR:` line names the problem: a value or a module combination in `site.conf` (fix the file with the user, show it again, run the box again) or a changed kit file (stop, as in 1.2).
- **Then:** record the three hashes in [[Setup/Progress]] (Hashes table) and copy the values from `site.conf` (including `MODE` and `MODULES`) into the Values table. From now on read the rendered notes again before using them; they now contain this home's addresses and names. End the phase as rule 12 says: the handover, then the kickstart prompt for Phase 2 in a new chat (template: [[Claude Setup]]).

If a value has to change later (for example an address turns out to be taken), fix `Transfer/site.conf` with the user and run the renderer again with ` -KitOnly` (Windows) or ` --kit-only` (Mac) added at the end of the box: it renders `Kit\pi` and `Kit\pc` again but leaves the notes alone; update the notes with normal note edits and record the new hashes.
