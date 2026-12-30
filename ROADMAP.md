# Roadmap

Phase 1 is built and passed its exit test on macOS arm64. There is no CI yet. A phase is finished when its exit test passes. No dates: Blood's rate of change makes them guesses.

| Phase | Scope | Exit test |
|---|---|---|
| **1. MVP** | Boot, typed config, worker-backed server, graceful shutdown, `hemo.Error`, request ID, logging, security headers, body limits, health and readiness, test client; `hemo new`, `server`, `routes`, `generate controller` | A generated app passes its tests, serves requests, and survives SIGTERM without losing one |
| **2. Data** | Pool wiring, query builder, reversible migrations, preloads, validation, pagination, optimistic locking; `hemo db *`, `generate model/migration/scaffold` | Generated scaffold does CRUD on real Postgres |
| **3. Identity** | Sessions, CSRF, passwords, tokens, reset and verification, throttling, policies | Tests for fixation, CSRF, timing and brute force |
| **4. Validation app** | Project management API: users, projects, tasks | Built using only public APIs; every rough edge is filed |
| **5. Background** | Jobs, schedules, dead letters, SMTP mailer, cache | Killing a worker mid-job loses nothing |
| **6. Files and operations** | Uploads, S3, metrics, OpenTelemetry, compression | Load, soak and trap-recovery tests |

The example app comes before jobs and mail, so real use can correct the core API while it is still cheap to change.

## Capability status

"Tested" means an automated test. "Checked live" means a running server was exercised by hand; nothing repeats that check yet.

| Capability | Status |
|---|---|
| Settings from environment and `.env` | Tested |
| `hemo.Error` to HTTP status | Tested |
| Request ID, security headers, request log | Tested, checked live |
| `/up` and `/ready` | Tested, checked live under full load |
| Refusing event-loop routes at boot | Tested |
| In-memory test client | Tested |
| `hemo new`, `hemo generate controller` | Tested; output compiled and run by hand |
| Worker pool, 503 when full, body limit, graceful shutdown | Checked live only |
| `hemo server`, `hemo routes`, `hemo test` | Checked live only |
| Request ID, headers and logs on 400 and 413 | **Partial:** Blood answers these below hemo |
| Linux | Not tried |
| Phases 2 to 6 | Not started |

## Phase 1 results

- **Shutdown:** 8 requests of 1.5 s were open or queued on 4 workers at SIGTERM. All 8 got a complete 200, new connections were refused, and the server exited 0.
- **Overload:** 20 slow requests against a limit of 8 gave 8 x 200 and 12 x 503. `/up` answered in 0.6 ms meanwhile.
- **Overhead:** the same JSON route on a worker, 50 connections, 8 workers, 3 alternating 5 s runs on an M1 laptop that was not idle:

| | Requests/s | p99 |
|---|---|---|
| Blood `http` alone | 51,856 to 62,156 | 1.6 to 2.5 ms |
| hemo | 38,782 to 49,369 | 2.2 to 3.2 ms |

By the median runs, hemo costs about 20% of throughput here. hemo adds the request log, request ID and headers, which the baseline lacks; the cost of each has not been measured. Memory was 3.5 MB against 3.2 MB.
