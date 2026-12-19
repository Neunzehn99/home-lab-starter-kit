#!/usr/bin/env python3
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: only the given config folder, which must be empty apart from backups/.
#   Never: run as root; take the encryption key from an argument or the environment, or show it; write
#     outside the config folder; extract absolute paths, '..', links leaving the folder or device files;
#     print file contents.
"""ha-restore-manual.py: restore a Home Assistant backup into an empty config folder by hand.

Fallback only, when "Restore from backup" in Home Assistant's onboarding fails. Runs on the Pi as the
admin user, with Home Assistant stopped, in a throwaway venv that has the securetar library
(see Runbooks, "Restore Home Assistant by hand"):

  /tmp/ha-restore/bin/python ~/stacks/host/ha-restore-manual.py --check-key <backup.tar>
  /tmp/ha-restore/bin/python ~/stacks/host/ha-restore-manual.py <backup.tar> <empty config folder>

Reads backup.json and homeassistant.tar.gz from the backup (a plain tar), asks for the encryption key
from the emergency kit if the backup is encrypted (typed, never shown, never taken from an argument or
the environment), checks the key, then extracts the files under data/ into the config folder. The
folder must exist and hold nothing but a backups folder. Extraction uses Python's "data" filter: no
absolute paths, no "..", no links leaving the folder, no device files. Prints counts and names of
key files only, never file contents. Writes nothing outside the config folder.
"""
import getpass
import json
import os
import sys
import tarfile

VERSION = "1.0.0"
STREAM_BUFSIZE = 1024 * 1024


def fail(msg, code=1):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(code)


def basename(name):
    return name.rstrip("/").split("/")[-1]


def find_member(outer, base):
    for m in outer.getmembers():
        if basename(m.name) == base and m.isfile():
            return m
    return None


def read_meta(path):
    """Return (backup.json as dict, TarInfo of homeassistant.tar.gz)."""
    try:
        outer = tarfile.open(path, "r:")
    except (OSError, tarfile.TarError) as e:
        fail("not a readable backup file (%s)" % e)
    with outer:
        try:
            bj = find_member(outer, "backup.json")
            inner = find_member(outer, "homeassistant.tar.gz")
        except (OSError, tarfile.TarError) as e:
            fail("not a readable backup file (%s)" % e)
        if bj is None or inner is None:
            fail("backup.json or homeassistant.tar.gz missing: not a Home Assistant backup")
        try:
            meta = json.load(outer.extractfile(bj))
        except ValueError:
            fail("backup.json is not readable")
    return meta, inner


def open_inner(path, inner, key):
    """Return (close function, readable stream of the gzipped inner tar, decrypted when a key is given)."""
    if key is None:
        outer = tarfile.open(path, "r:")
        return outer.close, outer.extractfile(inner)
    arch = securetar.SecureTarArchive(path, "r", password=key)
    arch.open()
    dec = arch.extract_tar(arch.tar.getmember(inner.name))
    stream = dec.__enter__()

    def close():
        dec.__exit__(None, None, None)
        arch.close()
    return close, stream


def check_key(path, inner, key):
    arch = securetar.SecureTarArchive(path, "r", password=key)
    arch.open()
    try:
        return arch.validate_password(arch.tar.getmember(inner.name))
    except (securetar.SecureTarError, ValueError):
        return False
    finally:
        arch.close()


def target_ok(target):
    if not os.path.isdir(target):
        fail("config folder %s does not exist (create it empty first)" % target)
    extra = [n for n in os.listdir(target) if n != "backups"]
    if extra:
        fail("config folder is not empty (%d entries besides backups): move it away and create a new empty one" % len(extra))


def members(tf, stats):
    """Members under data/, renamed to their path inside the config folder; everything else skipped."""
    for m in tf:
        n = m.name
        while n.startswith("./"):
            n = n[2:]
        if n == "data" or n == "data/":
            continue
        if not n.startswith("data/"):
            stats["skipped"] += 1
            continue
        rel = n[len("data/"):]
        if rel == "backups" or rel.startswith("backups/"):
            stats["skipped"] += 1
            continue
        m.name = rel
        if m.isfile():
            stats["files"] += 1
            stats["bytes"] += m.size
        yield m


def main(argv):
    global securetar
    args = [a for a in argv if a != "--check-key"]
    check_only = "--check-key" in argv
    if (check_only and len(args) != 1) or (not check_only and len(args) != 2) or any(a.startswith("-") for a in args):
        print("usage: ha-restore-manual.py --check-key <backup.tar>\n"
              "       ha-restore-manual.py <backup.tar> <empty config folder>", file=sys.stderr)
        sys.exit(2)
    if sys.version_info < (3, 12):
        fail("needs Python 3.12 or newer (tar extraction filter)")
    if os.geteuid() == 0:
        fail("run as the admin user, not with sudo")
    path = args[0]
    print("ha-restore-manual %s" % VERSION)
    meta, inner = read_meta(path)
    ha = meta.get("homeassistant") or {}
    encrypted = meta.get("protected") is True
    print("backup: date %s, Home Assistant %s, encrypted %s, database %s" % (
        meta.get("date", "-"), ha.get("version", "-"), "yes" if encrypted else "no",
        "excluded" if ha.get("exclude_database") else "included"))
    if not check_only:
        target_ok(args[1])
    key = None
    if encrypted:
        try:
            import securetar as _st
        except ImportError:
            fail("the securetar library is missing: run this with the venv's python (see Runbooks)")
        securetar = _st
        key = getpass.getpass("Encryption key (emergency kit in 1Password, with the hyphens): ").strip()
        if not key:
            fail("no key entered")
        if not check_key(path, inner, key):
            fail("the key does not open this backup (wrong key, or an older emergency kit is needed)")
        print("key: opens the backup")
    elif check_only:
        print("key: not needed, the backup is not encrypted")
    if check_only:
        return 0
    target = os.path.abspath(args[1])
    stats = {"files": 0, "bytes": 0, "skipped": 0}
    close, stream = open_inner(path, inner, key)
    try:
        with tarfile.open(fileobj=stream, mode="r|gz", bufsize=STREAM_BUFSIZE) as tf:
            tf.extractall(path=target, members=members(tf, stats), filter="data")
    except (tarfile.TarError, OSError, EOFError) as e:
        fail("extraction stopped (%s): the config folder is incomplete, move it away before trying again" % e)
    finally:
        close()
    if stats["files"] == 0:
        fail("no files under data/ in homeassistant.tar.gz: nothing was restored")
    print("restored: %d files, %d bytes; %d entries skipped (outside data/ or backups)" % (stats["files"], stats["bytes"], stats["skipped"]))
    ver = ""
    try:
        with open(os.path.join(target, ".HA_VERSION")) as f:
            ver = f.read(40).strip()
    except OSError:
        pass
    print(".HA_VERSION: %s" % (ver or "missing"))
    for n in ["configuration.yaml", ".storage/core.config_entries", ".storage/auth", "home-assistant_v2.db"]:
        print("%s: %s" % (n, "present" if os.path.exists(os.path.join(target, n)) else "missing"))
    return 0


securetar = None
if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
