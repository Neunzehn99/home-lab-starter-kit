---
tags: [homelab, setup]
phase: 3
---

# 03 Router

First of three short visits to the router: everything that doesn't depend on the Pi. Visit 2 (the Pi's reservation, needs the Pi on the network after its first boot) is in Phase 4, visit 3 (the DNS server, needs a working Pi-hole) in Phase 6. About 25 minutes with a FRITZ!Box; with another router plan for more, because the menu paths are worked out on the way. Rules: [[Start here]]. Next: [[Setup/04 Flash and first boot]].

**Module · Needs:** `pi-base` (3.1, 3.3, 3.4), needs `admin`; `router` (3.2, 3.5, 3.6), needs `vault`. 3.1 runs if either is chosen.

## Your router

Every router step in this kit (3.1 to 3.6, 4.3, A.2, R.7, 6.6 and D.4) says what to reach and why in its **Goal** line. The menu paths are for a FRITZ!Box, the tested case. This section has no values of its own, so it reads the same before rendering and in docs mode.

**With a FRITZ!Box** (`ROUTER_KIND=fritzbox`): use the paths as written. Compare the model and FRITZ!OS version from 3.1 with the tested ones in [[Setup/Hardware]]; menus move between models and versions, and labels differ (examples are named in the steps). If a menu isn't where the note says, ask for a screenshot instead of guessing.

**With any other router** (`ROUTER_KIND=other`):

1. Find the model and firmware version (label on the device, or the router's status page) and record them in [[Setup/Progress]].
2. For each step, research where its setting lives in the manufacturer's documentation for that model and version. Say which source you used and how sure you are; community sources only as a second opinion. If the router can't do something a step needs (for example a DHCP reservation or a local DNS server setting), say so and offer the alternative the step names.
3. Ask the user how they want to work through the router steps, and follow their choice:
   - **Screenshots:** before the first one, name what must never be captured (Wi-Fi and VPN keys, passwords, the public IP address, serial numbers) and ask to crop or black out anything like that.
   - **Description:** the user reads out menu names and options; you guide by the researched path.
   - **API:** only an official, local API of the router. Read-only first; the key or password is typed at a hidden prompt or comes from the password manager, never in the chat, a file or a command line. Changes are made in the web UI by default; a change through the API needs the user's OK for that exact change, and its result is checked in the UI.
4. Every change still follows the step: the user's OK first, the stated DNS downtime where DNS is affected, and afterwards the check: the entry opened again and the value read back.
5. Record the menu paths that worked in [[Network]] and in [[Kit Feedback]], so the next owner with the same router gets them.

## Opening the router

The user opens the router's address in a browser and logs in (1Password `Router`; with `ROUTER_CHANGES=no` there is no such item, and the router's owner logs in). Give the address alone in a code box:

```text
http://{{ROUTER_IP}}
```

There are no direct links to single pages: on a FRITZ!Box (FRITZ!OS 8.51, tested) a page address opened directly leads back to the login page, so every step gives the menu path from the start page. Claude gives the path and the value for every field of a step at once; the user clicks. Never drive the router with a browser tool. After **every** Apply, Save or OK: open the same entry or page again from the menu and read the value back; FRITZ!OS sometimes drops a change on the first Apply. Never ask the user to reload the page; a step that only checks a setting closes its dialog with Cancel. Provider-managed routers may lock some settings.

## A router that is not the user's to change

`ROUTER_CHANGES=no` in [[Setup/Progress]]: a shared household, a landlord's or a locked provider router. Nothing in the router is changed by this setup, with one exception that its owner must agree to: the Pi's reservation in 4.3 (adopt: A.2 of [[Setup/04A Adopt existing Pi]]). What follows from it:

| Step | With `ROUTER_CHANGES=no` |
|---|---|
| 3.1 | As written (reading only) |
| 3.2, 3.5, 3.6 | Not done: the `router` module can't be chosen (the renderer refuses it) |
| 3.3 | Reading only: look up the DHCP pool, change nothing |
| 3.4 | No new reservation: the admin computer keeps `{{CLIENT_IP}}` through a reservation that already exists, or through a static address on the computer itself |
| 4.3 (adopt: A.2) | The one change. If the router's owner doesn't allow it either, there is no prepared path: the way forward is a fixed address on the Pi itself, outside the pool and agreed with the router's owner, as 4.3 says |
| 6.6 | Not done: the router keeps handing out its own DNS server, and only devices whose DNS server is set by hand use Pi-hole (6.7) |

Tick the steps that are not done as `- [-] x.y skipped (ROUTER_CHANGES=no)`. A step that is skipped for two reasons (its module was not chosen, rule 14 of [[Start here]], and `ROUTER_CHANGES=no`) names the module, as rule 14 says; one reason in the tick is enough.

## 3.1 Model and version

- **Goal:** the router's exact model and firmware version are known, so the right menu paths and documentation are used.
- **How:** ask for a screenshot of the router's overview or status page rather than a typed model name (a wrong model has gone unnoticed until a screenshot showed the page header). Before it, ask the user to crop the picture to the model and version lines or to black out the public IP address and any serial number.
- **FRITZ!Box:** the model and FRITZ!OS version are on the Overview page and under System → Update.
- **Record** both in [[Setup/Progress]] (Hardware profile) and in [[Network]] (TODO line). FRITZ!Box: compare with the tested models in [[Setup/Hardware]] and say so if this one is a first run.

## 3.2 Updates

- **Goal:** the router runs its current firmware and installs security updates by itself. It is the only device that faces the internet.
- **FRITZ!Box:** System → Update → FRITZ!OS version: install a pending update first (the router restarts; the internet is gone for a few minutes, so announce it). Then Auto-Update: "Install all updates automatically" (or the highest level offered).
- **Other router:** the firmware update page and its automatic update setting. If the provider updates the router (often the case with cable), record that in [[Network]] instead.
- **Check:** once the router is back, open the update page again from the menu: the version shown is the current one and the automatic setting is still on.

## 3.3 Address plan and DHCP pool

- **Goal:** the router hands out automatic addresses only from the decided pool, and `{{PI_IP}}` and `{{CLIENT_IP}}` are **outside** it, so no other device can ever get them.
- **FRITZ!Box:** Home Network → Network → Network Settings → IPv4 settings (button "IPv4 settings" at the bottom).
- **Other router:** the LAN or DHCP server page with the range of addresses it hands out.

Compare with [[Setup/Progress]] (Decisions on site):
- DHCP range: the decided pool (`DHCP_POOL`, if recorded: `{{DHCP_POOL}}`).
- Router address and subnet: unchanged unless the design conversation decided otherwise.
- **Local DNS server** (the DNS server the router hands to devices): leave it for now (Phase 6).

If the pool changed, devices keep their old address until they renew; that's fine.

**With `ROUTER_CHANGES=no`:** only read the range and compare it with `DHCP_POOL`. If `{{PI_IP}}` or `{{CLIENT_IP}}` is inside it, say what that means (until its reservation exists, another device can be given that address) and record the owner's decision under Deviations.

**Adopt:** `{{PI_IP}}` is the old Pi's address. If it is inside the pool, shrink the pool so it is outside (not with `ROUTER_CHANGES=no`: that comes first, so the pool is only read and the owner's decision recorded, as the paragraph above says); the Pi keeps its address (its reservation follows in [[Setup/04A Adopt existing Pi]] A.2).

**Rebuild or adopt with Pi-hole as the home's DHCP server** ([[Setup/Progress]], Existing Pi; also with a container swap): DHCP moves to the router now, while the old Pi-hole still answers name lookups. In this order:
1. Old Pi-hole web UI → Settings → DHCP: note the fixed address assignments (static leases), which devices and addresses, and tell Claude only how many there are.
2. Old Pi-hole: turn the DHCP server **off** and save (v5: untick "DHCP server enabled", Save; v6: untick DHCP server, Save & Apply).
3. Router, same page as above: **DHCP server on** with the decided pool, **Local DNS server** the old Pi's address (ad blocking keeps working; a rebuild changes it in R.7) → Apply, then open the page again from the menu and read both values back. Do this within a few minutes of step 2; devices keep their current address until their lease runs out, so nobody notices.
4. Each device from step 1 gets its fixed address in the router once it appears in the device list (the reservation setting of 3.4).

## 3.4 The admin computer's fixed address

- **Goal:** the admin computer always has `{{CLIENT_IP}}`. Claude's SSH users on the Pi accept only this address; if the computer ever has another one, Claude's access fails with "Permission denied" instead of a clear error.

How it keeps the address was decided in 1.5 (`CLIENT_IP_HELD` in [[Setup/Progress]]: `{{CLIENT_IP_HELD}}`).

**`reservation`** (the router always gives this computer the same address):
- **FRITZ!Box:** Home Network → Network → Network Connections tab → the admin computer's entry (by name; compare its address with step 1.3) → edit (pencil) → "Always assign this network device the same IPv4 address" on, address `{{CLIENT_IP}}` → OK. On some models (seen on a 6690 Pro with FRITZ!OS 8.51) the setting is in the device's details on the Home Network tab and is called "Assign permanent IPv4 address".
- **Other router:** the DHCP reservation (also called static lease, fixed or reserved address) for this computer. If the router has no reservations: use `static` instead, and change `CLIENT_IP_HELD` in 1.6 before rendering, or record the change under Deviations.
- **Check:** open the entry again; it shows the setting with `{{CLIENT_IP}}`. With `ROUTER_CHANGES=no`: check only. Open the existing reservation, read that it shows `{{CLIENT_IP}}`, and close the dialog with Cancel.

**`static`** (the address is typed in on the computer itself): nothing changes in the router. Check on the computer that the address is `{{CLIENT_IP}}` with the home network's subnet mask and the router `{{ROUTER_IP}}` as gateway (Windows: Settings → Network & internet → the adapter → IP assignment; Mac: System Settings → Network → the service → Details → TCP/IP). The address must be outside the DHCP pool or also reserved in the router; otherwise the router can give it to another device. A static address also means the computer's DNS server is typed in by hand: 6.7 covers that.

If the admin computer's current address is not `{{CLIENT_IP}}` after a new reservation, make it take the new one. **Mac:** System Settings → Network → Ethernet or Wi-Fi → Details → TCP/IP → Renew DHCP Lease, then check the IPv4 address shown there. **Windows:**

- **Where:** PowerShell (normal).

```powershell
# Renew this PC's address from the router and show it
ipconfig /renew | Out-Null; Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -eq "Dhcp" } | Select-Object InterfaceAlias, IPAddress
```

- **Expect:** `{{CLIENT_IP}}`. If not: disconnect and reconnect the network (or restart the PC) and run the box again.

## 3.5 Hardening

- **Goal:** nothing in the home network is reachable from the internet, the router's own login is strong, and the Wi-Fi uses current encryption.

One row at a time. The first column is what to reach on any router; the second is where it is on a FRITZ!Box.

| Goal | FRITZ!Box |
|---|---|
| No port forwarding and no exposed host (DMZ), for IPv4 and IPv6 | Internet → Permit Access → Port Sharing: list empty, no "exposed host" |
| Devices can't open ports by themselves (UPnP, PCP, NAT-PMP port mapping off) | Same page, each device: Independent port sharing **not allowed** (some versions have one "Disable" switch for all) |
| The router's own web UI is not reachable from the internet; no vendor cloud or remote management account unless the user knowingly wants one | Internet → Permit Access → FRITZ!Box Services: internet access via HTTPS **off**; no MyFRITZ! account |
| Wi-Fi with WPA2 + WPA3 (or WPA3); WPS **off** | Wi-Fi → Security |
| Admin login with a strong, generated password (1Password `Router`); a second confirmation for important changes if the router offers one | System → FRITZ!Box Users; "Confirmation" for important changes on |
| The router's own security overview read through, if it has one: nothing open from the internet that can't be explained | Diagnostics → Security. Provider-managed routers (TR-069) show a management connection that only the provider controls: note it in [[Network]], it's accepted |

**Other router:** for a setting the router doesn't have, say so and record it in [[Network]]; for one it has but that can't be switched off (for example a provider's remote management), record it as accepted with the reason.

**FRITZ!Box extras:**

| Where on the FRITZ!Box | Setting |
|---|---|
| Internet → Filters → Lists → Global Filter Settings | Stealth mode on |
| Home Network → Network → Network Settings | Leave on, needed if Home Assistant's FRITZ!Box integration is added later: "Permit access for apps" (TR-064) and "Transmit status information over UPnP" |

Tick the router checklist in [[Network]].

## 3.6 Optional extras

- **Goal:** the extras agreed in Phase 1 are set up, each only if the router offers it.

| Extra | Goal | FRITZ!Box |
|---|---|---|
| Router as time server | The Pi can ask the router for the time, which works without internet (`NTP_SERVER={{ROUTER_IP}}` in Phase 5) | Home Network → Network → Network Settings → Time server: "Use FRITZ!Box as time server in the home network" on |
| Guest Wi-Fi for cloud-only devices | Devices that only need the cloud sit in a separate network that can't reach the home network. They use the router's DNS, not Pi-hole (unfiltered), and Home Assistant can't reach them locally | Wi-Fi → Guest Access: private guest access on, WPA2 + WPA3, "Guest devices may communicate with each other" off. Some FRITZ!Box models have frozen when Apple devices joined the guest network: if that happens, keep Apple devices on the main Wi-Fi |
| Block outgoing calls | Only with a router that has telephony and no landline phone in use: nobody can run up call charges (toll fraud) | Telephony → Call Handling → Call Blocking → Outgoing: block all outgoing numbers |

**Other router:** an extra the router doesn't offer is left out; say so and record it.

Record the choices in [[Network]] and [[Decisions]].
