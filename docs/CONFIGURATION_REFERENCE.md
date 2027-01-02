# Configuration

Status: **"today" is built; the rest is planned, accepted on 2027-01-01.**

## Files

| File | Holds | In Git | Now |
|---|---|---|---|
| `.env` | Development settings and secrets | No | Today |
| `infra/ENV.toml` | One environment: servers, domain, backups, security | Yes | Today |
| `hemo.toml` | What is the same in every environment: how the app is built, run and checked | Yes | P5, with containers for other languages |
| `infra/ENV.secrets.toml` | Encrypted values, by SOPS | Yes | P2 |
| `infra/platform.toml` | The platform server, if you have one | Yes | P3 |

**There is no single file for everything, and no inheritance.** Each environment's file is complete, so what you read is what you get. A small app needs only `.env` and one `infra/ENV.toml`; `hemo.toml` is optional for a Blood app, because the defaults fit.

## Rules

- TOML, so that a value can't change type by accident.
- Unknown, misspelled and repeated fields are refused by name.
- Fields that hold credentials don't exist. A secret is mentioned by name only.
- All problems are reported together, each with what to do. Only text that isn't TOML at all stops at the first.
- A new file starts with `schema = 1`. When the format changes, hemo says so and shows the edit; it doesn't rewrite your file.
- A field is added when a command uses it, not before.

## `infra/ENV.toml` today

| Field | Default | Meaning |
|---|---|---|
| `app` | required | The app's name |
| `server.host`, `server.ssh_port` | -, 22 | The server. Filled in by `hemo infra apply` |
| `web.domain` | required | Where the app is reached |
| `backup.destination`, `backup.keep_days` | on the server only, 14 | Where restic copies backups |
| `security.profile` | `standard` | Or `hardened`, which needs the next three |
| `security.ssh_from`, `security.host_key`, `security.outbound` | empty | Networks that may use SSH; the server's fingerprint; networks the app may reach |
| `audit.accept` | empty | Checks that may fail |
| `cloud.provider`, `region`, `size`, `ssh_from`, `ssh_key`, `dns_zone` | empty | Only if hemo creates the server |
| `shared.user`, `caddy`, `network`, `sites` | empty | Only beside other sites |

## Planned additions

```toml
# hemo.toml
schema = 1

[app]
name = "shop"
language = "blood"              # or "image", with build.dockerfile

[run]
web = "server"                  # commands of the app
worker = "jobs"                 # leave out to run jobs inside the web process

[checks]                        # what `hemo ci` runs, besides the tests
secrets = true
vulnerabilities = "critical"    # refuse a release from this level up
```

```toml
# infra/production.toml, new parts only
schema = 1

[database]
mode = "same_server"            # or "external", with its address in the secret DATABASE_URL

[release]
require_signature = true
approve = ["ana", "karma"]      # who may approve a deploy from a pipeline

[run]
web = 1                         # processes
worker = 1

[alerts]
email = "ops@example.com"
disk_percent = 85

[registry]
url = "registry.example.com/shop"

[recovery]                      # your targets; `hemo audit` says whether they are met
lose_at_most = "24h"
back_within = "4h"
```

`[recovery]` is checked against facts: the age of the last backup that was actually restored, and how long that took. hemo never reports a target as met from configuration alone.
