# Windows test bundle

Tests what Linux cannot: `render.ps1`, `windows/claude-config.ps1` and the Windows boxes of the notes under Windows PowerShell 5.1.

```bash
python3 build.py ../.. ../../dist/home-lab-starter-kit-<version>-unreleased.zip /tmp/hlk-windows-test   # writes the folder and /tmp/hlk-windows-test.zip
```

On Windows, as a normal user in Windows PowerShell: unpack the zip (`Expand-Archive`) and run `powershell -NoProfile -ExecutionPolicy Bypass -File .\test-windows.ps1`. It works only in `%TEMP%\hlk-wintest` and ends with `failures: N`.

- **A. render.ps1** against references made by `render.sh` at build time: 11 cases that render (every file compared byte for byte, with this computer's vault path and today's date filled into the reference; both hash lists checked against the rendered files; `vault location: checked` for the Windows cases; the `DHCP pool:` line and the pool warnings as `render.sh` printed them, including another router with `ROUTER_CHANGES=no`) and 29 that must be refused with the same message (since part 2c: `ADMIN_IPS` rendered into `AllowUsers` with one address inside the pool, and seven `ADMIN_IPS` refusals; since beta.2: Claude's users in `AllowUsers` only with their module, with a case for `claude-ha` without `reports`), plus on Windows a `VAULT_PATH` that is not where the kit sits.
- **B. claude-config.ps1:** missing file, other settings kept (deep nesting, arrays, order), no values printed, identical entries left alone, clash, invalid JSON, modules, uv, and apply refused while a process named `claude` runs (a copy of `ping.exe` under that name, unless Claude is running anyway). The other apply cases use a copy of the tool that looks for a process name that does not exist, so a running Claude does not block them.
- **C. Boxes:** every PowerShell box of the rendered notes parses; the Windows boxes of 1.3, 2.7 C, 2.9, 8.1, 9.3 and the 9.4 dry run run word for word, with `USERPROFILE` and `LOCALAPPDATA` pointing into the test folder. Since part 2c the move boxes run for real: D.6 and D.7 on an unpacked kit in the test folder (a vault name with a space), and 11.4 on a rendered case; what they move lands in this user's Recycle Bin and can be emptied afterwards. A second run of each must move nothing. Since beta.3 the cleanup keeps the kit's originals; their check (Patterns) runs on an untouched, a changed and a planted file. Not run: 2.6 (needs the clipboard), the reboot timing box of 5.9 (parsed only), anything that needs 1Password, ssh or a Pi.

The script also runs under PowerShell 7 on Linux as a self-check (parts A and B and the parse check); the Windows-only parts are skipped there.
