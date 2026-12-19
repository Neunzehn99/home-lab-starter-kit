#!/usr/bin/env python3
"""Mock test of the USB lookup in setup-base.sh --detect (maintainer tool, not in the zip).

    python3 tests/detect/run.py [kit folder]

Extracts usb_ids() and usb_driver() from stacks/host/setup-base.sh unchanged and runs them in bash
against fake sysfs trees shaped like a Pi 4 with a USB-SATA adapter, with a stub udevadm on PATH.
Found on a real Pi (2026-12-17): on trixie, udev names the adapter only as ID_USB_VENDOR_ID/ID_USB_MODEL_ID,
so the old lookup (ID_VENDOR_ID) gave an empty ID and an UNKNOWN adapter. Runs as any user.
"""
import os, re, subprocess, sys, tempfile

kit = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
src = open(os.path.join(kit, "stacks", "host", "setup-base.sh")).read()
funcs = ""
for name in ("usb_intf", "usb_ids", "usb_driver"):
    m = re.search(r"^%s\(\) \{\n.*?^\}\n" % name, src, re.M | re.S)
    if not m: sys.exit("FAIL: %s() not found in setup-base.sh" % name)
    funcs += m.group(0)
# detect must use the functions, and must not fall back to grepping all of lsusb
if 'usbid="$(usb_ids ' not in src or 'drv="$(usb_driver ' not in src: sys.exit("FAIL: detect does not use usb_ids/usb_driver")
if re.search(r'grep -i "\$usbid"', src): sys.exit("FAIL: detect still greps lsusb for the ID")

PCI = "devices/platform/scb/fd500000.pcie/pci0000:00/0000:00:00.0/0000:01:00.0"
def tree(root, vendor="14b0", product="0206", driver="usb-storage", with_ids=True):
    usb = os.path.join(root, PCI, "usb2/2-1"); intf = os.path.join(usb, "2-1:1.0")
    disk = os.path.join(intf, "host0/target0:0:0/0:0:0:0")
    os.makedirs(disk); os.makedirs(os.path.join(root, PCI, "usb2"), exist_ok=True)
    open(os.path.join(root, PCI, "usb2", "idVendor"), "w").write("1d6b\n")     # root hub: must not be picked
    open(os.path.join(root, PCI, "usb2", "idProduct"), "w").write("0003\n")
    if with_ids:
        open(os.path.join(usb, "idVendor"), "w").write(vendor + "\n"); open(os.path.join(usb, "idProduct"), "w").write(product + "\n")
    drvdir = os.path.join(root, "bus/usb/drivers", driver); os.makedirs(drvdir)
    os.symlink(drvdir, os.path.join(intf, "driver"))
    sd = os.path.join(root, "bus/scsi/drivers/sd"); os.makedirs(sd); os.symlink(sd, os.path.join(disk, "driver"))   # the disk's own driver: not it
    return disk

UDEV_NEW = "ID_MODEL=ExampleSSD1\nID_USB_MODEL=ExampleSSD1\nID_USB_MODEL_ID=0206\nID_USB_VENDOR=Example\nID_USB_VENDOR_ID=14b0\n"   # real Pi, trixie
UDEV_OLD = "ID_VENDOR=StarTech\nID_VENDOR_ID=14b0\nID_MODEL_ID=0206\n"
CASES = [
    # name, sysfs ids present, udev answer, expected id, expected driver
    ("real Pi: sysfs ids, udev with ID_USB_* only", True, UDEV_NEW, "14b0:0206", "usb-storage"),
    ("no ids in sysfs, udev ID_USB_* (trixie)", False, UDEV_NEW, "14b0:0206", "usb-storage"),
    ("no ids in sysfs, udev old names only", False, UDEV_OLD, "14b0:0206", "usb-storage"),
    ("nothing anywhere", False, "ID_MODEL=X\n", "", "usb-storage"),
    ("garbage in udev", False, "ID_USB_VENDOR_ID=zz\nID_USB_MODEL_ID=0206\n", "", "usb-storage"),
    ("uas driver", True, "", "14b0:0206", "uas"),
    ("SD card or NVMe: no USB interface above", None, "", "", ""),
]
bad = 0
for name, ids, udev, want_id, want_drv in CASES:
    with tempfile.TemporaryDirectory() as t:
        if ids is None:
            disk = os.path.join(t, "sys/devices/platform/emmc2bus/fe340000.mmc/mmc_host/mmc0/mmc0:0001/block/mmcblk0"); os.makedirs(disk)
        else:
            disk = tree(os.path.join(t, "sys"), driver=want_drv, with_ids=ids)
        b = os.path.join(t, "bin"); os.makedirs(b)
        open(os.path.join(t, "udev.txt"), "w").write(udev)
        u = os.path.join(b, "udevadm"); open(u, "w").write('#!/bin/bash\n[ "$*" = "info -q property -n /dev/sda" ] || { echo "UNPLANNED $*" >&2; exit 9; }\ncat "%s/udev.txt"\n' % t); os.chmod(u, 0o755)
        script = funcs + 'printf "%%s|%%s" "$(usb_ids "%s" sda)" "$(usb_driver "%s")"\n' % (disk, disk)
        p = subprocess.run(["bash", "-c", script], capture_output=True, text=True, env={"PATH": b + ":/usr/bin:/bin"})
        got = p.stdout
        ok = p.returncode == 0 and got == "%s|%s" % (want_id, want_drv) and "UNPLANNED" not in p.stderr
        print("%-4s %s%s" % ("PASS" if ok else "FAIL", name, "" if ok else "  got %r, rc %d, %s" % (got, p.returncode, p.stderr.strip())))
        bad += not ok
print("detect usb check: %d problem(s)" % bad)
sys.exit(1 if bad else 0)
