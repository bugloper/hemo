# hemo architecture

Status: **approved; Phases 1 and 2 are built.** hemo is **experimental** until Blood itself is stable. Evidence for the language claims is in [docs/BLOOD.md](docs/BLOOD.md). What exists today is listed in [ROADMAP.md](ROADMAP.md). This is the web framework; the servers, releases and security around it are in [docs/PLATFORM_ARCHITECTURE.md](docs/PLATFORM_ARCHITECTURE.md).

## Philosophy

Rails finds your code at runtime. hemo has the compiler check it.

- **Conventions live in generators and derives,** not in runtime lookup. You can read everything hemo generates.
- **Signatures tell the truth.** A controller that touches the database says `needs { sql.Db }`.
- **Every dependency can be swapped** in a test with `provide`, so there is no separate DI container or mocking library.
- **Reuse Blood's packages.** hemo owns the application experience, not HTTP parsing or the Postgres protocol.

## What replaces what

| Rails | hemo |
|---|---|
| Routes file + controller class | A `service` with `@derive(http.Api)`; its `layer` holds the actions |
| `before_action`, Rack middleware | Wrapping layers |
| `current_user`, `Current` | A request-scoped service |
| Active Record class | Struct with `@derive(sql.Table)` + typed `hemo.Query` |
| `rescue_from` | `hemo.Error` implementing `http.Status` |
| Service container | `provide { ... }` |

## Request path

```text
socket -> reactor thread: parse, route, health checks
            -> bounded queue (full: 503 + Retry-After)
               -> worker thread: request scope
                    Db from shared pool -> session -> identity -> middleware -> controller
            <- response
```

Every application route runs on a worker, and hemo refuses to boot otherwise. Only `/up` and `/ready` run on the reactor, so they answer even when every worker is busy.

hemo and an application meet at one service, `hemo.App` (`hemo/app.blood`): the app registers routes and builds the request scope; hemo owns everything around it. `hemo.Edge` is that surrounding layer, and tests go through it too, so a test sees the same headers, errors and routing as a real client.

Blood's parser answers malformed requests (400) and oversized bodies (413) by itself. hemo gets no hook there, so those responses have no request ID, security headers or log line.

## Public API

This composition is taken from code that compiled and ran against v0.0.28:

```blood
@derive(http.Api)
pub service Users {
    @http.get(path: "/users/{id}", body_plan: .Worker)
    fn show(id: i64) -> User fails { Fault }
}

pub layer Users.Live: Users needs { sql.Db, CurrentUser } {
    fn show(id: i64) -> User fails { Fault } { ... }
}

// One request scope per call, over a pool shared by all workers.
provide { sql.pg.Pooled(pool), CurrentUser.Of(move who), Users.Live, Users.Http.App } {
    http.App.handle(mut req)
}
```

Middleware is an ordinary layer, also tested:

```blood
pub layer App.RequireAuth: http.App needs { http.App } {
    fn handle(mut req: http.Request) -> http.Response {
        if req.bearer() is .None { return http.Response.status(401) }
        http.App.handle(mut req)
    }
    ..
}
```

In `provide { App, Auth, Log }`, the **last** layer is outermost and sees the request first.

`sql.Db` can't cross threads, so the process holds one shareable `hemo.Database` (the pool) and each request provides `hemo.Db`, which forwards to it. In tests, `hemo.TestDatabase` replaces only the first.

Typed queries, tested. Passing `"yes"` for `active` does not compile:

```blood
let c = User.c()
hemo.all<User>().where(c.active, true).where(c.email, email).limit(20).load()?
```

The request scope must live in app code (limits 1 and 2), so `hemo new` generates it as `app/app.blood`, and `hemo generate` adds controllers to it.

Only `main` and tests may wire up host services. Library functions must name the service in `needs`, which is why tests write `provide { Application, hemo.Testing }` instead of hemo hiding it.

## Modules

Logical modules start as namespaces in **one** `hemo` package. Split a package out only when it needs different capabilities.

| Namespace | Owns | Built on |
|---|---|---|
| `hemo` | Boot, server and worker wiring, shutdown, `hemo.Error` | `http`, `std.tasks` |
| `hemo.web` | Middleware, sessions, CSRF, security headers, params | `http`, `html`, `ratelimit` |
| `hemo.db` | Query builder, associations, migrations | `sql`, `sql.pg` |
| `hemo.valid` | Rules and error structure, `@derive(hemo.Validate)` | `std.meta` |
| `hemo.auth`, `hemo.policy` | Authentication; authorization, kept separate | `crypto` |
| `hemo.jobs` | Queue, retries, schedule, dead letters | Postgres, `schedule` |
| `hemo.cache`, `hemo.mail`, `hemo.storage` | One service each, several layers | `cache`, `redis`, new code |
| `hemo.testing` | Request client, database isolation, factories | `blood test` |
| `hemo_cli` (separate package) | `hemo` binary and generators | `cli.Command` |

## Application layout

```text
my_app/
├── package.blood, package.lock   # pinned toolchain, capability grants
├── main.blood                    # boot
├── app/
│   ├── app.blood                 # routes and request scope: middleware + controllers
│   ├── controllers/, models/
│   ├── views/                    # layout and pages, with `--html` scaffolds
├── .env.example
├── vendor/hemo/                  # the framework, copied by `hemo new`
├── db/migrations/
└── public/                       # files served as they are, sent with each release
```

Tests sit beside the code as `*_tests.blood`, which is Blood's convention.

## Risks

| Risk | Severity | Response |
|---|---|---|
| **Not production-ready underneath.** Blood says not to use it in production; its ownership checker has known gaps | Critical | Label hemo experimental until Blood says otherwise |
| **Churn.** The public repo dates from 2026-12-12 and v0.0.19 to v0.0.28 shipped in 8 days; v0.0.27 removed 41 and changed 297 public definitions | High | Pin the toolchain, upgrade on purpose, keep a thin seam over Blood packages |
| **A trap kills every in-flight request** | High | Several processes behind a proxy, a supervisor, lint for `v[i]` and unchecked arithmetic in app code |
| **Unaudited bindings to crypto and TLS** | High | Both run on AWS-LC; only Blood's bindings are unaudited. Incoming HTTPS ends at a proxy |
| **Worker starvation** by slow queries | Medium | Bounded queue, 503 shedding, statement timeouts, pool size matched to workers |
| **Upstream overlap.** Blood may add framework features itself | Medium | Stay at the application layer |
| **Derive cost and error quality** on large apps | Unknown | Measure during Phase 2 |
