# Commands

Status: **"now" exists; P2 to P7 are planned, accepted on 2027-01-01 and not built,** named after the [roadmap's](../ROADMAP.md) steps.

## Conventions

- `hemo THING ACTION ENV`, such as `hemo backup run production`. The environment is always written out; there is no "current" one to get wrong.
- **Exit codes:** 0 worked, 1 failed or needs attention, 2 wrong usage. `infra plan` also uses 2 for "something would change".
- Anything that changes a server shows what will change and asks. Anything that **destroys** asks you to type the environment's name.
- In a pipeline, a command that would ask is refused unless it's given the id of the plan or release that was approved. There is no general "yes to all".
- `--json` for reading commands (P7, when the dashboard needs it), with the same fields as the text.
- Secrets are typed or piped in, never arguments.

## App

| Command | | |
|---|---|---|
| `new`, `update`, `generate ...`, `db ...`, `server`, `routes`, `openapi`, `test`, `profile`, `observe` | now | |
| `dev` | now | The server, started again after every change that compiles |
| `build arm64\|x64` | now | Makes a release and prints its digest. Changes nothing else |
| `ci` | P4 | Everything a pipeline checks: tests, formatting, secrets, vulnerabilities |

## Releases

| Command | | |
|---|---|---|
| `deploy ENV` | now | Builds and deploys the last commit |
| `deploy ENV --release ID` | now | Deploys one that exists, such as what staging runs |
| `rollback`, `restart`, `status`, `logs` | now | |
| `releases ENV` | now | What was deployed, when, by whom, from which commit |
| `push` | P3 | Stores a release in the registry. `deploy` does it for you |
| `registry list`, `clean`, `keys` | P3 | |

## Servers

| Command | | |
|---|---|---|
| `setup ENV`, `setup ENV --check` | now | The second shows differences without changing them |
| `infra plan`, `apply`, `destroy` | now | `plan` also shows drift |
| `infra status` | P5 | What exists, with estimated cost (P6) |
| `audit ENV` | now | |
| `platform setup`, `status`, `upgrade` | P3 | The platform server |

## Secrets

| Command | | |
|---|---|---|
| `secrets set`, `secrets list` | now | |
| `secrets get ENV NAME` | now | On a terminal only, after asking, and recorded |
| `secrets history`, `secrets undo` | now | Versions by number and date, never values |
| `secrets rotate ENV DATABASE_URL` | now | The database password, without downtime |
| `secrets revoke ENV NAME` | now | Removes it, also from earlier versions. `history` shows what `audit` was planned for |
| `secrets edit ENV` | P2 | The encrypted file in Git, through SOPS |

## Backups and recovery

| Command | | |
|---|---|---|
| `backup run`, `backup check` | now | `check` restores into a temporary database |
| `backup list ENV` | now | With the date each was last proved to restore |
| `backup restore ENV [BACKUP]` | now | Asks for the environment's name, and saves the database it replaces |
| `recovery kit` | P2 | What you need offline to start again |
| `recovery test ENV` | P5 | Rebuilds on a fresh server and reports how long it took |

## Watching

| Command | | |
|---|---|---|
| `health ENV` | now | App, database, disk, memory, certificate, last backup and site: one line each |
| `issues ENV` | P6 | The same list as `/hemo` |
| `alerts ENV` | P6 | |
| `metrics`, `traces` | not planned | Charts belong in `/hemo` and Grafana; a terminal version would be worse at the same job |

## Where the brief's names differ

Existing names stay:

| Brief | hemo |
|---|---|
| `backup create`, `backup verify` | `backup run`, `backup check` |
| `infra drift` | `infra plan`, exit code 2 |
| `infra init`, `infra outputs` | Not needed: `apply` does both |
| `logs --follow` | `logs -f` |
| `secrets sync` | Not needed: a secret has one home per environment |
| `hemo setup` for configuring a project | `hemo generate server`; `setup` prepares a server |
