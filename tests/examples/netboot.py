#!/usr/bin/env python3
"""Test of examples/netboot-reinstall (maintainer tool, not in the zip).

    python3 tests/examples/netboot.py [kit folder]      # Linux; needs bash; PASS/FAIL per case, exit 1 on any problem

write-card.sh runs unmodified with stand-ins on its PATH for id, hostname, findmnt, lsblk, swapon, dd, sync, sysctl and
vcgencmd; the stand-in for dd writes to a plain file instead of a card. Checked: without --erase nothing is written;
with it one write and a read-back; a read-back that differs once leads to a second write; twice leads to an abort that
says not to restart, and never to a third write; and every guard, each with one planted fault, stops before any write.
server-prepare.sh and server-serve.sh: only their refusals, with a stand-in for id and ip, each before anything is
written or installed. Their real work (loop devices, packages, services, exports) needs a system of its own and was
run by hand on a test host: see the README of the release and the Patterns block for what that covered.
"""
import hashlib, os, re, shutil, subprocess, sys, tempfile

kit = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", ".."))
EX = os.path.join(kit, "examples", "netboot-reinstall")
W = tempfile.mkdtemp(prefix="nb-"); PROBLEMS = []
BIN = os.path.join(W, "bin"); os.makedirs(BIN)
STUBS = {
    "id": '#!/bin/sh\n[ "$1" = -u ] && { cat "$FAKE/uid"; exit 0; }\nexec /usr/bin/id "$@"\n',
    "hostname": '#!/bin/sh\ncat "$FAKE/hostname"\n',
    "findmnt": '#!/bin/sh\ncase "$*" in "-no FSTYPE /") cat "$FAKE/rootfs" ;; "-rno SOURCE") cat "$FAKE/mounts" ;; *) echo "unexpected findmnt $*" >&2; exit 9 ;; esac\n',
    "lsblk": '#!/bin/sh\ncase "$*" in "-dno NAME") cat "$FAKE/disks" ;; "-bdno SIZE /dev/mmcblk0") cat "$FAKE/cardsize" ;; *) echo "unexpected lsblk $*" >&2; exit 9 ;; esac\n',
    "swapon": '#!/bin/sh\ncat "$FAKE/swaps"\n',
    "sync": '#!/bin/sh\nexit 0\n',
    "sysctl": '#!/bin/sh\necho "$*" >> "$FAKE/sysctl"\n',
    # dd: a write to the card goes to $FAKE/card (damaged while $FAKE/damage holds a number above 0), a read comes from it
    "dd": '''#!/bin/bash
i=""; o=""; n=""
for a in "$@"; do case "$a" in if=*) i="${a#if=}" ;; of=*) o="${a#of=}" ;; count=*) n="${a#count=}" ;; esac; done
echo "dd if=$i of=$o" >> "$FAKE/dd"
if [ -n "$o" ]; then
  [ "$o" = /dev/mmcblk0 ] || { echo "WRITE TO $o" >> "$FAKE/wrong-target"; exit 1; }
  cp "$i" "$FAKE/card"
  d=$(cat "$FAKE/damage" 2>/dev/null || echo 0)
  if [ "$d" -gt 0 ]; then printf X | /bin/dd of="$FAKE/card" bs=1 seek=7 conv=notrunc status=none; echo $((d-1)) > "$FAKE/damage"; fi
else
  [ "$i" = /dev/mmcblk0 ] || exit 1
  head -c "$n" "$FAKE/card"
fi
''',
}
for n, c in STUBS.items():
    open(os.path.join(BIN, n), "w").write(c); os.chmod(os.path.join(BIN, n), 0o755)
VCG = '#!/bin/sh\ncat "$FAKE/throttled"\n'


def report(name, ok, why=""):
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
    if not ok: PROBLEMS.append(name)


class Card:
    """One pretend Pi in the temporary system: everything is as write-card.sh expects until a case changes it."""
    def __init__(self, name):
        self.fake = os.path.join(W, name); os.makedirs(self.fake)
        self.image = os.path.join(self.fake, "target.img")
        open(self.image, "wb").write(os.urandom(300000))
        self.sha = hashlib.sha256(open(self.image, "rb").read()).hexdigest()
        self.old = b"OLD SYSTEM " * 40000
        open(os.path.join(self.fake, "card"), "wb").write(self.old)
        self.set(uid="0", hostname="netboot-temp", rootfs="nfs", mounts="10.9.8.7:/srv/netboot/root\ntmpfs\n", disks="mmcblk0\nsda\n", cardsize="64000000", swaps="")
        self.args = {"--host": "netboot-temp", "--card-bytes": "64000000", "--image-bytes": "300000", "--sha256": self.sha, "--image": self.image}
    def set(self, **kv):
        for k, v in kv.items(): open(os.path.join(self.fake, k), "w").write(v if v.endswith("\n") or not v else v + "\n")
    def run(self, *extra, drop=()):
        a = []
        for k, v in self.args.items():
            if k not in drop: a += [k, v]
        env = {"PATH": BIN + ":/usr/bin:/bin", "FAKE": self.fake, "HOME": self.fake}
        return subprocess.run(["bash", os.path.join(EX, "write-card.sh")] + a + list(extra), capture_output=True, text=True, env=env)
    def card(self): return open(os.path.join(self.fake, "card"), "rb").read()
    def writes(self):
        p = os.path.join(self.fake, "dd")
        return sum(1 for l in open(p) if "of=/dev/mmcblk0" in l) if os.path.exists(p) else 0
    def untouched(self): return self.card() == self.old and self.writes() == 0 and not os.path.exists(os.path.join(self.fake, "wrong-target"))


# ---- the four ways through
c = Card("dry"); r = c.run()
report("write-card: without --erase the checks pass and nothing is written", r.returncode == 0 and "CHECKS PASSED, nothing written" in r.stdout and c.untouched(), r.stdout + r.stderr)
c = Card("write"); r = c.run("--erase")
report("write-card: --erase writes once and verifies", r.returncode == 0 and "VERIFIED" in r.stdout and c.writes() == 1 and c.card() == open(c.image, "rb").read() and os.path.exists(os.path.join(c.fake, "sysctl")), r.stdout + r.stderr)
c = Card("retry"); c.set(damage="1"); r = c.run("--erase")
report("write-card: a read-back that differs once leads to a second write", r.returncode == 0 and "read-back 1 differs" in r.stdout and "VERIFIED" in r.stdout and c.writes() == 2, r.stdout + r.stderr)
c = Card("twice"); c.set(damage="5"); r = c.run("--erase")
report("write-card: two read-backs that differ abort, without a third write", r.returncode == 1 and "Do NOT restart" in r.stdout and "VERIFIED" not in r.stdout and c.writes() == 2, r.stdout + r.stderr)
c = Card("vcg-ok"); open(os.path.join(BIN, "vcgencmd"), "w").write(VCG); os.chmod(os.path.join(BIN, "vcgencmd"), 0o755); c.set(throttled="throttled=0x0"); r = c.run()
report("write-card: with vcgencmd and throttled=0x0 the checks pass", r.returncode == 0 and "not checked" not in r.stdout, r.stdout + r.stderr)
c = Card("vcg-bad"); c.set(throttled="throttled=0x50005"); r = c.run("--erase")
report("write-card guard: a power problem stops before the write", r.returncode == 1 and "power or heat problem" in r.stdout and c.untouched(), r.stdout + r.stderr)
os.remove(os.path.join(BIN, "vcgencmd"))

# ---- every guard, one planted fault each, always with --erase
FAULTS = [
    ("not root", dict(uid="1000"), {}, (), "not root"),
    ("another host name", dict(hostname="raspberrypi"), {}, (), "wrong machine"),
    ("root file system on the card", dict(rootfs="ext4"), {}, (), "/ is not NFS"),
    ("a second card", dict(disks="mmcblk0\nmmcblk1\n"), {}, (), "exactly one card"),
    ("the only card is not mmcblk0", dict(disks="mmcblk1\nsda\n"), {}, (), "exactly one card"),
    ("no card", dict(disks="sda\nnvme0n1\n"), {}, (), "found: none"),
    ("boot areas of an eMMC do not count as cards, a second one still does", dict(disks="mmcblk0\nmmcblk0boot0\nmmcblk0boot1\nmmcblk2\n"), {}, (), "exactly one card"),
    ("card of another size", dict(cardsize="32000000"), {}, (), "card size differs"),
    ("a partition of the card is mounted", dict(mounts="10.9.8.7:/srv/netboot/root\n/dev/mmcblk0p1\n"), {}, (), "is mounted"),
    ("swap on the card", dict(swaps="/dev/mmcblk0p3\n"), {}, (), "swap on the card"),
    ("image of another size", {}, {"--image-bytes": "300001"}, (), "image size differs"),
    ("image larger than the card", dict(cardsize="1000"), {"--card-bytes": "1000"}, (), "larger than the card"),
    ("image with another hash", {}, {"--sha256": "0" * 64}, (), "image hash differs"),
    ("image missing", {}, {"--image": "/nonexistent/target.img"}, (), "image not found"),
    ("no --host", {}, {}, ("--host",), "--host is missing"),
    ("no --card-bytes", {}, {}, ("--card-bytes",), "--card-bytes is missing"),
    ("no --sha256", {}, {}, ("--sha256",), "--sha256 is missing"),
    ("hash in capitals", {}, {"--sha256": "A" * 64}, (), "--sha256 is missing or not"),
]
for i, (name, state, args, drop, expect) in enumerate(FAULTS):
    c = Card("fault%d" % i); c.set(**state); c.args.update(args); r = c.run("--erase", drop=drop)
    report("write-card guard: " + name, r.returncode == 1 and expect in r.stdout and "VERIFIED" not in r.stdout and c.untouched(), "rc=%s %s" % (r.returncode, (r.stdout + r.stderr)[-300:]))
c = Card("opt"); r = c.run("--erase", "--target", "/dev/sda")
report("write-card: there is no option for the target", r.returncode == 1 and "unknown option" in r.stdout and c.untouched(), r.stdout + r.stderr)
src = open(os.path.join(EX, "write-card.sh")).read()
code = "\n".join(l for l in src.splitlines() if not l.lstrip().startswith("#"))
report("write-card: one write command, to the fixed card, and no restart in it", code.count("of=") == 1 and 'of="$CARD"' in code and "CARD=/dev/mmcblk0" in code and "reboot" not in code and "shutdown" not in code and "mkfs" not in code)

# ---- the server scripts: refusals only, each before anything is written
GOOD = dict(PI_IP="10.9.8.20", SERVER_IP="10.9.8.7", GATEWAY_IP="10.9.8.1", DNS_IP="10.9.8.1", NETMASK="255.255.255.0", PREFIX="24",
            IMAGE_URL="https://downloads.example/raspios-lite-arm64.img.xz", IMAGE_SHA256="a" * 64, TEMP_HOSTNAME="netboot-temp", NETBOOT_DIR="/srv/netboot-test-%d" % os.getpid(),
            NEW_HOSTNAME="pi-new", PI_USER="admin", KEYS_FILE=os.path.join(W, "keys.pub"), TIME_ZONE="Europe/Berlin", LOCALE="en_GB.UTF-8", KEYBOARD="gb", SSH_PASSWORD_LOGIN="no")
open(GOOD["KEYS_FILE"], "w").write("# the admin computer\nssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeFakeFakeFakeFakeFakeFakeFakeFakeFakeFake admin\n")
PRIV = os.path.join(W, "id"); open(PRIV, "w").write("-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----\n")
JUNK = os.path.join(W, "junk.pub"); open(JUNK, "w").write("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFake admin\nnot a key line\n")
SBIN = os.path.join(W, "sbin"); os.makedirs(SBIN)
open(os.path.join(SBIN, "id"), "w").write('#!/bin/sh\n[ "$1" = -u ] && { echo "${FAKE_UID:-0}"; exit 0; }\nexec /usr/bin/id "$@"\n'); os.chmod(os.path.join(SBIN, "id"), 0o755)
open(os.path.join(SBIN, "ip"), "w").write('#!/bin/sh\nexit 0\n'); os.chmod(os.path.join(SBIN, "ip"), 0o755)   # this machine has none of the addresses


def server(script, change, *args, uid="0"):
    v = dict(GOOD); v.update(change)
    conf = os.path.join(W, "netboot.conf"); open(conf, "w").write("".join('%s="%s"\n' % kv for kv in v.items()))
    r = subprocess.run(["bash", os.path.join(EX, script), conf] + list(args), capture_output=True, text=True, env={"PATH": SBIN + ":/usr/sbin:/usr/bin:/sbin:/bin", "FAKE_UID": uid})
    return r, v["NETBOOT_DIR"]

PREP = [
    ("a marker left in", dict(PI_IP="<Pi address>"), "still holds a marker"),
    ("an empty value", dict(DNS_IP=""), "DNS_IP is empty"),
    ("not an address", dict(GATEWAY_IP="10.9.8.300"), "GATEWAY_IP is not an IPv4 address"),
    ("Pi and server the same", dict(SERVER_IP="10.9.8.20"), "are the same"),
    ("the Pi as its own DNS server", dict(DNS_IP="10.9.8.20"), "DNS_IP is the Pi itself"),
    ("a hash that is none", dict(IMAGE_SHA256="abc"), "IMAGE_SHA256"),
    ("an image address that is not an image", dict(IMAGE_URL="https://downloads.example/page.html"), "IMAGE_URL"),
    ("both systems with one host name", dict(NEW_HOSTNAME="netboot-temp"), "must differ"),
    ("root as the user", dict(PI_USER="root"), "must not be root"),
    ("a folder outside /srv", dict(NETBOOT_DIR="/home/someone/netboot"), "directly under /srv"),
    ("the whole of /srv", dict(NETBOOT_DIR="/srv/"), "directly under /srv"),
    ("a private key as the keys file", dict(KEYS_FILE=PRIV), "private key"),
    ("a keys file with another line", dict(KEYS_FILE=JUNK), "not a public key"),
    ("no keys file", dict(KEYS_FILE="/nonexistent/keys"), "KEYS_FILE not found"),
    ("password logins neither yes nor no", dict(SSH_PASSWORD_LOGIN="maybe"), "yes or no"),
]
for name, change, expect in PREP:
    r, n = server("server-prepare.sh", change)
    report("server-prepare refuses: " + name, r.returncode == 1 and expect in r.stderr and not os.path.exists(n if n.startswith("/srv/netboot-test-") else GOOD["NETBOOT_DIR"]), "rc=%s %s" % (r.returncode, (r.stdout + r.stderr)[-300:]))
r, n = server("server-prepare.sh", {}, uid="1000")
report("server-prepare refuses: not root", r.returncode == 1 and "run as root" in r.stderr and not os.path.exists(n), r.stderr)
r, n = server("server-prepare.sh", {})
report("server-prepare refuses: an address this machine does not have, before anything is written", r.returncode == 1 and ("is not an address of this machine" in r.stderr or "missing tool" in r.stderr or "less than 15 GB" in r.stderr or "not a Debian-family" in r.stderr) and not os.path.exists(n), r.stdout + r.stderr)
r, n = server("server-prepare.sh", {}, "--force")
report("server-prepare refuses: an unknown option", r.returncode == 1 and "unknown option" in r.stderr and not os.path.exists(n), r.stderr)
for name, change, args, expect in (
        ("a marker left in", dict(SERVER_IP="<server address>"), ("start",), "still holds a marker"),
        ("start before the build", {}, ("start",), "run server-prepare.sh first"),
        ("stop without a job", {}, ("stop",), "no job state"),
        ("remove without a job", {}, ("remove",), "no job state"),
        ("tftp-off without a job", {}, ("tftp-off",), "no job state"),
        ("a folder outside /srv", dict(NETBOOT_DIR="/etc"), ("remove",), "directly under /srv"),
        ("no action", {}, (), "usage"),
        ("an unknown action", {}, ("restart",), "usage")):
    r, n = server("server-serve.sh", change, *args)
    report("server-serve refuses: " + name, r.returncode == 1 and expect in r.stderr and not os.path.exists(GOOD["NETBOOT_DIR"]), "rc=%s %s" % (r.returncode, (r.stdout + r.stderr)[-300:]))
for s in ("server-prepare.sh", "server-serve.sh"):
    t = "\n".join(l for l in open(os.path.join(EX, s)).read().splitlines() if not l.lstrip().startswith("#"))
    report("%s: no DHCP server, no export to everyone, no firewall change" % s, "dnsmasq" not in t and "isc-dhcp" not in t and not re.search(r'[\s"]\*\(', t) and "ufw " not in t and "iptables" not in t and "nft " not in t)

shutil.rmtree(W, ignore_errors=True)
print("problems: %d" % len(PROBLEMS))
sys.exit(1 if PROBLEMS else 0)
