#!/usr/local/bin/python3
# Builds the audit.sh fixtures: a fake file tree, stub answers, canaries and the expected findings.
import hashlib, json, os, re, shutil, subprocess, sys

# Arguments are read only when run as a script; tests/adopt imports Fx and base() from here.
if __name__ == "__main__":
    AUDIT = sys.argv[1]
    OUT = sys.argv[2]
    FMT = re.search(r"^  fmt='(.*)'$", open(AUDIT).read(), re.M).group(1)
    FMT2 = re.search(r"^  fmt2='(.*)'$", open(AUDIT).read(), re.M).group(1)
    NFMT = re.search(r"^  nfmt='(.*)'$", open(AUDIT).read(), re.M).group(1)
SHA = lambda s: hashlib.sha256(s.encode()).hexdigest()

class Fx:
    def __init__(self, name):
        self.name = name; self.files = {}; self.modes = {}; self.canaries = []
        self.spec = {"cmds": {}, "units": {}, "packages": {}, "timers": [], "crontabs": {}, "procs": []}
        self.expected = []; self.have = []; self.owner = None; self.uids = {}
        self.meminfo_kb = 3884000; self.repos = []
    def c(self, src):            # short canary (survives the mask: tests the logic)
        v = "cnry%s%s" % (self.name, src); self.canaries.append(v); return v
    def L(self, src):            # long canary (48 chars: tests the mask)
        v = ("Lc" + SHA(self.name + src))[:48].replace("a", "Q"); self.canaries.append(v); return v
    def f(self, path, content, mode=0o644): self.files[path] = content; self.modes[path] = mode
    def cmd(self, c, k, v): self.spec["cmds"].setdefault(c, {})[k] = v
    def unit(self, u, act="active", file="enabled"): self.spec["units"][u] = [act, file]
    def pkg(self, **kw):
        for k, v in kw.items(): self.spec["packages"][k.replace("_", "-").replace("--", ".")] = v

def base(S, owner, code="trixie", arch="arm64", pretty=None):
    x = Fx(S); x.owner = owner
    pretty = pretty or {"trixie": "Debian GNU/Linux 13 (trixie)", "bookworm": "Debian GNU/Linux 12 (bookworm)",
                        "bullseye": "Debian GNU/Linux 11 (bullseye)"}[code]
    num = {"trixie": "13", "bookworm": "12", "bullseye": "11"}[code]
    x.f("etc/os-release", 'PRETTY_NAME="%s"\nNAME="Debian GNU/Linux"\nVERSION_ID="%s"\nVERSION_CODENAME=%s\nID=debian\n' % (pretty, num, code))
    x.f("etc/rpi-issue", "Raspberry Pi reference 2025-11-24\n")
    x.f("etc/hostname", "testpi\n")
    x.spec["arch"] = arch
    x.f("etc/passwd", "root:x:0:0:root:/root:/bin/bash\ndaemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin\n"
        "systemd-network:x:998:998:systemd Network Management:/:/usr/sbin/nologin\n"
        "%s:x:1000:1000:%s:/home/%s:/bin/bash\nnobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin\n" % (owner, x.c("gecos"), owner))
    x.f("etc/group", "root:x:0:\nadm:x:4:%s\nsudo:x:27:%s\ndocker:x:988:%s\n%s:x:1000:\nnogroup:x:65534:\n" % (owner, owner, owner, owner))
    x.f("etc/shadow", "root:*:20000:0:99999:7:::\ndaemon:*:20000:0:99999:7:::\nsystemd-network:!*:20000::::::\n"
        "%s:$y$j9T$%s$%s:20000:0:99999:7:::\nnobody:*:20000:0:99999:7:::\n" % (owner, x.c("salt"), x.L("hash")), 0o640)
    x.f("etc/sudoers", "Defaults env_reset\n# %s\nroot ALL=(ALL:ALL) ALL\n%%sudo ALL=(ALL:ALL) ALL\n"
        "%%adm ALL=(root) /usr/bin/journalctl %s\n@includedir /etc/sudoers.d\n" % (x.c("sudocomment"), x.c("sudocmd")), 0o440)
    x.f("etc/sudoers.d/README", "# %s\n" % x.c("sudoreadme"), 0o440)
    x.f("etc/ssh/sshd_config", "Include /etc/ssh/sshd_config.d/*.conf\n# %s\nBanner /etc/%s\nSubsystem sftp internal-sftp\n" % (x.c("sshcomment"), x.c("banner")))
    x.f("etc/ssh/sshd_config.d/50-cloud-init.conf", "PasswordAuthentication no\n")
    x.f("etc/ssh/ssh_host_ed25519_key", x.L("hostkey") + "\n", 0o600)
    x.f("etc/resolv.conf", "nameserver 192.168.1.1\n")
    x.f("etc/fstab", "proc /proc proc defaults 0 0\nPARTUUID=%s-01 /boot/firmware vfat defaults 0 2\n"
        "PARTUUID=%s-02 / ext4 defaults,noatime,%s 0 1\n" % (x.c("partuuid"), x.c("partuuid2"), x.c("fstabopt")))
    x.f("etc/crontab", "SHELL=/bin/sh\nPATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin\n# %s\n"
        "17 * * * * root cd / && run-parts --report /etc/cron.hourly\n" % x.c("crontabcomment"))
    x.f("etc/cron.d/e2scrub_all", "30 3 * * 0 root test -e /run/systemd/system || SERVICE_MODE=1 /usr/lib/x86_64-linux-gnu/e2fsprogs/e2scrub_all_cron %s\n" % x.c("crond"))
    x.f("etc/NetworkManager/system-connections/%s.nmconnection" % x.c("connfile"),
        "[connection]\nid=%s\n[wifi-security]\npsk=%s\n" % (x.c("ssid"), x.L("psk")), 0o600)
    x.f("home/%s/.ssh/authorized_keys" % owner, "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI%s %s\n" % (x.L("keyblob"), x.c("keycomment")), 0o600)
    x.f("home/%s/.bash_history" % owner, "export TOKEN=%s\n" % x.c("history"), 0o600)
    x.unit("ssh.service"); x.unit("NetworkManager.service")
    x.pkg(unattended_upgrades="2.12")
    x.spec["default_target"] = "multi-user.target"
    x.spec["timers"] = ["apt-daily.timer", "apt-daily-upgrade.timer", "dpkg-db-backup.timer", "logrotate.timer", "man-db.timer"]
    x.spec["sshd_T"] = {"port": "22", "permitrootlogin": "without-password", "passwordauthentication": "no",
                        "kbdinteractiveauthentication": "no", "pubkeyauthentication": "yes", "maxauthtries": "6",
                        "x11forwarding": "no", "allowagentforwarding": "yes", "allowtcpforwarding": "yes",
                        "permittunnel": "no", "gatewayports": "no", "authorizedkeysfile": ".ssh/authorized_keys .ssh/authorized_keys2",
                        "banner": "/etc/" + x.c("banner"), "usepam": "yes", "hostkey": "/etc/ssh/ssh_host_ed25519_key"}
    x.cmd("ip", "-br link", "lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>\neth0             UP             dc:a6:32:00:00:01 <BROADCAST,MULTICAST,UP,LOWER_UP>\nwlan0            DOWN           dc:a6:32:00:00:02 <NO-CARRIER,BROADCAST,MULTICAST,UP>\n")
    x.cmd("ip", "-4 -o addr show scope global", "2: eth0    inet 192.168.1.50/24 brd 192.168.1.255 scope global dynamic noprefixroute eth0\\       valid_lft 80000sec preferred_lft 80000sec\n")
    x.cmd("ip", "route show default", "default via 192.168.1.1 dev eth0 proto dhcp src 192.168.1.50 metric 100\n")
    x.cmd("ip", "-6 -o addr show scope global", "2: eth0    inet6 2a02:810d:1:2::50/64 scope global dynamic noprefixroute \\       valid_lft 7000sec preferred_lft 3000sec\n")
    x.cmd("ip", "-o addr show", "1: lo    inet 127.0.0.1/8 scope host lo\n2: eth0    inet 192.168.1.50/24 brd 192.168.1.255 scope global eth0\n")
    x.cmd("ip", "-br link show type wireguard", "")
    x.cmd("nmcli", "-t -f UUID,TYPE,DEVICE con show --active", "1b2c3d4e-0000-4000-8000-000000000001:802-3-ethernet:eth0\n4b2c3d4e-0000-4000-8000-000000000009:loopback:lo\n")
    x.cmd("nmcli", "-g ipv4.method con show 1b2c3d4e-0000-4000-8000-000000000001", "auto\n")
    x.cmd("findmnt", "-no SOURCE /", "/dev/sda2\n")
    x.cmd("lsblk", "-no PKNAME /dev/sda2", "sda\n")
    x.cmd("lsblk", "-e 1,7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT", "NAME   SIZE TYPE FSTYPE MOUNTPOINT\nsda  465.8G disk\n├─sda1 512M part vfat   /boot/firmware\n└─sda2 465.3G part ext4   /\n")
    x.cmd("swapon", "--noheadings --show=NAME,SIZE", "/dev/zram0 2G\n")
    x.cmd("df", "-P /", "Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/sda2 480000000 96000000 384000000 20% /\n")
    x.cmd("hostname", "", "testpi\n")
    return x

def sshd_T(x):
    t = "".join("%s %s\n" % kv for kv in x.spec["sshd_T"].items())
    x.cmd("sshd", "-T", t)

def ctr(x, name, image, iid, **kw):
    d = dict(name=name, image=image, iid=iid, id=SHA(name)[:12],
             env=["SECRET=" + x.c("env" + name)], cmd=[x.L("cmd" + name)])
    d.update(kw); x.spec.setdefault("docker", {"version": "29.1.2", "compose": "2.40.3", "containers": []})["containers"].append(d)
    return d

def docker_base(x, origin="https://download.docker.com/linux/debian trixie/stable arm64 Packages", listfile=False):
    x.have += ["docker"]
    x.pkg(docker_ce="5:29.1.2-1~debian.13~trixie", docker_ce_cli="5:29.1.2-1~debian.13~trixie",
          containerd__io="2.2.0-1", docker_compose_plugin="2.40.3-1~debian.13~trixie")
    x.cmd("apt-cache", "policy docker-ce", "docker-ce:\n  Installed: 5:29.1.2-1~debian.13~trixie\n  Candidate: 5:29.1.2-1~debian.13~trixie\n  Version table:\n"
          " *** 5:29.1.2-1~debian.13~trixie 500\n        500 %s\n        100 /var/lib/dpkg/status\n" % origin)
    if listfile: x.f("etc/apt/sources.list.d/docker.list", "deb [arch=arm64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable\n")
    else: x.f("etc/apt/sources.list.d/docker.sources", "Types: deb\nURIs: https://download.docker.com/linux/debian\n")
    x.f("etc/apt/keyrings/docker.asc", "-----BEGIN PGP PUBLIC KEY BLOCK-----\n")
    x.unit("docker.service"); x.unit("docker.socket", "active", "enabled"); x.unit("containerd.service")

def fixtures():
    F = []
    # ---------------- S0: clean kit-style Pi (control)
    x = base("S0", "alex"); sshd_T(x)
    x.f("etc/ssh/sshd_config.d/10-hardening.conf", "PasswordAuthentication no\nKbdInteractiveAuthentication no\nAllowUsers alex\n")
    x.spec["sshd_T"].update(passwordauthentication="no", allowusers="alex", maxauthtries="3", allowagentforwarding="no"); sshd_T(x)
    x.f("etc/sudoers.d/90-timestamp-tty", "Defaults timestamp_type=tty\n", 0o440)
    x.f("etc/resolv.conf", "nameserver 9.9.9.9\nnameserver 149.112.112.112\n")
    x.f("etc/default/ufw", "IPV6=yes\nDEFAULT_INPUT_POLICY=\"DROP\"\n")
    x.f("etc/docker/daemon.json", '{"log-driver": "local", "log-opts": {"max-size": "%s"}}\n' % x.c("daemonval"))
    docker_base(x); x.have += ["ufw", "nft", "iptables", "git"]
    x.pkg(ufw="0.36.2-9", git="1:2.47.3-0", sg3_utils="1.48-2")
    x.unit("ufw.service"); x.unit("fstrim.timer"); x.spec["timers"] += ["fstrim.timer", "pihole-teleporter-backup.timer"]
    x.cmd("ufw", "status", "Status: active\n\nTo Action From\n")
    x.cmd("ufw", "status numbered", "Status: active\n\n     To                         Action      From\n     --                         ------      ----\n"
          "[ 1] 22/tcp                     ALLOW IN    192.168.1.0/24             # SSH LAN %s\n"
          "[ 2] 8123/tcp                   ALLOW IN    192.168.1.0/24             # Home Assistant\n" % x.c("ufwcomment"))
    x.cmd("nft", "list tables", "table ip filter\ntable ip nat\ntable ip6 filter\ntable ip6 nat\n")
    x.cmd("iptables", "-S DOCKER-USER", "-N DOCKER-USER\n-A DOCKER-USER -s 172.30.50.0/24 -j DROP\n-A DOCKER-USER -s 172.30.50.0/24 -d 192.168.1.50/32 -j ACCEPT\n")
    x.cmd("ss", "-H -lntup", 'udp   UNCONN 0 0 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=901,fd=7))\n'
          'tcp   LISTEN 0 4096 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=900,fd=7))\n'
          'tcp   LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3),("systemd",pid=1,fd=50))\n'
          'tcp   LISTEN 0 128 [::]:22 [::]:* users:(("sshd",pid=600,fd=4))\n'
          'tcp   LISTEN 0 4096 0.0.0.0:8080 0.0.0.0:* users:(("docker-proxy",pid=902,fd=7))\n'
          'tcp   LISTEN 0 4096 0.0.0.0:8123 0.0.0.0:* users:(("python3",pid=1200,fd=20))\n'
          'tcp   LISTEN 0 4096 127.0.0.1:8086 0.0.0.0:* users:(("docker-proxy",pid=903,fd=7))\n'
          'udp   UNCONN 0 0 0.0.0.0:5353 0.0.0.0:* users:(("python3",pid=1200,fd=30))\n')
    st = "/home/alex/stacks"
    x.f("home/alex/stacks/save.sh", "#!/bin/bash\n"); x.f("home/alex/stacks/host/setup-base.sh", "#!/bin/bash\n")
    x.f("home/alex/stacks/pihole/compose.yml", "services:\n  pihole:\n    environment:\n      FTLCONF_webserver_api_password: %s\n" % x.c("composeenv"))
    x.f("home/alex/stacks/homeassistant/config/.HA_VERSION", "2026.12.1")
    x.f("home/alex/stacks/homeassistant/config/secrets.yaml", "api_key: %s\n" % x.c("secretsyaml"))
    x.f("home/alex/stacks/homeassistant/config/.storage/auth", '{"token": "%s"}\n' % x.L("hastorage"))
    x.f("home/alex/stacks/ha-mcp/ha-mcp.env", "HOMEASSISTANT_TOKEN=%s\n" % x.L("hamcptoken"))
    x.f("home/alex/stacks/.gitignore", "*.env\n")
    x.repos.append(("home/alex/stacks", "/mnt/nas/stacks.git"))
    dg = "sha256:" + SHA("pihole")
    ctr(x, "pihole", "pihole/pihole:2025.11.1@" + dg, "sha256:" + SHA("pi-iid"), digests=["pihole/pihole@" + dg],
        labels={"com.docker.compose.project": "pihole", "com.docker.compose.project.working_dir": st + "/pihole"},
        ports=[("53/tcp", "", "53"), ("53/udp", "", "53"), ("80/tcp", "", "8080")],
        exec={"pihole -v": "  Core version is v6.2.3 (Latest: v6.2.3)\n  Web version is v6.3 (Latest: v6.3)\n  FTL version is v6.3.3 (Latest: v6.3.3)\n",
              "pihole-FTL --config dhcp.active": "false\n"})
    dh = "sha256:" + SHA("ha")
    ctr(x, "homeassistant", "ghcr.io/home-assistant/home-assistant:2026.12.1@" + dh, "sha256:" + SHA("ha-iid"),
        digests=["ghcr.io/home-assistant/home-assistant@" + dh], net="host",
        labels={"com.docker.compose.project": "homeassistant", "com.docker.compose.project.working_dir": st + "/homeassistant"},
        config=st + "/homeassistant/config")
    dm = "sha256:" + SHA("hamcp")
    ctr(x, "ha-mcp-web", "ghcr.io/homeassistant-ai/ha-mcp:7.1.0@" + dm, "sha256:" + SHA("mcp-iid"), digests=["ghcr.io/homeassistant-ai/ha-mcp@" + dm],
        net="ha-mcp_mcp", labels={"com.docker.compose.project": "ha-mcp", "com.docker.compose.project.working_dir": st + "/ha-mcp"},
        ports=[("8086/tcp", "127.0.0.1", "8086")])
    x.expected = ["INFO|ports.lan", "INFO|fw.ufw.on", "INFO|fw.dockeruser", "INFO|docker.daemonjson",
                  "INFO|pihole.container.pihole", "INFO|ha.container.homeassistant", "INFO|stacks.kit"]
    F.append(x)
    import copy
    y = copy.deepcopy(x); y.name = "S6"; y.root_owned = ["home/alex/stacks"]   # ~/stacks made with sudo
    y.expected = x.expected + ["DECIDE|stacks.owner"]
    F.append(y)

    # ---------------- S7 (audit 1.1.2, from Pi 3 run A): UFW open to anywhere, the Pi-hole web password in the container's
    # environment, audit files left in another account's home
    z = copy.deepcopy(x); z.name = "S7"
    z.cmd("ufw", "status numbered", "Status: active\n\n     To                         Action      From\n     --                         ------      ----\n"
          "[ 1] 22/tcp                     ALLOW IN    Anywhere\n"
          "[ 2] 445/tcp                    ALLOW IN    Anywhere                   # %s\n"
          "[ 3] 1883/tcp                   ALLOW IN    192.168.1.0/24\n"
          "[ 4] Anywhere on lo             ALLOW IN    Anywhere\n"
          "[ 5] 23/tcp                     DENY IN     Anywhere\n"
          "[ 6] 22/tcp (v6)                ALLOW IN    Anywhere (v6)\n"
          "[ 7] 445/tcp (v6)               ALLOW IN    Anywhere (v6)\n" % z.c("ufwcomment7"))
    pc = next(c for c in z.spec["docker"]["containers"] if c["name"] == "pihole")
    pc["env"] = ["TZ=Europe/Berlin", "FTLCONF_webserver_api_password=" + z.c("envwebpw"), "FTLCONF_dns_upstreams=9.9.9.9;149.112.112.112", "PATH=/usr/bin"]
    z.f("home/pi/audit.sh", "#!/bin/bash\n"); z.f("home/pi/audit.txt", "earlier audit %s\n" % z.c("oldaudit"))
    z.f("home/alex/audit.txt", "this run\n")
    z.expected = x.expected + ["INFO|fw.ufw.wide", "DECIDE|pihole.envpassword.pihole", "INFO|run.leftover"]
    z.lines_re = [r"^INFO     fw\.ufw\.wide +UFW lets traffic in from anywhere, not only from the home network, to: 22/tcp, 22/tcp \(v6\), 445/tcp, 445/tcp \(v6\)\. ",
                  r"^   container pihole settings from the environment \(names only\): FTLCONF_dns_upstreams FTLCONF_webserver_api_password $",
                  r"^INFO     run\.leftover +audit files of an earlier run are still in another account's home: /home/pi/audit\.sh /home/pi/audit\.txt\. ",
                  r"^   container homeassistant\b|^   Home Assistant|homeassistant"]
    z.lines_absent = ["/home/alex/audit.txt", "1883/tcp,"]
    F.append(z)

    # ---------------- S1: Docker mess
    x = base("S1", "pi")
    x.f("etc/sudoers.d/010_pi-nopasswd", "pi ALL=(ALL) NOPASSWD: ALL\n", 0o440)
    x.f("etc/ssh/sshd_config.d/01-custom.conf", "PasswordAuthentication yes\n# %s\n" % x.c("dropin"))
    x.f("etc/ssh/sshd_config.d/60-backup.conf", "Match Address 192.168.1.20\n    AuthorizedKeysFile /srv/keys/%u\n")   # audit 1.1.1: keys by address
    x.lines_re = [r"^   authorized keys: resolved for a local connection; Match blocks by address or host can point elsewhere$"]
    x.spec["sshd_T"].update(passwordauthentication="yes"); sshd_T(x)
    x.f("home/pi/.ssh/authorized_keys", 'from="192.168.1.0/24",command="%s" ssh-rsa AAAAB3NzaC1yc2E%s %s\n' % (x.c("keycmd"), x.L("rsablob"), x.c("rsacomment")), 0o600)
    x.f("etc/docker/daemon.json", '{"log-driver": "json-file", "registry-mirrors": ["https://%s.example"]}\n' % x.c("mirror"))
    docker_base(x, listfile=True); x.have += ["ufw", "nft", "iptables", "git"]
    x.pkg(ufw="0.36.2-9", tailscale="1.90.0", git="1:2.47.3-0", avahi_daemon="0.8-16")
    x.unit("ufw.service", "inactive", "disabled"); x.unit("tailscaled.service"); x.unit("avahi-daemon.service")
    x.f("var/lib/tailscale/tailscaled.state", '{"key": "%s"}\n' % x.L("tskey"))
    x.cmd("ufw", "status", "Status: inactive\n")
    x.f("etc/default/ufw", "IPV6=yes\n")
    x.cmd("nft", "list tables", "table ip filter\ntable ip nat\ntable ip6 filter\ntable ip6 nat\n")
    x.cmd("iptables", "-S DOCKER-USER", "-N DOCKER-USER\n-A DOCKER-USER -j RETURN\n")
    x.cmd("nmcli", "-t -f UUID,TYPE,DEVICE con show --active", "5b2c3d4e-0000-4000-8000-000000000005:802-11-wireless:wlan0\n4b2c3d4e-0000-4000-8000-000000000009:loopback:lo\n")
    x.cmd("nmcli", "-g ipv4.method con show 5b2c3d4e-0000-4000-8000-000000000005", "auto\n")
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
          'tcp LISTEN 0 4096 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=900,fd=7))\n'
          'udp UNCONN 0 0 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=901,fd=7))\n'
          'udp UNCONN 0 0 0.0.0.0:67 0.0.0.0:* users:(("docker-proxy",pid=904,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:80 0.0.0.0:* users:(("docker-proxy",pid=902,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:9000 0.0.0.0:* users:(("docker-proxy",pid=905,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:8123 0.0.0.0:* users:(("python3",pid=1200,fd=20))\n'
          'udp UNCONN 0 0 0.0.0.0:5353 0.0.0.0:* users:(("avahi-daemon",pid=500,fd=12))\n'
          'udp UNCONN 0 0 100.101.102.103:41641 0.0.0.0:* users:(("tailscaled",pid=700,fd=9))\n')
    x.f("home/pi/docker/ha/compose.yml", "services:\n  homeassistant:\n    image: ghcr.io/home-assistant/home-assistant:stable\n")
    x.f("home/pi/docker/ha/config/.HA_VERSION", "2025.6.3")
    x.f("home/pi/stacks/watchtower/compose.yml", "services:\n  watchtower:\n    environment:\n      WATCHTOWER_NOTIFICATION_URL: %s\n" % x.c("wturl"))
    x.f("home/pi/stacks/tunnel/compose.yml", "services:\n  cloudflared:\n    command: tunnel run --token ${TOKEN}\n")
    x.f("home/pi/stacks/tunnel/.env", "TOKEN=%s\n" % x.L("cftoken"))
    x.repos.append(("home/pi/stacks", "https://pi:%s@github.com/%s/stacks.git" % (x.c("gitpat"), x.c("ghuser"))))
    x.spec["crontabs"]["pi"] = "# m h dom mon dow command\n0 3 * * * /home/pi/backup.sh %s\n@reboot /usr/bin/python3 /home/pi/%s.py\n" % (x.c("cron1"), x.c("cron2"))
    x.f("var/spool/cron/crontabs/pi", x.spec["crontabs"]["pi"], 0o600)
    ctr(x, "pihole", "pihole/pihole:latest", "sha256:" + SHA("s1pi"), digests=["pihole/pihole@sha256:" + SHA("s1pid")],
        ports=[("53/tcp", "", "53"), ("53/udp", "", "53"), ("67/udp", "", "67"), ("80/tcp", "", "80")],
        exec={"pihole -v": "  Core version is v6.1.4 (Latest: v6.2.3)\n  Web version is v6.2 (Latest: v6.3)\n  FTL version is v6.2.3 (Latest: v6.3.3)\n",
              "pihole-FTL --config dhcp.active": "true\n", "pihole-FTL --config dns.upstreams": "[ 1.1.1.1, 1.0.0.1 ]\n"})
    ctr(x, "homeassistant", "ghcr.io/home-assistant/home-assistant:stable", "sha256:" + SHA("s1ha"), net="host", priv=True,
        labels={"com.docker.compose.project": "ha", "com.docker.compose.project.working_dir": "/home/pi/docker/ha"}, config="/home/pi/docker/ha/config")
    ctr(x, "portainer", "portainer/portainer-ce:latest", "sha256:" + SHA("s1po"), sock=True, ports=[("9000/tcp", "", "9000")])
    ctr(x, "watchtower", "containrrr/watchtower", "sha256:" + SHA("s1wt"), sock=True,
        labels={"com.docker.compose.project": "watchtower", "com.docker.compose.project.working_dir": "/home/pi/stacks/watchtower"})
    ctr(x, "cloudflared", "cloudflare/cloudflared:latest", "sha256:" + SHA("s1cf"),
        labels={"com.docker.compose.project": "tunnel", "com.docker.compose.project.working_dir": "/home/pi/stacks/tunnel"})
    x.expected = ["DECIDE|user.pi", "DECIDE|ssh.dropin.order", "DECIDE|docker.list", "DECIDE|ctr.norun.pihole", "DECIDE|ctr.norun.portainer",
                  "DECIDE|ctr.sock.portainer", "DECIDE|ctr.sock.watchtower", "DECIDE|ctr.priv.homeassistant", "DECIDE|ctr.manager.portainer",
                  "DECIDE|ctr.manager.watchtower", "DECIDE|pihole.dhcp", "DECIDE|remote.tailscale", "DECIDE|remote.ctr.cloudflared",
                  "DECIDE|stacks.remotecreds", "DECIDE|stacks.foreign.used",
                  "INFO|sudo.nopasswd.owner", "INFO|ssh.password", "INFO|net.wifi", "INFO|ports.lan", "INFO|fw.ufw.off", "INFO|docker.daemonjson",
                  "INFO|ctr.unpinned.pihole", "INFO|ctr.unpinned.homeassistant", "INFO|ctr.unpinned.portainer", "INFO|ctr.unpinned.watchtower",
                  "INFO|ctr.unpinned.cloudflared", "INFO|pihole.container.pihole", "INFO|ha.container.homeassistant", "INFO|svc.avahi", "INFO|cron.pi"]
    F.append(x)

    # ---------------- S8 (audit 1.1.4, from the test host, 2026-12-27): S1 with an AllowUsers line. The admin user is pi,
    # so a new admin user comes (A.3), and sshd would refuse it until it is added to that line
    z = copy.deepcopy(x); z.name = "S8"
    z.spec["sshd_T"].update(allowusers="pi"); sshd_T(z)
    z.expected = x.expected[:x.expected.index("INFO|ssh.password") + 1] + ["INFO|ssh.allowlist"] + x.expected[x.expected.index("INFO|ssh.password") + 1:]
    z.lines_re = [r"^INFO +ssh\.allowlist +sshd lets only listed users or groups log in"]
    F.append(z)

    # ---------------- S2: native mess (Bookworm, SD card)
    x = base("S2", "sam", code="bookworm"); sshd_T(x)
    x.f("etc/passwd", x.files["etc/passwd"] + "homeassistant:x:999:999::/home/homeassistant:/bin/sh\npihole:x:997:997::/nonexistent:/usr/sbin/nologin\n")
    x.f("etc/shadow", x.files["etc/shadow"] + "homeassistant:!:20000::::::\npihole:!:20000::::::\n", 0o640)
    x.f("root/.ssh/authorized_keys", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI%s %s\n" % (x.L("rootkey"), x.c("rootkeycomment")), 0o600)
    x.f("etc/resolv.conf", "nameserver 127.0.0.1\n")
    x.cmd("nmcli", "-g ipv4.method con show 1b2c3d4e-0000-4000-8000-000000000001", "manual\n")
    x.f("etc/fstab", x.files["etc/fstab"] + "//192.168.1.20/backup /mnt/nas cifs credentials=/root/.%s,uid=1000,password=%s 0 0\n" % (x.c("credfile"), x.c("fstabpw")))
    x.cmd("findmnt", "-no SOURCE /", "/dev/mmcblk0p2\n"); x.cmd("lsblk", "-no PKNAME /dev/mmcblk0p2", "mmcblk0\n")
    x.cmd("lsblk", "-e 1,7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT", "NAME SIZE TYPE FSTYPE MOUNTPOINT\nmmcblk0 29.7G disk\n├─mmcblk0p1 512M part vfat /boot/firmware\n└─mmcblk0p2 29.2G part ext4 /\n")
    x.cmd("df", "-P /", "Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/mmcblk0p2 30000000 26400000 3600000 88% /\n")
    x.have += ["pihole", "pihole-FTL", "pivpn", "iptables", "nft"]
    x.f("etc/pihole/setupVars.conf", "WEBPASSWORD=%s\nDHCP_ACTIVE=true\nPIHOLE_INTERFACE=eth0\nPIHOLE_DNS_1=127.0.0.1#5335\n" % x.L("webpw"))
    x.f("etc/pihole/gravity.db", "x")
    x.cmd("pihole", "-v", "  Pi-hole version is v5.18.4 (Latest: v5.18.4)\n  web version is v5.21 (Latest: v5.21)\n  FTL version is v5.25.2 (Latest: v5.25.2)\n")
    x.unit("pihole-FTL.service"); x.unit("lighttpd.service"); x.unit("unbound.service"); x.unit("smbd.service"); x.unit("nmbd.service")
    x.unit("avahi-daemon.service"); x.unit("home-assistant@homeassistant.service"); x.unit("netfilter-persistent.service"); x.unit("wg-quick@wg0.service")
    x.f("etc/cron.d/pihole", "49 4 * * 7 root PATH=\"$PATH:/usr/sbin:/usr/local/bin/\" pihole updateGravity %s\n" % x.c("cronpihole"))
    x.pkg(unbound="1.17.1-2", samba="2:4.17.12", avahi_daemon="0.8-10", iptables_persistent="1.0.20", netfilter_persistent="1.0.20",
          wireguard_tools="1.0.20210914-1", lighttpd="1.4.69-1", git="1:2.39.5-0")
    x.f("etc/wireguard/wg0.conf", "[Interface]\nPrivateKey = %s\n[Peer]\nEndpoint = %s.duckdns.org:51820\n" % (x.L("wgkey"), x.c("ddns")), 0o600)
    x.f("etc/pivpn/wireguard/setupVars.conf", "pivpnHOST=%s\n" % x.c("pivpnhost"))
    x.cmd("ip", "-br link show type wireguard", "wg0              UNKNOWN        <POINTOPOINT,NOARP,UP,LOWER_UP>\n")
    x.f("srv/homeassistant/bin/hass", "#!/bin/sh\n", 0o755)
    x.f("home/homeassistant/.homeassistant/.HA_VERSION", "2024.6.4\n")
    x.f("home/homeassistant/.homeassistant/secrets.yaml", "mqtt_password: %s\n" % x.c("hasecret"))
    x.cmd("nft", "list tables", "table ip filter\ntable ip nat\n")
    x.cmd("iptables", "-S DOCKER-USER", ["iptables: No chain/target/match by that name.\n", 1])
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
          'tcp LISTEN 0 32 0.0.0.0:53 0.0.0.0:* users:(("pihole-FTL",pid=800,fd=5))\n'
          'udp UNCONN 0 0 0.0.0.0:53 0.0.0.0:* users:(("pihole-FTL",pid=800,fd=4))\n'
          'udp UNCONN 0 0 0.0.0.0:67 0.0.0.0:* users:(("pihole-FTL",pid=800,fd=6))\n'
          'tcp LISTEN 0 1024 0.0.0.0:80 0.0.0.0:* users:(("lighttpd",pid=810,fd=4))\n'
          'tcp LISTEN 0 50 0.0.0.0:445 0.0.0.0:* users:(("smbd",pid=820,fd=30))\n'
          'tcp LISTEN 0 50 0.0.0.0:139 0.0.0.0:* users:(("smbd",pid=820,fd=31))\n'
          'tcp LISTEN 0 256 127.0.0.1:5335 0.0.0.0:* users:(("unbound",pid=830,fd=4))\n'
          'tcp LISTEN 0 128 0.0.0.0:8123 0.0.0.0:* users:(("hass",pid=840,fd=12))\n'
          'udp UNCONN 0 0 0.0.0.0:51820 0.0.0.0:*\n'
          'udp UNCONN 0 0 0.0.0.0:5353 0.0.0.0:* users:(("avahi-daemon",pid=500,fd=12))\n')
    x.meminfo_kb = 3884000
    x.expected = ["DECIDE|os.bookworm", "DECIDE|user.rootkeys", "DECIDE|pihole.dhcp", "DECIDE|remote.wireguard", "DECIDE|remote.pivpn",
                  "DECIDE|fw.iptables-persistent", "DECIDE|fw.netfilter-persistent", "DECIDE|storage.full",
                  "REBUILD|pihole.native", "REBUILD|pihole.v5", "REBUILD|ha.core",
                  "INFO|net.static.eth0", "INFO|net.selfdns", "INFO|ports.lan", "INFO|docker.none", "INFO|svc.unbound", "INFO|svc.avahi",
                  "INFO|svc.samba", "INFO|svc.lighttpd", "INFO|storage.sd", "INFO|storage.netfs", "INFO|stacks.none"]
    F.append(x)

    # ---------------- S3: Supervised (Bookworm, SSD)
    x = base("S3", "kim", code="bookworm"); sshd_T(x)
    docker_base(x, origin="https://download.docker.com/linux/debian bookworm/stable arm64 Packages"); x.have += ["iptables", "nft"]
    x.pkg(homeassistant_supervised="3.0.0", os_agent="1.7.2", rpi_connect_lite="2.7.1", apparmor="3.0.8-3")
    x.spec["procs"] = ["rpi-connectd"]
    x.f("etc/docker/daemon.json", '{"log-driver": "journald", "storage-driver": "overlay2", "ip6tables": true}\n')
    x.cmd("nft", "list tables", "table ip filter\ntable ip nat\ntable ip6 filter\ntable ip6 nat\n")
    x.cmd("iptables", "-S DOCKER-USER", "-N DOCKER-USER\n-A DOCKER-USER -j RETURN\n")
    x.f("usr/share/hassio/homeassistant/.HA_VERSION", "2026.12.1")
    x.f("usr/share/hassio/homeassistant/secrets.yaml", "x: %s\n" % x.c("supsecret"))
    x.f("usr/share/hassio/config.json", '{"token": "%s"}\n' % x.L("suptoken"))
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
          'tcp LISTEN 0 4096 0.0.0.0:8123 0.0.0.0:* users:(("python3",pid=1200,fd=20))\n'
          'tcp LISTEN 0 4096 0.0.0.0:1883 0.0.0.0:* users:(("docker-proxy",pid=1300,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:4357 0.0.0.0:* users:(("docker-proxy",pid=1310,fd=7))\n')
    for n, img in [("hassio_supervisor", "ghcr.io/home-assistant/aarch64-hassio-supervisor:latest"),
                   ("hassio_dns", "ghcr.io/home-assistant/aarch64-hassio-dns:2025.08.0"),
                   ("hassio_cli", "ghcr.io/home-assistant/aarch64-hassio-cli:2025.08.0"),
                   ("hassio_observer", "ghcr.io/home-assistant/aarch64-hassio-observer:2025.02.0")]:
        ctr(x, n, img, "sha256:" + SHA(n), digests=[img.split(":")[0] + "@sha256:" + SHA(n + "d")],
            sock=(n == "hassio_supervisor"), priv=(n == "hassio_supervisor"))
    ctr(x, "homeassistant", "ghcr.io/home-assistant/raspberrypi4-64-homeassistant:2026.12.1", "sha256:" + SHA("s3ha"), net="host", priv=True,
        config="/usr/share/hassio/homeassistant")
    for n in ["addon_core_mosquitto", "addon_a0d7b954_nodered", "addon_core_ssh"]:
        ctr(x, n, "ghcr.io/home-assistant/aarch64-" + n + ":1.0", "sha256:" + SHA(n))
    x.expected = ["DECIDE|os.bookworm", "DECIDE|remote.rpi-connect-lite", "REBUILD|ha.supervised",
                  "INFO|ports.lan", "INFO|docker.daemonjson", "INFO|pihole.none", "INFO|stacks.none"]
    F.append(x)

    # ---------------- S4: blockers. a, b stop after System; c, d (32-bit, Bullseye) list the inventory for the rebuild
    for sub, mod in [("a", "haos"), ("b", "alpine"), ("c", "armhf"), ("d", "bullseye")]:
        x = base("S4" + sub, "pat", code="bullseye" if mod == "bullseye" else "trixie", arch="armhf" if mod == "armhf" else "arm64")
        sshd_T(x)
        if mod == "haos":
            x.f("etc/os-release", 'NAME="Home Assistant OS"\nVERSION="16.3"\nID=haos\nVERSION_ID=16.3\nPRETTY_NAME="Home Assistant OS 16.3"\n')
            x.files.pop("etc/rpi-issue")
        if mod == "alpine":
            x.f("etc/os-release", 'NAME="Alpine Linux"\nID=alpine\nVERSION_ID=3.22.2\nPRETTY_NAME="Alpine Linux v3.22"\n')
            x.files.pop("etc/rpi-issue")
        if mod == "armhf":   # 32-bit Trixie: native Pi-hole v5 with DHCP, HA Core, Mosquitto, a tunnel package
            x.have += ["pihole", "pihole-FTL", "iptables", "nft"]
            x.f("etc/pihole/setupVars.conf", "WEBPASSWORD=%s\nDHCP_ACTIVE=true\n" % x.L("webpw"))
            x.cmd("pihole", "-v", "  Pi-hole version is v5.18.4 (Latest: v5.18.4)\n  web version is v5.21 (Latest: v5.21)\n  FTL version is v5.25.2 (Latest: v5.25.2)\n")
            x.unit("pihole-FTL.service"); x.unit("lighttpd.service"); x.unit("mosquitto.service"); x.unit("home-assistant@homeassistant.service")
            x.pkg(lighttpd="1.4.69-1", mosquitto="2.0.21-1", tailscale="1.90.0"); x.unit("tailscaled.service")
            x.f("srv/homeassistant/bin/hass", "#!/bin/sh\n", 0o755)
            x.f("home/homeassistant/.homeassistant/.HA_VERSION", "2025.11.3\n")
            x.f("home/homeassistant/.homeassistant/secrets.yaml", "mqtt_password: %s\n" % x.c("hasecret"))
            x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
                  'udp UNCONN 0 0 0.0.0.0:53 0.0.0.0:* users:(("pihole-FTL",pid=800,fd=4))\n'
                  'udp UNCONN 0 0 0.0.0.0:67 0.0.0.0:* users:(("pihole-FTL",pid=800,fd=6))\n'
                  'tcp LISTEN 0 1024 0.0.0.0:80 0.0.0.0:* users:(("lighttpd",pid=810,fd=4))\n'
                  'tcp LISTEN 0 100 0.0.0.0:1883 0.0.0.0:* users:(("mosquitto",pid=850,fd=5))\n'
                  'tcp LISTEN 0 128 0.0.0.0:8123 0.0.0.0:* users:(("hass",pid=840,fd=12))\n')
            x.inventory = ["pihole-FTL", "lighttpd", "mosquitto", "Core (Python, no container)", "tailscale"]
        if mod == "bullseye":  # Bullseye with Docker: Pi-hole v5 container, HA container, Portainer
            docker_base(x, origin="https://download.docker.com/linux/debian bullseye/stable arm64 Packages", listfile=True)
            x.have += ["iptables", "nft"]
            x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
                  'tcp LISTEN 0 4096 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=900,fd=7))\n'
                  'tcp LISTEN 0 4096 0.0.0.0:9000 0.0.0.0:* users:(("docker-proxy",pid=905,fd=7))\n'
                  'tcp LISTEN 0 4096 0.0.0.0:8123 0.0.0.0:* users:(("python3",pid=1200,fd=20))\n')
            x.f("home/pat/ha/config/.HA_VERSION", "2026.10.2")
            x.f("home/pat/ha/config/secrets.yaml", "k: %s\n" % x.c("s4dsecret"))
            ctr(x, "pihole", "pihole/pihole:2024.07.0", "sha256:" + SHA("s4dpi"), digests=["pihole/pihole@sha256:" + SHA("s4dpid")],
                ports=[("53/tcp", "", "53"), ("53/udp", "", "53"), ("80/tcp", "", "80")],
                exec={"pihole -v": "  Pi-hole version is v5.18.3 (Latest: v6.2.3)\n  web version is v5.21 (Latest: v6.3)\n  FTL version is v5.25.2 (Latest: v6.3.3)\n",
                      "sed -n s/^DHCP_ACTIVE=//p /etc/pihole/setupVars.conf": "false\n"})
            ctr(x, "homeassistant", "ghcr.io/home-assistant/home-assistant:2026.10.2", "sha256:" + SHA("s4dha"), net="host", priv=True,
                config="/home/pat/ha/config")
            ctr(x, "portainer", "portainer/portainer-ce:latest", "sha256:" + SHA("s4dpo"), sock=True, ports=[("9000/tcp", "", "9000")])
            x.inventory = ["container pihole", "container homeassistant", "Containers"]
        x.expected = {"haos": ["BLOCKER|os.haos"], "alpine": ["BLOCKER|os.notdebian"],
                      "armhf": ["BLOCKER|os.arch", "REBUILD|pihole.native", "REBUILD|pihole.v5", "REBUILD|ha.core",
                                "DECIDE|pihole.dhcp", "DECIDE|remote.tailscale", "INFO|svc.mosquitto", "INFO|svc.lighttpd"],
                      "bullseye": ["BLOCKER|os.release", "REBUILD|pihole.v5.pihole", "INFO|ha.container.homeassistant"]}[mod]
        if mod in ("haos", "alpine"): x.blocker_only = True
        else: x.inventory_only = True
        F.append(x)

    # ---------------- S5: Docker installed but stopped (socket active): no docker call allowed
    x = base("S5", "lee"); sshd_T(x); docker_base(x)
    x.unit("docker.service", "inactive", "enabled")
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n')
    x.spec["docker"] = {"version": "x", "compose": "x", "containers": []}
    x.expected = ["DECIDE|docker.down", "INFO|ports.lan", "INFO|pihole.none", "INFO|ha.none", "INFO|stacks.none"]
    x.no_docker_calls = True
    F.append(x)
    # ---------------- P1: the reference Pi's shape (audit 1.1.1): S0 plus claude-ro and claude-ha with keys in
    # /etc/ssh/authorized_keys/%u set by Match User blocks, a NOPASSWD rule limited to one command, and
    # other NOPASSWD rules: ALL, an alias (counts as ALL), two commands behind a SETENV tag
    import copy
    x = copy.deepcopy(next(f for f in F if f.name == "S0")); x.name = "P1"
    x.f("etc/passwd", x.files["etc/passwd"] + "claude-ha:x:941:941::/home/claude-ha:/bin/bash\nops:x:1001:1001::/home/ops:/bin/bash\n"
        "claude-ro:x:1002:1002::/home/claude-ro:/bin/bash\nsvc:x:1003:1003::/home/svc:/bin/bash\nbk:x:1004:1004::/home/bk:/bin/bash\n")
    x.f("etc/shadow", x.files["etc/shadow"] + "".join("%s:!:20000:0:99999:7:::\n" % u for u in ["claude-ha", "ops", "claude-ro", "svc", "bk"]), 0o640)
    for u in ["claude-ro", "claude-ha"]:
        x.f("etc/ssh/authorized_keys/" + u, 'command="/x",restrict ssh-ed25519 %s %s\n' % (x.L("key" + u), x.c("keycomment" + u)))
    x.f("etc/ssh/sshd_config.d/20-claude-ro.conf", "Match User claude-ro\n    AuthorizedKeysFile /etc/ssh/authorized_keys/%u\n    ForceCommand /usr/bin/sudo -n /usr/local/sbin/pi-report\n")
    x.f("etc/ssh/sshd_config.d/21-claude-ha.conf", "Match User claude-ha\n    AuthorizedKeysFile /etc/ssh/authorized_keys/%u\n")
    x.sshd_user = {"claude-ro": {"authorizedkeysfile": "/etc/ssh/authorized_keys/%u"}, "claude-ha": {"authorizedkeysfile": "/etc/ssh/authorized_keys/%u"}}
    x.f("etc/sudoers.d/20-claude-ro", 'Defaults:claude-ro env_keep += "SSH_ORIGINAL_COMMAND"\nclaude-ro ALL=(root) NOPASSWD: /usr/local/sbin/pi-report "%s"\n' % x.c("sudoarg"), 0o440)
    x.f("etc/sudoers.d/30-ops", "ops ALL=(ALL) NOPASSWD: ALL\n", 0o440)
    x.f("etc/sudoers.d/31-svc", "svc ALL=(root) NOPASSWD: SETENV: /usr/bin/systemctl restart %s, /usr/bin/journalctl\n" % x.c("svcarg"), 0o440)
    x.f("etc/sudoers.d/32-bk", "Cmnd_Alias BACKUP = /usr/bin/rsync\nbk ALL=(root) NOPASSWD: BACKUP\n", 0o440)
    x.expected = x.expected + ["DECIDE|user.claude-ro", "DECIDE|user.claude-ha", "DECIDE|sudo.nopasswd.claude-ro", "DECIDE|sudo.nopasswd.ops",
                               "DECIDE|sudo.nopasswd.svc", "DECIDE|sudo.nopasswd.bk"]
    x.lines_re = [r"^ +claude-ro +1002 +locked +bash +- +ssh-ed25519 x1 \(1 with options\)$", r"^ +claude-ha +941 +locked +bash +- +ssh-ed25519 x1 \(1 with options\)$",
                  r"^ +ops +1001 +locked +bash +- +none$",
                  r"^   NOPASSWD for claude-ro: only /usr/local/sbin/pi-report$", r"^   NOPASSWD for svc: only /usr/bin/journalctl /usr/bin/systemctl$",
                  r"^   NOPASSWD rules for: bk claude-ro ops svc$", r"^   default route: \S+ via \S+$"]
    x.lines_absent = [r"NOPASSWD for ops", r"NOPASSWD for bk", r"authorized keys: resolved"]
    F.append(x)

    F += docs_fixtures(F)
    return F

def docs_fixtures(F):
    """--docs: S0, S1, S2, S3 again, plus D1 (the friend's shape), D2 32-bit Raspbian bullseye, D3 Ubuntu, D4 HA OS, D5 Fedora."""
    import copy
    G = []
    exp = {
        "S0": ["NOTE|ports.lan", "NOTE|fw.ufw.on", "NOTE|fw.dockeruser"],
        "S1": ["RISK|sudo.nopasswd.owner", "RISK|ssh.password", "RISK|ctr.sock.portainer", "RISK|ctr.sock.watchtower", "RISK|ctr.priv.homeassistant",
               "RISK|remote.tailscale", "RISK|remote.ctr.cloudflared", "RISK|stacks.remotecreds",
               "NOTE|net.wifi", "NOTE|ports.lan", "NOTE|fw.ufw.off", "NOTE|ctr.norun.pihole", "NOTE|ctr.norun.portainer",
               "NOTE|ctr.manager.portainer", "NOTE|ctr.manager.watchtower", "NOTE|ctr.unpinned.pihole", "NOTE|ctr.unpinned.homeassistant",
               "NOTE|ctr.unpinned.portainer", "NOTE|ctr.unpinned.watchtower", "NOTE|ctr.unpinned.cloudflared", "NOTE|pihole.dhcp", "NOTE|cron.pi"],
        "S2": ["NOTE|os.bookworm.lts", "RISK|user.rootkeys", "NOTE|net.static.eth0", "NOTE|net.selfdns", "NOTE|ports.lan",
               "NOTE|fw.iptables-persistent", "NOTE|fw.netfilter-persistent", "NOTE|pihole.native", "RISK|pihole.v5", "NOTE|pihole.dhcp",
               "RISK|ha.core", "RISK|remote.wireguard", "RISK|remote.pivpn", "NOTE|svc.unbound", "NOTE|svc.samba", "NOTE|svc.lighttpd",
               "NOTE|storage.sd", "RISK|storage.full", "NOTE|storage.netfs"],
        "S3": ["NOTE|os.bookworm.lts", "NOTE|ports.lan", "RISK|ha.supervised", "RISK|remote.rpi-connect-lite"],
        "S5": ["NOTE|docker.down", "NOTE|ports.lan"],
        "S7": ["NOTE|ports.lan", "NOTE|fw.ufw.on", "NOTE|fw.dockeruser", "NOTE|fw.ufw.wide", "RISK|pihole.envpassword.pihole", "NOTE|run.leftover"],
        "P1": ["NOTE|ports.lan", "NOTE|fw.ufw.on", "NOTE|fw.dockeruser", "NOTE|sudo.nopasswd.claude-ro", "NOTE|sudo.nopasswd.svc",
               "RISK|sudo.nopasswd.ops", "RISK|sudo.nopasswd.bk"],
    }
    lines = {
        "S0": ["in git repository /home/alex/stacks", "remotes (kind only): local-path", "networks: ha-mcp_mcp", "bridge   172.17.0.0/16 gw 172.17.0.1"],
        "S1": ["container pihole upstream DNS: 1.1.1.1 1.0.0.1", "/home/pi/docker/ha: owned by pi; not in a git repository",
               "bind /var/run/docker.sock:/var/run/docker.sock", "remotes (kind only): https"],
        "S2": ["native upstream DNS: 127.0.0.1#5335", "compose folders: none"],
        "S3": ["Supervised: yes"],
        "S5": ["containers: not checked", "networks: not checked", "compose folders: none"],
        "S7": ["UFW lets traffic in from any source address (not limited to the local network) to: 22/tcp, 22/tcp (v6), 445/tcp, 445/tcp (v6)",
               "container pihole gets its Pi-hole web password from the environment (FTLCONF_webserver_api_password)"],
        "P1": ["listening on network addresses:", "(UFW and Docker decide what is reachable)",
               "svc may run only these commands with sudo without password: /usr/bin/journalctl /usr/bin/systemctl"],
    }
    for x in F:
        if x.name in exp:
            y = copy.deepcopy(x); y.name = x.name + "d"; y.args = ["--docs"]; y.docs = True
            y.expected = exp[x.name]; y.docs_expect = lines[x.name]
            if x.name == "S7": y.lines_re = [r"to: 22/tcp, 22/tcp \(v6\), 445/tcp, 445/tcp \(v6\)$"]; y.lines_absent = ["/home/alex/audit.txt", "1883/tcp,"]
            y.blocker_only = False; y.inventory_only = False; y.no_docker_calls = (x.name == "S5")
            G.append(y)

    # ---------------- D1: the friend's shape. Pi 5 8GB, Bookworm, SD card, about 8 containers, Pi-hole on a macvlan (VLAN 20)
    x = base("D1", "max", code="bookworm"); sshd_T(x); x.args = ["--docs"]; x.docs = True
    del x.spec["packages"]["unattended-upgrades"]
    x.meminfo_kb = 8245000
    docker_base(x, origin="https://download.docker.com/linux/debian bookworm/stable arm64 Packages"); x.have += ["git"]
    x.pkg(git="1:2.39.5-0")
    x.f("etc/resolv.conf", "nameserver 192.168.20.3\n")
    x.cmd("findmnt", "-no SOURCE /", "/dev/mmcblk0p2\n"); x.cmd("lsblk", "-no PKNAME /dev/mmcblk0p2", "mmcblk0\n")
    x.cmd("lsblk", "-e 1,7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT", "NAME SIZE TYPE FSTYPE MOUNTPOINT\nmmcblk0 119.1G disk\n|-mmcblk0p1 512M part vfat /boot/firmware\n`-mmcblk0p2 118.6G part ext4 /\n")
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
          'tcp LISTEN 0 4096 0.0.0.0:32400 0.0.0.0:* users:(("Plex Media Serv",pid=2100,fd=40))\n'
          'tcp LISTEN 0 4096 0.0.0.0:3000 0.0.0.0:* users:(("docker-proxy",pid=901,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:3001 0.0.0.0:* users:(("docker-proxy",pid=902,fd=7))\n'
          'tcp LISTEN 0 4096 0.0.0.0:8181 0.0.0.0:* users:(("docker-proxy",pid=903,fd=7))\n')
    D = "/home/max/docker"
    x.f("home/max/docker/pihole/compose.yml", "services:\n  pihole:\n    environment:\n      FTLCONF_webserver_api_password: %s\n" % x.c("pwcompose"))
    x.f("home/max/docker/pihole/.env", "WEBPASSWORD=%s\n" % x.L("pwenv"))
    x.f("home/max/docker/plex/compose.yml", "services:\n  plex:\n    environment:\n      PLEX_CLAIM: %s\n" % x.c("plexclaim"))
    x.f("home/max/docker/monitoring/compose.yml", "services: {}\n")
    x.f("home/max/docker/sync/compose.yml", "services:\n  nebula-sync:\n    environment:\n      REPLICAS: https://192.168.20.3|%s\n" % x.c("replicapw"))
    x.repos.append(("home/max/docker", None))
    def lab(proj): return {"com.docker.compose.project": proj, "com.docker.compose.project.working_dir": D + "/" + proj,
                           "com.docker.compose.project.config_files": D + "/" + proj + "/compose.yml"}
    ctr(x, "pihole", "pihole/pihole:2025.11.1", "sha256:" + SHA("d1pi"), digests=["pihole/pihole@sha256:" + SHA("d1pid")],
        labels=lab("pihole"), net="pihole_vlan20", networks=["pihole_vlan20"],
        mounts=[("bind", D + "/pihole/etc-pihole", "/etc/pihole", False)],
        exec={"pihole -v": "  Core version is v6.2.3 (Latest: v6.2.3)\n  Web version is v6.3 (Latest: v6.3)\n  FTL version is v6.3.3 (Latest: v6.3.3)\n",
              "pihole-FTL --config dhcp.active": "false\n", "pihole-FTL --config dns.upstreams": "[ 9.9.9.9, 149.112.112.112 ]\n"})
    ctr(x, "plex", "lscr.io/linuxserver/plex:latest", "sha256:" + SHA("d1plex"), labels=lab("plex"), net="host", networks=["host"],
        mounts=[("bind", D + "/plex/config", "/config", False), ("bind", "/mnt/media", "/media", True)])
    ctr(x, "tautulli", "lscr.io/linuxserver/tautulli:latest", "sha256:" + SHA("d1tau"), ports=[("8181/tcp", "", "8181")],
        mounts=[("bind", D + "/tautulli", "/config", False)])
    ctr(x, "uptime-kuma", "louislam/uptime-kuma:1", "sha256:" + SHA("d1uk"), labels=lab("monitoring"), ports=[("3001/tcp", "", "3001")],
        networks=["monitoring_default", "monitoring_internal"], mounts=[("volume", "monitoring_uptime-kuma", "/app/data", False)])
    ctr(x, "homepage", "ghcr.io/gethomepage/homepage:latest", "sha256:" + SHA("d1hp"), labels=lab("monitoring"), sock=True,
        ports=[("3000/tcp", "", "3000")], networks=["monitoring_default"], mounts=[("bind", D + "/monitoring/homepage", "/app/config", False)])
    ctr(x, "nebula-sync", "ghcr.io/lovelaze/nebula-sync:latest", "sha256:" + SHA("d1ns"), labels=lab("sync"), networks=["sync_default"])
    ctr(x, "watchtower", "containrrr/watchtower", "sha256:" + SHA("d1wt"), labels=lab("monitoring"), sock=True, networks=["monitoring_default"])
    ctr(x, "unbound", "mvance/unbound:latest", "sha256:" + SHA("d1ub"), labels=lab("pihole"), networks=["pihole_vlan20"])
    x.spec["docker"]["networks"] = [
        {"name": "bridge", "driver": "bridge", "ipam": [("172.17.0.0/16", "172.17.0.1")]}, {"name": "host", "driver": "host"},
        {"name": "none", "driver": "null"},
        {"name": "pihole_vlan20", "driver": "macvlan", "ipam": [("192.168.20.0/24", "192.168.20.1")], "parent": "eth0.20"},
        {"name": "monitoring_default", "driver": "bridge", "ipam": [("172.18.0.0/16", "172.18.0.1")]},
        {"name": "monitoring_internal", "driver": "bridge", "ipam": [("172.19.0.0/16", "")], "internal": True},
        {"name": "sync_default", "driver": "bridge", "ipam": [("172.20.0.0/16", "172.20.0.1")]}]
    x.expected = ["NOTE|os.bookworm.lts", "NOTE|os.noautoupdates", "NOTE|ports.lan", "NOTE|storage.sd",
                  "NOTE|ctr.unpinned.pihole", "NOTE|ctr.unpinned.plex", "NOTE|ctr.unpinned.tautulli", "NOTE|ctr.unpinned.uptime-kuma",
                  "NOTE|ctr.unpinned.homepage", "NOTE|ctr.unpinned.nebula-sync", "NOTE|ctr.unpinned.watchtower", "NOTE|ctr.unpinned.unbound",
                  "NOTE|ctr.norun.tautulli", "RISK|ctr.sock.homepage", "RISK|ctr.sock.watchtower", "NOTE|ctr.manager.watchtower",
                  "NOTE|compose.noremote"]
    x.docs_expect = ["bind /mnt/media:/media:ro", "volume monitoring_uptime-kuma:/app/data", "networks: monitoring_default monitoring_internal",
                     "pihole_vlan20            macvlan  192.168.20.0/24 gw 192.168.20.1, parent eth0.20",
                     "monitoring_internal      bridge   172.19.0.0/16, internal", "container pihole upstream DNS: 9.9.9.9 149.112.112.112",
                     "container pihole DHCP server: off", "compose files: /home/max/docker/pihole/compose.yml",
                     "/home/max/docker/plex: owned by max; in git repository /home/max/docker",
                     "repository /home/max/docker: changed files 0, untracked files 1, remotes (kind only): none", "memory: 8051 MB",
                     "32400  Plex_Media_Serv"]
    G.append(x)

    # ---------------- D2: 32-bit Raspbian bullseye with Docker and a Pi-hole v6 container: every section, two OS findings
    x = base("D2", "ann", code="bullseye", arch="armhf"); sshd_T(x); x.args = ["--docs"]; x.docs = True
    x.f("etc/os-release", 'PRETTY_NAME="Raspbian GNU/Linux 11 (bullseye)"\nNAME="Raspbian GNU/Linux"\nVERSION_ID="11"\nVERSION_CODENAME=bullseye\nID=raspbian\nID_LIKE=debian\n')
    docker_base(x, origin="https://download.docker.com/linux/raspbian bullseye/stable armhf Packages", listfile=True)
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n'
          'tcp LISTEN 0 4096 0.0.0.0:53 0.0.0.0:* users:(("docker-proxy",pid=900,fd=7))\n')
    ctr(x, "pihole", "pihole/pihole:2025.11.1", "sha256:" + SHA("d2pi"), ports=[("53/tcp", "", "53")],
        exec={"pihole -v": "  Core version is v6.2.3\n", "pihole-FTL --config dhcp.active": "false\n",
              "pihole-FTL --config dns.upstreams": "[\n  \"9.9.9.10\",\n  \"%s\"\n]\n" % x.c("upstreamjunk").replace("cnry", "dns.")})
    x.expected = ["NOTE|os.arch", "RISK|os.eol", "NOTE|ports.lan", "NOTE|ctr.norun.pihole", "NOTE|ctr.unpinned.pihole"]
    x.docs_expect = ["architecture: armhf", "upstream DNS: 9.9.9.10", "compose folders: none"]
    x.canaries = [c for c in x.canaries if "upstreamjunk" not in c]   # an upstream name is meant to show
    G.append(x)

    # ---------------- D3: Ubuntu on a PC (not a Pi), no Docker, no unattended-upgrades
    x = base("D3", "joe"); sshd_T(x); x.args = ["--docs"]; x.docs = True
    x.f("etc/os-release", 'PRETTY_NAME="Ubuntu 24.04.3 LTS"\nNAME="Ubuntu"\nVERSION_ID="24.04"\nVERSION_CODENAME=noble\nID=ubuntu\nID_LIKE=debian\n')
    x.files.pop("etc/rpi-issue"); x.spec["arch"] = "amd64"
    del x.spec["packages"]["unattended-upgrades"]
    x.cmd("ss", "-H -lntup", 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=600,fd=3))\n')
    x.expected = ["NOTE|os.noautoupdates", "NOTE|ports.lan"]
    x.docs_expect = ["Ubuntu 24.04.3 LTS (id ubuntu, codename noble)", "Raspberry Pi OS marker (/etc/rpi-issue): no", "containers: not checked"]
    G.append(x)

    # ---------------- D4: HA OS and D5: Fedora stop after System with one NOTE
    for n, osr, fid in [("D4", 'NAME="Home Assistant OS"\nID=haos\nPRETTY_NAME="Home Assistant OS 16.3"\n', "os.haos"),
                        ("D5", 'NAME="Fedora Linux"\nID=fedora\nVERSION_ID=43\nPRETTY_NAME="Fedora Linux 43"\n', "os.notdebian")]:
        x = base(n, "pat"); sshd_T(x); x.args = ["--docs"]; x.docs = True
        x.f("etc/os-release", osr); x.files.pop("etc/rpi-issue")
        x.expected = ["NOTE|" + fid]; x.blocker_only = True
        G.append(x)
    return G

def write(x):
    d = os.path.join(OUT, x.name); shutil.rmtree(d, ignore_errors=True)
    r = os.path.join(d, "root")
    for top in ["etc", "home", "srv", "root", "var/spool/cron", "usr/share/hassio", "var/lib"]:
        os.makedirs(os.path.join(r, top), exist_ok=True)
    # what runuser, passwd and getent need from the real /etc
    for p in ["alternatives", "pam.d", "security", "nsswitch.conf", "login.defs", "ld.so.cache", "ld.so.conf", "ld.so.conf.d", "environment", "default/locale", "localtime"]:
        s = "/etc/" + p; t = os.path.join(r, "etc", p)
        if os.path.isdir(s): shutil.copytree(s, t, symlinks=True, dirs_exist_ok=True)
        elif os.path.exists(s): os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(s, t)
    for p, content in x.files.items():
        t = os.path.join(r, p); os.makedirs(os.path.dirname(t), exist_ok=True)
        open(t, "w").write(content); os.chmod(t, x.modes[p])
    for repo, remote in x.repos:
        t = os.path.join(r, repo)
        g = ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-C", t]
        subprocess.run(g[:1] + ["init", "-q", t], check=True)
        subprocess.run(g + ["add", "-A"], check=True); subprocess.run(g + ["commit", "-qm", "init"], check=True)
        if remote: subprocess.run(g + ["remote", "add", "origin", remote], check=True)
        open(os.path.join(t, "untracked.txt"), "w").write("u\n")
    subprocess.run(["chown", "-R", "1000:1000", os.path.join(r, "home", x.owner)], check=True)
    open(os.path.join(d, "meminfo"), "w").write("MemTotal:       %d kB\nMemFree:         100000 kB\n" % x.meminfo_kb)
    spec = x.spec; spec["inspect_fmt"] = FMT; spec["inspect_fmt2"] = FMT2; spec["net_fmt"] = NFMT
    spec["dump"] = "DUMP " + " ".join(x.canaries)
    spec.setdefault("docker", {"version": "x", "compose": "x", "containers": []})
    # sshd -T -C user=<u>,...: the global answer, with per-user overrides (Match User blocks)
    gl = spec["cmds"].get("sshd", {}).get("-T")
    if gl is not None:
        for line in x.files.get("etc/passwd", "").splitlines():
            u = line.split(":")[0]; over = getattr(x, "sshd_user", {}).get(u, {})
            txt = "".join(l + "\n" for l in gl.splitlines() if l.split(" ")[0] not in over) + "".join("%s %s\n" % kv for kv in over.items())
            spec["cmds"]["sshd"]["-T -C user=%s,host=localhost,addr=127.0.0.1" % u] = txt
    json.dump(spec, open(os.path.join(d, "spec.json"), "w"), indent=1)
    meta = {"owner": x.owner, "canaries": x.canaries, "expected": sorted(x.expected), "have": sorted(set(x.have)),
            "blocker_only": getattr(x, "blocker_only", False), "inventory_only": getattr(x, "inventory_only", False),
            "inventory": getattr(x, "inventory", []), "root_owned": getattr(x, "root_owned", []), "no_docker_calls": getattr(x, "no_docker_calls", False),
            "env_canary": x.c("environ"), "args": getattr(x, "args", []), "docs": getattr(x, "docs", False),
            "docs_expect": getattr(x, "docs_expect", []), "lines_re": getattr(x, "lines_re", []), "lines_absent": getattr(x, "lines_absent", [])}
    json.dump(meta, open(os.path.join(d, "meta.json"), "w"), indent=1)

if __name__ == "__main__":
    for x in fixtures(): write(x)
    print("fixtures:", " ".join(sorted(os.listdir(OUT))))
