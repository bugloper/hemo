# Subsystems

What each part owns, what it may not do, and how far it is. **Done** means built and tested, **part** means some of it, **no** means not started. Details of what was tried are in the [roadmap](../ROADMAP.md).

| Subsystem | Owns | Uses | Must not | Now | Phase |
|---|---|---|---|---|---|
| **Framework** | Requests, data, accounts, jobs, mail, files | Blood's packages | Run programs or use SSH | Part | F |
| **Configuration** | Reading and checking `infra/ENV.toml` | - | Accept a secret's value | Done for today's fields | P1 |
| **Provision** | Servers, networks, DNS, buckets | OpenTofu | Configure the inside of a server | DigitalOcean, without a real account | P5 |
| **Configure** | Packages, users, firewall, services | Ansible | Decide what a release is | Done for one server | - |
| **Release** | Build, store, verify, switch, roll back | Zig, Syft, Grype, Cosign | Deploy what it can't verify | Part: no signing, scanning or digest | P1, P3 |
| **Secrets** | Values, versions, who may read them | SOPS with age; OpenBao | Print, log or export a value | Part: set and list | P2 |
| **Registry** | Release artifacts and images | zot or Harbor | Be needed by a running app | No | P3 |
| **Pipeline** | When a release is made and who approves it | Your Git host's CI; Woodpecker | Give untrusted code a secret | No | P4 |
| **Data services** | Postgres, later a cache and object storage | Postgres, Valkey, S3 | Listen publicly | Postgres on the app's server | P5 |
| **Audit** | Facts, rules, reports | - | Change a server, or call it secure | Done: about 40 checks | P6 |
| **Observability** | Requests, issues, alerts, metrics | Built in; Grafana, Loki, Tempo, Prometheus | Slow a request down | Done in the app; no server metrics | P6 |
| **Backup and recovery** | Copies, and proof that they restore | restic, later pgBackRest | Call an untested copy a backup | Part: copies and restore test; **no restore command** | P1, P5 |
| **Cost** | Estimates before creating, and what exists | Provider price lists | Present an estimate as a bill | No | P6 |
| **Identity** | People, teams, roles, machines | SSH keys now; OpenBao and OIDC later | Share access between projects | SSH keys only | P2, P7 |
| **Dashboard** | Showing and starting what the CLI can do | The same modules as the CLI | Have logic of its own, or show a secret | No; `/hemo` shows one app | P7 |

## Gaps, most serious first

1. **No way to restore a backup with a command.** hemo proves that backups restore, but after a disaster you'd do it by hand.
2. **Secrets have no history.** A wrong `secrets set` overwrites the old value for good.
3. **A release isn't verified on the server** beyond arriving over SSH, and nobody is told about known holes in its packages.
4. **Staging and production are built separately,** so what you tested isn't exactly what you ship.
5. **Nothing watches the server itself:** a full disk or an expiring certificate raises no alert.
6. **One person, one key.** Access is whoever has an SSH key for the `hemo` user, who can do everything.
7. **The framework can't render pages conveniently:** no layouts, static files, form helpers, or live updates.

## Boundaries inside the code

The CLI is one Blood package today. Split it when a part needs different permissions, not before. The dashboard will need such a split: it must not inherit the right to run programs.
