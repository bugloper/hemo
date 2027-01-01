# Platform architecture

Status: **planned, accepted on 2027-01-01, and not built,** except where "today" is stated. The web framework's own design is in [ARCHITECTURE.md](../ARCHITECTURE.md). This document replaces the earlier `docs/INFRASTRUCTURE.md`.

## Today

```text
your machine                                   one Ubuntu server per app, or one shared with other sites
+--------------------------------+             +-----------------------------------------------+
| hemo (CLI)                     |   SSH       | Caddy -> app (systemd or container, 2 slots)  |
|  infra/ENV.toml -> checks      | ----------> |          Postgres, loopback only              |
|  OpenTofu -> creates a server  |             |          hemo-release, backup timers          |
|  Ansible  -> configures it     |             | /hemo dashboard, issues, /metrics (in the app)|
|  Zig      -> builds for Linux  |             +-----------------------------------------------+
+--------------------------------+                       | restic
                                                         v
                                               backup folder, or S3
```

There is no hemo server, agent or account. A release is one native binary, built and tested on your machine and copied over SSH.

## Planned

The same, plus one **optional** machine: the platform server.

```text
 Git host --webhook--> +--------------- platform server ---------------+
                       | pipeline     registry      secrets    monitoring|
 hemo CLI ------------>| (Woodpecker) (zot or       (OpenBao)  (Grafana, |
                       |               Harbor)                 Loki, ...)|
                       +-------------------------------------------------+
                            |  signed release, by digest     | secrets, written as files
                            v                                v
                       +------------- app servers (as today) ------------+
                       | keep their last releases and secrets on disk, so |
                       | they run, restart and roll back on their own      |
                       +--------------------------------------------------+
```

**Why a separate server.** The registry, pipeline and secrets manager can change what runs in production. On the app's own server, a break-in through the app would reach all three, and they would compete with the app for memory. **Without a platform server hemo still works**: releases go over SSH and secrets live in root-only files, as today.

**Modular, not distributed.** hemo's own code stays one command-line program with separate modules. The only new long-running programs are the tools above, each installed by the same Ansible path as Caddy and Postgres today.

## The four stages

They share only the checked configuration and a list of hosts.

| Stage | Does | Never |
|---|---|---|
| **Provision** | Runs OpenTofu with a provider folder; gives back hosts | Touches the inside of a server |
| **Configure** | Runs Ansible roles for what the configuration asks | Creates cloud resources |
| **Release** | Build, check, sign, store, verify, migrate, start, check, switch | Knows which provider made the server |
| **Audit** | Reads facts from the server and judges them | Asks Ansible what it did, or changes anything |

## Releases

**A release becomes an OCI artifact, identified by its digest.** OCI is the format container registries store; it can hold any file. One format then covers both ways of running an app:

| App | The artifact holds | Runs as |
|---|---|---|
| Blood | The native binary | systemd service (default), or a container beside other sites |
| Any other language | A container image | Container |

Beside it, tied to the same digest: the list of what's inside (SBOM), the scan result, the commit and build details, and the signature.

| Step | If it fails |
|---|---|
| Check configuration, tools, clean Git tree | Stop; nothing changed |
| Test, build, list contents, scan | Stop; nothing changed |
| Sign and store, by digest | Stop; nothing changed |
| **On the server:** fetch, verify the signature and digest | Stop; the old release keeps serving |
| Migrate the database | Stop; the old release keeps serving |
| Start in the idle slot, wait for `/ready` | Stop the new one; the old keeps serving |
| Switch Caddy, drain the old release, record it | Warn |

Steps in between exist today without signing, scanning or a registry. Staging and production can already get the **same** file, with `hemo deploy ENV --release ID`: promotion doesn't rebuild.

Rollback starts a kept release. It never reverses migrations, because that can destroy data written since.

No requests were lost in tests of today's deploy. That holds only if the old release can run on the new schema; hemo can't check that.

## Runtime contract

What hemo needs from an app, in any language:

- Listens on `HOST` and `PORT`.
- Answers `/ready` with 200 only when it can serve.
- Finishes open requests on SIGTERM, within 30 seconds.
- Reads settings from the environment and logs to standard output.
- Names its commands: `web`, optional `worker`, optional `migrate`.

## Providers

A provider is a folder with an OpenTofu module, not code in hemo. It takes the same inputs and returns the same outputs as every other, so anyone can add one.

A provider is called supported only after a test on a real account. **None has passed yet, DigitalOcean included.** Each new one needs a paid account and someone who pays for repeated tests.

## Databases

| Mode | Today | Trade-off |
|---|---|---|
| Postgres on the app's server | Works | Cheapest. Losing the server loses everything since the last backup |
| Managed by the cloud provider | Needs TLS to Postgres, not tried | The provider handles failures and point-in-time recovery; costs more |
| Your own, elsewhere | Same | You operate it |

MySQL, MariaDB and SQLite can serve apps in other languages. hemo's own data layer is for Postgres: jobs, sessions, issues and locking all rely on it.

## Cryptography

Blood's TLS runs on AWS-LC, but Blood's bindings to it aren't audited.

| Path | Protected by |
|---|---|
| Browser to server | Caddy |
| Your machine to servers | OpenSSH |
| Cloud providers' APIs | OpenTofu |
| OpenTofu's state | OpenTofu's own encryption |
| App to Postgres on the same server | Not encrypted; loopback only |
| App to mail, S3, Sentry | AWS-LC through Blood's bindings |
| Secrets, registry, pipeline | Their own TLS, behind Caddy |

## Profiles

| | Development | One server | Standard | Several servers |
|---|---|---|---|---|
| Machines | Yours | 1 | App server + platform server | 2 or more app servers, load balancer, managed database |
| A crash | Restart it | Restarts in about a second; open requests are lost | Same | Others keep serving |
| A dead server | - | Down until restored from backup | Same for the app; the platform server's loss stops new deploys, not apps | Fewer servers serve |
| Possible today | Yes | Yes | No | No |

"High availability" isn't a profile name: each part has to earn it in a test that kills it.

## Risks

| Risk | Response |
|---|---|
| **Scope.** This is several products; each could take a team years | Milestones that are useful alone, in order, stopping anywhere |
| **Blood isn't ready for production** | Say so at every deploy. Keep powers such as cloud credentials out of Blood servers; the CLI holds them only while it runs |
| **The platform server is a prize for attackers** | Separate from apps, hardened profile, no inbound access beyond HTTPS and SSH, audited like the others |
| **Running other people's tools** means following their security releases | Pinned versions in one file, with a check for newer ones; upgrades tested in CI |
| **Cloud support without accounts** can only be simulated | It stays labelled untested |
