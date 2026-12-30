# hemo

A batteries-included web framework for [Blood](docs/BLOOD.md). It has Rails' conventions and generators, with the compiler checking the wiring.

> **Experimental. Do not use it in production.** Blood itself says it is not ready for production, and hemo has completed only the first of six phases. There is no database, authentication or background work yet. See the [status table](ROADMAP.md#capability-status).

## Start

You need Blood v0.0.28.

```sh
blood build cli -o bin/hemo        # from this directory
export PATH="$PWD/bin:$PATH"

cd somewhere/else
hemo new blog && cd blog
blood pkg lock
hemo test
hemo server                        # http://127.0.0.1:3000
```

`hemo new` copies the framework into the app, so the binary must stay in this checkout's `bin/`.

## Controllers

```sh
hemo generate controller Posts     # app/controllers/posts.blood, its tests, and the /posts mount
hemo routes
```

A controller is a service. Its layer holds the actions:

```blood
@derive(http.Api)
pub service Posts {
    @http.get(path: "/{id}", body_plan: .Worker)
    fn show(id: u64) -> str fails { hemo.Error }
}

pub layer Posts.Live: Posts {
    fn show(id: u64) -> str fails { hemo.Error } {
        if id == 0 { fail .NotFound }
        "post $id"
    }
}
```

Every route needs `body_plan: .Worker`. Without it an action would block the event loop, so hemo refuses to start and names the route.

`hemo.Current.request_id()` returns the request's ID inside an action that declares `needs { hemo.Current }`.

## Tests

```blood
test "a missing post is a 404" {
    provide { Application, hemo.Testing } {
        assert hemo.get("/posts/0").status == 404
    }
}
```

`hemo.get`, `hemo.post` (JSON) and `hemo.call` (any `http.TestReq`) run the full stack in memory. `blood test` compiles only what the tests reach, so run `blood check` too.

## Settings

Read from the environment, then `.env`, then these defaults:

| Variable | Default | Meaning |
|---|---|---|
| `HEMO_ENV` | `development` | `development`, `test` or `production`. Production logs JSON and sends HSTS |
| `HOST`, `PORT` | `127.0.0.1`, `3000` | IPv4 address and port |
| `HEMO_WORKERS` | `8` | Threads running controllers. `0` lets hemo choose |
| `HEMO_MAX_IN_FLIGHT` | `256` | Requests running or queued before hemo answers 503 |
| `HEMO_MAX_BODY` | `1048576` | Largest request body, in bytes |
| `HEMO_DRAIN_MS` | `10000` | How long open requests get at shutdown |

## Running a build

`blood build --release -o bin/app`, then run `bin/app`. It drains on SIGINT and SIGTERM. Point health checks at `/up` (process is running) and `/ready` (accepting traffic). Put a TLS proxy and a supervisor in front: an out-of-bounds index in a controller ends the whole process.

## More

[Architecture](ARCHITECTURE.md) · [Decisions](DESIGN_DECISIONS.md) · [Roadmap](ROADMAP.md) · [Blood capabilities](docs/BLOOD.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)
