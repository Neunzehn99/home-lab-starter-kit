#!/usr/local/bin/python3
# Fixtures for the setup-base.sh tests: a fake Pi as a file tree plus the stub's state.
# Reuses Fx and base() from tests/audit/build.py for /etc (users, sudoers, sshd, secrets with canaries).
import importlib.util, json, os, re, shutil, subprocess
_spec = importlib.util.spec_from_file_location("audit_build", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audit", "build.py"))
audit = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(audit)

OWNER = "kitadmin"
SITE = {"PI_HOST": "testpi", "PI_USER": OWNER, "PI_IP": "192.168.1.2", "LAN_CIDR": "192.168.1.0/24", "CLIENT_IP": "192.168.1.20", "ADMIN_IPS": "192.168.1.21", "ADMIN_ALLOW": "%s@192.168.1.20 %s@192.168.1.21" % (OWNER, OWNER),
        "ROUTER_IP": "192.168.1.1", "ROUTER_NAME": "FRITZ!Box", "ROUTER_KIND": "fritzbox", "ROUTER_CHANGES": "yes", "CLIENT_IP_HELD": "reservation", "DHCP_POOL": "192.168.1.50-192.168.1.200", "MCP_SUBNET": "172.30.50.0/24", "CLAUDE_HA_UID": "950", "TZ": "Europe/Berlin", "PC_OS": "windows",
        "PC_USER": "alex", "VAULT": "Notes", "OWNER": "Alex", "OP_VAULT": "Home Lab", "HA_BACKUP_TIME": "05:00",
        "MODULES": "vault admin pi-base router pihole ha claude-ha reports backups harden-pc", "PIHOLE_CONTAINER": "pihole",
        "HA_CONTAINER": "homeassistant", "HA_CONFIG": "/home/%s/stacks/homeassistant/config" % OWNER, "TODAY": "2026-12-16"}
PI4 = "raspberrypi,4-model-b\0brcm,bcm2711\0"
PI3 = "raspberrypi,3-model-b\0brcm,bcm2837\0"
UUID = "0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
HOSTCOPY = ["alternatives", "pam.d", "security", "nsswitch.conf", "login.defs", "ld.so.cache", "ld.so.conf", "ld.so.conf.d",
            "environment", "default/locale", "localtime", "gitconfig"]

def render(text, mode, modules=None):
    v = dict(SITE, MODE=mode)
    if modules is not None: v["MODULES"] = modules
    v.setdefault("VAULT_PATH", "C:/Users/alex/Notes"); v["KIT_VERSION"] = "2.0.0-test"
    v["CLAUDE_ALLOW"] = "".join(" %s@%s" % (u, v["CLIENT_IP"]) for m, u in (("reports", "claude-ro"), ("claude-ha", "claude-ha")) if m in v["MODULES"].split())
    for k, x in v.items(): text = text.replace("{{%s}}" % k, x)
    left = re.findall(r"\{\{[A-Z_]+\}\}", text)
    if left: raise SystemExit("unrendered placeholders: %s" % left)
    return text

class Pi:
    def __init__(self, name, mode, compat=PI4, modules=None):
        x = audit.base(name, OWNER)
        self.name = name; self.mode = mode; self.compat = compat; self.fx = x; self.modules = modules
        self.files = dict(x.files); self.modes = dict(x.modes)
        # secrets that must never reach host/pre-adopt or git
        self.secrets = [x.L("psk"), x.L("hash"), x.c("salt"), x.L("keyblob"), x.c("keycomment"), x.c("history"), x.L("hostkey"), x.c("ssid")]
        self.f("etc/group", "root:x:0:\nadm:x:4:%s\nsudo:x:27:%s\ndocker:x:988:\n%s:x:1000:\nnogroup:x:65534:\n" % (OWNER, OWNER, OWNER))
        self.f("etc/default/ufw", "IPV6=yes\n")
        self.f("boot/firmware/cmdline.txt", "console=serial0,115200 console=tty1 root=PARTUUID=abcd1234-02 rootfstype=ext4 fsck.repair=yes rootwait\n")
        self.f("boot/firmware/config.txt", "dtparam=audio=on\n[all]\n")
        self.f("etc/sudoers.d/010_pi-nopasswd", "%s ALL=(ALL) NOPASSWD: ALL\n" % OWNER, 0o440)
        self.setup = {"STORAGE": "usb-sata", "USB_ID": "14b0:0206", "UAS_QUIRK": "yes", "TRIM": "rule", "TRIM_LIMIT": "2147450880",
                      "NET": "ethernet", "BLUETOOTH": "off", "NTP_SERVER": "192.168.1.1", "CONFIRMED_UNTESTED": "no", "KEEP": "", "LAN_PORTS": ""}
        self.state = {
            "units": {"ssh.service": dict(enabled="enabled", active="active"),
                      "avahi-daemon.service": dict(enabled="enabled", active="active"), "avahi-daemon.socket": dict(enabled="enabled", active="active"),
                      "wpa_supplicant.service": dict(enabled="enabled", active="active"), "serial-getty@ttyS0.service": dict(enabled="enabled", active="active"),
                      "fstrim.timer": dict(enabled="enabled", active="active"), "systemd-journald.service": dict(enabled="static", active="active"),
                      "systemd-timesyncd.service": dict(enabled="enabled", active="active")},
            "packages": {"ca-certificates": "1.0", "openssh-server": "1.0"},
            "upgradable": ["libc6"],
            "nm": [{"name": "Wired connection 1", "uuid": UUID, "type": "802-3-ethernet", "device": "eth0", "dns": [], "ignore": "no"}],
            "rootsrc": "/dev/sda2", "rootdisk": "sda", "route_dev": "eth0",
            "ss": ["tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:*", "tcp LISTEN 0 128 [::]:22 [::]:*", "udp UNCONN 0 0 0.0.0.0:5353 0.0.0.0:*",
                   "udp UNCONN 0 0 0.0.0.0:68 0.0.0.0:*", "tcp LISTEN 0 4096 127.0.0.1:631 0.0.0.0:*"],
            "docker": {"containers": [], "images": []}, "ufw": {"active": False, "rules": [], "defaults": {}, "logging": "low"}}
        self.stubs = ["systemctl", "systemd-run", "nmcli", "apt-get", "dpkg-query", "dpkg", "docker", "ufw", "sshd", "visudo", "usermod",
                      "dpkg-deb", "curl", "gpg", "rpi-eeprom-update", "udevadm", "findmnt", "lsblk", "ss", "ip", "nft"]
    def f(self, path, content, mode=0o644): self.files[path] = content; self.modes[path] = mode
    def rm(self, path): self.files.pop(path, None); self.modes.pop(path, None)
    def conf(self, **kw): self.setup.update(kw)

    def write(self, kit, d):
        shutil.rmtree(d, ignore_errors=True)
        r = os.path.join(d, "root")
        for top in ["etc", "home", "boot/firmware", "var/lib/home-lab-kit", "var/backups/home-lab-kit", "etc/apt/sources.list.d", "etc/apt/keyrings",
                    "etc/apt/apt.conf.d", "etc/ssh/sshd_config.d", "etc/sudoers.d", "etc/udev/rules.d", "etc/systemd/system"]:
            os.makedirs(os.path.join(r, top), exist_ok=True)
        for p in HOSTCOPY:
            s = "/etc/" + p; t = os.path.join(r, "etc", p)
            if os.path.isdir(s): shutil.copytree(s, t, symlinks=True, dirs_exist_ok=True)
            elif os.path.exists(s): os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(s, t)
        for p, c in self.files.items():
            t = os.path.join(r, p); os.makedirs(os.path.dirname(t), exist_ok=True)
            open(t, "w").write(c); os.chmod(t, self.modes[p])
        # the kit, rendered for this Pi, as unpacked in Setup/04
        st = os.path.join(r, "home", OWNER, "stacks")
        for dp, dn, fn in os.walk(os.path.join(kit, "stacks")):
            for f in fn:
                src = os.path.join(dp, f); rel = os.path.relpath(src, os.path.join(kit, "stacks")); t = os.path.join(st, rel)
                os.makedirs(os.path.dirname(t), exist_ok=True)
                open(t, "w").write(render(open(src).read(), self.mode, self.modules))
        open(os.path.join(st, "host", "setup.conf"), "w").write("".join("%s=%s\n" % kv for kv in self.setup.items()))
        subprocess.run(["chown", "-R", "1000:1000", os.path.join(r, "home", OWNER)], check=True)
        json.dump(self.state, open(os.path.join(d, "state.json"), "w"), indent=1)
        json.dump({"name": self.name, "mode": self.mode, "stubs": self.stubs, "secrets": self.secrets, "compat": self.compat},
                  open(os.path.join(d, "meta.json"), "w"), indent=1)

def fresh(name="fresh", mode="new", compat=PI4, modules=None):
    return Pi(name, mode, compat, modules)

NO_HA = "vault admin pi-base pihole reports backups harden-pc"
def messy(name="messy", modules=None):
    x = Pi(name, "adopt", modules=modules)
    x.conf(STORAGE="sd", USB_ID="", UAS_QUIRK="no", TRIM="none", TRIM_LIMIT="", NTP_SERVER="")
    s = x.state
    s["rootsrc"], s["rootdisk"] = "/dev/mmcblk0p2", "mmcblk0"
    s["packages"].update({"docker-ce": "5:29.1.2", "docker-ce-cli": "5:29.1.2", "containerd.io": "2.2.0", "docker-compose-plugin": "2.40.3",
                          "git": "1.0", "curl": "1.0", "gnupg": "1.0", "ufw": "0.36", "rpi-connect-lite": "2.7"})
    s["units"]["docker.service"] = dict(enabled="enabled", active="active")
    s["upgradable"] = ["docker-ce", "libc6"]
    s["nm"][0].update(dns=["127.0.0.1"], ignore="yes")
    s["docker"] = {"containers": [{"name": "pihole", "image": "pihole/pihole:2025.11.0", "running": True, "health": "healthy", "ports": []}], "images": []}
    s["ufw"] = {"active": True, "rules": ["allow 445/tcp"], "defaults": {}, "logging": "low"}
    s["ss"] += ["tcp LISTEN 0 32 0.0.0.0:53 0.0.0.0:*", "udp UNCONN 0 0 0.0.0.0:53 0.0.0.0:*", "tcp LISTEN 0 200 0.0.0.0:80 0.0.0.0:*",
                "tcp LISTEN 0 100 0.0.0.0:1883 0.0.0.0:*", "tcp LISTEN 0 50 0.0.0.0:445 0.0.0.0:*"]
    x.f("etc/resolv.conf", "nameserver 127.0.0.1\n")
    x.f("etc/apt/sources.list.d/docker.list", "deb [arch=arm64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable\n")
    x.f("etc/apt/keyrings/docker.asc", "-----BEGIN PGP PUBLIC KEY BLOCK-----\nold\n")
    x.f("etc/docker/daemon.json", '{"log-driver": "journald"}\n')
    x.f("etc/systemd/journald.conf.d/size.conf", "[Journal]\nSystemMaxUse=50M\n")
    x.f("etc/passwd", x.files["etc/passwd"] + "bob:x:1001:1001:Bob:/home/bob:/bin/bash\n")
    x.rm("etc/ssh/sshd_config.d/50-cloud-init.conf")
    return x

def trixie_dio(name="trixie-dio"):
    """Debian 13 with Debian's own Docker, as on the Pi of run A (2026-12-20): docker.io is split into
    docker.io, docker-cli and docker-buildx, and docker-buildx owns a file that docker-buildx-plugin ships."""
    x = messy(name)
    s = x.state
    for p in ("docker-ce", "docker-ce-cli", "containerd.io", "docker-compose-plugin", "rpi-connect-lite"): s["packages"].pop(p)
    s["packages"].update({"docker.io": "26.1.5", "docker-cli": "26.1.5", "docker-buildx": "0.13.1", "docker-compose": "2.26.1", "containerd": "1.7.24", "runc": "1.1.15"})
    s["upgradable"] = ["libc6"]
    s["owns"] = {"/usr/bin/docker": "docker-cli", "/usr/libexec/docker/cli-plugins/docker-buildx": "docker-buildx",
                 "/usr/libexec/docker/cli-plugins/docker-compose": "docker-compose", "/usr/bin/containerd": "containerd", "/usr/bin/runc": "runc",
                 "/usr/share/zsh/vendor-completions/_docker": "docker-cli"}
    s["debfiles"] = {"docker-ce": ["/usr/bin/dockerd", "/usr/bin/docker-proxy", "/usr/lib/systemd/system/docker.service"],
                     "docker-ce-cli": ["/usr/bin/docker", "/usr/share/zsh/vendor-completions/_docker"],
                     "containerd.io": ["/usr/bin/containerd", "/usr/bin/runc", "/usr/bin/ctr"],
                     "docker-buildx-plugin": ["/usr/libexec/docker/cli-plugins/docker-buildx"],
                     "docker-compose-plugin": ["/usr/libexec/docker/cli-plugins/docker-compose"],
                     "docker-ce-rootless-extras": ["/usr/bin/rootlesskit"]}
    s["docker"]["containers"].append({"name": "oneshot", "image": "busybox:1.37", "running": False, "restart": "no", "ports": []})
    x.rm("etc/apt/sources.list.d/docker.list"); x.rm("etc/apt/keyrings/docker.asc")
    return x

def run_a(name="run-a"):
    """The firewall and module shape of the Pi of run A (2026-12-20): no ha and no claude-ha, UFW already active with
    SSH and Samba allowed from anywhere, the adopted Pi-hole publishing its web UI on port 80."""
    x = messy(name, NO_HA)
    s = x.state
    s["ufw"] = {"active": True, "rules": ["allow 22/tcp", "allow 445/tcp", "allow from 192.168.1.0/24 to any port 1883 proto tcp", "deny 23/tcp",
                                          "allow from 10.9.0.0/24 to any port 9100 proto tcp"], "defaults": {}, "logging": "low"}
    s["docker"]["containers"][0]["ports"] = ["0.0.0.0:80->80/tcp", "[::]:80->80/tcp", "0.0.0.0:53->53/tcp", "0.0.0.0:53->53/udp"]
    return x

def wifi(name="wifi"):
    x = Pi(name, "adopt")
    x.state["route_dev"] = "wlan0"
    return x

def docker_stopped(name="dstop"):
    x = Pi(name, "adopt")
    x.state["packages"].update({"docker-ce": "5:29.1.2", "docker-ce-cli": "5:29.1.2", "containerd.io": "2.2.0", "ufw": "0.36"})
    x.state["units"]["docker.service"] = dict(enabled="enabled", active="inactive")
    x.f("etc/apt/sources.list.d/docker.sources", "Types: deb\n")
    return x
