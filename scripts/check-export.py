"""Runs a built app against `hemo observe`, and looks for its requests in Grafana.

Usage: check-export.py BINARY, in the app's folder, with PORT and DATABASE_URL set. GET /posts must
work and POST /account must fail, so the accounts migration has to be rolled back first. A small
server stands in for Sentry: it shows what is sent, not that Sentry accepts it.
"""
import http.server, json, os, pathlib, subprocess, sys, threading, time, urllib.error, urllib.parse, urllib.request

GRAFANA = "http://127.0.0.1:3001"
APP = f"http://127.0.0.1:{os.environ['PORT']}"
SERVICE = f"check-{os.getpid()}"
events = []


class Sentry(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        events.append((self.path, self.headers.get("X-Sentry-Auth", ""), body))
        self.send_response(200)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"{}")

    def log_message(self, *_):
        pass


def ask(path, body=None):
    """The status and request id the app answers with."""
    req = urllib.request.Request(APP + path, data=body and json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status, r.headers["X-Request-Id"]
    except urllib.error.HTTPError as e:
        return e.code, e.headers["X-Request-Id"]


def grafana(path, **query):
    url = GRAFANA + path + ("?" + urllib.parse.urlencode(query) if query else "")
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Accept": "application/json"}), timeout=10) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise SystemExit(f"{url} answered {e.code}: {e.read()[:300]}")


def prometheus(expr):
    return grafana("/api/datasources/proxy/uid/prometheus/api/v1/query", query=expr)["data"]["result"]


def loki(expr):
    return grafana("/api/datasources/proxy/uid/loki/loki/api/v1/query_range", query=expr, since="10m")["data"]["result"]


def wait_for(what, get, seconds=45):
    end = time.time() + seconds
    while time.time() < end:
        if got := get():
            print(f"ok: {what}", flush=True)
            return got
        time.sleep(1)
    raise SystemExit(f"not found in {seconds} s: {what}")


def trace_id(request_id):
    first, second = request_id.split("-")
    return first + second.rjust(16, "0")


def spans(trace):
    found = []
    for batch in (trace or {}).get("batches", []) + (trace or {}).get("resourceSpans", []):
        for scope in batch.get("scopeSpans", []):
            found += scope["spans"]
    return found


sentry = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Sentry)
threading.Thread(target=sentry.serve_forever, daemon=True).start()
env = os.environ | {
    "OTEL_EXPORTER_OTLP_ENDPOINT": "http://127.0.0.1:4318", "OTEL_SERVICE_NAME": SERVICE, "HEMO_RELEASE": "check-1",
    "SENTRY_DSN": f"http://key1@127.0.0.1:{sentry.server_port}/42",
}
log = open("export.log", "w+")
app = subprocess.Popen([sys.argv[1]], env=env, stdout=log, stderr=log)
try:
    for _ in range(40):
        try:
            if ask("/ready")[0] == 200:
                break
        except OSError:
            time.sleep(0.25)
    status, good = ask("/posts")
    assert status == 200, status
    status, bad = ask("/account", {"email": "a@example.com", "password": "a long password"})
    assert status == 500, status

    got = wait_for("the request's trace, with its query", lambda: spans(grafana(f"/api/datasources/proxy/uid/tempo/api/traces/{trace_id(good)}")))
    assert {"GET /posts"} < {s["name"] for s in got}, got
    for what, id in (("request", good), ("failed request", bad)):
        wait_for(f"the {what}'s log line, searching for its id as the dashboard does", lambda: loki(f'{{service_name=~".+"}} |= `{id}`'))
    path, auth, body = wait_for("the failure, in Sentry's format", lambda: events and events[0])
    header, item, event = (json.loads(line) for line in body.decode().strip().split("\n"))
    assert path == "/api/42/envelope/" and "sentry_key=key1" in auth and item["type"] == "event"
    assert event["tags"]["request_id"] == bad and event["release"] == "check-1" and event["breadcrumbs"]["values"], event
    assert len(events) == 1, "the request that worked was sent too"

    def metrics():
        ask("/posts")
        return prometheus(f'rate(hemo_request_duration_seconds_count{{job="{SERVICE}",route="/posts"}}[1m]) > 0')

    wait_for("the request rate", metrics, 60)
    folder = pathlib.Path(__file__).parent.parent / "deploy/grafana"
    dashboard = json.loads((folder / "dashboard.json").read_text())
    everything = dashboard["templating"]["list"][0]["allValue"]
    for panel in dashboard["panels"]:
        for target in panel["targets"]:
            expr = target["expr"].replace("$__rate_interval", "1m").replace("$service", SERVICE).replace("$search", "")
            found = loki(expr) if panel["type"] == "logs" else prometheus(expr)
            print(f"{'ok' if found else 'empty'}: panel {panel['title']}: {target.get('legendFormat', '')}")
            # What the panel asks when no app is chosen, which is how the dashboard opens.
            (loki if panel["type"] == "logs" else prometheus)(expr.replace(SERVICE, everything))
            if not found and 'method="JOB"' not in expr:
                raise SystemExit(f"nothing for: {expr}")
finally:
    app.terminate()
    if app.wait(20) != 0:
        log.seek(0)
        raise SystemExit(f"the app stopped badly:\n{log.read()[-2000:]}")
log.seek(0)
if "hemo.export can't send" in (text := log.read()):
    raise SystemExit(text[-2000:])

names = {"hemo-failing", "hemo-slow", "hemo-turned-away", "hemo-jobs"}


def rules():
    groups = grafana("/api/prometheus/grafana/api/v1/rules")["data"]["groups"]
    found = {r["uid"]: r["health"] for g in groups for r in g["rules"]}
    if "error" in found.values():
        raise SystemExit(f"an alert rule can't run: {found}")
    return names <= found.keys() and all(found[n] in ("ok", "nodata") for n in names)


wait_for("every alert rule runs", rules, 70)
print("export: ok")
