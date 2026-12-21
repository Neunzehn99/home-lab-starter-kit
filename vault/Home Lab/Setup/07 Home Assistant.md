---
tags: [homelab, setup]
phase: 7
---

# 07 Home Assistant

Start Home Assistant, onboard it with the right time zone, set backups, create Claude's user and token, register the phone app. About 30 minutes. Rules: [[Start here]]. Details: [[Home Assistant]]. Next: [[Setup/08 Claude access on the Pi]].

**Module · Needs:** `ha`, needs `pi-base`.

**Adopt** ([[Setup/Progress]], Existing Pi): Home Assistant not there before: every step as written. **Adopted container** (`{{HA_CONTAINER}}`, config in `{{HA_CONFIG}}`, its compose file stays where it was): 7.0, 7.1, 7.2 and 7.2a are skipped and replaced by the check below; 7.3: check the table instead of setting it up (as the Rebuild paragraph there says; the emergency kit in `HA owner` was compared in A.1); 7.4 to 7.7 as written (phones are already registered in 7.6). Never run `docker compose up` in `~/stacks/homeassistant` for an adopted container. Its updates happen in its own compose folder, outside the kit for now: record that under Open questions.

```bash
# Adopted Home Assistant: show its state, image, restart policy, network and stop timeout (changes nothing)
docker ps --filter name='^{{HA_CONTAINER}}$' --format '{{.Names}}: {{.Status}}, {{.Image}}' && docker inspect -f 'restart: {{.HostConfig.RestartPolicy.Name}}, network: {{.HostConfig.NetworkMode}}, stop timeout: {{.Config.StopTimeout}}' {{HA_CONTAINER}}
```

- **Expect (adopted):** `Up`, restart `unless-stopped` or `always`, network `host` (or a published port 8123), stop timeout ideally `120`. The owner logs in at `http://{{PI_IP}}:8123` with 1Password `HA owner`; Settings → About shows the version: record it under Existing Pi. A missing stop timeout or another restart policy is noted under Open questions, not changed now.

**Rebuild:** with **Rebuild: yes** and a Home Assistant backup recorded in [[Setup/Progress]], 7.0 comes before 7.1 and 7.2a replaces 7.2; 7.3 to 7.6 then check and adjust what the restore brought back.

## 7.0 Put the backup in place (rebuild only)

Home Assistant offers a restore at its first start only if its config folder holds nothing but `backups`. This puts the checked backup there before 7.1 starts Home Assistant for the first time.

**Windows** (PowerShell, normal):
```powershell
# Create the empty config folder on the Pi and copy the checked Home Assistant backup into its backups folder
$ErrorActionPreference = "Stop"; $b = @(Get-ChildItem "$env:USERPROFILE\Backups\{{PI_HOST}}\pre-rebuild\*.tar"); if ($b.Count -ne 1) { throw "expected exactly one .tar in pre-rebuild, found $($b.Count)" }; ssh {{PI_HOST}} "mkdir -p ~/stacks/homeassistant/config/backups"; if ($LASTEXITCODE -ne 0) { throw "ssh failed" }; scp $b[0].FullName "{{PI_HOST}}:stacks/homeassistant/config/backups/"; if ($LASTEXITCODE -ne 0) { throw "scp failed" }; "sent $($b[0].Name)"
```

**macOS** (Terminal):
```bash
# Create the empty config folder on the Pi and copy the checked Home Assistant backup into its backups folder
set -- "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Home Lab Backups/{{PI_HOST}}/pre-rebuild/"*.tar; [ $# -eq 1 ] && [ -f "$1" ] || { echo "expected exactly one .tar in pre-rebuild"; false; } && ssh {{PI_HOST}} "mkdir -p ~/stacks/homeassistant/config/backups" && scp "$1" {{PI_HOST}}:stacks/homeassistant/config/backups/ && echo "sent $(basename "$1")"
```

- **Where:** Pi session.

```bash
# The config folder must hold only backups; show the backup's hash to compare with Setup/Progress
ls -A ~/stacks/homeassistant/config; sha256sum ~/stacks/homeassistant/config/backups/*.tar
```

- **Run once, before 7.1:** the copy box belongs before Home Assistant's first start. Once 7.1 has run, the config folder is no longer empty and a restore is no longer offered: don't send the backup again, go to [[Runbooks#Restore Home Assistant by hand]] instead.
- **Expect:** only `backups`, and the hash recorded in R.3. Anything else in the folder: stop and find out why before 7.1.

## 7.1 Start and check

- **Where:** Pi session.

```bash
# Start Home Assistant, show the digest of the image it runs and its stop timeout
cd ~/stacks/homeassistant && docker compose up -d && sleep 20 && docker image inspect --format '{{index .RepoDigests 0}}' "$(docker inspect -f '{{.Image}}' homeassistant)" && grep 'image:' compose.yml && docker inspect -f '{{.Config.StopTimeout}}' homeassistant
```

- **Expect:** digest `ghcr.io/home-assistant/home-assistant@sha256:03c0f60f...` matching the `image:` line, stop timeout `120`. The box itself returns after about 20 seconds; Home Assistant needs longer to answer in the browser (7.2). (A newer image from R.6: its digest as recorded under Deviations.)
- Known gap: Docker's own service stops after 90 seconds at a system shutdown, shorter than HA's 2 minutes. Harmless in daily use; noted in [[Open Tasks]].

## 7.2 Onboarding

Open Home Assistant in the browser. The first start takes a few minutes (5 to 10 on a Raspberry Pi 3 or an SD card); reload until the onboarding page appears.

```text
http://{{PI_IP}}:8123
```

1. Create the owner account: name as the user likes, username and password from 1Password `HA owner`.
2. Location: the home address or just the town; **time zone `{{TZ}}`**, units metric, currency as the user likes.
3. Analytics: the user's choice. Devices found automatically: skip for now.

**What is there without anyone adding it.** Onboarding sets up a few integrations by itself (seen on 2026.12: Shopping list, Radio Browser and Google Translate text-to-speech; the last two use internet services when they are used). Home Assistant may also set up **Google Cast** and **Thread** on its own when it sees such devices on the network (the firewall allows mDNS from the home network). None of this is a fault. Don't add anything else now; step 11.5 lists what is there for the [[Home Assistant]] note.

Bluetooth: off on the host, so HA has none; ignore a Bluetooth discovery if it appears.

## 7.2a Restore instead of onboarding (rebuild only)

Open Home Assistant in the browser (reload until the welcome page appears):

```text
http://{{PI_IP}}:8123
```

1. Choose **Restore from backup** instead of creating a new home (the wording differs between versions). Choose the backup listed from this system; if none is listed, upload the same file from `pre-rebuild`.
2. Restore the Home Assistant settings and history (everything offered). Enter the encryption key: the user copies it from the emergency kit in the 1Password item `HA owner`, with the hyphens.
3. Start the restore. Home Assistant restarts by itself; this takes several minutes (on a Pi 3 longer). Reload until the login page appears, then log in with the **old** owner account (1Password `HA owner`, R.4).

- **If the welcome page offers no restore, the key is refused, or the restore ends on the onboarding page again:** stop. A refused key: check that the emergency kit is the one from R.4 (an older kit if the key changed after the backup). Otherwise the manual restore in [[Runbooks#Restore Home Assistant by hand]], after the user's OK.

Then check, and fix with the user:

| Where | What |
|---|---|
| Settings → System → General | Time zone `{{TZ}}` |
| Settings → System → Network | Home Assistant URL (local network): `http://{{PI_IP}}:8123` if it still shows the old address |
| Settings → System → Repairs | Work through every item. Integrations that used a dropped add-on (for example MQTT with the Mosquitto add-on) fail: remove them or point them at the replacement decided in step 1.5 |
| Settings → Devices & services | Integrations asking to sign in again (cloud services with rotating tokens) |
| Settings → Devices & services | Bluetooth: remove it if it came back (the host has none) |

Record in [[Setup/Progress]]: restored, backup date, what was removed or repointed.

## 7.3 Automatic backups

Settings → System → Backups → automatic backups (Configure / Set up; the button's name differs between versions). The page directly:

```text
http://{{PI_IP}}:8123/config/backup/overview
```

| Field | Value |
|---|---|
| Schedule | Daily, **custom time `{{HA_BACKUP_TIME}}`** (not "System optimal") |
| Backups to keep | 3 |
| Content | Settings and history (Home Assistant data) |
| Location | This system |
| Encryption | On |

HA shows an **emergency kit** (the encryption key): download it and attach the file to the 1Password item `HA owner` (Edit → add file), then delete the download. Without it no backup can be restored. Then Settings → System → Backups → **Backup now** once, with the automatic backup settings (the default choice in the dialog).

- **Expect:** the backup list shows an entry of today on **This system**, of type **Automatic** (Backup now with the automatic settings makes an automatic backup, not a "Manual" one), named like `Automatic backup <version>`. One or two entries a minute apart are both normal: saving the schedule can start a backup of its own. A size of some tens of kilobytes is plausible for a fresh install; that the file can really be restored is proven in 10.3 and in the restore test, not here. Phase 10 makes a fresh backup before the first pull, because this one is older than Claude's user, its token and the automations.

**Rebuild:** the restore brought the old backup settings and the old key back, so the emergency kit in `HA owner` stays valid. Check the table above instead of setting it up: schedule and custom time, keep 3, content, encryption on, and **This system** as the only location (network storage from HA OS doesn't exist here; remove it if listed). Then **Backup now** once.

## 7.4 User for Claude

Settings → People → **Add person**. The page directly:

```text
http://{{PI_IP}}:8123/config/person
```

These are two dialogs, one after the other (labels as on Home Assistant 2026.12; if a label differs, ask what the user sees). The second opens only when the switch in the first is turned on.

| Dialog | Field | Value |
|---|---|---|
| 1. Add person | Name | `Claude MCP` |
| 1. Add person | Allow login | on: this opens the dialog "Add user" |
| 2. Add user | Display name | `Claude MCP` (filled in already) |
| 2. Add user | Username | `claude-mcp` |
| 2. Add user | Password, Confirm password | From 1Password `HA claude-mcp` |
| 2. Add user | Local access only | on |
| 2. Add user | Administrator | on |

Finish with **Create** in the second dialog, then **Add** in the first. Check: open the person again; it shows the user `claude-mcp`. Close without saving.

This also creates a person "Claude MCP" without devices: harmless. Claude needs administrator rights to read and change automations; its writes still need the user's OK each time.

## 7.5 Token for Claude

In a **private browser window**, open the page below and log in as `claude-mcp`. It leads to the profile's **Security** tab (by hand: profile, bottom left → Security). There: Long-lived access tokens → **Create token**, name `ha-mcp-{{PI_HOST}}`.

```text
http://{{PI_IP}}:8123/profile/security
```

The token is shown once: copy it into the 1Password item `HA MCP token` (password field), then close the private window. Never paste the token into a chat or a note.

## 7.6 Phone app

On the phone, on the home Wi-Fi: install **Home Assistant** (App Store or Play Store) → server `http://{{PI_IP}}:8123` (enter it by hand if it isn't found) → log in with the owner account → allow notifications.

Check: Settings → Devices & services → **Mobile App** lists the phone. The push automations in Phase 9 use `notify.notify`, which exists only after this step. Keep it to one phone; with several, the automations need `notify.mobile_app_<phone>`.

**Rebuild:** phones registered with the old system came back with the restore. Open the app; if `{{PI_IP}}` is not the old address, change the server address in the app (Settings → Companion app → the server → Internal connection URL). With several phones, the Phase 9 automations need `notify.mobile_app_<phone>`.

## 7.7 Commit

- **Where:** Pi session.

```bash
# Record Home Assistant in the config repo
cd ~/stacks && ./save.sh "Home Assistant"
```

- **Expect:** as in 6.8: maybe the sudo password, `not present, skipped` lines for files of later phases, then a commit or `No changes.`. `No changes.` is normal: the compose file was committed in 5.11 and Home Assistant's config folder is not in git (it is covered by the backups of 7.3).
