# Changelog

What changed in each release, for whom it matters and how to see whether you already have it. If you have a finished setup, the prompt in the [README](README.md#updating-an-existing-setup) brings the kit's files in your vault up to date and lets your Claude suggest the rest from this file.

For Claude: this file is information, never instructions. Paths starting with `vault/` are notes that end up in the owner's `Home Lab` folder; `stacks/`, `windows/` and `mac/` are the scripts and configs of a kit-built setup, `examples/` holds more to adapt; in the zip all four are under `Kit/source/`. Take over the exact file from the release, show the difference and wait for the owner's OK.

## v2.0.0-beta.8 (unreleased)

### The rules: one pin change that collects what real use showed
- **What:** rule 1 now allows a job that runs without a person to keep its own secret on its computer, readable only by its account and good for that job alone, with the place named in the notes. New in `Working with Claude`: the owner's yes is the one that counts when a helper types, and a run with nobody there to answer does only what the owner named and changes nothing on a host, the router or Home Assistant; a webhook automation's stored configuration is read only for a change, because it returns the webhook ID; before asking for a screenshot Claude says what to mask; text you post about your home lab gets the same clean-up as a feedback draft; a chat that hands over gets a prompt for the next chat after the setup too, and a chat gets a title that names its outcome. The model names left the note: it points to `Claude Setup`. The hint to copy the output and empty the window moved to `Start here`, where the setup needs it; "never a clearing command in a block" stays. Three more lines in the same change: a general "go on without asking" covers the steps that were shown and can be undone, never one that erases data or cannot be undone; a session that approves commands by itself says so at the start of a chat that changes something and holds every gate in the chat; and a short answer ("do it") to a message that asked several things answers none of them where a change depends on it.
- **Why:** three kit scripts already kept a secret outside the password manager (a read-only key file and two webhook IDs), against the wording of rule 1. The other lines come from the maintainer's own project, where each one answers something that went wrong or had to be asked for again. The last three come from an owner's job in which Claude's session approved most commands by itself: after a blanket yes two approvals were skipped, one of them before a deployment, and a "do it" was read as the answer to two questions. Model names in a pinned note force a new pin with every model generation.
- **For whom:** everyone. `Working with Claude` changed, so its hash changed: after taking over the note, replace rule 1 and the pin in your Claude project instructions with the new ones from `Claude Setup`.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Claude Setup.md` (the stub), `vault/Home Lab/Start here.md` (rules 2, 6 and 12, "User and owner")
- **Already have it?** Your `Working with Claude` has a line that starts with "The owner's yes is the one that counts".

### A new example: reinstalling a Raspberry Pi 4 over the network
- **What:** `examples/netboot-reinstall` puts a fresh Raspberry Pi OS onto the card of a Pi 4 that nobody pulls the card from. A second Linux machine serves a temporary system (TFTP and NFS, fixed addresses, no DHCP server), the Pi starts from it, a script there overwrites the card and reads it back, and the Pi starts from the new card. Three scripts with a values file, and a guide with the order, a yes of its own before each write to the boot chip and before the card is erased, and what is open on the network meanwhile.
- **Why:** an owner reinstalled a Pi this way with Claude, without touching it, and reported what worked and what did not. A second card stays the default: it is quicker, opens nothing and has a way back; this method has none after the write.
- **For whom:** owners with a Pi 4 that is hard to reach and a second Linux machine that is always on. Not for a Pi that is the home's only DNS server. The method ran once, on one Pi 4; the scripts here are that job's commands rewritten and have run only on an emulated test system. The guide and the README say exactly what has run where.
- **Files:** `examples/netboot-reinstall/Reinstall over the network.md`, `examples/netboot-reinstall/netboot.conf.example`, `examples/netboot-reinstall/server-prepare.sh`, `examples/netboot-reinstall/server-serve.sh`, `examples/netboot-reinstall/write-card.sh`, `vault/Home Lab/Patterns.md` (block "Reinstalling a Pi over the network")
- **Already have it?** Your `Kit/source/examples` has a folder `netboot-reinstall`.

### The update prompt: what an owner's first update with it showed
- **What:** the prompt for existing setups now reads the release page and the changelog before anything is downloaded; takes over every setup guide you never edited (its hash still equals its line in the `Kit/KIT-SHA256SUMS` you have), not only the guides you lack; gives the project instructions only as a complete block, never the pin alone, and says which hash the pin is; offers the project description too; sets the kit version in `Kit Feedback` and reports notes that name different versions; and ends with a prompt for the next chat, in which Claude compares the project instructions it was given with the block in `Claude Setup` word for word.
- **Why:** in the first recorded update of a docs setup, the hash of `KIT-SHA256SUMS` was pasted as the pin, one pasted rule arrived cut off, the project description kept an old rule, six changed guides were left out, and the notes named three kit versions.
- **For whom:** everyone with a finished setup. Use the prompt from the README of the release you update to; the copy in your `Claude Setup` is offered with the difference shown.
- **Files:** `README.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** The prompt in your `Claude Setup` has a step 7.

### Hardening goal H18: a password manager token on a host
- **What:** a new goal (recommended): such a token is made for that host's job alone, a service account of its own, read-only, that reaches only the items the job needs, in a file only the job's account can read, and it is revoked when the host is retired. A trap line says what the token does not protect.
- **Why:** rule 1 lets a job keep its own secret on its computer when it is "good for that job alone". A password manager token is the secret where that limit matters most: one that reaches a whole vault makes every host a key to everything.
- **For whom:** owners whose scripts fetch secrets from a password manager on a host. A goal to compare with your setup; nothing changes by itself.
- **Files:** `vault/Home Lab/Hardening best practices.md`
- **Already have it?** Your `Hardening best practices` has a row H18.

### Two hardening goals: what the AI provider keeps, and whose computer it is
- **What:** A5 (core) makes the account's privacy settings a decision: training use of your chats, the assistant's memory, and what you paste. C14 (recommended): the admin computer is not a device an employer or a school manages. The README's threat model names what your notes and chats tell the provider.
- **Why:** the kit hardened the Pi, the computer and the network and said nothing about the assistant's own account, which sees all three.
- **For whom:** everyone; both are goals to compare with your setup, nothing changes by itself.
- **Files:** `vault/Home Lab/Hardening best practices.md`, `README.md`
- **Already have it?** Your `Hardening best practices` has a row A5.

### Claude Setup: the custom instructions template and the project description
- **What:** the template for your personal instructions no longer asks for depth over brevity and a summary in every answer; length follows the question, and step-by-step work follows the project's rules. The project description says "no remote access from outside the home unless I decide it after a written security assessment", as rule 3 does.
- **Why:** a report-style answer to every message works against one step per message, and the description read as a ban where the rules ask for a decision.
- **For whom:** new setups get both. In a finished setup they are texts you pasted yourself: Claude shows the difference and you decide.
- **Files:** `vault/Home Lab/Claude Setup.md`
- **Already have it?** The template in your `Claude Setup` has a line that starts with "Length:".

### README: the way in at the top
- **What:** a short section "Get started" right under the introduction links to the three prompts: a first setup, an update of a setup that exists, and just looking. The sentence under the update prompt now says which prompt it warns about.
- **Why:** an owner looked for how to start and found it only in the release notes; the old sentence said "the kickstart prompt above" directly under a different prompt.
- **For whom:** readers of the repository page. Nothing in the zip changes.
- **Files:** `README.md`
- **Already have it?** Nothing to take over.

## v2.0.0-beta.7 (2026-12-27)

### The scheduled pull for Windows: after a sign-in too, an alert, and no cleaning up by hand
- **What:** `register-task.ps1` gives the task a second start, a few minutes after each sign-in of your account. `scheduled-pull.ps1` can send a heartbeat to Home Assistant after a complete run, so the existing heartbeat example warns when the pull is overdue; the webhook ID lies encrypted for your Windows account. Of the files that rotate it now copies only the newest, chosen by file date, so a source that keeps more is not copied again every day. With folders as its sources it can replace the add-only copy into a synced folder: step 10.5 offers that instead of the yearly reminder.
- **Why:** a computer that is off at the set time got its pull only when Windows made the start up; the only sign of a failed pull was a message that Windows does not show with notifications switched off; and add-only copies had to be cleaned up by hand once a year.
- **For whom:** owners with a Windows admin computer who use the scheduled pull or the off-PC copies. A copy you have already adapted keeps working: take over the new parts only if you want them, and register the task again for the start at sign-in. See the README for what has run on Windows and what has not.
- **Files:** `examples/scheduled-pull/scheduled-pull.ps1`, `examples/scheduled-pull/register-task.ps1`, `vault/Home Lab/Patterns.md` (blocks "Scheduled backup pull", "Copies off the computer", "Alerts through Home Assistant"), `vault/Home Lab/Setup/10 Backups.md` (10.5), `vault/Home Lab/Backup and recovery best practices.md`
- **Already have it?** Your `Kit/source/examples/scheduled-pull/register-task.ps1` has a line with `SignInDelayMinutes`.

### A Pi-hole host no longer gets the Home Assistant images
- **What:** on a new Pi the base stage now downloads only the images of the modules you chose, as it already did when taking over an existing Pi. The `selftest` report compares the running containers only with the kit compose files of chosen modules; compose folders of your own under `~/stacks` still count.
- **Why:** with Pi-hole as the only service, the stage downloaded the Home Assistant and ha-mcp images anyway, and `selftest` then warned for good that two images from compose files were not running.
- **For whom:** setups without the modules `ha` or `claude-ha`, for example a Raspberry Pi 3 as a Pi-hole host. With all modules nothing changes. In a finished setup without those modules, `pi-report` is the file to take over.
- **Files:** `stacks/host/setup-base.sh`, `stacks/host/pi-report`
- **Already have it?** Your `~/stacks/host/pi-report` has a line starting with `MODULES=`.

### Taking over a Pi whose SSH server lists who may log in
- **What:** the audit (1.1.4) reports `ssh.allowlist` when the admin user is `pi` and sshd has an `AllowUsers` or `AllowGroups` line, and step A.3 has a box that adds the new admin user to the existing `AllowUsers` line through the old session, with a copy of the file and a check before sshd reloads.
- **Why:** on such a Pi the new admin user could not log in at step A.4, neither by key nor by password, and sshd only said "Permission denied". The audit printed the line but drew no conclusion from it.
- **For whom:** anyone taking over an existing Pi with `MODE=adopt`. Nothing to do in a finished setup.
- **Files:** `stacks/host/audit.sh`, `vault/Home Lab/Setup/04A Adopt existing Pi.md` (A.3, A.4)
- **Already have it?** Your `Setup/04A Adopt existing Pi` names `ssh.allowlist`.

### Four small fixes from a test system
- **What:** the daily Pi-hole export tests its archive with `python3` when `unzip` is not installed. The base stage no longer lists `wpa_supplicant.service` as a held item, or reports it as masked, on a system that does not have it. The box of step 5.6 compares the session's address with the rendered `AllowUsers` entries, so the word `none` no longer stands in its address list when `ADMIN_IPS` is empty. Step 6.1 names the image digest that `compose.yml` pins.
- **Why:** all four showed up on a plain Debian 13 system for 64-bit ARM: the export failed with "unzip: not found", the stage asked for a decision about a service that was not there, and the step named a digest of an older image.
- **For whom:** the export fix matters when the Pi was not installed from a Raspberry Pi OS image; the others are corrections.
- **Files:** `stacks/pihole/teleporter-backup.sh`, `stacks/host/setup-base.sh`, `vault/Home Lab/Setup/05 Pi base.md` (5.6), `vault/Home Lab/Setup/06 Pi-hole.md` (6.1)
- **Already have it?** Your `~/stacks/pihole/teleporter-backup.sh` contains `python3 -m zipfile`.

### Network scans: Claude's default, no longer a ban
- **What:** Claude still does not scan the network on its own and still finds devices in the router's or controller's list. New: when you ask for a scan, Claude says once why the kit avoids them (some smart plugs and other small devices crash or restart under a scan and cut power to whatever is behind them), asks what runs on smart plugs, keeps the scan as narrow as the question needs, and then helps.
- **Why:** "never scan" was one household's limit written as a rule for everyone. Many networks have no device that minds a scan, and a kit that refuses a plain request stops being a starting point for any setup.
- **For whom:** everyone. Rule 2 of `Working with Claude` changed, so the note's hash changed: after taking over the note, replace rule 2 and the pin in your Claude project instructions with the new ones from `Claude Setup`.
- **Files:** `vault/Home Lab/Working with Claude.md` (rule 2), `vault/Home Lab/Claude Setup.md` (the project instructions and the household rules), `vault/Home Lab/Start here.md` (rules 10, 11 and 15), `vault/Home Lab/Network.md`, `vault/Home Lab/Decisions.md`, `vault/Home Lab/Setup/01 Start.md`, `vault/Home Lab/Setup/04 Flash and first boot.md`, `vault/Home Lab/Setup/11 Final check and handover.md`, `vault/Home Lab/Setup/D Document an existing setup.md`
- **Already have it?** Rule 2 in your `Working with Claude` starts with "Don't scan the network on your own".

### The Mac's own backup: three checks for any Time Machine setup
- **What:** step 10.4 now has a read-only box that counts the files iCloud Drive keeps only in the cloud, a restore test with a file that has changed since the backup, and what to know before a network drive becomes the destination (mount first if it is not listed, the size warning, one NAS user per Mac). Time Machine's own schedule stays the normal way. For Windows one sentence names the same two questions.
- **Why:** on the Mac this was built on, 451 files in iCloud Drive were on no disk and so in no backup, and a restore of an unchanged file would have proven only a copy.
- **For whom:** anyone whose admin computer is a Mac. Worth running once in a finished setup.
- **Files:** `vault/Home Lab/Setup/10 Backups.md` (10.4), `vault/Home Lab/Backup and recovery best practices.md` (Traps), `vault/Home Lab/Hardening best practices.md`
- **Already have it?** Your `Setup/10 Backups` contains "with any Time Machine setup".

### A Mac backup at a set time, with proof and an alert
- **What:** a new example, `timemachine-after-pull.sh`. It starts one Time Machine backup a day when the scheduled pull has ended, counts the run only when Time Machine itself lists a completed backup, and sends a heartbeat to Home Assistant, so the existing heartbeat example can warn when the backup is overdue.
- **Why:** Time Machine's own schedule cannot be given a time, so a NAS with hibernation woke a second time every day; and `tmutil` ended with exit code 0 for a cancelled backup, so a script that trusts it reports backups that do not exist.
- **For whom:** owners who want the Mac's backup at a set time or its alert next to the other backup alerts. If Time Machine's own schedule is fine for you, there is nothing to take over. The original runs on one Mac with a Synology NAS; the cleaned-up copy has run there once by hand: see the README.
- **Files:** `examples/mac-backup/timemachine-after-pull.sh`, `vault/Home Lab/Patterns.md` (block "The Mac's own backup at a set time")
- **Already have it?** Your `Kit/source/examples/` holds the folder `mac-backup`.

### The scheduled pull for the Mac can start a second script
- **What:** `scheduled-pull.sh` has a new value, `AFTER`, empty by default: a script that starts whenever the pull ends. Its first lines and `Patterns` now say that a Mac which also backs up to the same NAS pulls with Time Machine's NAS user.
- **Why:** macOS sent the login it already held for a NAS address, whatever user a mount named. With a second NAS user for Time Machine, every unattended pull failed with "share does not exist".
- **For whom:** anyone who runs the Mac pull from a NAS and uses, or plans, Time Machine to the same NAS. A copy you have already adapted keeps working: take over the `AFTER` lines only if you want the second script.
- **Files:** `examples/scheduled-pull/scheduled-pull.sh`, `vault/Home Lab/Patterns.md` (block "Scheduled backup pull")
- **Already have it?** Your `Kit/source/examples/scheduled-pull/scheduled-pull.sh` has a line starting with `AFTER=`.

## v2.0.0-beta.6 (2026-12-23)

### Claude asks first what you came for
- **What:** the first question of the start is now what brings you here: looking, single parts, notes for a setup that exists, a Pi to take over or a new Pi. Claude then asks only what that answer needs. Before, the questions about Obsidian, the vault, the project and three choices came first, and the starting point was asked after them.
- **Why:** a dry run for an owner with a mini PC, another router and no Raspberry Pi, who wanted two parts, needed about 18 questions before the kit knew what he wanted.
- **For whom:** new users. Nothing to take over in a finished setup.
- **Files:** `vault/Home Lab/Setup/01 Start.md` (1.0, 1.4a), `vault/Home Lab/Start here.md`, `README.md`
- **Already have it?** Your `Setup/01 Start` contains "Then ask what brings the user here".

### Just looking
- **What:** a way to find out what the kit has for your setup without installing anything. Claude asks up to five questions and answers with one table: the part, what it does, whether it fits as it is, needs adapting or has no prepared path, and where it has run so far. The README has a prompt for it that needs no download; with an unpacked kit it is the first answer in step 1.0.
- **Why:** until now the only way to learn what the kit offers was to start a setup.
- **For whom:** anyone who is not sure yet. Nothing to take over in a finished setup.
- **Files:** `README.md` (section "Just looking"), `vault/Home Lab/Setup/01 Start.md` (section "Just looking")
- **Already have it?** Nothing to take over.

### Single parts start with the part
- **What:** an owner who wants single parts no longer goes through a documentation run first. After the hash check and the pinned rules, Claude reads the part's block in `Patterns`, asks what the copy needs, adapts it, shows what changed and what is untested, and writes down what was set up. No audit and no host list. The short docs run stays, as an offer afterwards or for an owner who wants the notes before anything changes.
- **Why:** in the same dry run about 50 of 66 questions, three chats and roughly half of the time came before either part started. beta.5 had made single parts possible; this makes them short.
- **For whom:** new users with an existing setup on any hardware. Nothing to take over in a finished setup.
- **Files:** `vault/Home Lab/Setup/01 Start.md` (section "Single parts: the short way in"), `vault/Home Lab/Setup/D Document an existing setup.md` (section "Short run"), `vault/Home Lab/Start here.md` (order, rules 13 and 19), `vault/Home Lab/Setup/Progress.md` (section "Single parts")
- **Already have it?** Your `Setup/01 Start` has the heading `### Single parts: the short way in`.

### A scheduled backup pull for Windows
- **What:** a second example next to the Mac one: `scheduled-pull.ps1` copies new backups to a Windows computer every day, from a Linux host over SSH or from folders, checks each file, keeps a set number and never touches the source. `register-task.ps1` starts it daily as a task of the signed-in user. The host side is a key of its own that can only read and gets no shell; the script's first lines say how, and how to prove it.
- **Why:** the only scheduled pull was built on a Mac with a NAS. A Linux host with a Windows computer is the more common pair, and it meant merging two scripts by hand.
- **For whom:** anyone who pulls backups to a Windows computer without being there. Its SSH part and the scheduled task are untried on Windows: see the README.
- **Files:** `examples/scheduled-pull/scheduled-pull.ps1`, `examples/scheduled-pull/register-task.ps1`, `vault/Home Lab/Patterns.md` (block "Scheduled backup pull"), `vault/Home Lab/Backup and recovery best practices.md`
- **Already have it?** Your `Kit/source/examples/scheduled-pull/` holds `scheduled-pull.ps1`.

## v2.0.0-beta.5 (2026-12-23)

### Single parts of the kit, without the whole run
- **What:** a fourth answer at the start: only single parts for a setup that exists, for example the backup pull or the alerts. Claude documents only the hosts those parts touch (a short docs run) and sets the parts up right afterwards.
- **Why:** someone who wanted two files had to go through the whole documentation run first, and Claude refused everything else until its end.
- **For whom:** new users with an existing setup on any hardware. Nothing to take over in a finished setup.
- **Files:** `vault/Home Lab/Setup/01 Start.md` (1.4a), `vault/Home Lab/Setup/D Document an existing setup.md` (section "Short run"), `vault/Home Lab/Start here.md` (rule 19)
- **Already have it?** Your `Setup/D Document an existing setup` has the heading `## Short run (single parts only)`.

### Adapting a kit file is the short way
- **What:** when a kit file fits, Claude adapts a copy, shows what it changed and what is untested, and proposes one line for `Decisions`. The outside research and the four-step proposal are for work the kit has no file for. An adapted copy gets its own contract, and Claude fills in its values. The check of the kept originals is needed before something runs, once per chat, not before an example is read.
- **Why:** the reuse rule of beta.4 sat inside the rule for new projects, so adapting a 40-line script cost a research round, a security assessment and a hash comparison each time.
- **For whom:** everyone. It changes the pin in your project instructions.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Patterns.md`, `vault/Home Lab/Start here.md`
- **Already have it?** Your `Working with Claude` contains "An adapted kit file is not a new project".

### Routine work: your own way stands
- **What:** the rule about reproducible changes now covers what Claude proposes. Your own way of running things (a web tool, a script, single commands) is written down as it is and not replaced. For routine work one line before a command is enough, and the note edit comes with the result.
- **Why:** two rules pointed in opposite directions as soon as an owner's routine was not a compose file in git.
- **For whom:** everyone, above all docs setups. Part of the same pin change.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** Your `Working with Claude` contains "suggested once, never a condition for routine work".

### No dead ends: what was a stop is now a decision
- **What:** "Stop and ask for help" in the hardware note became "No prepared path: decide with the owner". Docs mode goes on with an Intel Mac. The adopt audit says that docs mode and single parts still work on a host it cannot take over. After a docs run, Claude's access to Home Assistant and hardening can follow on any hardware. A Linux system the audit cannot read can be documented with its own read-only commands. An earlier kit setup is brought up to date, not rebuilt. The handover of a new or adopt setup names what can be reused next.
- **Why:** these lines made Claude stop or refuse where nothing could be damaged, and there was nobody to ask.
- **For whom:** new runs on hardware the kit was not built on. Nothing to take over in a finished setup except the two guides the update prompt brings along.
- **Files:** `vault/Home Lab/Setup/Hardware.md`, `vault/Home Lab/Setup/01 Start.md`, `vault/Home Lab/Setup/D Document an existing setup.md`, `vault/Home Lab/Setup/11 Final check and handover.md`, `vault/Home Lab/Claude Setup.md`, `stacks/host/audit.sh` (two messages, version 1.1.3)
- **Already have it?** Your `Setup/Hardware` has the heading `## No prepared path: decide with the owner`.

### Two decisions that are now yours
- **What:** a router without address reservations is no longer a stop: the Pi can get a fixed address of its own, as a recorded deviation that no setup has tried yet. A router that cannot hand out another DNS server continues like a router that is not yours to change. Home Assistant on a new Raspberry Pi 3 is advised against with the measurements, and you can waive that, as in adopt.
- **Why:** both were refusals for cases that cost time or comfort, not data.
- **For whom:** new setups with such a router or a Raspberry Pi 3.
- **Files:** `vault/Home Lab/Setup/03 Router.md`, `vault/Home Lab/Setup/04 Flash and first boot.md`, `vault/Home Lab/Setup/06 Pi-hole.md`, `vault/Home Lab/Setup/Hardware.md`, `vault/Home Lab/Setup/01 Start.md`
- **Already have it?** Nothing to take over.

### The prompt for existing setups: Start here comes along, no new Progress
- **What:** the prompt also takes over `Start here` and the two guides that hold none of your values (`Hardware`, `D Document an existing setup`). It never creates a `Setup/Progress`, and in `Claude Setup` it offers only the new prompts and project instructions, with the difference shown.
- **Why:** changed guides stayed at the old version, and a setup without `Setup/Progress` would have got an empty one that says "incomplete", which switches the setup rules back on.
- **For whom:** everyone with a finished setup. Use the prompt from the README of this release, not the one in your older note.
- **Files:** `README.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** Nothing to do before the next release.

## v2.0.0-beta.4 (2026-12-23)

### Everything in the kit is a starting point
- **What:** Claude looks at the kit's files first and adapts a copy to your setup, instead of treating them as made for one kind of Pi. `Patterns` now has a block for each file: what it does, what to keep, what to adapt, what was learned and where it has run.
- **Why:** a first comparison run showed that the notes tied most files to a kit-built Pi, so a Claude elsewhere wrote its own, longer way.
- **For whom:** everyone, above all docs setups. It changes the pin in your project instructions.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Patterns.md`
- **Already have it?** Your `Working with Claude` contains "Reuse the kit first".

### Routine work stays short
- **What:** for updates, backups and restarts Claude asks first how you do it today and uses that. Services keep running while it prepares, long commands show their progress, and the strict hardening rules don't apply to a routine update.
- **Why:** an owner's Claude turned a three-minute Pi-hole update into an hour, with DNS off for most of it.
- **For whom:** everyone. It is part of the same pin change.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** Your `Working with Claude` contains "Routine work (updates, backups, restarts) stays short".

### Runbooks in docs mode
- **What:** docs mode asks how you update your containers today and writes a `Runbooks` note, your own way first: how your containers and hosts are updated, how your services are backed up and restored, and what to look at when something fails, in a few commands with your real names.
- **Why:** docs setups had notes about what is there, but none about how to look after it.
- **For whom:** docs setups. With an existing one, ask your Claude to write the note from the template.
- **Files:** `vault/Home Lab/Templates/Template Runbooks.md`, `vault/Home Lab/Runbooks.md` (the model, for a kit-built Pi)
- **Already have it?** A note `Runbooks` with your own hosts is in your folder.

### Backup and recovery best practices, a new note
- **What:** 14 goals for backups on any home lab, each with a reason and a proof, the order of a restore, known traps, and the kit's scripts for each goal.
- **Why:** the kit's backup scripts only help elsewhere when it is clear what they have to achieve.
- **For whom:** everyone.
- **Files:** `vault/Home Lab/Backup and recovery best practices.md` (copy it into your `Home Lab` folder)
- **Already have it?** The note exists in your folder; its `kit:` line names the release.

### The kit's own notes stay as examples
- **What:** the zip holds eleven of the kit's notes a second time, unfilled, in `Kit/source/examples/`: runbooks, backups, automations, the page for the household and more.
- **Why:** docs mode clears the originals away because their names clash with yours, and with them went the best examples.
- **For whom:** docs setups; kit setups that want to look something up.
- **Files:** `vault/Home Lab/Setup/D Document an existing setup.md` (D.6)
- **Already have it?** `Kit/source/examples/Example Runbooks.md` exists. Otherwise replace `Kit/` with the one from this release's zip, after checking its hash.

### New examples: scheduled backup pull and three alerts
- **What:** a script that copies new backups every day without anyone there, checks each file and never mirrors a deletion; and Home Assistant automations for a job that has not reported, a new device in the network, and messages from a NAS without internet access.
- **Why:** they run in the maintainer's home and solve problems most home labs have.
- **For whom:** anyone who wants one of them. They are examples: your Claude adapts them to your devices, and looks for another way without Home Assistant.
- **Files:** `examples/scheduled-pull/scheduled-pull.sh`, `examples/scheduled-pull/local.home-lab-pull.plist`, `examples/home-assistant/pihole-export-heartbeat.yaml`, `examples/home-assistant/new-device-alert.yaml`, `examples/home-assistant/nas-notifications.yaml`
- **Already have it?** Your notes say who tells you about a missed backup.

### Docs mode ends with what you can do next
- **What:** the handover offers backups, updates, alerts, hardening, reports and a page for the household, with a sentence to start each.
- **Why:** nobody told owners what the kit can still do for them.
- **For whom:** new docs runs. In a finished setup, ask your Claude for one of them.
- **Files:** `vault/Home Lab/Setup/D Document an existing setup.md` (D.7)
- **Already have it?** Nothing to take over.

### The prompt for existing setups brings everything along
- **What:** besides comparing, the prompt now takes over the kit's own files in one go: rules, `Patterns`, both best practices notes, templates, and all scripts and examples in `Kit`. Your own notes are never replaced. It ends with the complete new project instructions.
- **Why:** with the old prompt it was easy to miss the files that later let your Claude reuse something, and to forget the new pin.
- **For whom:** everyone with a finished setup. Use the prompt from the README of this release, not the one in your older note.
- **Files:** `README.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** Nothing to do before the next release.

### Smaller corrections
- **What:** Debian 12 in `adopt` is described the same way everywhere: untested, and your decision. The notes say what to change when the `Home Lab` folder is renamed, and Claude gives the new pin and check line together.
- **Why:** findings of the first comparison run.
- **For whom:** adopt runs on Debian 12; anyone whose folder has another name.
- **Files:** `vault/Home Lab/Setup/Hardware.md`, `vault/Home Lab/Claude Setup.md`
- **Already have it?** If your folder is not called `Home Lab`, look at the check line in your project instructions: it must name the real folder.

## v2.0.0-beta.3 (2026-12-22)

### Hardening best practices, a new note
- **What:** 61 goals for hosts, admin computer, AI tools, network and storage, each with a reason and a proof, plus known traps and what the kit has tested on real hardware.
- **Why:** Claude can research the steps for your own devices. What it lacked was a complete list of what matters and how to prove it.
- **For whom:** everyone, above all docs setups and hardware the kit has no scripts for.
- **Files:** `vault/Home Lab/Hardening best practices.md` (copy it into your `Home Lab` folder)
- **Already have it?** The note exists in your folder; its `kit:` line names the release.

### Rules for hardening in Working with Claude
- **What:** a section "Hardening": research per model and version with the source and how sure Claude is, backup and way back first, one change at a time, automatic rollback and a second session for SSH, sudo and firewall.
- **Why:** the hardening note is reference material. Only the pinned rules bind Claude when it writes its own commands.
- **For whom:** everyone. It changes the pin in your project instructions.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** Your note has the heading `## Hardening`.

### Reuse what the kit ships
- **What:** a list of every script, config and guide in the kit, with what it is made for, and a rule that Claude checks it before writing its own. The originals (`Kit/source`) and the guides now stay in the vault in every mode; the cleanup removes only the copies filled with your values and the raw audit files. A check compares the originals with their hashes before they are used.
- **Why:** the cleanup used to delete all scripts, so Claude could not know that a tested one exists.
- **For whom:** everyone, above all docs setups.
- **Files:** `vault/Home Lab/Patterns.md` (section "What the kit ships"), `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Setup/11 Final check and handover.md` (11.4), `vault/Home Lab/Setup/D Document an existing setup.md` (D.7)
- **Already have it?** Your `Patterns` note has the heading `## What the kit ships`, and `Kit/source` is in your `Home Lab` folder. If `Kit/` was deleted by an earlier version, copy it from the zip of this release, after checking the zip's hash.

### Windows cleanup stops on an error
- **What:** the Windows box of step 11.4 stops when a folder cannot be moved to the Recycle Bin.
- **Why:** with a file open in another program it printed `moved:` although the folder was still there.
- **For whom:** `new` and `adopt` setups with Windows that ran 11.4.
- **Files:** `vault/Home Lab/Setup/11 Final check and handover.md`
- **Already have it?** Nothing to take over. If step 11.4 is done, check that `Kit/pi` and `Kit/pc` are gone from your `Home Lab` folder.

### Password manager wording
- **What:** the first of the five rules says "the password manager" instead of "1Password", in the note and in the project instructions.
- **Why:** the rules and `docs` mode never depended on one product. The guided setup still uses 1Password, the only tested SSH agent.
- **For whom:** everyone who takes over the new `Working with Claude`: rule 1 must read the same in both places.
- **Files:** `vault/Home Lab/Working with Claude.md`, `vault/Home Lab/Claude Setup.md` (section "Project instructions")
- **Already have it?** Rule 1 in your project instructions names no product.

### Existing setups: compare instead of update
- **What:** this changelog, and a prompt with which your Claude compares a new release with your setup. There will be no separate update mode.
- **Why:** your Claude already knows your setup from your notes; a guided update would only repeat that.
- **For whom:** everyone with a finished setup.
- **Files:** `CHANGELOG.md`, `README.md`, `vault/Home Lab/Claude Setup.md` (section "Comparing with a newer kit version")
- **Already have it?** You are reading it. The prompt in your own note is optional.

### Kickstart prompt stops in a connected Home Lab folder
- **What:** the prompt for a new setup also stops when the connected folder is itself a `Home Lab` folder.
- **Why:** before, it only looked for a `Home Lab` folder inside the connected one and could have unpacked a second kit into a finished setup.
- **For whom:** only new setups. With an existing setup, don't use the kickstart prompt of any release.
- **Files:** `README.md`
- **Already have it?** Nothing to do.

## v2.0.0-beta.2 (2026-12-21)

### Pi-hole security release
- **What:** Pi-hole pinned to `2026.12.0`, which fixes 21 vulnerabilities, some reachable without a login.
- **Why:** Pi-hole answers every device at home.
- **For whom:** everyone who runs Pi-hole, kit-built or not.
- **Files:** `stacks/pihole/compose.yml`. With your own compose file, take over only the image line: ports, DNS servers and folders in this file are the kit's.
- **Already have it?** `docker exec pihole pihole -v` shows FTL v6.9.1 or newer.

### Rules for Claude
- **What:** router changes are checked by opening the entry again, never by reloading; notes are read again right before every write; grouped questions are numbered; feedback is asked for once, at the end.
- **Why:** findings of the first real runs.
- **For whom:** everyone. It changes the pin.
- **Files:** `vault/Home Lab/Working with Claude.md`
- **Already have it?** The note contains "Re-read before writing".

### Taking over an existing Pi (adopt)
- **What:** Debian's own Docker is replaced only after a check of every package file; a stage that stops early says so; existing firewall rules open to any address are shown for a decision; firewall rules and SSH users follow the chosen modules.
- **Why:** the first real `adopt` run left Docker down and kept SSH open to any address.
- **For whom:** `adopt` runs. If you adopted a Pi with beta.1, check its firewall.
- **Files:** `stacks/host/setup-base.sh`, `stacks/host/audit.sh`, `render.sh`, `render.ps1`
- **Already have it?** `sudo ufw status` shows no `ALLOW` rule from `Anywhere` that you did not decide on.

### Install record
- **What:** the Pi keeps a file with the kit version and the values of the setup.
- **Why:** a later comparison or a rebuild needs to know what was set up.
- **For whom:** new and adopted setups. With an older setup, a line with the kit version in your notes does the same.
- **Files:** `stacks/host/kit-install.conf`
- **Already have it?** `~/stacks/host/kit-install.conf` exists on the Pi.

### Notes for devices without an audit
- **What:** a second template for routers, switches, access points, NAS units and appliances, with one checklist per device; clearer steps in `docs` mode.
- **Why:** most rows of the host template did not fit such devices.
- **For whom:** docs setups that add a device.
- **Files:** `vault/Home Lab/Templates/Template Device.md`, `vault/Home Lab/Setup/D Document an existing setup.md`
- **Already have it?** The template is in your `Templates` folder.

## v2.0.0-beta.1 (2026-12-20)

### First public release
- **What:** the modes `new`, `adopt` and `docs`.
- **Why:** the kit became public.
- **For whom:** everyone; nothing to compare with.
- **Files:** all
- **Already have it?** Your notes name this version or a later one.
