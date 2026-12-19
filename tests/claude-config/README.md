# Claude Desktop config tools test

Runs `windows/claude-config.ps1` (with `pwsh`) and the logic of `mac/claude-config.js` (with `node`, through a stand-in for its I/O object) against config files in a temporary folder. Linux, as root for the PowerShell part: pwsh runs in its own PID namespace (`unshare -fp --mount-proc`), because the test machine may itself run a process named `claude`.

```bash
python3 run.py ../..              # the kit folder; PASS/FAIL per case, exit 1 on any problem
python3 run.py ../.. --impl ps1   # only the Windows tool; --impl js only the Mac tool's logic
```

- **Cases** (10 per tool): missing file, empty file, other settings and entries kept unchanged (deep nesting, one-item and empty arrays, non-ASCII, order of existing entries), clash stops without writing, identical entry left alone, modules decide the entries, uv required for the report entry, no module refused, invalid JSON and a non-object `mcpServers` refused, apply refused while Claude runs. Canary values in `env`, `url` and app settings must never appear in the output of show, dry-run or apply; a backup is made before every write to an existing file and no temporary file is left.
- **Not covered here:** Windows PowerShell 5.1 (Windows test bundle), the JXA I/O layer on a Mac (`osascript`, Foundation file calls, the running-app check: one manual run on the Mac against a copy of the config, see the fix round notes), and whether Claude Desktop accepts the written file (the setup's 9.5 and 9.6).
