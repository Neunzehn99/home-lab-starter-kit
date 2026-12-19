#!/usr/local/bin/python3
# Mock UniFi console for unifi-export tests: HTTPS with a self-signed certificate, the Network Integration
# API's page envelope (offset, limit, count, totalCount, data) and schema field names from Ubiquiti's spec
# (Network 10.1.68). Logs every request; on every request also checks that the API key is not in any
# process's command line or environment.
import hashlib, http.server, json, os, ssl, sys, threading, uuid
from urllib.parse import urlsplit, parse_qs

CFG = json.load(open(sys.argv[1]))           # scenario: key, data, log path, certs, swap_after
LOG = open(CFG["log"], "a", buffering=1)
KEY = CFG["key"]
BASE = "/proxy/network/integration"
CONN = {"n": 0}

def key_in_procs():
    hits = []
    if not os.path.isdir("/proc"): return hits          # macOS: this check needs Linux
    for pid in os.listdir("/proc"):
        if not pid.isdigit() or int(pid) == os.getpid(): continue
        for f in ("cmdline", "environ"):
            try:
                if KEY.encode() in open("/proc/%s/%s" % (pid, f), "rb").read(): hits.append("%s:%s" % (pid, f))
            except OSError: pass
    return hits

class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def send(self, rec, code, obj):
        b = json.dumps(obj).encode()
        if CFG.get("record"): rec["status"] = code; rec["body"] = b.decode()
        LOG.write(json.dumps(rec) + "\n")
        self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)
    def any(self):
        u = urlsplit(self.path); q = parse_qs(u.query)
        rec = {"method": self.command, "path": u.path, "query": u.query, "key_ok": self.headers.get("X-API-KEY") == KEY,
               "key_in_procs": key_in_procs()}
        if self.command != "GET": return self.send(rec, 405, {"statusCode": 405, "statusName": "METHOD_NOT_ALLOWED"})
        if not rec["key_ok"]: return self.send(rec, 401, {"statusCode": 401, "statusName": "UNAUTHORIZED", "message": "invalid key"})
        if not u.path.startswith(BASE + "/"): return self.send(rec, 404, {"statusCode": 404})
        p = u.path[len(BASE):]
        ans = CFG["data"].get(p)
        if ans is None: return self.send(rec, 404, {"statusCode": 404, "statusName": "NOT_FOUND", "requestPath": p})
        if isinstance(ans, dict) and "_status" in ans: return self.send(rec, ans["_status"], {"statusCode": ans["_status"]})
        if isinstance(ans, dict) and "_raw" in ans: return self.send(rec, 200, ans["_raw"])
        if isinstance(ans, list):                      # a list endpoint: page it as the console does
            off = int(q.get("offset", ["0"])[0]); lim = min(int(q.get("limit", ["25"])[0]), 200)
            page = ans[off:off + lim]
            return self.send(rec, 200, {"offset": off, "limit": lim, "count": len(page), "totalCount": len(ans), "data": page})
        return self.send(rec, 200, ans)
    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = any

class S(http.server.ThreadingHTTPServer):
    def get_request(self):
        sock, addr = self.socket.accept()
        CONN["n"] += 1
        ctx = CTX_B if (CFG.get("swap_after") and CONN["n"] > CFG["swap_after"]) else CTX_A
        return ctx.wrap_socket(sock, server_side=True), addr

def ctx(c, k):
    x = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); x.load_cert_chain(c, k); return x
CTX_A = ctx(CFG["cert"], CFG["keyfile"]); CTX_B = ctx(CFG["cert_b"], CFG["keyfile_b"])
srv = S(("127.0.0.1", CFG["port"]), H)
open(CFG["ready"], "w").write("ready\n")
srv.serve_forever()
