"""Keeps 1,000 pages open on https://shop.localhost until SIGTERM, as /hemo/live.js does: a stream
that closes is opened again. At the end every page must still hear of a change."""
import asyncio, collections, http.client, random, resource, signal, socket, ssl, sys, time

PAGES = 1000
most_files = resource.getrlimit(resource.RLIMIT_NOFILE)[1]
resource.setrlimit(resource.RLIMIT_NOFILE, (min(8000, most_files), most_files))
context = ssl.create_default_context()
context.check_hostname = False
context.verify_mode = ssl.CERT_NONE  # shop.localhost has a certificate from Caddy's own authority
opened, refused, is_open, heard = collections.Counter(), collections.Counter(), set(), set()


async def page(i):
    await asyncio.sleep(random.random() * 5)
    while True:
        try:
            r, w = await asyncio.open_connection("127.0.0.1", 443, ssl=context, server_hostname="shop.localhost")
            w.write(b"GET /uploads/live HTTP/1.1\r\nHost: shop.localhost\r\nAccept: text/event-stream\r\n\r\n")
            head = await r.readuntil(b"\r\n\r\n")
            if b" 200 " not in head.split(b"\r\n")[0]: raise OSError(head.split(b"\r\n")[0].decode())
            opened[i] += 1
            is_open.add(i)
            # The last chunk is empty. Caddy ends a stream with it, and keeps the connection.
            while (line := await r.readline()) not in (b"", b"0\r\n"):
                if line.startswith(b"event: changed") or line.startswith(b"event:changed"): heard.add(i)
            w.close()
        except (OSError, asyncio.IncompleteReadError) as e: refused[str(e)[:60]] += 1
        is_open.discard(i)
        await asyncio.sleep(1 + random.random() * 4)


def change():
    c = http.client.HTTPSConnection("shop.localhost", context=context, timeout=10)
    c.sock = context.wrap_socket(socket.create_connection(("127.0.0.1", 443), 10), server_hostname="shop.localhost")
    c.request("POST", "/uploads/changed", "")
    assert c.getresponse().status == 204


async def main():
    tasks = [asyncio.create_task(page(i)) for i in range(PAGES)]
    done = asyncio.Event()
    asyncio.get_running_loop().add_signal_handler(signal.SIGTERM, done.set)
    await done.wait()
    # The last ones to lose their stream wait up to five seconds, and longer if they were refused.
    await asyncio.sleep(8)
    waited = time.time()
    while len(is_open) < PAGES and time.time() - waited < 30: await asyncio.sleep(0.05)
    heard.clear()
    began = time.time()
    await asyncio.to_thread(change)
    while len(heard) < PAGES and time.time() - began < 10: await asyncio.sleep(0.05)
    print(f"pages: {len(is_open)} open, {len(heard)} heard of the change within {time.time() - began:.2f} s, opened {sum(opened.values())} times, refused {dict(refused)}")
    for t in tasks: t.cancel()
    return len(heard) == PAGES and min(opened.values()) >= 2

sys.exit(0 if asyncio.run(main()) else 1)
