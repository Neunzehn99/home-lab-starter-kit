#!/usr/bin/python3
# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: nothing on disk.
#   Never: connect anywhere but the URL in the root-owned /etc/ha-mcp-bridge/url (127.0.0.1); put that
#     URL or its secret path in arguments, logs or error messages; use anything outside the Python
#     standard library.
"""ha-mcp-bridge: relay MCP JSON-RPC between stdio and a local streamable-HTTP server.

Runs on the Pi as the forced command of the SSH user claude-ha. The Claude
desktop app on the admin PC starts `ssh -T <host>-mcp`; this script then forwards
every JSON-RPC line from stdin to the ha-mcp container and writes the
server's answers back to stdout.

Standard library only. The server URL (with its secret path) is read from a
root-owned file the SSH user may read but not change; it never appears in
arguments, logs or error messages.

Behaviour:
- One HTTP POST per incoming message, each in its own thread, so a slow tool
  call does not block other requests.
- Keeps the Mcp-Session-Id from the initialize answer and sends it, together
  with MCP-Protocol-Version, on every later request.
- Answers come back either as one JSON body or as a server-sent event stream;
  both are written to stdout as one JSON-RPC message per line.
- A lost session (server restart) or an unreachable server turns into a
  JSON-RPC error for the pending request instead of a hang.
- After the client's notifications/initialized, holds the GET stream for
  messages the server sends on its own (notifications, server-to-client
  requests) and reconnects it while the session lives.
- On end of input, ends the session with DELETE and exits.
"""

import http.client
import json
import sys
import threading
import urllib.parse

URL_FILE = "/etc/ha-mcp-bridge/url"
ALLOWED_HOSTS = {"127.0.0.1", "localhost"}
TIMEOUT = 600  # seconds; long tool calls are allowed
SESSION_LOST = -32001
SERVER_UNREACHABLE = -32002

_out_lock = threading.Lock()
_state_lock = threading.Lock()
_session = {"id": None, "protocol": None}
_initialized = threading.Event()


def log(message):
    sys.stderr.write("ha-mcp-bridge: " + message + "\n")
    sys.stderr.flush()


def write_message(message):
    line = json.dumps(message, separators=(",", ":"), ensure_ascii=False)
    with _out_lock:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()


def write_raw_json(text):
    """Write one JSON body (object or array) as one line, normalized."""
    try:
        parsed = json.loads(text)
    except ValueError:
        log("server sent a body that is not JSON; dropped")
        return
    write_message(parsed)


def load_url(path):
    try:
        with open(path, encoding="utf-8") as handle:
            raw = handle.read().strip()
    except OSError as exc:
        log("cannot read the URL file (" + exc.__class__.__name__ + ")")
        sys.exit(1)
    parsed = urllib.parse.urlsplit(raw)
    if parsed.scheme != "http" or parsed.hostname not in ALLOWED_HOSTS or not parsed.port:
        log("URL file must hold http://127.0.0.1:<port>/<secret path>")
        sys.exit(1)
    if len(parsed.path.strip("/")) < 16:
        log("URL file must contain a secret path of at least 16 characters")
        sys.exit(1)
    return parsed


def error_for(message, code, text):
    """JSON-RPC error answer for a request; None for notifications and answers."""
    if isinstance(message, dict) and "method" in message and "id" in message:
        return {"jsonrpc": "2.0", "id": message["id"], "error": {"code": code, "message": text}}
    return None


def headers_for(with_session):
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json, text/event-stream",
    }
    if with_session:
        with _state_lock:
            if _session["id"]:
                headers["Mcp-Session-Id"] = _session["id"]
            if _session["protocol"]:
                headers["MCP-Protocol-Version"] = _session["protocol"]
    return headers


def remember_initialize(answer, session_id):
    with _state_lock:
        if session_id:
            _session["id"] = session_id
        result = answer.get("result") if isinstance(answer, dict) else None
        if isinstance(result, dict) and isinstance(result.get("protocolVersion"), str):
            _session["protocol"] = result["protocolVersion"]


def relay_event_stream(response, on_message):
    """Read text/event-stream and hand every complete event's data to on_message."""
    data_lines = []
    while True:
        raw = response.readline()
        if not raw:
            break
        line = raw.decode("utf-8", errors="replace").rstrip("\r\n")
        if line == "":
            if data_lines:
                on_message("\n".join(data_lines))
                data_lines = []
            continue
        if line.startswith(":"):
            continue
        field, _, value = line.partition(":")
        if value.startswith(" "):
            value = value[1:]
        if field == "data":
            data_lines.append(value)
    if data_lines:
        on_message("\n".join(data_lines))


def post(target, message, is_initialize):
    body = json.dumps(message, separators=(",", ":")).encode("utf-8")
    connection = http.client.HTTPConnection(target.hostname, target.port, timeout=TIMEOUT)
    try:
        connection.request("POST", target.path or "/", body=body, headers=headers_for(not is_initialize))
        response = connection.getresponse()
        status = response.status
        content_type = (response.getheader("Content-Type") or "").split(";")[0].strip().lower()

        if is_initialize:
            session_id = response.getheader("Mcp-Session-Id")
        else:
            session_id = None

        if status == 202:
            response.read()
            return
        if status == 404 and not is_initialize:
            response.read()
            reply = error_for(message, SESSION_LOST,
                              "ha-mcp session lost (server restarted). Restart Claude to reconnect.")
            if reply:
                write_message(reply)
            log("session lost (HTTP 404)")
            return
        if status >= 400:
            response.read()
            reply = error_for(message, SERVER_UNREACHABLE, "ha-mcp answered HTTP " + str(status))
            if reply:
                write_message(reply)
            log("HTTP " + str(status))
            return

        if content_type == "text/event-stream":
            def on_data(text):
                try:
                    parsed = json.loads(text)
                except ValueError:
                    log("event without JSON data; dropped")
                    return
                if is_initialize and isinstance(parsed, dict) and "result" in parsed:
                    remember_initialize(parsed, session_id)
                    _initialized.set()
                write_message(parsed)
            relay_event_stream(response, on_data)
        else:
            text = response.read().decode("utf-8", errors="replace")
            if text.strip():
                if is_initialize:
                    try:
                        remember_initialize(json.loads(text), session_id)
                    except ValueError:
                        pass
                write_raw_json(text)
    except (OSError, http.client.HTTPException) as exc:
        reply = error_for(message, SERVER_UNREACHABLE,
                          "ha-mcp not reachable on the Pi (" + exc.__class__.__name__ + ")")
        if reply:
            write_message(reply)
        log("request failed: " + exc.__class__.__name__)
    finally:
        if is_initialize:
            _initialized.set()
        connection.close()


def listen(target, stop):
    """Hold the optional GET stream for messages the server sends on its own
    (notifications, server-to-client requests). Reconnects while the session
    lives; gives up if the server does not offer the stream."""
    while not stop.is_set():
        connection = http.client.HTTPConnection(target.hostname, target.port, timeout=None)
        try:
            headers = headers_for(True)
            headers["Accept"] = "text/event-stream"
            del headers["Content-Type"]
            connection.request("GET", target.path or "/", headers=headers)
            response = connection.getresponse()
            if response.status in (404, 405):
                response.read()
                return
            if response.status != 200:
                response.read()
                log("listen stream HTTP " + str(response.status))
            else:
                def on_data(text):
                    try:
                        write_message(json.loads(text))
                    except ValueError:
                        log("event without JSON data; dropped")
                relay_event_stream(response, on_data)
        except (OSError, http.client.HTTPException) as exc:
            log("listen stream dropped: " + exc.__class__.__name__)
        finally:
            connection.close()
        stop.wait(2)


def end_session(target):
    with _state_lock:
        session_id = _session["id"]
    if not session_id:
        return
    connection = http.client.HTTPConnection(target.hostname, target.port, timeout=10)
    try:
        connection.request("DELETE", target.path or "/", headers=headers_for(True))
        connection.getresponse().read()
    except (OSError, http.client.HTTPException):
        pass
    finally:
        connection.close()


def main():
    target = load_url(sys.argv[1] if len(sys.argv) > 1 else URL_FILE)
    workers = []
    stop_listen = threading.Event()
    listener = None
    for raw in sys.stdin.buffer:
        line = raw.decode("utf-8", errors="replace").strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except ValueError:
            log("input line is not JSON; dropped")
            continue
        is_initialize = isinstance(message, dict) and message.get("method") == "initialize"
        if is_initialize:
            _initialized.clear()
        else:
            # Keep later messages behind the initialize exchange.
            _initialized.wait(timeout=TIMEOUT)
        if is_initialize and listener is not None:
            stop_listen.set()
            listener.join(timeout=5)
            stop_listen = threading.Event()
            listener = None
        worker = threading.Thread(target=post, args=(target, message, is_initialize), daemon=True)
        worker.start()
        workers.append(worker)
        workers = [w for w in workers if w.is_alive()]
        if (listener is None and isinstance(message, dict)
                and message.get("method") == "notifications/initialized"):
            listener = threading.Thread(target=listen, args=(target, stop_listen), daemon=True)
            listener.start()
    stop_listen.set()
    for worker in workers:
        worker.join(timeout=5)
    end_session(target)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
