# Operations

How to install, upgrade, watch and recover hemo and what it runs. Step-by-step instructions for today's commands are in the [README](../README.md). **Sections marked "planned" aren't built.**

## Installing hemo

Today: clone the repository and build the command. It needs Blood v0.0.28; the first deploy downloads Ansible and Zig, about 520 MB, with pinned versions. Nothing runs in the background, and there is no account.

Planned: signed builds to download, so that using hemo for another language doesn't need Blood.

## Upgrading

| What | Today |
|---|---|
| The command | Build a newer version |
| An app | `hemo update`, then its tests |
| A server | `hemo setup ENV --check`, then `hemo setup ENV` |
| Ubuntu and Caddy | Security updates are automatic |
| Postgres on its own server | Minor versions are automatic. **A new major version is a manual job** |
| Containers on a shared server | Only when hemo's pinned version changes |

**Going back:** rebuild the older hemo and run setup again. That undoes settings, not data. Planned: CI runs each release's setup over a server made by the previous release.

## Watching

| Signal | Today | Planned |
|---|---|---|
| Errors and crashes | `/hemo`, and an email | |
| The app is down | **Nothing tells you** if the whole server is gone. Watch `/up` from elsewhere | The platform server checks each app |
| Disk filling up, memory | `hemo health`, when you run it | P6 as an alert |
| Certificate about to expire | `hemo health`, when you run it | P6 as an alert |
| Backup failed or too old | `hemo health` and the audit, when you run them | P6 as an alert |

Alerts must not come only from the machine they're about.

## Backups

| | One server | Shared server |
|---|---|---|
| What | Database every night; uploaded files when there's a destination | Database every night |
| Where | On the server, and a second place if `backup.destination` is set | On the server only |
| Proved to restore | `hemo backup check`; weekly in the hardened profile | The same command |
| You could lose | Up to a day; **everything if the server dies and there is no second place** | The same |

Not backed up: secrets, `infra/.state` and its passphrase, `RESTIC_PASSWORD`. Keep copies yourself.

## Recovering

| What happened | Today |
|---|---|
| A bad release | `hemo rollback ENV` |
| A wrong secret | Set it again; the old value is gone |
| Data deleted by mistake | `hemo backup restore`. What was written since the backup is saved as another one |
| The server is gone | New server, `hemo setup`, `hemo backup restore`, set the secrets, deploy: [steps](../README.md#restoring). Rehearsed once, with a tiny database, in 3 min 18 s |
| Your laptop is gone | Another SSH key that is already on the server, or the provider's console |

The order of work follows from this table: restoring is the first thing to build.

## Running a platform server (planned)

- Installed by `hemo platform setup`, on its own machine, with the hardened profile.
- It backs itself up like an app server: the secrets manager's snapshots and the registry's files.
- **If it's down:** apps run and restart. Deploying from your own machine over SSH still works with releases you already have.
- **If it's lost:** rebuild it with the recovery kit and the backups. This is tested before the platform server is offered to anyone.
- **Without internet access:** tools and packages would come from a local mirror. Not designed yet.

## Before calling something highly available

Write down each thing that can fail, kill it under load, and record what was lost and for how long. Until then the word isn't used.
