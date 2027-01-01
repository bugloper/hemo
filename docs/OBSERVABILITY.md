# Observability: design

Status: **built** (O1 to O5, except where noted). No account or extra server is needed.

**[D]** marks what documentation says. Everything else is design until a test proves it.

## What you get

| Like | In hemo | Where it runs |
|---|---|---|
| NestJS Observe | A dashboard at `/hemo`: routes by traffic, latency and failures, then one request with its queries and logs in order | Inside the app |
| Sentry | Failures and logged errors grouped by cause, with count, release and latest requests; resolve, ignore, reopen; email when one is new or back. signed-in users reached; errors in the browser. *Missing: stack traces on the server* | Inside the app |
| Grafana | Prometheus metrics at `/metrics`, ready-made dashboards and alert rules, and OTLP export | Your Grafana, or one that `hemo observe` starts locally |
| Profiling | `hemo profile` for processor time (not memory); time per request split into database, waiting and your code | Your machine; the split also in production |

NestJS Observe is a hosted service that needs an API key **[D]**. hemo's dashboard stays in your app and your database.

## How it works

```text
request -> hemo records route, status, time, queries, error
              |
              v
        bounded queue in memory  --full--> drop, and count what was dropped
              |
              +--> /metrics
              +--> Postgres, tables hemo_*, in batches    --> /hemo dashboard
              +--> OTLP to a collector on this machine        --> Grafana, Sentry, others
```

- **One recording point.** Requests pass through `hemo.Edge` and queries through `hemo.Database`, so apps need no instrumentation. Custom spans use Blood's `std.Log.span`.
- **It must never slow or break a request.** Recording doesn't wait. If storage is slow or down, data is dropped and the dashboard says how much.
- **Errors and slow requests are always kept;** the rest is sampled. Metrics count every request.
- **Limited size.** Old data is deleted by age. Metrics are labelled by route pattern (`/posts/{id}`), never by the actual path, so their number can't grow without limit.
- **Repeated queries are flagged:** the same statement many times in one request is the classic N+1 mistake.

## Privacy and access

Recorded: route, status, timing, SQL text with placeholders, error type and message, request ID, and for a request with an error the signed-in user's number. To find that, the hash of the session or API token waits in memory until the next save. **Never recorded:** query parameters, bodies, cookies, authorisation headers, query strings.

`/hemo` and `/metrics` are open in development only on this machine. In production they are off until `HEMO_OBSERVE_TOKEN` is set. It is a separate password, not an app account, so it works in apps that have no accounts.

## Limits to design around

- **A crash ends the process,** so it can't record itself. Blood's last line names the cause, function, file and line. On a server, `hemo-release APP crashes` runs every minute, finds those lines in the log and puts them in `hemo_crashes`, and the running app files them as issues. hemo can't say which request was running, and the addresses Blood prints below that line aren't translated into names.
- **Telemetry goes to an `https://` address,** or unencrypted to a collector on the same machine. An app deployed beside other sites runs in a container, where the server isn't "the same machine", so it needs `https://`.
- **Sentry** accepts traces and logs over OTLP but not metrics, and calls its traces endpoint "in development" **[D]**. hemo sends failures in Sentry's own event format. This has not been tried with Sentry itself.
- **Grafana's all-in-one image** (`grafana/otel-lgtm`) is for development and testing, not production **[D]**. `hemo observe` uses it only locally.
- **Continuous production profiling** has no Blood support that I found. `blood profile` works on a developer's machine **[D]**. `hemo profile` runs on your machine too. Profiling in production is not built.

hemo writes the export formats itself, from the requests it already recorded; see [decisions](../DESIGN_DECISIONS.md) 53 to 56.

## Order

| Step | Scope | Exit test |
|---|---|---|
| **O1. Record** | Route and query timings, `/metrics`, bounded queue | **Passed.** Cost is in the [roadmap](../ROADMAP.md#observability-results); stopping storage affects no request |
| **O2. Errors** | Grouping, resolve and reopen, crash capture | **Passed.** The same bug from two routes is one issue; a crash appears after restart |
| **O3. Dashboard** | `/hemo`: overview, route, request, errors | **Passed.** A planted slow query and N+1 were found using only the dashboard |
| **O4. Export** | OTLP, `hemo observe`, Grafana dashboards and alerts, Sentry | **Passed for Grafana,** in CI: one request is found by its ID. Sentry: only against a stand-in |
| **O5. Profile** | `hemo profile`, flame graphs. *Missing: a production profiling trial* | **Passed** on macOS and Linux: a planted hot function is named |

## Sources

- [NestJS Observe](https://docs.nestjs.com/observability/overview)
- [Sentry over OTLP](https://docs.sentry.io/concepts/otlp/) and its [traces endpoint](https://docs.sentry.io/concepts/otlp/direct/traces)
- [grafana/otel-lgtm](https://grafana.com/docs/opentelemetry/docker-lgtm/) and [its announcement](https://grafana.com/blog/an-opentelemetry-backend-in-a-docker-image-introducing-grafana-otel-lgtm/)
- Blood: `pkg/metrics`, `pkg/otel`, `pkg/otel/http` and `docs/guide/perf.md` at v0.0.28
