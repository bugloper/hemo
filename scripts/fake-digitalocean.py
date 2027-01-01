#!/usr/bin/env python3
"""The few parts of DigitalOcean's API that providers/digitalocean uses, kept in memory.

usage: fake-digitalocean.py PORT
It proves that hemo's commands work together, not that DigitalOcean agrees.
"""
import json, re, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# What each kind is called in a path, for one item, and for several.
KINDS = {"account/keys": ("ssh_key", "ssh_keys"), "droplets": ("droplet", "droplets"), "firewalls": ("firewall", "firewalls"),
         r"domains/[^/]+/records": ("domain_record", "domain_records")}
things, last = {}, 100


def fill(one, body, number):
    thing = dict(body, id=number)
    if one == "ssh_key":
        thing["fingerprint"] = f"fa:ke:{number}"
    elif one == "firewall":
        thing.update(id=f"firewall-{number}", status="succeeded", pending_changes=[])
    elif one == "droplet":
        thing.update(status="active", locked=False, memory=2048, vcpus=1, disk=50, created_at="2027-01-01T00:00:00Z", features=[], volume_ids=[], tags=[],
                     region={"slug": body["region"]}, size_slug=body["size"], size={"slug": body["size"], "price_monthly": 12, "price_hourly": 0.018},
                     image={"id": 1, "slug": body["image"]}, networks={"v4": [{"ip_address": "203.0.113.10", "type": "public"}], "v6": []})
    return thing


class Api(BaseHTTPRequestHandler):
    def log_message(self, *_): pass

    def answer(self, status, body=None):
        text = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(text)))
        self.end_headers()
        self.wfile.write(text)

    def handle_any(self):
        global last
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        path = self.path.split("?")[0]
        if path == "/all":
            return self.answer(200, things)
        if self.headers.get("Authorization") != "Bearer test-token":
            return self.answer(401, {"id": "unauthorized", "message": "Unable to authenticate you"})
        for kind, (one, several) in KINDS.items():
            m = re.fullmatch(rf"/v2/({kind})(?:/([^/]+))?", path)
            if not m: continue
            key = path if m[2] else None
            if self.command == "POST":
                last += 1
                thing = fill(one, body, last)
                things[f"/v2/{m[1]}/{thing['id']}"] = thing
                return self.answer(201, {one: thing})
            if not key:
                found = [v for k, v in things.items() if k.rsplit("/", 1)[0] == path]
                return self.answer(200, {several: found, "links": {}, "meta": {"total": len(found)}})
            if key not in things:
                return self.answer(404, {"id": "not_found", "message": "not found"})
            if self.command == "DELETE":
                del things[key]
                return self.answer(204)
            if self.command == "PUT":
                things[key].update(body)
            return self.answer(200, {one: things[key]})
        self.answer(404, {"id": "not_found", "message": path})

    do_GET = do_POST = do_PUT = do_DELETE = handle_any


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Api).serve_forever()
