# Roadmap

The [vision](docs/HEMO_VISION.md) is a whole platform. This is the order to build it in. Each step is useful alone, and finished only when its exit test passes. No dates: Blood changes too fast for them to mean anything.

**Built:** the framework's core (requests, HTML pages, data, accounts, jobs, mail, files, errors and monitoring) and deploying to one server. What exactly was tested is in the [status table](#capability-status).

## Next: finish the framework (F)

| Step | Scope | Exit test |
|---|---|---|
| **F1. Pages** (built) | Layouts and partials, static files from `public/`, form helpers that show validation errors, messages after a redirect, `generate scaffold --html` | A scaffolded site creates, edits and deletes in a browser, with errors shown beside their fields |
| **F2. APIs** (built) | OpenAPI description, rate limits per route, access from other sites (CORS) | A client made from the description passes its tests; limits hold under load |
| **F3. Live** (built) | Pages that update themselves, over server-sent events. WebSockets wait for Blood | 1,000 open connections don't starve ordinary requests, and survive a deploy by reconnecting |
| **F4. Comfort** (built) | `hemo dev` with restart on change, associations, email templates and attachments, translations | The example app uses each |
| **F5. Connections** (a real mail provider is left) | TLS to Postgres, a real mail provider, Git dependency instead of a copied framework | Each tried against the real thing |

## Then: the platform (P)

| Step | Scope | Needs | Exit test |
|---|---|---|---|
| **P1. Trustworthy on one server** (built) | `backup restore` and `list`, `build`, releases with a digest and a history, the same release in staging and production, `health`, all configuration problems at once | - | A deleted table comes back. A server is rebuilt from its backup on a new machine, timed. Staging's exact release runs in production |
| **P2. Secrets and identity** (SOPS, recovery kit and OpenBao are left) | History, undo, rotation, SOPS and age, recovery kit; OpenBao is measured and prepared | P1 | The database password is changed under load without a failed request. A new laptop gets access from the kit alone |
| **P3. Verified releases** | Contents list, scan, signature, check on the server; platform server with zot and OpenBao; Harbor as an option | P1, P2 | A changed file, a wrong signature and a missing one are all refused by the server. The platform server is deleted and rebuilt. Apps keep running without it |
| **P4. Pipelines** | `hemo ci`, files for GitHub Actions, GitLab and Forgejo, approvals, then Woodpecker with disposable runners, previews | P3 | A hostile pull request finds no secret and reaches no server |
| **P5. Infrastructure** | DNS providers, managed databases, buckets, point-in-time recovery, containers for other languages, a second provider | P1; **paid accounts** | For each provider: an empty account to a working site, then destroyed, without a manual step |
| **P6. Operating** | Server metrics, alerts from outside the server, cost estimates, more audit rules, several app servers | P5 | Each alert is set off for real. One server is killed under load and the site stays up |
| **P7. Teams and dashboard** | Organisations, roles, team login, a web page over the same modules as the CLI | P2, P3 | Someone with `view` can't deploy or read a secret, by any route |
| **P8. Later** | Several regions, networks without internet access, compliance mapping | P7 | Written when needed |

Why this order:

- **Restoring comes first** because hemo makes backups today and can't put one back with a command.
- **Secrets before the registry,** because the registry's keys have to live somewhere.
- **Signing before pipelines.** Automating deploys before the server can check them would make a break-in faster.
- **Clouds after that.** Each needs a paid account that is tested again and again. Without one it stays labelled untested.

**First milestone: F1, then P1, both built.** F1 makes hemo a web framework rather than an API framework. P1 closes the gaps that could lose someone's data.

## Capability status

"Tested" means an automated test. "Checked live" means a running server was exercised by hand; nothing repeats that check yet, except where CI is named.

| Capability | Status |
|---|---|
| Settings from environment and `.env` | Tested |
| `hemo.Error` to HTTP status | Tested |
| Request ID, security headers, request log | Tested, checked live |
| `/up` and `/ready` | Tested, checked live under full load |
| `/ready` waits for the database | Tested; good, missing and unreachable databases checked live |
| Refusing event-loop routes at boot | Tested |
| In-memory test client | Tested |
| `hemo update` | Tested, also in CI, and used to bring an app from an earlier version up to date |
| `hemo openapi` | Tested. In CI a client made only from the description uses a generated app, and every answer fits it. By hand: Redocly finds the document valid, and a TypeScript client from `openapi-typescript` used the example app. What routes need to sign in isn't described |
| Limits for each address on a route | Tested. In CI, of 300 requests at once from each of two addresses, a limit of 20 let only its share through. Counted in each process, not across several servers |
| Other sites (`HEMO_CORS_ORIGINS`) | Tested, also in CI, and checked in Chrome: a listed page could read and write but not with cookies, and another page could do neither. Not tried in Firefox or Safari |
| Live pages | Tested. In CI 1,000 pages stay open through a deploy and a rollback under load, and then all hear of a change. Measured on a Mac: 1,000 open pages took 7% off 10,700 requests a second, and a change reached them all in 13 ms. In Chrome a page caught up after a restart and after losing the database, and kept the focus |
| `hemo dev` | Checked live on a Mac: a change was serving after 3 to 6 seconds, one that didn't compile left the old version running, and Ctrl-C stopped both |
| Associations, `hemo.find_all`, `hemo generate mail` | Tested, also in CI with a generated app |
| HTML emails and attachments | Tested. Sent to a local SMTP server and read back with another parser. Not yet through a real mail provider |
| Languages | Tested |
| TLS to Postgres, with a provider's own authority | Settings tested. Checked live with Postgres on a Mac that accepts only TLS: it was refused without the authority, with another one, and under another name. Not yet with a managed database |
| `hemo secrets history`, `undo`, `get`, `revoke`, `rotate` | Tested by CI on real servers while requests run, except `get`. On a test machine, two rotations during 111,803 requests lost none, and a rotation that couldn't start changed nothing |
| `hemo new --git` | Tested. By hand, an app built and passed its tests with hemo fetched from GitHub |
| `hemo new`, `hemo generate controller` | Tested; output compiled and run by hand |
| Worker pool, 503 when full, body limit, graceful shutdown | Checked live only |
| `hemo server`, `hemo routes`, `hemo test` | Checked live only |
| Request ID, headers and logs on 400 and 413 | **Partial:** Blood answers these below hemo |
| Records, typed queries, pages, preloads, optimistic locking | Tested on Postgres 18 |
| Migrations: apply, roll back, status, atomic failure | Tested on Postgres 18 |
| Servers migrating at the same time | Checked live only |
| Validation with 422 responses | Tested |
| `hemo generate model`, `migration`, `scaffold` | Tested; a scaffold app is compiled and run in CI |
| `hemo db create`, `drop`, `migrate`, `rollback`, `status` | Checked live only |
| Statement timeout, Postgres stopping and returning | Checked live only |
| Password logins to Postgres | Tested in CI |
| TLS to Postgres | Not tried |
| Ubuntu 24.04, x64 and arm64 | Tested in CI, including a generated scaffold app |
| Password hashing, sessions, attempt limit, cross-site protection | Tested, attacked live |
| `hemo generate auth` | Tested in CI |
| Permissions: `require_user`, `authorize`, `require_in_person`, roles, verified users | Tested |
| Password reset, email verification, API tokens | Tested; verification also through a running server in CI |
| Jobs: retries, giving up, schedules, transactions, taking over from a dead process | Tested; also live, with a process killed during a job |
| Email over SMTP | Encoding and address checks tested. Checked live: Gmail's server up to the login, with an invalid login; refusal of bad certificates and of servers without encryption. **No message has been delivered through a real provider yet** |
| TLS through AWS-LC | Checked live as a client on macOS arm64 |
| Request recording, `/metrics`, issues, `/hemo` dashboard | Tested, checked live, dashboard and metrics in CI |
| Errors in the browser | Tested, and checked live in Chrome. Not tried in Firefox or Safari |
| Signed-in users reached by an issue | Tested, and checked live with two users |
| Crashes as issues with their file and line | Tested in CI on x64, on all three kinds of server |
| Issues from logged errors, ignoring, alert emails | Tested; checked live up to the email in the log. Not tried through a real mail provider |
| Export to Grafana, `hemo observe`, dashboard and alert rules | Tested against a real Grafana, Tempo, Loki and Prometheus, also in CI: a request is found by its ID and every panel has data. Not tried: Grafana Cloud, or whether an alert reaches anyone |
| Export to Sentry | The format is tested against a stand-in server. **Not tried with Sentry itself,** which needs an account |
| `hemo profile` | Checked live on macOS and Linux, arm64: a planted slow function is named. Reading both formats is tested |
| Deploying to your own server: `setup`, `deploy`, `rollback`, `status`, `logs`, `secrets`, `backup` | Tested on Ubuntu 24.04, arm64 in a local VM and x64 in CI. Not tried: a rented server, a public certificate in this mode, S3 backups |
| One release for staging and production: `build`, `deploy --release`, `releases` | Tested, and [tried live](#deployment-results) with two arm64 servers. In CI on x64 with one server |
| `hemo health` | Tested in CI on x64 in every mode, with the database stopped. On an arm64 VM [each part was broken on purpose](#deployment-results) and noticed. Not tried: S3 |
| Reporting every mistake in `infra/ENV.toml` at once | Tested |
| Deploying beside other sites (`[shared]`) | Tested in CI on x64 and in a local arm64 VM, and used on a real server with a public certificate |
| `hemo audit` | Tested. On a throwaway arm64 server, 24 settings were broken on purpose and all are found; the audit changed no file. Partly checked in CI on x64, in both modes, and used on a real shared server, port scan included |
| Hardened profile | Tested in CI on x64, and on a local arm64 VM: from inside the app's sandbox a shell didn't start and the internet couldn't be reached, extra SSH openings were found and closed, and it switched off and on with the app running. Not tried: a rented server, or an S3 destination |
| Creating a server on DigitalOcean: `hemo infra` | Creating, changing and destroying are tested in CI with the real provider plugin against a stand-in API. **Not tried with a real account** |
| Restoring a backup with a command: `backup list`, `backup restore` | Tested in CI in every mode, and live on arm64: a dropped table came back, and a destroyed server was [rebuilt from its backup](#deployment-results). Not tried: a large database, or S3 |
| HTML pages: layout, `public/`, forms, messages, `--html` scaffolds | Tested. Checked in Chrome on macOS: a scaffolded site created, changed and deleted a record, with errors beside their fields. In CI a deployed app serves `public/` and a form. Error pages are still JSON |
| Registry, signed releases, secrets manager, pipelines, platform dashboard | Not started; [planned](docs/PLATFORM_ARCHITECTURE.md) |
| Several servers, managed databases, other providers | Not started |
| Uploads, files in a folder | Tested, with 20,000 damaged forms; on a deployed server in CI |
| Files in S3 | Signing tested; checked live against rclone's S3 server. Not tried: AWS, R2 or another provider |
| Cache | Tested |
| Example app, `examples/tracker` | Tested in CI. Checked live on macOS arm64, killed in the middle of a job too: another process reported the crash and finished the job 67 seconds later |
| Compression | Done by Caddy on deployed servers, checked in CI. The app itself doesn't compress |
| Load, two hours without a leak, overload | Checked live with the example app on macOS arm64: [results](#load-results). Nearly two hours on Linux, arm64. Not tried for days |

## Phase 1 results

- **Shutdown:** 8 requests of 1.5 s were open or queued on 4 workers at SIGTERM. All 8 got a complete 200, new connections were refused, and the server exited 0.
- **Overload:** 20 slow requests against a limit of 8 gave 8 x 200 and 12 x 503. `/up` answered in 0.6 ms meanwhile.
- **Overhead:** the same JSON route on a worker, 50 connections, 8 workers, 3 alternating 5 s runs on an M1 laptop that was not idle:

| | Requests/s | p99 |
|---|---|---|
| Blood `http` alone | 51,856 to 62,156 | 1.6 to 2.5 ms |
| hemo | 38,782 to 49,369 | 2.2 to 3.2 ms |

By the median runs, hemo costs about 20% of throughput here. hemo adds the request log, request ID and headers, which the baseline lacks; the cost of each has not been measured. Memory was 3.5 MB against 3.2 MB.

## Phase 2 results

- **Scaffold:** a generated app with two related resources created its databases, migrated, passed its tests and served create, read, update and delete over HTTP.
- **Migrations:** six processes migrating one empty database together applied each migration once.
- **Failures:** a locked table gave 503 after the 1 s limit set for the test. With Postgres stopped, requests got 503 in about 1 ms, `/up` stayed up, and the next request after Postgres returned succeeded.
- **Speed:** 50 connections, 16 workers and 16 database connections, two 5 s runs on a laptop that was not idle, with Postgres on the same machine:

| Route | Requests/s | p99 |
|---|---|---|
| No database | 47,226 to 51,597 | 2.0 to 2.3 ms |
| One row by key | 19,862 to 25,628 | 4.4 to 12.1 ms |
| A page of 20 rows with a count (two queries) | 8,280 to 15,544 | 5.8 to 23.5 ms |

The spread between runs is too wide to use these numbers for comparisons.

## Phase 3 results

A release build in production mode, on the same laptop:

- **Guessing:** of 40 simultaneous wrong passwords for one account, 10 were checked and 30 got 429.
- **Finding accounts:** a failed login took a median of 16.8 ms for a known address and 16.7 ms for an unknown one (64 each, interleaved).
- **Cross-site:** a login with the right password but another site's `Origin` got 403.
- **Logs** contained no address or password.

## Observability results

- **Losing the database:** with Postgres stopped, 11,999 of 11,999 requests to a route without queries got 200. When it returned, all 11,999 were saved.
- **Crash:** an out-of-bounds index killed the process. The next one filed it once, and normal stops file nothing.
- **Cost:** hemo before and after this change, same app, 50 connections, 16 workers, three alternating 4 s runs on a laptop that was not idle:

| Route | Before, requests/s | After, requests/s |
|---|---|---|
| No database | 52,560 to 81,579 | 46,243 to 61,410 |
| One row by key | 30,435 to 37,216 | 27,521 to 35,606 |

By the medians, recording costs about 15% of the highest throughput. It can't be turned off yet. Memory went from 3.4 to 8.4 MB.

## Load results

The example app, release build in production mode, 8 workers and 8 database connections, with Postgres and the load generator on the same laptop:

- **Mixed use for five minutes:** 20 clients creating, reading, listing, changing and deleting tasks, with 200 KB uploads and downloads. 3,863,554 requests, 12,700 a second, median 1.3 ms and p99 4.7 ms. None got an unexpected answer.
- **No leak:** sampled every 15 s over the last four minutes, memory stayed between 12.2 and 15.0 MB and open files between 54 and 56. No deleted task's file was left behind.
- **Password hashing on Linux:** each hash uses 19 MB while it runs, as OWASP recommends, and the system's allocator kept it for each worker. After 40 sign-ups, 10 at a time, the app held 154 MB; with the setting that `hemo setup` now applies, 2 MB, at the same speed. At its peak it still needs about 155 MB with 8 workers.
- **Nearly two hours on Linux:** the same mix at a steady 490 requests a second against an arm64 VM with 2 CPUs and 1.5 GB. 3,270,222 requests, none with an unexpected answer and no restart. The median was 0.7 to 0.9 ms. The p99 was 2.5 to 64 ms: the laptop was also compiling, mostly in the first half.
- **No leak there either:** after the first two minutes, memory went from 168 to 170 MB, and only 0.3 MB of that came in the last hour. Most of it is what password hashing kept, since this build came before the setting below. Open files stayed between 58 and 79.
- **What that run doesn't show:** it was meant to last three hours, and stopped because the laptop's disk was nearly full. Halfway through, the system's second copy of the app's log was turned off, because it had grown by 278 MB in 35 minutes; `hemo setup` now does that itself. This build also lacked the limit on rows kept for `/hemo`.
- **Overload:** 1,500 connections against the limit of 256 in flight. Listing 20 tasks still succeeded 12,700 times a second, against 15,500 to 16,000 without the overload, and the rest got 503. `/up` answered within 0.14 s, and latency was back to normal two seconds later.

## Deployment results

On a local Ubuntu 24.04 VM (arm64, 2 CPUs, 1.5 GB), with 12 connections sending requests over HTTPS:

- **No request was lost:** 74,855 requests during a deploy, a rollback, a restart and three broken releases got 200 or 201, and all 3,740 writes were in the database.
- **The same on x64,** on GitHub's Ubuntu machine: 84,306 requests during a deploy, a rollback and a broken release, none lost. CI repeats this on every push.
- **Broken releases never got traffic:** one that crashes on start, one with a failing migration and one damaged in transit.
- **Connection cut one second into a deploy:** the server finished it, and refused a second deploy meanwhile.
- **App killed:** it answered again within 2.5 seconds. **Server rebooted:** the app came back by itself.
- **Backup:** restored from an encrypted restic repository, and counted.
- **Restore:** a dropped table with 500 rows and a deleted file came back. Asked every 0.1 s, the site gave two 502s, about 0.1 s in all. A backup that the app can't work with was refused, and the old database went back.
- **A destroyed server, rebuilt on a new one in 3:18:** setup 2:25, restore 5 s, deploy 0:48. Every row and the identical file were there. The database was tiny and the tools were already downloaded, so this proves the steps, not the time for a real one.
- **One release on two servers:** after it was deployed to staging and another commit was made, `deploy production --release` sent staging's file in 2 seconds. The running programs had the same SHA-256. A changed file was refused on the laptop, and by the server when the laptop's record was changed as well.
- **Health:** it noticed a stopped app, Postgres and web server, a disk at 95% and memory at 93%, a backup from the day before, a backup destination with the wrong password, no repository or no copies, and, with the clock moved, a certificate that wasn't renewed and one that had expired.
- **Time:** setup about 1:50, a deploy 51 seconds, with tests and a full build.

Beside another site, on the same kind of VM with Docker and a shared Caddy:

- **No request was lost on either site** in 50 seconds with a deploy, a rollback, a restart, three broken releases and a refused Caddy file: 21,158 to the other site and 13,708 to the app, 684 of them writes.
- **A site file that claims the other site's domain** was refused and taken out again.
- **Not changed by setup:** the other containers, SSH settings and packages. Docker added 4 firewall rules for the private network.
- **Server rebooted:** both sites came back by themselves.
- **On a real x64 server with several other sites:** setup, a deploy and a rollback from a Mac, with a certificate from Let's Encrypt. None of the 399 requests to the app during the second deploy and the rollback failed. The app used 3 MB of memory and its Postgres 54 MB.
