# setup-base.sh mock test (adopt and new)

Runs `stacks/host/setup-base.sh` and `check-base.sh` against fake Pis. Linux only, as root (private mount namespace via `unshare -m`; outside it only `/var/tmp/ad`, `/var/lib/home-lab-kit` and `/var/backups/home-lab-kit` are touched, the last two as empty mount points).

```bash
sudo python3 run.py ../..        # the kit folder; PASS/FAIL per case, exit 1 on any problem
```

- **Fixtures** (`build.py`): a fresh Pi (MODE=new), a messy Pi (MODE=adopt: Pi-hole container, docker.list, different daemon.json and journald drop-in, avahi, rpi-connect-lite, NOPASSWD, password login, no AllowUsers, a second login user, UFW active with an extra rule, ports 80, 445, 1883), a Pi on Wi-Fi, a Pi with Docker stopped, a Pi 3. `/etc` comes from `tests/audit/build.py` (`base()`), including its secret canaries. The kit is rendered into `~/stacks` as after Setup/04.
- **Stub** (`stub.py`): one stateful stand-in for systemctl, nmcli, apt-get, dpkg-query, docker, ufw, sshd and the rest. Changing calls update `state.json`, so a second run sees the first. `sshd -T` is computed from the files (assumption: the first AllowUsers wins). An unplanned call fails the case. `git` and `runuser` are the real tools.
- **N0 regression:** MODE=new must behave exactly like `baseline/setup-base-before-adopt.sh` (the version before the adopt slice): same output, same calls, same final files, all four stages, dry and real. Delete the baseline and these two cases once the slice is accepted on a real Pi, or keep them as long as MODE=new must not change.
- **Adopt cases:** snapshot (two commits, tags, no secrets, never twice, stages refused without it), base (exact held list, only additive calls, nothing else changed, idempotent), single accepts, DNS group (wrong code refused, right code in order with the Pi-hole health check, stale code refused), KEEP (kept list, code changes), docker.repo, sshd (held, accepted, earlier drop-in wins and is restored, existing AllowUsers kept), sudo, ufw (undecided ports stop it, kit ports refused, closed: removes rules, Docker ports, second firewall), Wi-Fi guard, Docker stopped (no docker call), a kit-built Pi adopted (nothing changes), check-base.sh with KEEP, a Pi 3 without bootloader EEPROM, refused options.
- Needs: python3 at `/usr/local/bin/python3` (shebangs), git, util-linux `unshare`. The audit test must still pass after changes to `tests/audit/build.py`.
