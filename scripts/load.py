"""Sends requests to https://shop.localhost on this machine for some seconds, and fails if any fail."""
import collections, http.client, socket, ssl, sys, threading, time

end = time.time() + float(sys.argv[1])
seen = collections.Counter()
context = ssl.create_default_context()
context.check_hostname = False
context.verify_mode = ssl.CERT_NONE  # shop.localhost has a certificate from Caddy's own authority


def connect():
    c = http.client.HTTPSConnection("shop.localhost", context=context, timeout=10)
    c.sock = context.wrap_socket(socket.create_connection(("127.0.0.1", 443), 10), server_hostname="shop.localhost")
    return c


def work():
    c, n = connect(), 0
    while time.time() < end:
        n += 1
        method = "POST" if n % 20 == 0 else "GET"
        try:
            c.request(method, "/posts", '{"title":"load"}' if method == "POST" else None, {"Content-Type": "application/json"})
            r = c.getresponse()
            r.read()
            seen[r.status] += 1
        except Exception as e:
            seen[type(e).__name__] += 1
            c = connect()


threads = [threading.Thread(target=work) for _ in range(12)]
for t in threads: t.start()
for t in threads: t.join()
print(dict(seen))
print("written", seen[201])
sys.exit(0 if set(seen) == {200, 201} else 1)
