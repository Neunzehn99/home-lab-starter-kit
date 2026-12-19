#!/usr/local/bin/python3
# Builds the fixtures for the restore tests: Pi-hole Teleporter archives (v6 zip, v5 tar.gz) and Home
# Assistant backups (SecureTar v3 and v2 encrypted, plain, HA OS style with add-ons, broken ones).
# Run with a python that has securetar (the venv from README.md). Usage: build.py <out dir>
import gzip, io, json, os, shutil, sys, tarfile, zipfile
import securetar

OUT = sys.argv[1]
KEY = "Q7KD-3MZX-PL2W-8RTN-V4HC-J9SB-6FYA"   # test key in the emergency kit format
CANARIES = []


def cnry(s):
    v = "cnryRESTORE" + s; CANARIES.append(v); return v


def tinfo(name, data, mode=0o644, kind=tarfile.REGTYPE, link=""):
    t = tarfile.TarInfo(name); t.size = len(data) if kind == tarfile.REGTYPE else 0
    t.mode = mode; t.mtime = 1797400000; t.type = kind; t.linkname = link
    return t


_CONFIG = None


def config_files():   # the same files (and the same random database bytes) for every backup
    global _CONFIG
    if _CONFIG is None: _CONFIG = _config_files()
    return dict(_CONFIG)


def _config_files():
    return {
        "data/.HA_VERSION": b"2026.12.2",
        "data/configuration.yaml": b"default_config:\nhomeassistant:\n  name: %s\n" % cnry("haname").encode(),
        "data/secrets.yaml": b"api_key: %s\n" % cnry("secret").encode(),
        "data/automations.yaml": b"- id: '1'\n  alias: %s\n" % cnry("automation").encode(),
        "data/.storage/core.config_entries": json.dumps({"data": {"entries": [{"token": cnry("token")}]}}).encode(),
        "data/.storage/auth": json.dumps({"users": [cnry("user")]}).encode(),
        "data/home-assistant_v2.db": b"SQLite format 3\x00" + os.urandom(200000),
        "data/custom_components/demo/__init__.py": b"# demo\n",
    }


def inner_tar(files, extra=()):
    """The plain gzipped tar that HA calls homeassistant.tar.gz (before encryption)."""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        t.addfile(tinfo("./homeassistant.json", b"{}"), io.BytesIO(b"{}"))   # outside data/: skipped by the restore
        dirs = sorted({os.path.dirname(n) for n in files} | {"data"})
        for d in dirs:
            if d: t.addfile(tinfo("./" + d, b"", 0o755, tarfile.DIRTYPE))
        for n, d in files.items(): t.addfile(tinfo("./" + n, d), io.BytesIO(d))
        for ti, d in extra: t.addfile(ti, io.BytesIO(d))
    return buf.getvalue()


def backup_json(protected, addons=(), folders=(), version="2026.12.2", sup=None, exclude_db=False):
    return json.dumps({"slug": "a1b2c3d4", "version": 2, "name": "Automatic backup %s" % version, "date": "2026-12-16T04:45:00.000000+01:00",
                       "type": "partial" if not addons else "full", "supervisor_version": sup,
                       "extra": {"instance_id": "0123456789abcdef", "with_automatic_settings": True},
                       "homeassistant": {"version": version, "exclude_database": exclude_db, "size": 0.2},
                       "compressed": True, "protected": protected, "crypto": "aes128" if protected else None,
                       "addons": [{"slug": a[0], "name": a[1], "version": a[2], "size": 0.1} for a in addons],
                       "folders": list(folders), "repositories": []}, indent=2).encode()


def ha_backup(path, protected, version=3, addons=(), folders=(), files=None, extra=(), bj=None):
    files = files or config_files()
    plain = inner_tar(files, extra)
    with tarfile.open(path, "w:", format=tarfile.PAX_FORMAT) as outer:
        b = bj if bj is not None else backup_json(protected, addons, folders, sup="2026.12.1" if addons else None)
        outer.addfile(tinfo("./backup.json", b), io.BytesIO(b))
        if protected:
            arch = securetar.SecureTarArchive(None, "w", fileobj=outer.fileobj, password=KEY, create_version=version)
            arch._tar = outer   # write the encrypted member into this outer tar
            arch.import_tar(io.BytesIO(plain), tinfo("./homeassistant.tar.gz", plain))
            for a in addons:
                d = gzip.compress(b"addon " + a[0].encode())
                arch.import_tar(io.BytesIO(d), tinfo("./%s.tar.gz" % a[0], d))
        else:
            outer.addfile(tinfo("./homeassistant.tar.gz", plain), io.BytesIO(plain))
    return files


def zipit(path, files):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for n, d in files.items(): z.writestr(n, d)


def main():
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
    f = lambda n: os.path.join(OUT, n)
    v6 = {"etc/pihole/pihole.toml": b"[webserver.api]\n  pwhash = \"%s\"\n" % cnry("pwhash").encode(),
          "etc/pihole/gravity.db": b"SQLite format 3\x00" + os.urandom(4000), "etc/pihole/pihole-FTL.db": b"SQLite format 3\x00",
          "etc/hosts": b"127.0.0.1 localhost\n", "etc/pihole/dhcp.leases": b"", "etc/dnsmasq.d/README": b"x\n"}
    zipit(f("pi-hole_testpi_teleporter_2026-12-16_05-50-00_CET.zip"), v6)
    with tarfile.open(f("pi-hole-testpi-teleporter_2026-12-16_05-50-00.tar.gz"), "w:gz") as t:
        for n, d in {"adlist.json": b"[]", "setupVars.conf": b"WEBPASSWORD=%s\nDHCP_ACTIVE=true\n" % cnry("webpw").encode(),
                     "custom.list": b"192.168.1.5 nas.lan\n", "group.json": b"[]", "client.json": b"[]",
                     "dnsmasq.d/05-pihole-custom-cname.conf": b"cname=a.lan,b.lan\n"}.items():
            t.addfile(tinfo(n, d), io.BytesIO(d))
    # a zip whose member data is damaged: the listing works, decompression fails
    zipit(f("damaged.zip"), v6)
    raw = bytearray(open(f("damaged.zip"), "rb").read())
    pos = raw.find(b"PK\x03\x04", 1)   # second local header: damage the data of the first member before it
    for i in range(60, min(pos, 200)): raw[i] ^= 0xFF
    open(f("damaged.zip"), "wb").write(raw)
    ha_backup(f("Automatic backup 2026.12.2 v3.tar"), True, 3)
    ha_backup(f("ha-v2.tar"), True, 2)
    ha_backup(f("ha-plain.tar"), False)
    ha_backup(f("ha-os.tar"), True, 3, addons=[("core_mosquitto", "Mosquitto broker", "6.5.1"), ("a0d7b954_nodered", "Node-RED", "19.0.2")],
              folders=["share", "ssl", "media"])
    # truncated outer tar
    d = open(f("ha-plain.tar"), "rb").read(); open(f("truncated.tar"), "wb").write(d[: len(d) // 2])
    # backup.json not JSON
    ha_backup(f("badjson.tar"), False, bj=b"{not json")
    # says not encrypted, inner is encrypted
    ha_backup(f("mismatch.tar"), True, 3, bj=backup_json(False))
    # traversal and absolute link inside data/: the restore must refuse and write nothing outside the target
    ev = b"evil %s\n" % cnry("evil").encode()
    ha_backup(f("evil.tar"), False, extra=[(tinfo("./data/../../evil.txt", ev), ev),
                                         (tinfo("./data/link", b"", kind=tarfile.SYMTYPE, link="/etc/passwd"), b"")])
    open(f("notes.txt"), "w").write("just text %s\n" % cnry("text"))
    zipit(f("other.zip"), {"readme.txt": b"hello"})
    json.dump({"key": KEY, "canaries": CANARIES, "config": sorted(n[5:] for n in config_files())}, open(f("meta.json"), "w"), indent=1)
    print("fixtures in", OUT)


if __name__ == "__main__":
    main()
