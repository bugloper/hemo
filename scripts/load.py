"""Sends requests to https://shop.localhost on this machine until SIGTERM, and fails if any fail.

With an argument it also reads from that host, another site on the same server."""
import collections, http.client, signal, socket, ssl, sys, threading

done = threading.Event()
signal.signal(signal.SIGTERM, lambda *_: done.set())
seen, beside = collections.Counter(), collections.Counter()
context = ssl.create_default_context()
context.check_hostname = False
context.verify_mode = ssl.CERT_NONE  # shop.localhost has a certificate from Caddy's own authority


def connect(host):
    c = http.client.HTTPSConnection(host, context=context, timeout=10)
    c.sock = context.wrap_socket(socket.create_connection(("127.0.0.1", 443), 10), server_hostname=host)
    return c


def work(host="shop.localhost", path="/posts", count=seen):
    c, n = connect(host), 0
    while not done.is_set():
        n += 1
        method = "POST" if count is seen and n % 20 == 0 else "GET"
        try:
            c.request(method, path, '{"title":"load"}' if method == "POST" else None, {"Content-Type": "application/json"})
            r = c.getresponse()
            r.read()
            count[r.status] += 1
        except Exception as e:
            count[type(e).__name__] += 1
            c = connect(host)


threads = [threading.Thread(target=work) for _ in range(12)]
threads += [threading.Thread(target=work, args=(host, "/", beside)) for host in sys.argv[1:] for _ in range(4)]
for t in threads: t.start()
for t in threads: t.join()
print(dict(seen))
print("written", seen[201])
if beside: print("other site", dict(beside))
sys.exit(0 if set(seen) == {200, 201} and set(beside) <= {200} else 1)
