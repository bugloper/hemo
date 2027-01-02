# Changelog

## Unreleased (0.1.0)

hemo is experimental and needs Blood v0.0.28. What has and hasn't been tried is in the [status table](ROADMAP.md#capability-status).

- **Apps:** `hemo new`, and generators for controllers, models, scaffolds, migrations and accounts. `hemo update` gives an app a newer hemo.
- **Requests:** a worker pool that refuses work when full and finishes open requests before stopping, security headers, request IDs, and refusal of changes sent from other sites.
- **Pages:** `hemo generate scaffold --html`, with a layout, forms that show their errors, messages after a redirect, and files served from `public/`.
- **Secrets:** `hemo secrets history`, `undo`, `get`, `revoke`, and `rotate` for the database password, without stopping the app.
- Deploys no longer stop with "less than 500 MB of disk space" on servers whose `df` is the one from uutils, such as Ubuntu 26.10. hemo is still tested on 24.04 only.
- **Connections:** `sslrootcert` in `DATABASE_URL` names the authority that signed the database's certificate. `hemo new --git` gets hemo from GitHub instead of copying it into the app.
- **Comfort:** `hemo dev` restarts the app after each change; `post:references` connects models in both directions; emails can have HTML and attachments, and `hemo generate mail` writes one; `hemo.Current.language` picks the reader's language.
- **Live pages:** `hemo.changed` makes every open page that shows something fetch it again, through `hemo.live` and `/hemo/live.js`.
- **Your API for others:** `hemo openapi` describes it as OpenAPI 3.1, routes can have limits for each address, and `HEMO_CORS_ORIGINS` lets pages on other sites use it with API tokens.
- **Data:** typed queries, pages, preloads, validation, optimistic locking, transactions and reversible migrations, on Postgres.
- **Accounts:** sign up, login, password reset, email verification, API tokens, roles and a limit on password attempts.
- **Background work:** jobs and schedules in Postgres, and email over SMTP.
- **Files and cache:** uploads to a folder or to S3, and an in-memory cache.
- **Watching your app:** `/hemo` shows routes, slow requests and queries. Errors, crashes and JavaScript errors become issues, with alert emails. `/metrics`, and export to Grafana and Sentry if you want them. `hemo profile` shows which functions take the time.
- **Your own server:** `hemo setup`, `deploy`, `releases`, `rollback`, `logs`, `secrets` and `backup`, with `backup restore`, for Ubuntu 24.04, alone or beside other sites. `hemo audit` checks its security, and a hardened profile makes it stricter.
- **One build for staging and production:** `hemo deploy production --release ID` sends the file that staging runs, and checks that it is the same.
- **Health:** `hemo health` checks the app, database, disk, memory, certificate, last backup and site, one line each. Mistakes in `infra/ENV.toml` are all reported at once.
- **New servers:** `hemo infra` creates one on DigitalOcean. It hasn't been tried with a real account.
- **Tests:** an in-memory client, and a Postgres schema of its own for each test.
- **Disk use:** `/hemo` keeps at most the newest 200,000 requests, and on a server of its own the app's log is kept once, in the system journal, which limits its size.

### If your app is older than this release

1. Build the new `hemo` command, commit your app, and run `hemo update` in it. Then `blood pkg lock`, `hemo db migrate` and `hemo test`.
2. If the compiler complains, these changed:
   - `main.blood` provides `hemo.Storage.Of(settings)` if the app uses files.
   - `package.blood` needs `tls.awslc`, and the two grants in `workspace.blood` must go. Compare with a new app.
   - `hemo.Identity.Session(hemo.session_token(...))` is now `hemo.Identity.Of(hemo.credentials(...))`.
   - An app that already ran the migration with `hemo.SESSION_TABLES` must add the tables `hemo_tokens` and `hemo_links` in a new one.
3. In `.env`, `OTEL_SERVICE_NAME` may have the app's name in the variable's own name. Correct it.
4. For each server, run `hemo setup` again **before** the next deploy. Otherwise `hemo releases` and `hemo backup restore` don't work, releases have no name on issues, crashes have no details, and the app keeps more memory than it needs. An app with files in `public/` can't be deployed at all until then.
