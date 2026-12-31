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
- `hemo new`, `generate controller`, `server`, `routes` and `test`.
