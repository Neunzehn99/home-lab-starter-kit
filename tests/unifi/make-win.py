#!/usr/local/bin/python3
# Builds the Windows test of unifi-export.ps1 (tests/unifi/win): runs every case with the Mac script against
# mock.py, records the console's answers, the requests made, exit code and output (the reference, since the
# Mac script passes run.py), writes win/cases.json and two throwaway test certificates, and packs a zip
# for Windows with the ps1 under test. Linux, python3, openssl, curl, jq.
#
#   python3 make-win.py <kit folder> <zip to write>
import base64, json, os, shutil, subprocess, sys, zipfile
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run as R

R.KIT = os.path.abspath(sys.argv[1]); R.RECORD = True
ZIP = os.path.abspath(sys.argv[2])
WIN = os.path.join(HERE, "win")

CASES = [  # name, test function, expected stderr text (empty: none checked)
    ("U1-full", R.t_full, ""), ("U8-too-many-details", R.t_toomany, ""), ("U2-wrong-key", R.t_badkey, "rejected the API key"),
    ("U3-no-integration-api", R.t_oldversion, "Network 9.4 or later"), ("U4-certificate-changes", R.t_pin, "connection failed"),
    ("U5-output-exists", R.t_exists, "output file exists"), ("U6-bad-address", R.t_badhost, "not an address"),
    ("U7-key-format", R.t_badkeyformat, "does not look like an API key")]
KEYS = {"U2-wrong-key": "Wr" + "x" * 30, "U7-key-format": 'abc"def'}

def pfx(name):
    d = os.path.join(R.WORK, "certs"); os.makedirs(d, exist_ok=True)
    k, c, p = (os.path.join(d, name + x) for x in (".key", ".pem", ".pfx"))
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3650", "-subj", "/CN=unifi-test",
                    "-keyout", k, "-out", c], check=True, capture_output=True)
    subprocess.run(["openssl", "pkcs12", "-export", "-inkey", k, "-in", c, "-out", p, "-passout", "pass:",
                    "-keypbe", "PBE-SHA1-3DES", "-certpbe", "PBE-SHA1-3DES", "-macalg", "sha1"], check=True, capture_output=True)
    return p

cases = []
for name, t, err in CASES:
    probs, r = t("sh")
    if probs: sys.exit("reference run %s failed: %s" % (name, probs))
    table = [{"method": q["method"], "path": q["path"], "query": q["query"], "status": q["status"], "body": q["body"]}
             for q in r["reqs"] if q["key_ok"]]
    c = {"name": name, "key": KEYS.get(name, R.KEY), "rc": r["rc"], "stderr": err, "output": os.path.exists(r["out"]) and name != "U5-output-exists",
         "outExists": name == "U5-output-exists", "host": "127.0.0.1;touch /tmp/x" if name == "U6-bad-address" else "",
         "swapAfter": 1 if name == "U4-certificate-changes" else 0, "table": table,
         "requests": [[q["method"], q["path"], q["query"]] for q in r["reqs"]]}
    if name == "U1-full":
        o = json.load(open(r["out"])); o.pop("generated"); o["console"].pop("address"); o["console"].pop("certificateSha256")
        c["expected"] = o
    cases.append(c)
os.makedirs(WIN, exist_ok=True)
json.dump({"apiKey": R.KEY, "canaries": R.CANARY, "long": R.LONG, "cases": cases}, open(os.path.join(WIN, "cases.json"), "w"), indent=1)
for n in ("a", "b"): shutil.copy(pfx(n), os.path.join(WIN, "test-%s.pfx" % n))
with zipfile.ZipFile(ZIP, "w", zipfile.ZIP_DEFLATED) as z:
    for f in ("run-win.ps1", "cases.json", "test-a.pfx", "test-b.pfx"): z.write(os.path.join(WIN, f), "unifi-win-test/" + f)
    z.write(os.path.join(R.KIT, "windows/unifi-export.ps1"), "unifi-win-test/unifi-export.ps1")
print("cases:", len(cases), " zip:", ZIP)
