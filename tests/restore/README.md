# Restore tests (check-backup and ha-restore-manual)

Runs `mac/check-backup.sh`, `windows/check-backup.ps1` and `stacks/host/ha-restore-manual.py` against generated backups. Linux, as root (creates the user `rtest`, because the restore helper refuses root). Outside the zip, like the other tests.

```bash
python3 -m venv /opt/st && /opt/st/bin/pip install securetar==2026.10.0     # the library the restore helper uses on the Pi
apt-get install -y libarchive-tools                                       # bsdtar: the tar of macOS and Windows
sudo /opt/st/bin/python build.py /var/tmp/rs                              # fixtures
sudo python3 run.py ../.. /var/tmp/rs /opt/st/bin/python [<pwsh>]         # PASS/FAIL per case, exit 1 on any problem
```

- **Fixtures** (`build.py`): Pi-hole v6 Teleporter zip, Pi-hole v5 tar.gz (member names from memory of the v5 format, to confirm with a real export in the Pi 3 test), a zip with damaged member data, HA backups encrypted with SecureTar v3 and v2 (the real library, test key in the emergency kit format), a plain one, an HA OS style one with add-ons and folders, a truncated one, one whose backup.json is not JSON, one that says "not encrypted" but is, one with `..` and an absolute symlink under `data/`, a text file and an unrelated zip. Secret-looking values are canaries.
- **check-backup:** the macOS script runs under bash with `tar` pointing to bsdtar and `osascript` replaced by a stub that runs the same JavaScript in node; the PowerShell script runs under `pwsh` (PowerShell 7 on Linux, `SystemRoot` pointing to a folder whose `System32\tar.exe` is bsdtar). Checks: the expected RESULT and lines per file, exit codes, no canary, no full path, and **identical output from both scripts**. Not covered here: macOS's bash 3.2 (checked by reading: no arrays, no bash 4 features) and Windows PowerShell 5.1 (run the PowerShell part on Windows before a release).
- **ha-restore-manual:** key check with the right and a wrong key, restore of the v3, v2, plain and HA OS backups into an empty folder (tree compared with the source, `data/` stripped, other entries skipped), wrong key and truncated backup leave the folder empty, a non-empty or missing target is refused, the traversal backup is refused and writes nothing outside the target, usage, root refused, no canary and never the key in the output.
- Real Home Assistant backups (structure of `homeassistant.tar.gz`, `backup.json` fields of Core and HA OS backups) are confirmed in the Pi 3 rebuild test.
