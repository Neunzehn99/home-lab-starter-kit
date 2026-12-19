---
tags: [homelab, setup]
phase: 12
---

# 12 Admin computer hardening

The admin computer holds Claude Desktop, the 1Password SSH agent and the only access path to the home lab, so it gets the same care as the Pi: the everyday account becomes a standard user, admin rights come from a separate account. About 35 minutes. Rules: [[Start here]]. Use the part for the admin computer's system (`PC_OS` in [[Setup/Progress]]): [[#Windows]] or [[#macOS]].

**Module · Needs:** `harden-pc`, needs `admin`; always part of `MODE=new`.

**Why last, and why today:** done earlier, its admin prompts would interrupt every install. The cost: until this phase the everyday account is an administrator, so malware or a bad installer would get admin rights without a prompt. This is an accepted risk only for the setup day ([[Decisions]]). **The setup is not complete until the last step (12.9) passes**; [[Setup/Progress]] says so, and Claude raises it at the start of every chat until it's done.

## Windows

Windows Home has no BitLocker management, no Remote Desktop host and no Group Policy editor; the steps below work on Home and Pro.

### 12.1 Admin account

- **Where:** PC, **PowerShell as administrator** (Start → "PowerShell" → right-click → Run as administrator). The password is the 1Password item `PC admin`; type it when asked (nothing is shown).

```powershell
# Create the local admin account pcadmin and list the members of the Administrators group
New-LocalUser -Name "pcadmin" -FullName "PC admin" -Password (Read-Host -AsSecureString "Password for pcadmin"); Add-LocalGroupMember -SID S-1-5-32-544 -Member "pcadmin"; Get-LocalGroupMember -SID S-1-5-32-544
```

- **Run once:** a second run fails with "user pcadmin already exists" and "already a member" and then prints the list; nothing changes. If the first run was interrupted after the password prompt, look at the list before deciding anything.
- **Expect:** the list shows `pcadmin` and the everyday account. Note the everyday account's exact `Name` from that list (a Microsoft account looks like `<PC>\name` or `MicrosoftAccount\name@example.com`). The group is addressed by its SID because its name depends on the Windows language ("Administratoren" on German Windows).

### 12.2 Test the admin account

Sign out, sign in as `pcadmin` once (the first sign-in takes a minute), sign out, back into the everyday account. Continue only if that sign-in worked; otherwise the next step could leave the PC without a working admin.

### 12.3 Demote the everyday account

- **Where:** PC, **PowerShell as administrator** (the prompt now asks for the `pcadmin` password: that prompt is the protection from now on). Replace `<exact name from 12.1>`.

```powershell
# Remove the everyday account from the Administrators group and list what is left
Remove-LocalGroupMember -SID S-1-5-32-544 -Member "<exact name from 12.1>"; Get-LocalGroupMember -SID S-1-5-32-544
```

- **Run once:** a second run reports that the account is not a member and prints the list; nothing changes. Never run it with another name "to be sure": removing `pcadmin` here would leave the PC without a usable administrator.
- **Expect:** only `pcadmin` (and the built-in Administrator, which is disabled). Sign out and in again so the change applies.

### 12.4 UAC and Remote Assistance

- Start → "Change User Account Control settings" → slider to the top, **Always notify**.
- Start → "Allow remote access to your computer" (`SystemPropertiesRemote.exe`) → untick **Allow Remote Assistance connections to this computer**.

### 12.5 Windows Security

Start → Windows Security:

| Page | Setting |
|---|---|
| Virus & threat protection → Manage settings | Real-time protection **on**, Cloud-delivered protection **on**, **Tamper Protection on** |
| App & browser control → Reputation-based protection | Check apps and files **on**, SmartScreen for Microsoft Edge **on**, Potentially unwanted app blocking **on** (block apps and downloads) |
| Firewall & network protection | Domain, Private and Public network: firewall **on** |
| Device security | If "Device encryption" is offered (Home) or BitLocker (Pro): note it in [[Open Tasks]] with the recovery key going to 1Password; enabling it is a separate decision |

### 12.6 Network profile

Settings → Network & internet → Ethernet (or Wi-Fi) → Network profile type **Public**: stricter than Private (no discovery, no file sharing); SSH to the Pi and Claude work fine. Private only if the PC must share files or a printer.

### 12.7 Updates

Settings → Windows Update → Check for updates, install everything, restart if asked. Later, now and then, in PowerShell as administrator: `winget upgrade --all`.

### 12.8 Check

- **Where:** PC, PowerShell (normal).

```powershell
# Defender, firewall, network profile, and whether this account is still an administrator
Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled, IsTamperProtected; Get-NetFirewallProfile | Select-Object Name, Enabled; Get-NetConnectionProfile | Select-Object Name, NetworkCategory; "admin group membership: " + [bool](whoami /groups | Select-String -Pattern 'S-1-5-32-544')
```

- **Expect:** `True` / `True`, all three profiles `True`, category `Public`, `admin group membership: False`.

### 12.9 Everything still works as a standard user

After signing out and in (12.3), check:
1. `ssh-add -l` lists the keys; `ssh {{PI_HOST}} true` works.
2. Claude reads one Home Assistant state (and `pi_report health`, if installed).
3. With off-PC copies (10.5): the tasks ran at this sign-in:

```powershell
# Last run of the off-PC copy tasks after the sign-in as a standard user
Get-ScheduledTask -TaskName "Home Lab - *" | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult
```

- **Expect:** `LastRunTime` after the latest sign-in, `LastTaskResult 0`.

Then: set **Setup: complete** in [[Setup/Progress]] with the date, tick the Windows table in [[Admin computer]], and record the date in [[Decisions]]. From now on, normal working rules apply ([[Claude Setup]], project instructions); [[Start here]] stays as the record of how the setup was done.

## macOS

Settings names are from current macOS (System Settings); if one isn't where the step says, ask for a screenshot. The admin password prompts from step 12.3 on ask for the `macadmin` account.

### 12.1 Admin account (macOS)

System Settings → **Users & Groups** → **Add User** (asks for the current password):

| Field | Value |
|---|---|
| New account / user type | **Administrator** |
| Full name | `Mac admin` |
| Account name | `macadmin` |
| Password | From 1Password `PC admin` |

Created this way (in System Settings, by an account that can unlock the disk), the new account can also unlock FileVault.

- **Where:** Mac, Terminal.

```bash
# Check that macadmin is an administrator and can unlock the disk (secure token)
dseditgroup -o checkmember -m macadmin admin; sysadminctl -secureTokenStatus macadmin 2>&1 | grep -o 'Secure token is [A-Z]*'
```

- **Expect:** `yes macadmin is a member of admin`, `Secure token is ENABLED`.

### 12.2 Test the admin account (macOS)

Log out (Apple menu → Log Out), log in as `macadmin` once (skip the Apple Account sign-in and the other setup screens), log out, back into the everyday account. Continue only if that worked.

### 12.3 Demote the everyday account (macOS)

System Settings → Users & Groups → the ⓘ next to the everyday account → **Allow this user to administer this computer: off** → confirm with `macadmin` and its password. Log out and in again.

- **Where:** Mac, Terminal.

```bash
# Is this account still an administrator?
dseditgroup -o checkmember -m "$USER" admin
```

- **Expect:** `no {{PC_USER}} is NOT a member of admin`. From now on every admin prompt asks for `macadmin`: that prompt is the protection.

### 12.4 FileVault (macOS)

System Settings → Privacy & Security → **FileVault**. If it's off: Turn On → "Create a recovery key and do not use my iCloud account" → store the recovery key in a new 1Password item `Mac FileVault recovery key` → continue; encryption runs in the background. If it's already on: make sure the recovery key (or the iCloud recovery) is known, and record which in [[Admin computer]].

### 12.5 Firewall (macOS)

System Settings → Network → **Firewall: on** → Options → **Enable stealth mode: on**. "Block all incoming connections" stays off (not needed; SSH to the Pi and Claude are outgoing).

### 12.6 Sharing, AirDrop, Gatekeeper, lock screen (macOS)

| Where | Setting |
|---|---|
| General → Sharing | Every service **off** (File Sharing, Screen Sharing, Remote Login, Remote Management, Media Sharing, Printer Sharing, Internet Sharing, Bluetooth Sharing, Content Caching) |
| General → AirDrop & Handoff | AirDrop: **Contacts Only** |
| Privacy & Security → Allow applications from | **App Store & Known Developers** |
| Lock Screen | Require password after screen saver begins or display is turned off: **Immediately** |

### 12.7 Updates (macOS)

General → Software Update → ⓘ next to Automatic updates: everything **on** (download, install macOS updates, install application updates from the App Store, install Security Responses and system files). Install pending updates. Homebrew programs: `brew upgrade` now and then; apps installed with Homebrew into Applications (1Password, Raspberry Pi Imager) update themselves, because a standard user can't write to Applications.

### 12.8 Check (macOS)

- **Where:** Mac, Terminal.

```bash
# FileVault, firewall, stealth mode, Gatekeeper, and whether this account is still an administrator
fdesetup status; /usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate; /usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode; spctl --status; dseditgroup -o checkmember -m "$USER" admin
```

- **Expect:** `FileVault is On.` (or encryption in progress), firewall `enabled`, stealth mode `on`, `assessments enabled`, `no {{PC_USER}} is NOT a member of admin`.

### 12.9 Everything still works as a standard user (macOS)

- **Where:** Mac, Terminal.

```bash
# The 1Password agent, the SSH login to the Pi and Homebrew, as a standard user
SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock ssh-add -l; ssh {{PI_HOST}} true && echo "ssh ok"; brew --version | head -1
```

- **Expect:** the three keys, `ssh ok`, a Homebrew version.
- Claude reads one Home Assistant state (and `pi_report health`, if installed).

Then: set **Setup: complete** in [[Setup/Progress]] with the date, tick the macOS table in [[Admin computer]], and record the date in [[Decisions]]. From now on, normal working rules apply ([[Claude Setup]], project instructions); [[Start here]] stays as the record of how the setup was done.
