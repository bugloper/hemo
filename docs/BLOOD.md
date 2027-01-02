# Blood capability assessment

Target: [`anomalyco/blood`](https://github.com/anomalyco/blood) **v0.0.28**, assessed 2026-12-30 on an Apple M1.
**[T]** = tested with running code. **[D]** = read in Blood's docs or source, not independently tested.

## Summary

Blood already ships good HTTP, SQL, Postgres, JSON and observability packages. hemo should integrate them, not rewrite them.
The constraints are the pre-alpha toolchain, traps that end the process, and a service system that rules out runtime handler registries.

## Language

| # | Topic | What Blood has | Effect on hemo |
|---|---|---|---|
| 1 | Syntax | `namespace`, no imports, no `;`, `needs`/`fails` in signatures [T] | Public names are always qualified: `hemo.X` |
| 2 | Types | Static, inferred, refinement types, exhaustive `match` [T] | Typed columns and params are practical |
| 3 | Abstraction | Structs, enums, traits, services + layers. No classes, inheritance, `dyn` or associated types [D] | No `ApplicationController` base class |
| 4 | Closures | Capturing closures can't be stored; functions with `needs` can't be stored either [T] | **No runtime table of handlers** |
| 5 | Errors | Typed `fails`, `?`, `catch`. Traps (bounds, overflow) are not catchable [T] | See Risks |
| 6 | Memory | Ownership without GC or lifetime syntax; `linear` types must be consumed [T] | Leaked tasks and connections are compile errors |
| 7, 8 | Concurrency | Structured tasks on OS threads, channels, cancellation. No async/await [T] | Blocking code in workers |
| 9 | Networking | `http`: HTTP/1.1, HTTP/2, SSE, WebSocket, routing [T for HTTP/1.1] | Use it |
| 10 | Files | `std.sys.Fs`, with in-memory `MemFs` for tests [D] | Easy storage tests |
| 11 | Packages | Git-based, lockfile, per-dependency capability grants, no registry [T] | Apps must list grants; `hemo new` writes them |
| 12 | Metaprogramming | Compile-time `@derive`, open to third-party packages [T]. No runtime reflection | Derives replace Rails-style magic |
| 13 | Testing | Built in: property tests, deterministic scheduler, swappable services [T in part] | Build on `blood test` |
| 14 | Databases | `sql` with SQLite and Postgres adapters, pool, migrations [T] | Use it |
| 15 | JSON | `@derive(std.Json)` [T] | Use it |
| 16 | Stdlib | Broad: time, crypto, compression, URL, logging [D] | |
| 17 | Execution | Native via Clang, WebAssembly, incremental builds [T for native] | Single-binary deploys |
| 18 | FFI | C ABI, declared per package and granted by the app [T via AWS-LC] | Native crypto is available |

## Coverage of the requested batteries

| Provided by Blood | hemo adds a layer on top | hemo must build |
|---|---|---|
| HTTP, routing, JSON, forms, cookies, CORS, SSE | Validation, error mapping, sessions, auth | **Mailer/SMTP** (no package exists) |
| Postgres, pool, transactions, savepoints | Query builder, associations, reversible migrations | **S3 storage** |
| `ratelimit`, `cache`, `redis`, `jwt`, Argon2id | Middleware, cache interface | **Durable job queue** |
| `log`, `metrics`, `otel`, `config` | Conventions and defaults | **CLI and generators** |
| | | **Multipart uploads** |

A search of the v0.0.28 source found no multipart, SMTP or S3 signing code.

## Limits found by testing

1. **Traits can't declare `needs`** ("traits are strictly pure"). hemo can't define an `Application` trait with a database-using `handle`.
2. **Layers can't be generic.** hemo can't supply `Serve<MyApp>`. The app assembles its own request scope.
3. **`sql.Db` is not `shareable`.** Workers share the *pool* and create a `Db` layer per request.
4. **Orphan rule.** Neither hemo nor an app can implement `http.Status` for `sql.Error`. hemo needs its own error type.
5. **A trap ends the process.** `v[i]` out of bounds in a handler: exit 101, all connections dropped.
6. **Inline handlers block the server.** During a 2 s handler, an unrelated request waited 1.8 s.
7. **No WebSocket server.** `http` finishes the handshake and hands over a bare connection. Reading, writing and closing frames on it is left to the caller, and a worker can't upgrade (501). Only a client exists.

## Measurements

Local loopback, client on the same machine, one run each. Treat these as orders of magnitude, not benchmarks.

| Case | Result |
|---|---|
| Minimal `http.App`, 50 connections | 183k req/s, p99 0.56 ms, 1.6 MB RSS |
| Postgres row to JSON through 8 workers, 32 connections | 55k req/s, p99 1.1 ms |
| Fast route while 8 workers sleep in Postgres | 0.9 ms |
| 8 concurrent `pg_sleep(1)` | 1.08 s total |
| SIGTERM with a request in flight | Response delivered, exit 0 |
| Argon2id 19 MiB / t=2, pure Blood vs AWS-LC | 17 ms vs 30 ms |
