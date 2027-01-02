# Design decisions

Decisions 1 to 12 were reviewed and accepted on 2026-12-30. Decisions 13 to 25 were made while building Phases 1 and 2 and have not been reviewed.

1. **Modular monolith.** One `hemo` package with namespaces, plus a CLI package.
2. **PostgreSQL first.** Through `sql.pg`. SQLite stays available for fast tests, but features that depend on Postgres are tested on Postgres.
3. **Type-safe, Active Record-inspired ORM.** Rows are plain structs. Queries are explicit; there is no lazy loading, because a field access can't declare `needs { sql.Db }`. Associations are loaded with explicit batched preloads.
4. **Build on Blood's `http`, `sql`, `pg`, `pool`.** Rewriting them would cost months and be worse. The price is exposure to their churn.
5. **Controllers are services, not classes.** Handlers with `needs` can't be stored in a table (tested), and `http.Api` already gives compile-checked routes, a typed client and OpenAPI.
6. **Database routes run on workers.** Tested: inline handlers stall the whole server.
7. **hemo owns its error type.** The orphan rule forbids mapping `sql.Error` to a status directly.
8. **The CLI is `hemo`, not `blood`.** `blood new`, `blood test` and `blood run` belong to the compiler. So: `hemo new`, `hemo server`, `hemo db migrate`. `hemo test` prepares the database, then calls `blood test`.
9. **No `hemo console` at first.** Blood is compiled and has no REPL.
10. **Reversible migrations are hemo's job.** `sql.migrate` is forward-only and allows one migrator at a time. hemo adds `down`, status and an advisory lock.
11. **Jobs use Postgres first.** A job can be enqueued in the same transaction as the data it refers to, with no extra server to run.
12. **AWS-LC is the default crypto layer.** `crypto.Unaudited` was faster at Argon2id here (17 vs 30 ms), but maturity matters more for passwords. Cost: apps must grant `allow_ffi`.

13. **`hemo new` copies the framework into `vendor/hemo`.** Blood accepts workspace members only inside the checkout, and hemo is not published. The copy makes an app self-contained, but upgrading means copying again. Replace this with a Git dependency once hemo has a public repository.
14. **Boot fails if a route would run on the event loop.** The mistake is one missing attribute, and it stalls every connection. A warning would be missed.
15. **Request logs contain the path but not the query string,** because query strings often carry tokens. Paths are logged as they are, so don't put secrets in them.
16. **The default Content-Security-Policy allows only the app's own origin.** An app overrides any default header by setting it on its response.
17. **`hemo generate` edits `app/app.blood` at `// hemo:` markers.** If a marker is missing it refuses and changes nothing.
18. **The app loads settings once, in `main`, and passes them down.** Blood doesn't let a layer that threads share read the environment.
19. **Data functions fail with `hemo.Error`, not `sql.Error`.** Controllers can then use `?` directly. The cost is that code needing the exact database failure must use `sql` itself.
20. **Input structs are separate from models.** A client can set only the fields in `PostInput`, which rules out mass assignment.
21. **Validation is an explicit function, not a derive.** It handles rules across fields with no attribute language to learn.
22. **Each database test gets its own schema,** not a transaction that is rolled back. Tests can commit and run in parallel, at the price of running every migration per test.
23. **Migrations are SQL.** hemo runs, orders, locks and reverses them, but doesn't wrap `CREATE TABLE` in an API.
24. **The test client is `hemo.testing.*`** because `hemo.delete` removes a row.
25. **`/ready` waits for the database once, then stops asking.** A release with a bad `DATABASE_URL` never gets traffic. After that, a database outage gives 503s from the routes that need it, but doesn't take every server out of rotation.

Accepted on 2026-12-31:

26. **Infrastructure:** your own server before DigitalOcean, Ansible, TOML. See [docs/PLATFORM_ARCHITECTURE.md](docs/PLATFORM_ARCHITECTURE.md).
27. **Observability is built in,** not an add-on: errors, metrics, dashboard and profiling. See [docs/OBSERVABILITY.md](docs/OBSERVABILITY.md).

Made while building Phase 3, not reviewed:

28. **Sessions are rows in Postgres, not signed cookies.** Logging out and changing a password end them at once. The price is one query per request that asks who the user is.
29. **Cross-site requests are refused by `Sec-Fetch-Site` and `Origin`,** not by tokens in forms. Nothing has to be added to each form, and it can't be forgotten.
30. **Attempts are counted per account in Postgres, before the password is checked.** The limit then holds across servers and for simultaneous guesses.
31. **Every app links C code for password hashing** (AWS-LC and the reference Argon2), following decision 12. That code is widely used; Blood's bindings to it are unaudited.
32. **`hemo generate auth` writes the account code into the app.** Rules about accounts differ between apps, so they should be easy to read and change. The parts that are easy to get wrong stay in hemo.

Made while building observability, not reviewed:

33. **Queries and log lines are tied to a request by its thread.** A worker runs one request at a time, so apps need no changes. Work a controller moves to another thread isn't attributed.
34. **Records are saved in the app's own database.** There is nothing else to run. The price is some extra writes, at most once every two seconds, and that records wait in memory while the database is away.
35. **The dashboard has its own password,** not an app account.
36. **`/hemo`, `/metrics`, `/up` and `/ready` are reserved.** An app that defines them won't start.

Made while building deployment, not reviewed:

37. **Linux programs are built with Zig on your machine,** instead of in a Linux container as first proposed.
38. **The `hemo` user can do everything on the server.** Setup needs that, and a second, weaker user for deploys would add little: a deploy already decides what code runs next to the database.
39. **Restic makes the off-server copies.** It encrypts them, supports many kinds of storage, and gets security updates from Ubuntu.
40. **One app per server** for now, except on a shared one.

Made while adding shared servers, approved as a plan:

41. **Beside other sites, the app runs in Docker and joins the Caddy that is already there.** The alternative, a second web server, would fight over ports 80 and 443. The program is still the same native binary; it's mounted into a plain Ubuntu image, so nothing is built on the server.
42. **Both kinds of server share one release script.** Only starting, stopping and reaching Postgres differ, so the order of a deploy and its failure handling can't drift apart.

Made while adding jobs, email and account recovery:

43. **Jobs live in Postgres.** A job saved in the same transaction as the data can't be lost or run for data that was rolled back, and there is nothing else to install. The cost is one small query a second per worker.
44. **Jobs are found by name in one `match`,** not registered by type. Blood has no reflection, and the `match` shows every job an app has.
45. **Jobs run in the web process** by default. One process is simpler to deploy. `HEMO_JOB_WORKERS=0` turns them off where they don't belong.
46. **All TLS uses AWS-LC** (`tls.awslc`), replacing Blood's own TLS. hemo now sends passwords to mail servers over the internet, which is not the place for new cryptography. It speaks TLS 1.3 only.
47. **Mail never falls back to an unencrypted connection,** except on the same machine.
48. **The password reset request does the same work for any address.** The account is looked up in the job, so the time the answer takes reveals nothing.
49. **Roles are a column, and rules are functions.** A policy language would be one more thing to learn, and a Blood function is already type checked.

Made while adding files and the cache:

50. **hemo decides a file's type from its content,** and only images and PDFs open in the browser. The browser's claim is an attacker's to choose.
51. **One size limit for all requests.** Blood can lower the limit for one route but not raise it, and holds a body in memory.
52. **The cache is in memory.** A deployed app is one process today, so a shared cache would cost a network trip for nothing.

Made while adding export and profiling:

53. **hemo writes the OTLP and Sentry bodies itself.** It already holds each finished request, so Blood's `otel` package would record everything a second time.
54. **Failed requests go to Sentry in its own event format.** Sentry groups those into issues, and hemo sends its own grouping so both sides agree.
55. **Exported data is dropped, never queued without limit,** when the other side is down. The app matters more.
56. **`hemo profile` uses the system's profiler,** `sample` on macOS and `perf` on Linux. `blood profile` starts the program itself, more than once, which doesn't suit a server.

Made while adding the security audit:

57. **The audit judges facts, and only reads.** One script prints facts, and tested Blood code decides. The script is sent over SSH and never saved on the server.
58. **What can't be read is unknown, and fails the audit.** Silence must not look like safety.
59. **Accepted failures stay in the report.** Hiding them would make the next reader think they passed.

Made while building the example app:

60. **`hemo.transaction` leaves `provide { sql.InTx(tx) }` to the app.** A block uses the database of the place it was written, so a version that hid the line compiled and rolled nothing back. What it adds to `sql.tx` is that failures are already a `hemo.Error`.
61. **The example app is a member of this workspace,** not a copy with its own framework, so it can't fall behind.

Made while adding `hemo infra`:

62. **hemo creates the server and its network, and nothing inside it.** `hemo setup` does the rest the same way on any server, so there is no cloud-init.
63. **`apply` applies only the plan it has just shown,** after you type the environment's name. A saved plan could be out of date.
64. **OpenTofu itself refuses to delete the server,** through `prevent_destroy`, except for `hemo infra destroy`. A check in hemo would have to understand every provider's plans.
65. **The server's address goes into `infra/ENV.toml`,** so that everyone with the repository can deploy, not only whoever has the state.

Made while adding the hardened profile:

66. **The app's outgoing connections are limited by address, in systemd.** A list of names would need a proxy that every library has to use.
67. **No AppArmor profile.** systemd's sandbox already covers files, programs, system calls and the network, and a second list of the same rules would drift from it.

Made while extending error tracking:

68. **Logging an error is how an app reports one.** A separate `report` function would be a second way to say the same thing, and existing log lines would stay invisible.
69. **Alerts go through the job queue, in the transaction that marks them sent.** Several processes then send one email, and a mail server that is down only delays it.
70. **The server reads crashes from the system log,** and the app doesn't watch itself. A second process around the app would complicate every start, stop and signal, for something that is rare.
71. **The user behind an error is looked up while saving, from the hash of their session.** Apps need no code for it, and no request waits for a query. Someone who signs out within those two seconds isn't counted.
72. **Browser errors are off by default and never emailed.** The address that takes them is open to anyone, who could otherwise write the emails you receive.

**Accepted on 2027-01-01, for the platform.** Reasons are in the [technology evaluation](docs/TECHNOLOGY_EVALUATION.md) and the [security architecture](docs/SECURITY_ARCHITECTURE.md).

73. **The platform server is optional and separate from apps.** What can change production mustn't share a machine with what the public can reach.
74. **Running apps never depend on the platform.** They keep their releases and secrets on their own disk.
75. **A release is an OCI artifact, deployed by digest,** for programs and containers alike. Registries, signing and scanning then work the same way for both.
76. **zot is the default registry and Harbor an option,** against the brief's preference. Harbor's minimum is 4 GB of memory.
77. **OpenBao comes with the platform server;** a single server keeps versioned files. Beside the app, OpenBao would add a dependency without adding protection.
78. **Syft and Grype, not Trivy.** Smaller tools, run without credentials.
79. **hemo lists Blood packages itself,** and reports them as unknown, because no scanner has data for them.
80. **Releases are signed with our own key, without the public log,** which would publish email addresses.
81. **The pipeline is a command, `hemo ci`.** Your Git host runs it first; Woodpecker is for those who want their own.
82. **The framework is finished before the platform grows,** starting with HTML pages.

Made while adding pages, not reviewed:

83. **Views are Blood functions.** Blood's `html"..."` escapes by context and is type checked, so a template language would only add a second one to learn.
84. **The form holds what was typed and its errors together.** Rendering it again needs nothing else, and a number that isn't one is shown as it was typed.
85. **Files in `public/` get routes at start,** one for each name at the top level. A route for everything would answer 405 instead of 404 to other requests, and search the disk for each wrong address.
86. **Browsers ask each time whether a file changed.** It costs a request, but nobody sees an old stylesheet after a deploy. Names with a fingerprint could be kept for good; that needs a build step.
87. **The message after a redirect is in an unsigned cookie.** It is only shown, and escaped.
88. **A release with `public/` is an archive, made by `git archive`.** So it holds what was committed and nothing else. The server unpacks it as a user who may do nothing, and refuses links.

Made while adding `hemo backup restore`, not reviewed:

89. **A restore goes into a new database, and the two then swap names.** The app is down for the swap and not for the whole restore, and going back is another swap.
90. **The replaced database becomes a backup.** Restoring the wrong one is then a mistake you can undo.
91. **Uploaded files are only added.** Their names are never used twice, so a missing file can come back without harm, and deleting extra ones would risk data to save some space.

Made while adding `hemo deploy --release`, not reviewed:

92. **A release stays on the computer that built it until there is a registry** (P3). Copying it from staging would let whoever controls staging decide what production runs.
93. **Promoting neither builds nor runs the tests again.** They ran when the release was built, and the code in the folder may be newer.
94. **`hemo build` asks for the processor** and doesn't guess, because the wrong one only fails once it's on a server.

Made while adding `hemo health`, not reviewed:

95. **Health runs on the server and then asks the site from your computer.** The server can't see a wrong DNS entry or a closed port, and your computer can't see a full disk.
96. **The certificate's limit is a share of its lifetime,** not a number of days. Caddy renews with a third left, so less than a sixth means that renewing fails, for 90-day and 6-day certificates alike.
97. **With a backup destination, only copies there count.** A backup that is lost with the server isn't the one that was asked for.
98. **`hemo.toml` and `--json` move to the steps that need them.** No command would use them yet.

Made while adding F2, not reviewed:

99. **hemo writes the OpenAPI document itself.** Blood's own lists only routes and statuses, without parameters or fields, and a client can't be made from that.
100. **Types are described by a derive and listed in the app.** Blood's route table holds only type names. A type that is missing is an error, because an incomplete description misleads.
101. **The description is a file, not a route.** An app shouldn't publish a map of itself without being asked.
102. **Limits are counted in memory.** Counting in Postgres would cost a write for each request, including the ones a limit is there to refuse. Password attempts stay in Postgres, where a restart doesn't forget them.
103. **Other sites never get cookies.** Then a listed site that is broken into can't act as your signed-in users.

Made while adding F3, not reviewed:

104. **Live pages fetch themselves again.** Sending HTML or data over the stream would need a second check of who may see it, for each reader and each change.
105. **Changes travel through Postgres `NOTIFY`.** It reaches every process, and obeys transactions. Redis would be one more thing to run.
106. **No WebSockets for now.** Writing a WebSocket server in hemo would mean owning a security-sensitive protocol that belongs in Blood.

Made while adding F4, not reviewed:

107. **Translations are Blood structs, not files of strings.** The compiler then finds every text that is missing, and there is no format to learn. The cost is that a translator edits source code.
108. **`hemo dev` is a small shell script,** like `hemo observe`. Blood has no watch mode. It looks for newer files twice a second.
109. **Attachments are kept in the job** rather than as references to stored files, so an email doesn't change if its file does.

Made while adding F5, not reviewed:

110. **Copying hemo into the app stays the default.** It works offline, and hemo is young enough that people will want to read and change it. `--git` is for those who don't.
111. **`--git` pins a commit, not a branch or a version,** so a build today and one next year get the same code. There is no released version to name yet.

Made while adding P2, not reviewed:

112. **The database password changes by taking turns between two logins,** `app` and `app-2`. Postgres has one password per login, so changing it in place would break the release that is still serving. The second login acts as the first, which goes on owning everything.
113. **Undo leaves the database password alone,** because the database no longer takes the older one.
114. **There is no `secrets audit`.** Reads, changes and starts are in one history. It is kept on the server, so someone with full control of it can erase it.
