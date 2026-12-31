# Observability: design

Status: **required, not built.** Error tracking, metrics, traces, dashboards and profiling ship with hemo and are on from the first run. No account or extra server is needed.

**[D]** marks what documentation says. Everything else is design until a test proves it.

## What you get

| Like | In hemo | Where it runs |
|---|---|---|
| NestJS Observe | A dashboard at `/hemo`: routes by traffic, latency and failures, then one request with its queries and logs in order | Inside the app |
| Sentry | Errors grouped by cause, with first and last seen, count, release, route and request ID; mark as resolved; reopened if it returns | Inside the app |
| Grafana | Prometheus metrics at `/metrics`, ready-made dashboards and alert rules, and OTLP export | Your Grafana, or one that `hemo observe` starts locally |
| Profiling | `hemo profile` for CPU and memory; time per request split into database, waiting and your code | Your machine; the split also in production |

NestJS Observe is a hosted service that needs an API key **[D]**. hemo's dashboard stays in your app and your database.

## How it works

```text
request -> hemo records route, status, time, queries, error
              |
              v
        bounded queue in memory  --full--> drop, and count what was dropped
              |
              +--> /metrics
              +--> Postgres, schema hemo_observe, in batches  --> /hemo dashboard
              +--> OTLP to a collector on this machine        --> Grafana, Sentry, others
```

- **One recording point.** Requests pass through `hemo.Edge` and queries through `hemo.Database`, so apps need no instrumentation. Custom spans use Blood's `std.Log.span`.
- **It must never slow or break a request.** Recording doesn't wait. If storage is slow or down, data is dropped and the dashboard says how much.
- **Errors and slow requests are always kept;** the rest is sampled. Metrics count every request.
- **Limited size.** Old data is deleted by age. Metrics are labelled by route pattern (`/posts/{id}`), never by the actual path, so their number can't grow without limit.
- **Repeated queries are flagged:** the same statement many times in one request is the classic N+1 mistake.

## Privacy and access

Recorded: route, status, timing, SQL text with placeholders, error type and message, request ID. **Never recorded:** query parameters, bodies, cookies, authorisation headers, query strings.

`/hemo` and `/metrics` are open in development only on this machine. In production they are off until you set who may see them, which needs Phase 3's login.

## Limits to design around

- **A crash ends the process,** so it can't record itself. The supervisor keeps the last output, and the next start files it as an error. How much detail Blood's crash output gives must be tested.
- **Blood's TLS is unaudited,** so telemetry goes unencrypted to a collector on the same machine, and the collector sends it on over its own TLS.
- **Sentry** accepts traces and logs over OTLP but not metrics, and calls its traces endpoint "in development" **[D]**. Grouped Sentry *issues* may need its own protocol; to be tested.
- **Grafana's all-in-one image** (`grafana/otel-lgtm`) is for development and testing, not production **[D]**. `hemo observe` uses it only locally.
- **Continuous production profiling** has no Blood support that I found. `blood profile` works on a developer's machine **[D]**. Linux `perf` or Grafana Pyroscope may cover production; to be tested.

Blood already has the parts: `metrics` (Prometheus format), `otel`, and `otel.http` (OTLP export with a bounded queue) **[D]**.

## Order

| Step | Scope | Exit test |
|---|---|---|
| **O1. Record** | Route and query timings, `/metrics`, bounded queue | Cost under load is measured and published; stopping storage affects no request |
| **O2. Errors** | Grouping, releases, resolve and reopen, crash capture | The same bug from two routes is one issue; a crash appears after restart |
| **O3. Dashboard** | `/hemo`: overview, route, request, errors | Find a planted slow query and N+1 using only the dashboard |
| **O4. Export** | OTLP, `hemo observe`, Grafana dashboards and alerts, Sentry | One request is found by its ID in Grafana and in Sentry |
| **O5. Profile** | `hemo profile`, flame graphs, a production profiling trial | A planted hot function is named |

## Sources

- [NestJS Observe](https://docs.nestjs.com/observability/overview)
- [Sentry over OTLP](https://docs.sentry.io/concepts/otlp/) and its [traces endpoint](https://docs.sentry.io/concepts/otlp/direct/traces)
- [grafana/otel-lgtm](https://grafana.com/docs/opentelemetry/docker-lgtm/) and [its announcement](https://grafana.com/blog/an-opentelemetry-backend-in-a-docker-image-introducing-grafana-otel-lgtm/)
- Blood: `pkg/metrics`, `pkg/otel`, `pkg/otel/http` and `docs/guide/perf.md` at v0.0.28
