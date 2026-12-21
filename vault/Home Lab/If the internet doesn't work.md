---
tags: [homelab, household]
updated: {{TODAY}}
---

# If the internet doesn't work

For everyone in the household. Print this page and keep it near the router. Back to [[Home Lab]].

**Symptom:** websites don't open on any device ("server not found"), but the Wi-Fi is connected. Usually the small server (Raspberry Pi) that answers name lookups is down.

1. **Restart the Pi:** unplug its power cable, wait 10 seconds, plug it back in. Wait 2 minutes and try again.
2. **Still broken?** Switch the router back to answering names itself:
   - On a computer or phone in the home network, open **http://{{ROUTER_IP}}** (type the numbers; a name like "fritz.box" may not work right now)
   - Log in with the {{ROUTER_NAME}} password (ask {{OWNER}} if you don't have it)
   - Find the setting **Local DNS server** (the DNS server the router gives to all devices) and change `{{PI_IP}}` to `{{ROUTER_IP}}`, then **Apply** or **Save**. On a FRITZ!Box: Home Network → Network → Network Settings → **IPv4 settings**. On another router: TODO (the path from [[Network]], written in here before printing)
   - Open the same page again from the menu and check that the field now shows `{{ROUTER_IP}}` (the router sometimes drops a change on the first try; if so, enter it again)
   - Turn Wi-Fi off and on again on your devices (or restart them)
3. **Tell {{OWNER}}.** Ad blocking is off until the Pi works again and the setting is changed back to `{{PI_IP}}`.

If the Wi-Fi itself is gone or the router lights look wrong, the problem is the router or the provider, not the Pi.
