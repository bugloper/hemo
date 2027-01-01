# hemo: vision

**Write, test, build, secure, store, provision, deploy, watch, scale, back up, recover, maintain: one tool, from an empty folder to an app that has run for years.**

hemo starts as a web framework for [Blood](BLOOD.md). It grows into the platform around the app: the servers, secrets, releases, pipelines, monitoring and backups that a team would otherwise assemble from a dozen products.

## What hemo owns, and what it doesn't

hemo owns the **experience**: commands, configuration, defaults, checks, the order things happen in, and what happens when a step fails.

It doesn't own the **engines**. OpenTofu creates servers, Ansible configures them, Caddy serves HTTPS, Postgres stores data, restic makes backups. For each new need, in this order:

1. Use a maintained open-source project that meets it.
2. Put it behind a hemo command, so that it can be replaced.
3. Add the configuration, policy and lifecycle that it lacks.
4. Write our own only when nothing fits, and write down why.

Three things are hemo's own so far: the web framework, the release process, and built-in error tracking. The last one exists because the alternatives need their own servers.

## Principles

- **One server must be enough.** Everything a small app needs runs on one modest machine. Bigger set-ups are added, never assumed.
- **The app doesn't depend on the platform to stay up.** If the registry, secrets manager, pipeline or dashboard is down, running apps keep running and can restart.
- **Nothing is called done until it has been tested**, and nothing is called safe, highly available or compliant because a check passed. The [roadmap](../ROADMAP.md) says what was tried, where, and what wasn't.
- **Every destructive step is shown first and confirmed by hand.**
- **A secret has one home.** It is never in Git in readable form, in an image, in a log or on a command line.
- **What can't be restored isn't a backup.**

## Who it's for, in order

1. One developer with one server.
2. A small team with staging and production.
3. An organisation with several teams and apps.

Each step must work without the next one. Features for the third group don't get to complicate the first.

## What hemo is not

- **Not ready for production.** Blood says so about itself, and hemo builds on it.
- **Not a hosted service.** It runs on your machines.
- **Not Kubernetes**, and not a layer over it.
- **Not a replacement for your Git host.**

## Languages

Blood is the first and only language today. Any other language fits through the [runtime contract](PLATFORM_ARCHITECTURE.md#runtime-contract): a container image that listens on a port, answers a health check and stops when asked.

**Emery:** the brief for this document mentions an existing Emery adapter. This repository has none, Blood's toolchain doesn't mention Emery, and a web search found no such language. Nothing is designed for it until we know what it is.
