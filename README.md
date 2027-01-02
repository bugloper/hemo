# hemo

<img src="docs/assets/hemo.svg" alt="" width="140">

A batteries-included web framework for [Blood](docs/BLOOD.md). It has Rails' conventions and generators, with the compiler checking the wiring.

> **Experimental. Do not use it in production.** Blood itself says it is not ready for production, and hemo is unfinished: it has had little real use, and nobody has audited it. See the [status table](ROADMAP.md#capability-status).

## Start

You need Blood v0.0.28 and Postgres.

First build the `hemo` command, once, in your copy of this repository:

```sh
git clone https://github.com/bugloper/hemo && cd hemo
blood build cli -o bin/hemo
export PATH="$PWD/bin:$PATH"       # add this to your shell's settings, with the full path
```

Then create an app anywhere else. `hemo new` makes the folder, so it must not exist yet:

```sh
cd ..
hemo new blog && cd blog
blood pkg lock
cp .env.example .env               # then set the two database URLs
hemo generate scaffold Post title:str 'body:str?'
hemo db create && hemo db migrate
hemo test
hemo dev                           # http://127.0.0.1:3000/posts
```

`hemo dev` builds and starts the app again after each change. If a change doesn't compile, it shows why and keeps the last version running. `hemo server` runs it once.

`hemo new` copies the framework into the app, so the binary must stay in this checkout's `bin/`.

### Updating

Each app has its own copy of hemo in `vendor/hemo`. To move an app to a newer version, first read the [changelog](CHANGELOG.md), then:

```sh
cd hemo && git pull && blood build cli -o bin/hemo
cd ../blog && hemo update
blood pkg lock && hemo db migrate && hemo test
```

`hemo update` replaces only `vendor/hemo`. It first asks you to commit that folder, so git can show what changed and bring it back.

To keep hemo out of your repository, make the app with `hemo new blog --git`. Its `package.blood` then names a commit of hemo on GitHub, `package.lock` holds the hash of what was fetched, and `hemo update` moves it to the commit your `hemo` command was built from. Building needs the network the first time.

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

## Languages

Write what your app says as a struct, with one value for each language:

```blood
pub struct Texts { pub welcome: str, pub sign_in: str }

pub fn texts() -> Texts needs { hemo.Current } {
    match hemo.Current.language(["en", "de"]) {
        "de" => Texts { welcome: "Willkommen", sign_in: "Anmelden" },
        _ => Texts { welcome: "Welcome", sign_in: "Sign in" },
    }
}
```

If a language lacks a text, the app doesn't compile. `hemo.Current.language` picks the one that the reader's browser prefers, or the first. A job has no reader, so save the language with the user and choose by that. hemo's own error messages are in English.

## Your API for others

### A description

```sh
hemo openapi     # writes openapi.json
```

It's an [OpenAPI 3.1](https://spec.openapis.org/oas/v3.1.0) document with every route, parameter, body and answer, for tools that make clients and documentation. `bunx openapi-typescript openapi.json -o api.d.ts` makes TypeScript types, for example. It's only a file: the app doesn't serve it, and you decide who gets it.

Scaffolds describe their own types. Do the same for yours, or `hemo openapi` names the ones that are missing:

```blood
@derive(std.Json, hemo.Shape)
pub struct Summary { pub open: i64, pub done: i64 }

// in app/app.blood
fn shapes() -> Vec<str> { [hemo.Shape.shape<Summary>()] }
```

- **Answers you build yourself,** as `http.Response`, and forms are listed without their fields. So is a body that an action reads from the request itself, such as an upload, and what it needs to sign in.
- **A field that `@std.Json(rename: ...)` renames** is described under its name in Blood, because a derive can't see another's settings.

### Limits

```blood
// in app/app.blood
fn limits() -> Vec<hemo.Limit> { [hemo.Limit { route: "POST /posts", most: 10, seconds: 60 }] }
```

One address can then send 10 at once, and after that one every 6 seconds. More get 429, with `Retry-After`. The route is written as `hemo routes` prints it, and the app doesn't start if there's no such route.

- **Each process counts for itself,** and a deploy or restart starts again from zero.
- **The address comes from Caddy,** in the last entry of `X-Forwarded-For`. If people can reach the app without Caddy, they can make one up. If there's another proxy in front of Caddy, such as Cloudflare, all visitors count as that proxy.
- **An IPv6 customer** has billions of addresses, so the first half of the address (its /64) is what counts.

### Other sites

Pages on other sites can't read your answers or change anything, until you list them:

```sh
HEMO_CORS_ORIGINS=https://app.example.com,http://localhost:5173
```

They never get a user's cookies, so they sign in with API tokens. hemo refuses a change from another site that comes with a cookie, listed or not. `*` lists every site, for a public API.

## Pages

`hemo generate scaffold Post title:str 'body:str?' --html` makes the same thing for people with a browser: pages to list, read, create, change and delete posts, with each error beside its field. Without `--html` you get a JSON API.

| In | Is |
|---|---|
| `app/views/layout.blood` | The page around every view. The first `--html` scaffold adds it |
| `app/views/posts.blood` | The views. A view or a partial is a function that returns `html.Html` |
| `public/` | Files served as they are: `public/app.css` is at `/app.css`. Restart after adding one at the top level |

```blood
fn create(req: http.Request) -> http.Response fails { hemo.Error } {
    let form = hemo.read_form(req)?
    let input = PostInput { title: form.text("title"), stars: form.int("stars") }
    if !form.valid(input) { return hemo.page(422, layout("New post", post_form(form, "/posts", "Create post")))? }
    let post = hemo.create<Post, PostInput>(input)?
    hemo.redirect("/posts/${post.id}", "The post was created.")?
}
```

- **Text is escaped** by Blood's `html"..."`, whatever it contains.
- **A form keeps what was typed** and what is wrong with it. `form.text_field("title", "Title")` shows both; there are also `number_field`, `text_area`, `checkbox`, `select` and `password_field`. `form.valid` runs the input's `hemo.Validate` rules, and `form.add_error` adds your own.
- **A message after a redirect** is in `hemo.Current.notice()` on the next page, once. It travels in a cookie that the browser's owner can change, so never decide anything by it.
- **`hemo.redirect`** only leads to this app.
- **Styles and scripts** must be files in `public/`: the default `Content-Security-Policy` refuses inline ones.

Not there yet: pages for errors such as 404, which are still JSON, and pages for `hemo generate auth`.

### Pages that change by themselves

Someone adds a post, and everyone looking at the list sees it. Say what changed:

```blood
let item = hemo.create<Post, PostInput>(input)?
hemo.changed("posts")?      // in a transaction, this happens when it commits
```

Add a stream that waits for it. Like any action, it can check who is asking first:

```blood
@http.get(path: "/live", body_plan: .Worker)
fn live() -> http.Response fails { hemo.Error }

fn live() -> http.Response fails { hemo.Error } { hemo.live(["posts"])? }
```

Then mark the part of the page that shows it, which needs an `id`, and load the script in the layout:

```html
<script src="/hemo/live.js" defer></script>
<div id="posts" data-live="/posts/live">...</div>
```

The page fetches itself again and replaces that part. Your views stay the only place that makes HTML.

- **The stream says that something changed, never what.** So a page shows only what its reader may see, and someone who has logged out learns nothing from a stream that is still open.
- **It catches up** after a deploy, a lost connection or a hidden tab. Hidden tabs hold no connection.
- **A part isn't replaced while the focus is in it,** so nobody loses what they are typing.
- **Many readers** spread their requests: with 1,000 of them, over two seconds.
- **Your own scripts** can use the same stream: `new EventSource("/posts/live").addEventListener("changed", ...)`.

It works across all processes that share a database, and needs one. Each process uses one connection more than `HEMO_DB_POOL`. There are no WebSockets: Blood can accept one, but has nothing yet to run it with on the server.

## Data

Models are plain structs. Queries run only when you ask, and there is no lazy loading.

```blood
let c = Post.c()
hemo.all<Post>().where(c.title, "Hi").order(sql.desc(c.id)).limit(20).load()?
hemo.all<Post>().filter(sql.gt(c.id, 10)).page(1)?          // items, page, per_page, total
hemo.find<Post, i64>(id)?                                   // or 404
hemo.create<Post, PostInput>(input)?                        // returns the whole row
hemo.update<Post, i64, PostInput>(id, input)?               // also sets updated_at
hemo.update_locked<Post, i64, PostInput>(id, version, input)?  // 409 if someone else changed it
hemo.delete<Post, i64>(id)?
hemo.preload<Comment>(Comment.c().post_id, ids, |c| c.post_id)?  // one query, grouped by parent
hemo.find_all<Post>(ids, |p| p.id)?                          // one query, by id
```

`hemo generate model Comment post:references body:str` also connects the two models, if the app has a `Post`:

```blood
comment.post()?                                             // its Post
post.comments().order(sql.desc(Comment.c().id)).limit(5).load()?
```

Each call is one query. For a whole list use `find_all` or `preload`, and one query does for all of it.

`where` checks the value's type against the column when compiling. `sql.gt` and the other `sql.*` conditions don't. Values are always sent as parameters, never as SQL text. For anything else, write `sql"..."` and turn its failure into a response with `hemo.Error.from_sql(e)`.

Failures become responses: missing row 404, unique or foreign key conflict 409, database down or too slow 503, anything else 500. The detail goes to the log, not the client.

`hemo.check(input)?` runs the input's `hemo.Validate` rules and answers 422 with every problem. The action must declare `fails { hemo.Error, http.Answered }`.

To make several changes together:

```blood
hemo.transaction(|tx: u64| -> Post {
    provide { sql.InTx(tx) } { ... }    // every hemo call in here is in the transaction
})?
```

Only what is inside `provide { sql.InTx(tx) }` can be undone. Without that line it compiles and runs, but outside the transaction.

## Migrations

`hemo generate migration NAME` adds a file with an `up` and a `down`. Each migration runs in a transaction, and servers that migrate at the same time take turns. A migration older than the newest applied one is refused, so after merging a branch, give yours a newer version.

`hemo db create|drop|migrate|rollback|status` manages the schema. A built app does the same with `bin/app db migrate`. `db drop` refuses to run when `HEMO_ENV` is `production`.

## Accounts

`hemo generate auth` adds a `User` model, its tables and an `/account` controller:

| Request | Does |
|---|---|
| `POST /account` | Signs up and logs in |
| `GET /account` | Shows the signed-in account |
| `POST /account/session` | Logs in |
| `DELETE /account/session` | Logs out |
| `PUT /account/password` | Changes the password and ends every other session |
| `POST /account/verification` | Sends the verification email again; signing up sends the first |
| `GET`, `POST /account/verify?token=` | The page behind that link, and its button |
| `POST /account/forgotten` | Emails a reset link, if the address has an account |
| `GET`, `POST /account/reset?token=` | The page behind that link, and its form |
| `GET`, `POST /account/tokens`, `DELETE /account/tokens/{id}` | API tokens |

In any action, on a layer that `needs { hemo.Identity }`:

```blood
let id = hemo.require_user()?                  // or 401
hemo.authorize(post.author_id == id)?          // or 403
hemo.require_in_person()?                      // 403 for an API token
let user = require_verified()?                 // or 403; also current_user() and require_admin()
```

- **Roles** are `member` and `admin`. Everyone starts as a member. Make the first admin by hand: `UPDATE users SET role = 'admin' WHERE email = '...'`.
- **API tokens** go in `Authorization: Bearer hemo_...`. One acts as its user, can be limited to reading, and can't manage the account. It's shown once; the database holds a hash.
- **Links in emails** work once: a day to verify, an hour to reset. Opening one changes nothing, because mail scanners open links too; the button on the page does.
- **Resetting a password** ends every session and API token, since the old password may have been stolen.

- **Passwords** are hashed with Argon2id. The code is yours to change in `app/models/user.blood`.
- **Sessions** last 14 days and are kept in Postgres, which holds only a hash of each token.
- **Guessing** stops after 10 attempts on one account in 15 minutes, with 429. The cost is that someone can deliberately lock an account's login for that long; existing sessions keep working. To limit by address as well, add a [limit](#limits) for `POST /account/session`.
- **Other sites** can't make a browser change anything: hemo refuses such requests with 403. This covers every route, not just accounts. You can [let some sites in](#other-sites), without cookies.
- **Signing up** with a taken address answers 409, which reveals that it has an account.

## Jobs

Work that should happen after the response, and survive a crash, goes in a job. Jobs are rows in your Postgres, so there is nothing else to run.

```blood
hemo.enqueue("welcome", user.id)?                      // in a transaction, only if it commits
hemo.enqueue("reminder", user.id, 3600)?               // in an hour
```

`perform` in `app/app.blood` runs them:

```blood
match job.name {
    "welcome" => welcome(job.input<i64>()?)?,
    _ => fail .NotFound,
}
```

- **A job can run twice,** for example if the server stops just after finishing it. Write jobs so that this does no harm.
- **A failed job is tried 10 times** over about an hour and a half, then set aside. `/hemo` lists those, and can run them again or delete them.
- **If a process dies,** another picks up its jobs within about a minute.
- **For set times,** return `hemo.Schedule { name: "report", cron: "0 3 * * *" }` from `schedules`. Times are UTC. However many servers you have, each time enqueues one job.
- **During a deploy** the old version can pick up a job only the new one knows. It fails there and is tried again 10 seconds later.

## Email

```blood
hemo.deliver(hemo.Message { to: user.email, subject: "Hello", text: "..." })?
```

`hemo generate mail Welcome` writes `welcome_mail(to)` in `app/mails/`, with a text version, an HTML version and the layout that all your emails share. To attach files of up to 10 MB together:

```blood
attachments: [hemo.MailFile.new("invoice.pdf", "application/pdf", bytes)]
```

This sends through a job. Set `SMTP_URL` and `MAIL_FROM`; without them development writes the message to the log, and in production the job fails. Make links with `hemo.Current.link("/path")`, which uses `APP_URL`.

- **The connection is always encrypted** and the mail server must support TLS 1.3. There is no fallback, except to a mail server on the same machine.
- **One recipient per message.**
- **The message is in the database until it is sent,** including its files and any reset link in it.

## Files

Browsers send files as `multipart/form-data`:

```blood
@http.post(path: "/{id}/avatar", body_plan: .Worker)
@http.request(req)
fn set_avatar(id: i64, req: http.Request) -> http.Response fails { hemo.Error }

let form = hemo.read_upload_form(req)?
let .Some(upload) = form.file("avatar") else { fail .Invalid }
if hemo.file_type(upload.bytes) != "image/png" { fail .Invalid }
let file = hemo.save_file(upload)?             // keep file.id: BIGINT REFERENCES hemo_files (id)

hemo.send_file(file.id)?                       // check that the user may see it first
hemo.delete_file(file.id)?                     // the bytes go through a job, after a commit
```

The controller's layer `needs { hemo.Storage }`.

- **Files go to the folder `storage`,** or to S3 or anything compatible with it: `HEMO_STORAGE=s3://KEY:SECRET@host/bucket?region=REGION`. The connection needs TLS 1.3.
- **Raise `HEMO_MAX_BODY`** for more than 1 MB. It counts for every route, and each upload is held in memory while it's handled.
- **What a browser says a file is counts for nothing.** hemo looks at the content. Images and PDFs open in the browser and everything else is downloaded, so an uploaded page can't run as part of your site.

## Cache

```blood
let stats = hemo.cached<Stats, hemo.Error>("stats ${user.id}", 60, || -> Stats { slow_stats(user.id)? })?
hemo.Cache.forget("stats ${user.id}")
```

The layer `needs { hemo.Cache }`. The cache is 32 MB in the process's memory. Each process has its own, so `forget` reaches only one; when you run several, keep the times short.

## Watching your app

Open `/hemo` on a running app. There is nothing to install or configure.

- **Routes:** traffic, failures, average and slowest times, and how much of that is queries.
- **Requests:** each statement with its time, and the request's log lines. A statement that runs five times or more is pointed out.
- **Issues:** errors grouped by cause; see below.

`/metrics` has the same totals for Prometheus and Grafana.

### Errors

hemo has its own error tracking, kept in your database. You don't need an account anywhere.

A failed request (500 or above), a failed job and a process that died each open an issue. So does an error you log, even if the request then succeeds:

```blood
std.Log.error("the receipt wasn't printed", [.Str("printer", name)])
```

- **Grouping:** numbers, long random ids and quoted text are ignored, so `order 17` and `order 18` are one issue.
- **Each issue** shows how often it happened, how many signed-in users it reached, in which release it began, and its latest requests with their queries and log lines.
- **Resolve** it when it's fixed; it reopens if it happens again. **Ignore** it to keep counting without hearing about it.
- **Crashes:** on a server that `hemo setup` prepared, a crash becomes an issue with its cause, function, file and line, such as `crashed: bounds_check in shop.pick at app/pick.blood:12: index 7 out of bounds for len 3`. It takes up to about a minute, and needs the app to be running again. Elsewhere, and for a process that was killed, the issue only says that one ended, and its output is in your terminal or your host's log.
- **Email:** set `HEMO_ALERT_EMAIL` to hear about issues that are new or came back. There is at most one email every five minutes, listing all of them. It contains each issue's title, which is your log message with its values, so don't log secrets or personal data.

Failed requests are kept for up to 7 days and issues until you delete them from `hemo_issues`. For a request with an error, hemo also keeps the number of the signed-in user, when the app uses `hemo generate auth`. It stays with the issue after the account is deleted, and is never sent to Grafana or Sentry. hemo doesn't record stack traces of errors on the server. If the database or the mail server is down, no email arrives, so also watch `/up` from somewhere else.

#### Errors in the browser

Set `HEMO_BROWSER_ERRORS=true`, and put this first in the `<head>` of your pages:

```html
<script src="/hemo/browser.js"></script>
```

JavaScript errors and unhandled promise rejections then become issues, with their message, script, line and stack. The script sends at most five for each page view. It removes the query from addresses and leaves out the page's own address, but an error's message is sent as it is.

Anyone can send made-up errors to this address, so it is off by default. hemo takes 60 a minute for each running process, keeps at most 200 different ones, and never sends an email about them.

### Grafana and Sentry

`hemo observe` starts Grafana on your machine (it needs Docker and downloads about 900 MB), with a dashboard and alert rules for hemo. Add the line it prints to `.env` and restart the app. To find one request, paste its `X-Request-Id` into the dashboard's search box; the log line links to its trace. Under heavy traffic only a sample of ordinary requests is sent, but every failed or slow one is. The charts need two readings, about 30 seconds, and leave out a route's requests from before its first reading.

For a Grafana of your own, set `OTEL_EXPORTER_OTLP_ENDPOINT` to its OTLP address, and load `deploy/grafana/dashboard.json` and `alerts.yaml`. The alert rules don't notify anyone until you add a contact point in Grafana. 

If you prefer Sentry, set `SENTRY_DSN`. The same errors go there as well, grouped the same way, and `/hemo` keeps working.

Data leaves every 2 seconds, metrics every 15. The address must be `https://`, or on the same machine. If the other side is slow or down, data is dropped and requests are not affected.

### Finding slow code

```sh
hemo profile /posts
hemo profile /posts "Authorization: Bearer TOKEN"    # a page that needs a login
```

This builds a release version, requests the path for a few seconds, and lists the functions that used the processor. `.blood/profile/flame.svg` shows the same as a picture. It uses the database in your `.env`. On Linux it needs `perf`. It doesn't show time spent waiting, such as for queries; `/hemo` does.

In development both are open on this machine only. In production they are closed until you set `HEMO_OBSERVE_TOKEN`. Then use it as the password at `/hemo` (any user name), or send `Authorization: Bearer TOKEN` to `/metrics`.

Recorded: route patterns, statuses, times, SQL with placeholders, and log lines, so don't log secrets. Never recorded: paths, query values, bodies, cookies or other headers. Every failed or slow (0.5 s) request is kept for up to 7 days, with a sample of the rest; totals count every request. When more than 200,000 are kept, about 200 MB, the oldest go first. That is checked once an hour, so a very busy app holds somewhat more for a while.

## Tests

```blood
test "a missing post is a 404" {
    provide { hemo.TestPlatform } {
        let url = hemo.test_url()?
        provide { hemo.TestDatabase(url, migrations()), Application, hemo.Testing } {
            assert hemo.testing.get("/posts/0").status == 404
        }
    }
}
```

`hemo.TestDatabase` gives each test its own migrated Postgres schema and drops it afterwards. A test that needs no database can use `provide { hemo.Database.None, Application, hemo.Testing }`.

`hemo.testing.run_jobs()` runs the jobs that are due and returns how many failed. `hemo.testing.sent_mail()` returns the emails they sent; nothing leaves the test.

`hemo.testing` has `get`, `post`, `put`, `delete` and `call` (any `http.TestReq`). They run the full stack in memory. As a signed-in user: `hemo.testing.call(http.TestReq.post("/posts").json(input).header("Cookie", cookie))`. [`examples/tracker`](examples/tracker) shows this and most of the rest in a whole app. `blood test` compiles only what the tests reach, so run `blood check` too.

## Settings

Read from the environment, then `.env`, then these defaults:

| Variable | Default | Meaning |
|---|---|---|
| `HEMO_ENV` | `development` | `development`, `test` or `production`. Production logs JSON and sends HSTS |
| `HOST`, `PORT` | `127.0.0.1`, `3000` | IPv4 address and port |
| `DATABASE_URL` | none | Required once the app has migrations. See [below](#a-database-on-another-machine) if it isn't on this machine |
| `TEST_DATABASE_URL` | none | Tests create and drop schemas here |
| `HEMO_DB_POOL` | `8` | Most database connections |
| `HEMO_DB_TIMEOUT_MS` | `5000` | Postgres cancels slower statements. `0` turns this off |
| `HEMO_WORKERS` | `8` | Threads running controllers. `0` lets hemo choose |
| `HEMO_MAX_IN_FLIGHT` | `256` | Requests running or queued before hemo answers 503 |
| `HEMO_MAX_BODY` | `1048576` | Largest request body, in bytes |
| `HEMO_OBSERVE_TOKEN` | none | Password for `/hemo` and `/metrics` |
| `HEMO_STORAGE` | `storage` | A folder for uploaded files, or `s3://KEY:SECRET@host/bucket?region=REGION` |
| `HEMO_JOB_WORKERS` | `2` | Threads running jobs. `0` runs none in this process |
| `APP_URL` | `http://127.0.0.1:3000` | Where people reach the app, for links in emails. A deploy sets it |
| `SMTP_URL` | none | `smtps://user:password@host:465`, or `smtp://` with port 587. Write `@`, `:` and `/` in the password as `%40`, `%3A` and `%2F` |
| `MAIL_FROM` | none | The address emails come from |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | none | Where to send traces, logs and metrics, without `/v1/...` |
| `OTEL_EXPORTER_OTLP_HEADERS` | none | `name=value,name=value`, for a service that needs a key |
| `OTEL_SERVICE_NAME` | see `.env.example` | The app's name there. A deploy sets it |
| `HEMO_ALERT_EMAIL` | none | Who gets an email about new and returning issues. In production it needs `SMTP_URL` and `MAIL_FROM` |
| `HEMO_BROWSER_ERRORS` | `false` | Whether pages may report JavaScript errors |
| `HEMO_CORS_ORIGINS` | none | Other sites whose pages may use the API, without cookies |
| `SENTRY_DSN` | none | Where to send errors as well: `https://KEY@HOST/PROJECT` |
| `HEMO_RELEASE` | none | The running version, shown on issues. A deploy sets it |
| `HEMO_DRAIN_MS` | `10000` | How long open requests get at shutdown |

### A database on another machine

Add `?sslmode=verify-full`, so that the connection is encrypted and only the right server is accepted. Many providers sign certificates themselves. Download theirs and name the file too:

```
DATABASE_URL=postgres://user:password@host:5432/app?sslmode=verify-full&sslrootcert=db-ca.crt
```

hemo then trusts only that authority for the database. The server must support TLS 1.3. Without `sslmode`, a server that offers no encryption gets a plain connection.

Running a Linux app without `hemo setup`? Also set `MALLOC_MMAP_THRESHOLD_=1048576` in its real environment, not in `.env`. Without it, each worker keeps about 19 MB after hashing a password.

## Deploying

You need a server with Ubuntu 24.04 that your SSH key can log in to, and a domain that points to it. Setup takes over the whole server for one app, so use an empty one. If the server already has other sites, see [below](#beside-other-sites).

```sh
hemo generate server production 203.0.113.10 example.com    # writes infra/production.toml
hemo setup production                                       # asks before it changes anything
hemo deploy production
```

**Setup** installs Caddy (HTTPS certificates are automatic, and so is compression), Postgres, a firewall and nightly backups. It creates the user `hemo`, checks that it can log in, and only then turns off password and root logins. Use `--as ubuntu` if you can't log in as root. Running it again is safe, and `--check` shows what it would change.

**Deploy** runs your tests, builds the last commit for Linux on your own machine (Docker isn't needed), and starts it beside the running version. Traffic moves only once the new version is ready. If anything fails before that, the old version keeps serving. Migrations run first, so the old version must be able to work with the new tables for a few seconds.

| Command | Does |
|---|---|
| `hemo rollback production` | Goes back to the previous release. Migrations are not undone |
| `hemo releases production` | Shows the last 20 times something was deployed: when, which release, how and by whom |
| `hemo status production`, `hemo logs production -f` | Shows what is running |
| `hemo health production` | Checks the app, database, disk, memory, certificate, last backup and site |
| `hemo secrets set production NAME` | Asks for a value and stores it only on the server. `hemo restart production` applies it |
| `hemo backup run production`, `hemo backup check production` | Backs up now; restores the last backup into a temporary database to prove that it works |
| `hemo backup list production` | Shows the backups, where each one is, and when it was last proved to restore |
| `hemo backup restore production [BACKUP]` | Puts the database back as it was in the newest backup, or in BACKUP |

#### Is everything all right?

```
$ hemo health production
ok       app          ready, 20270102122930-45e5b0fe816b, restarted 0 times
ok       database     answers, 8031 kB
ok       disk         35% used on /, 4506M free
ok       memory       17% used
ok       certificate  valid until 2027-03-28 00:28 UTC
PROBLEM  backup       36 hours old, only on this server, last proved to restore: never
ok       site         https://example.com works from here
```

It exits with 1 if anything needs attention: a disk or memory 90% full, a certificate that should have been renewed by now, or a backup older than 26 hours. It changes nothing and only looks when you run it, so it's no alarm. On a server set up by an earlier hemo, run `hemo setup` again first.

#### The same release in staging and production

`hemo deploy` builds again each time. To run in production exactly what you tested, name the release:

```sh
hemo deploy staging                              # prints the release's name
hemo deploy production --release 20270102093000-1a2b3c4d5e6f
```

Nothing is built or tested the second time. hemo compares the file's SHA-256 with the one from when it was built, and so does the server when it arrives. `hemo status` shows it for what is running, so you can compare two servers.

- **Only the computer that built a release has it,** and keeps the last 10.
- **Both servers need the same type of processor,** arm64 or x64.
- **Secrets have a history.** `hemo secrets history production` lists who changed or read which one, and which version each release started with, never the values. `undo` goes back one change, and the server keeps the last 20 versions. `hemo restart production` applies what you changed.
- **A new database password** takes one command and no downtime: `hemo secrets rotate production DATABASE_URL`. If the app can't start with it, the old one stays. A key from another company must be replaced there; then use `hemo secrets set`.
- **A leaked secret:** stop it where it came from first. `hemo secrets revoke production NAME` only removes it from the server, with its earlier versions.
- **Settings and secrets aren't in a release,** so each server uses its own.
- **The name in `hemo releases` is what git says on the sender's computer.** It helps a team find out who to ask, and proves nothing.

`hemo build x64` makes a release without deploying it.

**Backups stay on the server, and are lost with it, until you set `backup.destination`** and its `RESTIC_PASSWORD`. Keep that password somewhere else as well: without it the backups can't be read. Uploaded files are only in these off-server backups, not in the nightly one on the server.

#### Restoring

`hemo backup restore production` asks for the environment's name first. The app keeps serving while the backup goes into a database of its own, then stops for some seconds to switch. If the app doesn't start with the backup, the old database goes back.

- **What was written since the backup disappears from the app.** It is saved first as a backup ending in `-before-restore`, which you can restore too. That copy is only on the server, for as long as other backups.
- **Revoked access comes back.** Sessions, passwords and API tokens are as they were then. If you restore because of a break-in, change them again.
- **Waiting jobs run again,** so an email can be sent twice.
- **Uploaded files** that are missing come back, if `backup.destination` is set. None are deleted.

**To rebuild a lost server,** put the new address into `infra/production.toml`, then:

```sh
hemo setup production
hemo secrets set production RESTIC_PASSWORD --backup    # and any access keys
hemo backup restore production
hemo secrets set production NAME                        # the app's own secrets: they aren't in the backup
hemo deploy production
```

The first run downloads Ansible and Zig into `~/.hemo/tools`, about 520 MB. x64 servers need a processor with AVX2 (most since 2013).

Whoever has an SSH key for the `hemo` user has full control of the server. A basic setup like this doesn't make a server secure, and Blood's own documentation says not to use it in production yet.

### Creating the server on DigitalOcean

**This hasn't been tried with a real DigitalOcean account yet,** only against a stand-in for its API. Watch the first run, and check your account afterwards.

hemo can create the server for you with [OpenTofu](https://opentofu.org/docs/intro/install) 1.13, which you install yourself:

```sh
hemo generate server production --cloud digitalocean example.com   # then set ssh_from in infra/production.toml
export DIGITALOCEAN_TOKEN=...                                       # from your account; hemo never stores it
export TF_VAR_state_passphrase=...                                  # from `openssl rand -hex 32`; keep a copy
hemo infra plan production                                          # shows what would be created
hemo infra apply production                                         # shows it again, and asks
hemo setup production && hemo deploy production
```

That creates one Ubuntu 24.04 server, a firewall that allows only the web and SSH from `ssh_from`, your SSH key if the account doesn't have it, and a DNS record if you set `dns_zone`. `apply` writes the server's address into `infra/production.toml`.

- **It costs money** until `hemo infra destroy production`, which also deletes the database and any backups on the server. hemo doesn't check that you have another copy.
- **Nothing else can delete the server.** Changing its region, for example, is refused, because it would mean a new server.
- **If your own address changes,** SSH stops working. Update `ssh_from` and apply again.
- **hemo's record of what it created** is in `infra/.state`, encrypted and outside git. Without that folder and the passphrase, hemo can't change or destroy the server, so back both up.

For another provider, add a folder like [`providers/digitalocean`](providers/digitalocean). Nothing in hemo's code needs to change.

### Checking a server's security

```sh
hemo audit production                          # exits with 1 if anything needs attention
hemo audit production --markdown > audit.md    # the same, as a report
```

It checks about 40 things: logins, updates, the firewall, open ports, the app's sandbox, who can read secrets and backups, database rights, HTTPS, and backup age. It reads from the server and looks at it from your computer, and changes nothing. What it can't read is reported as unknown, never as passed. The end of the report lists what it doesn't check, such as your app's own code. **Passing doesn't make a server secure.**

If a check doesn't fit your server, accept it in `infra/production.toml`. It stays in the report:

```toml
[audit]
accept = "updates.restart, ssh.match"
```

`hemo setup production --check` shows which of hemo's own settings somebody has changed.

### The hardened profile

For a server of its own, this is stricter, and easier to lock yourself out of. Add it to `infra/production.toml` and run `hemo setup production` again:

```toml
[security]
profile = "hardened"
ssh_from = "198.51.100.7/32"    # who may connect to SSH; your own address
host_key = "SHA256:..."         # from the server's console: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
outbound = ""                   # networks the app may connect to, such as "203.0.113.0/24"
```

It also needs `backup.destination` and its `RESTIC_PASSWORD`. It adds:

- **SSH only from `ssh_from`.** Setup refuses a list that leaves you out. If your address changes later, you need the server's console.
- **The app can't connect to anything but its own server** and `outbound`. That stops mail, S3, Sentry and Grafana until you add their networks. Names don't work, because the system filters by address. Other programs on the server aren't limited.
- **The app can't start other programs,** such as a shell.
- **A log of changes** to secrets, programs and logins: `sudo ausearch -k hemo -i` on the server. It's kept on that server, so someone with full control can erase it.
- **A restored backup every week,** in a temporary database. `hemo audit` fails if none worked in 8 days; nothing emails you.
- **A check of the server's fingerprint** before anything logs in.

To go back, remove the section and run setup again.

### Beside other sites

If a server already serves sites from Docker behind one Caddy container, hemo can add an app without taking the server over. Add this to `infra/production.toml` before `hemo setup`:

```toml
[shared]
user = "root"                 # who logs in
caddy = "caddy"               # Caddy's container
network = "edge"              # the Docker network it shares with the sites
sites = "/opt/proxy/sites"    # its folder of site files, imported by /etc/caddy/Caddyfile
```

The app and its Postgres then run in containers, each limited to 512 MB and one processor, and neither opens a port. The commands are the same. hemo adds one file to Caddy's folder and takes it out again if Caddy refuses it.

- **Setup reloads Caddy once,** which can interrupt a request to any site on the server. Deploys don't reload it.
- **Logins, packages and your firewall rules stay as they are.** Docker adds a few rules of its own for the app's private network.
- **Other containers on the same network can reach the app directly,** as they can each other. Only the app can reach its database.
- **Backups stay on the server,** and leave out uploaded files. `backup.destination` doesn't work here yet, so keep files in S3.
- **The Ubuntu and Postgres images are pinned,** so they get security updates only when hemo changes the pinned version.

To remove an app called `shop`, and its data for good:

```sh
rm /opt/proxy/sites/hemo-shop.*
docker exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl disable --now hemo-shop-backup.timer && rm /etc/systemd/system/hemo-shop-backup.*
docker rm -f hemo-shop-1 hemo-shop-2 hemo-shop-db
docker network rm hemo-shop && docker volume rm hemo-shop-db
rm -r /srv/shop /var/lib/hemo/shop /etc/hemo/shop.* /var/backups/hemo/shop-*
```

## Running a build

`blood build --release -o bin/app`, then run `bin/app`. It drains on SIGINT and SIGTERM. Point health checks at `/up` (process is running) and `/ready` (accepting traffic). `/ready` answers 503 until the database has answered once. Put a TLS proxy and a supervisor in front: an out-of-bounds index in a controller ends the whole process.

## More

[Architecture](ARCHITECTURE.md) · [Decisions](DESIGN_DECISIONS.md) · [Roadmap](ROADMAP.md) · [Vision](docs/HEMO_VISION.md) · [Platform](docs/PLATFORM_ARCHITECTURE.md) · [Blood capabilities](docs/BLOOD.md) · [Observability](docs/OBSERVABILITY.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

## License

[MIT](LICENSE)
