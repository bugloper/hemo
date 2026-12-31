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
- `hemo new`, `generate controller`, `server`, `routes` and `test`.
