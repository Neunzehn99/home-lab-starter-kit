#!/usr/local/bin/python3
# unifi-export mock test. Runs the Mac script (and the Windows script under pwsh, when installed) against
# mock.py and checks: GET only, only the allowlisted paths and query, the key never in a process's command
# line or environment, nor in any output; no canary secret in the output; removed field names listed;
# paging; 403, 404 and odd answers reported per endpoint; refusals. Linux, python3, openssl, curl, jq.
#
#   python3 run.py <kit folder>          [--impl sh|ps1|both]   (default: both if pwsh exists, else sh)
import hashlib, json, os, re, shutil, socket, subprocess, sys, time, uuid

KIT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else ""
IMPL = sys.argv[sys.argv.index("--impl") + 1] if "--impl" in sys.argv else ("both" if shutil.which("pwsh") else "sh")
HERE = os.path.dirname(os.path.abspath(__file__))
WORK = "/var/tmp/ut"
RECORD = False                                                       # make-win.py sets it
KEY = "Ut" + hashlib.sha256(b"unifi-key").hexdigest()[:30]          # 32 characters, like a console key
CANARY = []
def can(tag, n=12):
    v = "cnry" + tag + hashlib.sha256(tag.encode()).hexdigest()[:n]; CANARY.append(v); return v
def U(tag): return str(uuid.UUID(hashlib.md5(tag.encode()).hexdigest()))
LONG = "Lt" + hashlib.sha256(b"long").hexdigest()[:46]                # 48 token-like characters: masked

S1, S2 = U("site1"), U("site2")
PATHS = ["devices", "networks", "wifi/broadcasts", "firewall/zones", "firewall/policies", "dns/policies", "acl-rules",
         "wans", "vpn/servers", "vpn/site-to-site-tunnels", "traffic-matching-lists", "switching/lags", "switching/switch-stacks",
         "switching/mc-lag-domains"]
DETAILS = ["networks", "devices", "traffic-matching-lists"]
ENDPOINTS = PATHS + [p + "/{id}" for p in DETAILS]

def meta(): return {"origin": "USER_DEFINED"}
# List shapes follow a real console (Network 11.1.61): overview lists carry no secrets. Secrets are planted in
# detail answers and in the VPN lists to test the field removal, and in paths the script must never request.
def dev_detail(x):
    o = dict(x); o.update({"adoptedAt": "2026-01-02T03:04:05Z", "provisionedAt": "2026-01-02T03:05:00Z", "configurationId": "c1",
                           "uplink": {"deviceId": U("udm")}, "features": {"accessPoint": {}},
                           "interfaces": {"ports": [{"idx": 1, "state": "UP", "connector": "RJ45", "maxSpeedMbps": 2500, "speedMbps": 2500,
                                                     "poe": {"standard": "802.3at", "type": 2, "enabled": True, "state": "UP"}}],
                                          "radios": [{"wlanStandard": "802.11be", "frequencyGHz": 6, "channelWidthMHz": 160, "channel": 37}]},
                           "provisioning": {"sshPassword": can("devssh" + x["id"][:4], 8)}})
    return o
def data():
    d = {"/v1/info": {"applicationVersion": "11.1.61"},
         "/v1/sites": [{"id": S1, "internalReference": "default", "name": "Default"}, {"id": S2, "internalReference": "garage", "name": "Garage"}]}
    devs = [{"id": U("dev%d" % i), "macAddress": "f4:e2:c6:00:%02x:%02x" % (i // 256, i % 256), "ipAddress": "192.168.1.%d" % (i % 250 + 2),
             "name": "AP %d" % i, "model": "U7 Pro", "state": "ONLINE", "supported": True, "firmwareVersion": "8.1.113",
             "firmwareUpdatable": False, "features": ["accessPoint"], "interfaces": ["radios"]} for i in range(250)]
    devs[0]["name"] = "UDM Pro " + LONG
    devs.insert(0, {"id": U("udm"), "macAddress": "f4:e2:c6:aa:bb:cc", "ipAddress": "192.168.1.1", "name": "UDM Pro", "model": "UDM Pro",
                    "state": "ONLINE", "supported": True, "firmwareVersion": "4.3.6", "features": ["switching", "gateway"], "interfaces": ["ports"]})
    nets = [{"management": "GATEWAY", "id": U("lan"), "name": "Default", "enabled": True, "vlanId": 1, "metadata": meta(), "zoneId": U("zint"), "default": True},
            {"management": "GATEWAY", "id": U("iot"), "name": "IoT", "enabled": True, "vlanId": 20, "metadata": meta(), "zoneId": U("ziot"), "default": False}]
    def net_detail(n, third):
        o = dict(n); o.update({"dhcpGuarding": None, "isolationEnabled": n["name"] == "IoT", "cellularBackupEnabled": False, "internetAccessEnabled": True,
               "mdnsForwardingEnabled": False,
               "ipv4Configuration": {"autoScaleEnabled": False, "hostIpAddress": "192.168.%d.1" % third, "prefixLength": 24, "additionalHostIpSubnets": [],
                                     "dhcpConfiguration": {"mode": "SERVER", "ipAddressRange": {"start": "192.168.%d.100" % third, "stop": "192.168.%d.199" % third},
                                                           "leaseTimeSeconds": 86400, "domainName": "home.arpa", "radiusSecret": can("dhcp" + n["name"], 8)}},
               "ipv6Configuration": {"interfaceType": "PREFIX_DELEGATION", "prefixDelegationWanInterfaceId": U("wan1"),
                                     "clientAddressAssignment": {"slaacEnabled": True}}})
        return o
    wifi = [{"type": "STANDARD", "id": U("w1"), "name": "Home", "enabled": True, "metadata": meta(), "network": {"type": "SPECIFIC", "networkId": U("lan")},
             "securityConfiguration": {"type": "WPA2_PERSONAL", "presharedKeyNetworkIds": [U("iot")]}, "broadcastingFrequenciesGHz": [2.4, 5]},
            {"type": "IOT_OPTIMIZED", "id": U("w2"), "name": "IoT", "enabled": True, "metadata": meta(), "network": {"type": "SPECIFIC", "networkId": U("iot")},
             "securityConfiguration": {"type": "WPA3_PERSONAL"}, "broadcastingFrequenciesGHz": [2.4]},
            {"type": "STANDARD", "id": U("w3"), "name": "Guest", "enabled": False, "metadata": meta(), "securityConfiguration": {"type": "OPEN"}}]
    wifi_detail = {"type": "STANDARD", "id": U("w1"), "name": "Home", "securityConfiguration": {"type": "WPA2_PERSONAL", "passphrase": can("wifipass"),
                   "presharedKeys": [{"network": {"networkId": U("iot")}, "passphrase": can("ppsk")}]}}
    zones = [{"id": U("zint"), "name": "Internal", "networkIds": [U("lan")], "metadata": {"origin": "SYSTEM_DEFINED", "configurable": True}},
             {"id": U("ziot"), "name": "IoT", "networkIds": [U("iot")], "metadata": meta()}]
    pols = [{"id": U("p%d" % i), "enabled": True, "name": "Allow IoT to LAN %d" % i, "index": 10000 + i,
             "action": {"type": "ALLOW", "allowReturnTraffic": True}, "source": {"zoneId": U("ziot")},
             "destination": {"zoneId": U("zint"), "trafficFilter": {"type": "PORT", "portFilter": {"type": "TRAFFIC_MATCHING_LIST",
                             "trafficMatchingListId": U("tml1"), "matchOpposite": False}}},
             "ipProtocolScope": {"ipVersion": "IPV4_AND_IPV6"}, "loggingEnabled": False, "reportFlowEnabled": False, "metadata": meta()} for i in range(3)]
    tml = [{"id": U("tml1"), "name": "MQTT and HTTP", "type": "PORTS"}, {"id": U("tml2"), "name": "Cameras", "type": "IPV4_ADDRESSES"}]
    tml_detail = {U("tml1"): dict(tml[0], items=[{"type": "PORT_NUMBER", "value": 1883}, {"type": "PORT_NUMBER_RANGE", "start": 8080, "stop": 8090}]),
                  U("tml2"): dict(tml[1], items=[{"type": "SUBNET", "value": "192.168.20.0/28"}])}
    dns = [{"type": "A_RECORD", "id": U("dns1"), "enabled": True, "domain": "nas.home.arpa", "ipv4Address": "192.168.1.19"}]
    acl = [{"type": "IPV4", "id": U("acl1"), "enabled": True, "name": "cams", "description": "", "action": "BLOCK", "index": 0, "metadata": meta()}]
    wans = [{"id": U("wan1"), "name": "Internet 1"}]
    vpns = [{"type": "WIREGUARD", "id": U("vpn1"), "name": "Phones", "enabled": True, "metadata": meta(), "privateKey": can("wgkey"),
             "settings": {"presharedKey": can("wgpsk"), "listenPort": 51820, "tags": [], "extra": {}}}]   # an empty list and an empty object
    s2s = [{"type": "IPSEC", "id": U("s2s1"), "name": "Parents", "metadata": meta(), "auth": {"psk": can("ipsecpsk")}}]
    lags = [{"id": U("lag1"), "name": "Uplink LAG", "deviceId": U("udm"), "portIdxs": [9, 10]}]
    for s, devices in [(S1, devs), (S2, devs[:3])]:
        b = "/v1/sites/%s/" % s
        d.update({b + "devices": devices, b + "networks": nets, b + "wifi/broadcasts": wifi, b + "firewall/zones": zones,
                  b + "firewall/policies": pols, b + "dns/policies": dns, b + "acl-rules": acl, b + "wans": wans,
                  b + "vpn/servers": vpns, b + "vpn/site-to-site-tunnels": s2s, b + "traffic-matching-lists": tml,
                  b + "switching/lags": lags, b + "switching/switch-stacks": [],
                  # never requested by the script: a request for these fails the test
                  b + "clients": [{"name": can("client"), "macAddress": "aa:bb:cc:dd:ee:ff"}],
                  b + "radius/profiles": [{"name": "r", "secret": can("radius")}],
                  b + "hotspot/vouchers": [{"code": can("voucher")}],
                  b + "wifi/broadcasts/" + U("w1"): wifi_detail,
                  b + "firewall/policies/ordering": {"orderedFirewallPolicyIds": {"beforeSystemDefined": [], "afterSystemDefined": []}}})
        for i, n in enumerate(nets): d[b + "networks/" + n["id"]] = net_detail(n, 1 + 19 * i)
        for x in devices: d[b + "devices/" + x["id"]] = dev_detail(x)
        for k, v in tml_detail.items(): d[b + "traffic-matching-lists/" + k] = v
    d["/v1/sites/%s/dns/policies" % S2] = None                                   # 404 on this version
    d["/v1/sites/%s/vpn/site-to-site-tunnels" % S2] = {"_status": 403}           # no permission
    d["/v1/sites/%s/acl-rules" % S2] = {"_raw": {"error": "not a page"}}          # odd answer
    d["/v1/sites/%s/traffic-matching-lists" % S2] = None                         # list 404: no details
    d["/v1/sites/%s/networks/%s" % (S2, U("iot"))] = {"_status": 403}             # one detail refused
    return {k: v for k, v in d.items() if v is not None}

def allowed(dd):
    a = {"/proxy/network/integration/v1/info", "/proxy/network/integration/v1/sites"} | {
        "/proxy/network/integration/v1/sites/%s/%s" % (s, p) for s in (S1, S2) for p in PATHS}
    for k in dd:                                       # details of the ids in the network, device and list lists
        m = re.fullmatch(r"/v1/sites/[^/]+/(networks|devices|traffic-matching-lists)/[0-9a-f-]{36}", k)
        if m: a.add("/proxy/network/integration" + k)
    return a
WANT_REMOVED = ["sites[].endpoints.devices/{id}.items[].provisioning.sshPassword",
                "sites[].endpoints.networks/{id}.items[].ipv4Configuration.dhcpConfiguration.radiusSecret",
                "sites[].endpoints.vpn/servers.items[].privateKey", "sites[].endpoints.vpn/servers.items[].settings.presharedKey",
                "sites[].endpoints.vpn/site-to-site-tunnels.items[].auth.psk"]

def certs(d):
    for n in ("a", "b"):
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-days", "2",
                        "-subj", "/CN=unifi", "-keyout", "%s/%s.key" % (d, n), "-out", "%s/%s.pem" % (d, n)], check=True, capture_output=True)
    der = subprocess.run(["openssl", "x509", "-in", d + "/a.pem", "-outform", "DER"], capture_output=True, check=True).stdout
    return hashlib.sha256(der).hexdigest()

def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close(); return p

def run(impl, name, key=KEY, mod=None, out_exists=False, host=None, swap_after=None):
    d = os.path.join(WORK, impl, name); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    fp = certs(d); port = free_port(); dd = data()
    if mod: mod(dd)
    cfg = {"record": RECORD, "key": KEY, "data": dd, "log": d + "/requests.log", "cert": d + "/a.pem", "keyfile": d + "/a.key",
           "cert_b": d + "/b.pem", "keyfile_b": d + "/b.key", "port": port, "ready": d + "/ready", "swap_after": swap_after}
    json.dump(cfg, open(d + "/cfg.json", "w")); open(d + "/requests.log", "w").close()
    srv = subprocess.Popen([sys.executable, os.path.join(HERE, "mock.py"), d + "/cfg.json"])
    for _ in range(100):
        if os.path.exists(d + "/ready"): break
        time.sleep(0.05)
    out = d + "/unifi-export.json"
    if out_exists: open(out, "w").write("old\n")
    h = host or "127.0.0.1:%d" % port
    if impl == "sh": cmd = ["bash", os.path.join(KIT, "mac/unifi-export.sh"), h, out]
    else: cmd = ["pwsh", "-NoProfile", "-NonInteractive", "-File", os.path.join(KIT, "windows/unifi-export.ps1"), h, out]
    env = {"PATH": "/usr/local/bin:/usr/bin:/bin", "HOME": d, "LANG": "C.UTF-8"}
    p = subprocess.run(cmd, input=key + "\n", capture_output=True, text=True, env=env, timeout=600)
    srv.terminate(); srv.wait()
    reqs = [json.loads(l) for l in open(d + "/requests.log")]
    res = {"rc": p.returncode, "stdout": p.stdout, "stderr": p.stderr, "reqs": reqs, "out": out, "fp": fp, "dir": d, "allowed": allowed(dd)}
    open(d + "/stdout.txt", "w").write(p.stdout + "\n---- stderr\n" + p.stderr)
    return res

def common(r, probs, expect_rc):
    if r["rc"] != expect_rc: probs.append("exit code %d, expected %d: %s" % (r["rc"], expect_rc, r["stderr"].strip()[:300]))
    for q in r["reqs"]:
        if q["method"] != "GET": probs.append("non-GET request: %s %s" % (q["method"], q["path"]))
        if q["path"] not in r["allowed"]: probs.append("path not on the allowlist: " + q["path"])
        if q["query"] and not re.fullmatch(r"offset=\d+&limit=200", q["query"]): probs.append("unexpected query: " + q["query"])
        if q["key_in_procs"]: probs.append("API key visible in /proc: " + ", ".join(q["key_in_procs"]))
    blob = r["stdout"] + r["stderr"] + (open(r["out"]).read() if os.path.exists(r["out"]) else "")
    if KEY in blob: probs.append("API key in the output")
    leaked = [c for c in CANARY if c in blob]
    if leaked: probs.append("CANARY LEAK: " + ", ".join(leaked))
    if LONG in blob: probs.append("48-character token not masked")

def t_full(impl):
    r = run(impl, "U1-full"); probs = []; common(r, probs, 0)
    if not os.path.exists(r["out"]): return probs + ["no output file"], r
    o = json.load(open(r["out"]))
    if oct(os.stat(r["out"]).st_mode & 0o777) not in ("0o600",) and impl == "sh": probs.append("output mode %s" % oct(os.stat(r["out"]).st_mode & 0o777))
    if o["console"]["certificateSha256"] != r["fp"]: probs.append("certificate fingerprint %s, expected %s" % (o["console"]["certificateSha256"], r["fp"]))
    if o["console"]["applicationVersion"] != "11.1.61": probs.append("applicationVersion missing")
    if o["version"] != "1.1.0": probs.append("version %s" % o["version"])
    if sorted(o["removedFields"]) != sorted(WANT_REMOVED): probs.append("removedFields: %s" % o["removedFields"])
    if [s["site"]["id"] for s in o["sites"]] != [S1, S2]: probs.append("sites: %s" % [s["site"].get("id") for s in o["sites"]])
    e1, e2 = o["sites"][0]["endpoints"], o["sites"][1]["endpoints"]
    if list(e1) != ENDPOINTS or list(e2) != ENDPOINTS: probs.append("endpoint order: %s" % list(e1))
    if e1["devices"]["totalCount"] != 251 or len(e1["devices"]["items"]) != 251: probs.append("paging: %s items of %s" % (len(e1["devices"].get("items", [])), e1["devices"].get("totalCount")))
    if len({x["id"] for x in e1["devices"]["items"]}) != 251: probs.append("paging: duplicate or missing devices")
    if e1["devices"]["items"][1]["name"] != "UDM Pro [masked]": probs.append("masking: " + e1["devices"]["items"][1]["name"])
    # details: one GET per id, in list order, masked and cleaned like everything else
    if e1["devices/{id}"].get("totalCount") != 251 or [x["id"] for x in e1["devices/{id}"]["items"]] != [x["id"] for x in e1["devices"]["items"]]:
        probs.append("device details: %s" % e1["devices/{id}"].get("status"))
    elif e1["devices/{id}"]["items"][1]["name"] != "UDM Pro [masked]" or e1["devices/{id}"]["items"][0]["interfaces"]["ports"][0]["poe"]["standard"] != "802.3at":
        probs.append("device details content")
    nd = e1["networks/{id}"]
    if nd.get("status") != "ok" or nd["items"][1]["ipv4Configuration"]["dhcpConfiguration"].get("ipAddressRange") != {"start": "192.168.20.100", "stop": "192.168.20.199"}:
        probs.append("network details: %s" % nd.get("status"))
    td = e1["traffic-matching-lists/{id}"]
    if td.get("status") != "ok" or td["items"][0]["items"][1] != {"type": "PORT_NUMBER_RANGE", "start": 8080, "stop": 8090}: probs.append("list details: %s" % td.get("status"))
    if e1["switching/lags"].get("totalCount") != 1 or e1["switching/switch-stacks"] != {"status": "ok", "totalCount": 0, "items": []}: probs.append("switching lists")
    for k in ("networks", "devices", "traffic-matching-lists"):
        n = sum(1 for q in r["reqs"] if re.fullmatch(r".*/sites/%s/%s/[0-9a-f-]{36}" % (S1, k), q["path"]))
        if n != e1[k]["totalCount"]: probs.append("%s: %d detail requests for %d items" % (k, n, e1[k]["totalCount"]))
    if any(q["query"] for q in r["reqs"] if re.fullmatch(r".*/(networks|devices|traffic-matching-lists)/[0-9a-f-]{36}", q["path"])): probs.append("query on a detail request")
    want2 = {"dns/policies": "not available on this version", "vpn/site-to-site-tunnels": "no permission (HTTP 403)", "acl-rules": "unexpected answer (not a page)",
             "switching/mc-lag-domains": "not available on this version", "traffic-matching-lists": "not available on this version",
             "traffic-matching-lists/{id}": "list not available", "networks/{id}": "no permission (HTTP 403)"}
    for k, v in want2.items():
        if e2[k]["status"] != v: probs.append("site 2 %s: %s" % (k, e2[k]))
    if e1["wifi/broadcasts"]["items"][0]["securityConfiguration"].get("presharedKeyNetworkIds") != [U("iot")]: probs.append("presharedKeyNetworkIds was removed")
    if e1["wifi/broadcasts"]["items"][0]["securityConfiguration"]["type"] != "WPA2_PERSONAL": probs.append("security type lost")
    if e1["vpn/servers"]["items"][0]["settings"] != {"listenPort": 51820, "tags": [], "extra": {}}: probs.append("vpn settings: %s" % e1["vpn/servers"]["items"][0]["settings"])
    n = sum(1 for q in r["reqs"] if q["path"].endswith(S1 + "/devices"))
    if n != 2: probs.append("devices fetched in %d requests, expected 2 pages" % n)
    if "Delete the API key" not in r["stdout"]: probs.append("no reminder to delete the key")
    return probs, r

def t_toomany(impl):
    def mod(d):
        b = "/v1/sites/%s/" % S1
        d[b + "devices"] = [dict(d[b + "devices"][1], id=U("many%d" % i)) for i in range(501)]
    r = run(impl, "U8-too-many-details", mod=mod); probs = []; common(r, probs, 0)
    if not os.path.exists(r["out"]): return probs + ["no output file"], r
    e1 = json.load(open(r["out"]))["sites"][0]["endpoints"]
    if e1["devices/{id}"] != {"status": "more than 500 items, details skipped"}: probs.append("devices/{id}: %s" % e1["devices/{id}"])
    if any(re.search(r"/sites/%s/devices/[0-9a-f-]{36}$" % S1, q["path"]) for q in r["reqs"]): probs.append("device details requested above the limit")
    return probs, r

def t_badkey(impl):
    r = run(impl, "U2-wrong-key", key="Wr" + "x" * 30); probs = []; common(r, probs, 1)
    if os.path.exists(r["out"]): probs.append("output written despite a rejected key")
    if "rejected the API key" not in r["stderr"]: probs.append("no clear message for a rejected key")
    if len(r["reqs"]) != 1: probs.append("%d requests after a 401, expected 1" % len(r["reqs"]))
    return probs, r

def t_oldversion(impl):
    r = run(impl, "U3-no-integration-api", mod=lambda d: d.pop("/v1/info")); probs = []; common(r, probs, 1)
    if os.path.exists(r["out"]): probs.append("output written without the API")
    if "Network 9.4 or later" not in r["stderr"]: probs.append("no version hint")
    return probs, r

def t_pin(impl):
    r = run(impl, "U4-certificate-changes", swap_after=1); probs = []; common(r, probs, 1)
    if os.path.exists(r["out"]): probs.append("output written although the certificate changed")
    if r["reqs"]: probs.append("%d request(s) answered with the changed certificate" % len(r["reqs"]))
    return probs, r

def t_exists(impl):
    r = run(impl, "U5-output-exists", out_exists=True); probs = []; common(r, probs, 2)
    if open(r["out"]).read() != "old\n": probs.append("existing output overwritten")
    if r["reqs"]: probs.append("requests made although the output exists")
    return probs, r

def t_badhost(impl):
    r = run(impl, "U6-bad-address", host="127.0.0.1;touch /tmp/x"); probs = []; common(r, probs, 2)
    if r["reqs"]: probs.append("requests made with a bad address")
    return probs, r

def t_badkeyformat(impl):
    r = run(impl, "U7-key-format", key='abc"def'); probs = []; common(r, probs, 2)
    if r["reqs"]: probs.append("requests made with a malformed key")
    return probs, r

def static():
    probs = []
    sh = open(os.path.join(KIT, "mac/unifi-export.sh")).read(); ps = open(os.path.join(KIT, "windows/unifi-export.ps1")).read()
    calls = re.findall(r"^[^#\n]*\bcurl\s+-.*$", sh, re.M)
    if len(calls) != 1 or "--config -" not in calls[0]: probs.append("sh: %d curl request lines, expected one reading its header from stdin" % len(calls))
    if "-X GET" not in sh or re.search(r"-X (POST|PUT|PATCH|DELETE)|--data|\s-d\s|--upload-file|\s-T\s", sh): probs.append("sh: request is not GET only")
    if re.findall(r"HttpMethod\.\w+", ps) != ["HttpMethod.Get"]: probs.append("ps1: methods %s" % re.findall(r"HttpMethod\.\w+", ps))
    if re.search(r"Invoke-(WebRequest|RestMethod)|WebClient|PostAsync|PutAsync|DeleteAsync|PatchAsync", ps): probs.append("ps1: another HTTP path")
    sp = re.search(r'SITE_PATHS="([^"]*)"', sh).group(1).split()
    pp = re.findall(r"'([^']+)'", re.search(r"\$SitePaths = @\(([^)]*)\)", ps, re.S).group(1))
    if sp != PATHS or pp != PATHS: probs.append("endpoint lists differ: sh %s, ps1 %s" % (sp, pp))
    sd = re.search(r'DETAIL_PATHS="([^"]*)"', sh).group(1).split()
    pd = re.findall(r"'([^']+)'", re.search(r"\$DetailPaths = @\(([^)]*)\)", ps, re.S).group(1))
    if sd != DETAILS or pd != DETAILS: probs.append("detail lists differ: sh %s, ps1 %s" % (sd, pd))
    for n, v in (("sh", re.search(r"^MAXDETAILS=(\d+)$", sh, re.M)), ("ps1", re.search(r"^\$MaxDetails = (\d+)$", ps, re.M))):
        if not v or v.group(1) != "500": probs.append("%s: detail limit is not 500" % n)
    f1 = re.search(r"^FIELDS='([^']*)'", sh, re.M).group(1); f2 = re.search(r"^\$Fields = '([^']*)'", ps, re.M).group(1)
    t1 = re.search(r"^TOKEN='([^']*)'", sh, re.M).group(1); t2 = re.search(r"^\$Token = '([^']*)'", ps, re.M).group(1)
    if f1 != f2 or t1 != t2: probs.append("field or token patterns differ between sh and ps1")
    return probs

def main():
    global KIT
    sp = static(); print("%-31s %s" % ("static (both scripts)", "PASS" if not sp else "FAIL"))
    for x in sp: print("       - " + x)
    TESTS = [t_full, t_toomany, t_badkey, t_oldversion, t_pin, t_exists, t_badhost, t_badkeyformat]
    total = len(sp); outs = {}
    for impl in (["sh", "ps1"] if IMPL == "both" else [IMPL]):
        for t in TESTS:
            probs, r = t(impl)
            print("%-4s %-26s %s" % (impl, t.__name__[2:], "PASS" if not probs else "FAIL"))
            for x in probs: print("       - " + x)
            total += len(probs)
            if t is t_full and os.path.exists(r["out"]): outs[impl] = r["out"]
    if len(outs) == 2:
        a, b = (json.load(open(outs[i])) for i in ("sh", "ps1"))
        for x in (a, b): x.pop("generated", None); x["console"].pop("address", None); x["console"].pop("certificateSha256", None)
        same = json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)
        print("sh = ps1 (canonical JSON, without time, address and certificate) %s" % ("PASS" if same else "FAIL")); total += 0 if same else 1
    print("problems: %d" % total)
    sys.exit(1 if total else 0)

if __name__ == "__main__":
    main()
