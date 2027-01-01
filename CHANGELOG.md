# Changelog

## Unreleased (0.1.0)

- Server with a worker pool, overload shedding and graceful shutdown.
- `hemo.App`, `hemo.Current` and `hemo.Error`.
- Settings from the environment and `.env`.
- Request IDs, security headers, request logs, `/up` and `/ready`.
- `hemo.Testing`, an in-memory test client.
- Postgres: `hemo.Database`, records, typed queries, pages, preloads and optimistic locking.
- Reversible migrations and `hemo db`.
- `hemo.Validate` and `hemo.check`, with 422 responses that list each problem.
- `hemo generate model`, `migration` and `scaffold`.
- `hemo.TestDatabase`, a separate schema for each test.
- `/ready` waits until the database has answered once.
- Accounts: `hemo generate auth`, `hemo.Secrets`, sessions, `hemo.require_user`, `hemo.authorize` and a limit on password attempts.
- State-changing requests from other sites are refused with 403.
- `hemo.Error.TooMany` (429).
- Deployment to an Ubuntu 24.04 server: `hemo setup`, `deploy`, `rollback`, `restart`, `status`, `logs`, `secrets` and `backup`.
- `[shared]` in `infra/ENV.toml` adds an app to a server that already serves other sites from Docker behind Caddy.
- Built-in observability: `/hemo` dashboard, issues, `/metrics` and `HEMO_OBSERVE_TOKEN`. Run `hemo db migrate` to create its tables.
- Background jobs in Postgres: `hemo.enqueue`, `App.perform`, schedules, retries, and failed jobs in `/hemo`.
- Email over SMTP: `hemo.deliver`, `SMTP_URL`, `MAIL_FROM` and `APP_URL`.
- Accounts: email verification, password reset, API tokens and roles.
- File uploads: `hemo.read_upload_form`, `save_file`, `send_file`, and storage in a folder or in S3 (`HEMO_STORAGE`).
- `hemo.cached` and `hemo.Cache`.
- **Changed:** `main.blood` must provide `hemo.Storage.Of(settings)` if the app uses files, and `hemo db migrate` creates `hemo_files`.
- Export to Grafana (`OTEL_EXPORTER_OTLP_ENDPOINT`) and Sentry (`SENTRY_DSN`), and `hemo observe`, which starts Grafana locally with a dashboard and alert rules.
- **Fixed:** the Grafana dashboard's Log panel failed until an app was chosen, and successful requests had no log line, so searching for their ID found nothing.
- `hemo profile PATH` shows which functions use the processor.
- Issues show the releases they were first and last seen in. **Run `hemo setup` again before the next deploy to your own server,** or releases stay unnamed.
- **Fixed:** `smtp://` without TLS was allowed to a host such as `127.0.0.1.example.com`, which is not this machine.
- TLS now runs on AWS-LC instead of Blood's own code. Apps need `tls.awslc` in their `package.blood`, and the two grants in `workspace.blood` must go.
- **Changed:** `hemo.Identity.Session(hemo.session_token(...))` is now `hemo.Identity.Of(hemo.credentials(...))`. `hemo.SESSION_TABLES` gained two tables, so an app that already ran that migration must add `hemo_tokens` and `hemo_links` in a new one.
- `hemo audit ENV` checks a server's security without changing it, and `--markdown` writes a report.
- `hemo new`, `generate controller`, `server`, `routes` and `test`.
- `hemo.transaction`, and an example app in `examples/tracker`.
- **Fixed:** in a new app's `.env.example`, `OTEL_SERVICE_NAME` had the app's name in it, so Grafana didn't get the name. In an app you already have, correct that line in `.env`.
- `hemo infra plan`, `apply` and `destroy` create a server on DigitalOcean with OpenTofu, and `hemo generate server ENV --cloud digitalocean DOMAIN`. Not yet tried with a real account.
- **Fixed:** a scheduled job could run twice when the app's clock was slightly behind the database's.
