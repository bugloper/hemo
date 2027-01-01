# Infrastructure and deployment: proposal

Status: **approved on 2026-12-31. Steps I0 and I1 are built, and a first version of I2; the rest is design.** The decisions are listed at the end.

**[T]** means I ran it on Blood v0.0.28 on this Mac. **[D]** means it comes from documentation. Anything unmarked is design.

## Summary

- hemo owns the configuration, the checks, the release process and the audit. **OpenTofu** creates cloud resources, **Ansible** configures servers, **Caddy** handles HTTPS, **systemd** runs the app, and **OpenSSH** carries everything.
- **A provider is a folder, not code:** an OpenTofu module plus a manifest. Adding one changes nothing in hemo.
- **An app deploys as one native binary.** The server needs no compiler, no Blood runtime and no containers.
- **I recommend a different first step from your brief:** deploy to a server you already have, then add DigitalOcean. That proves the riskiest part without cloud accounts or bills.

## What exists today

| Need | Finding |
|---|---|
| Running other programs | Works, including secrets passed on stdin so they never appear in a process list **[T]** |
| Strict configuration | TOML parses, duplicate keys are refused, and unknown fields are refused by name **[T]** |
| Policies as data | A table of pure check functions works **[T]**. Checks that run commands can't be stored, so collecting facts and judging them must be separate steps |
| Hidden prompts, atomic writes, file locks | In the standard library **[D]** |
| SSH | Blood has no SSH package. Use the system's `ssh` |
| Shutdown | hemo finishes open requests on SIGTERM **[T]** |
| Migrations | Safe when several processes start them together **[T]** |
| Release size | A small hemo app is a 1.1 MB binary on macOS **[T]** |
| **Building for Linux on a Mac** | Works with the official Zig release as the C compiler, for arm64 and x64, in about 30 seconds **[T]**. `scripts/install-linux-builder.sh` installs it |
| Running hemo on Linux | Tests pass on Ubuntu 24.04 x64 and arm64 in CI, and a generated app builds and serves there **[T]** |
| Test machine | A local Ubuntu VM with Lima. Caddy runs there and in CI |

### Gaps in hemo to close first

1. Done: a Linux build and a test run on Linux.
2. Done: `/ready` answers 503 until the database has answered once, so a release with a wrong `DATABASE_URL` fails its health check.
3. hemo can't use Redis yet (cache and jobs are Phase 5) and has no metrics ([observability](OBSERVABILITY.md)). Installing Redis before then would give apps a service they can't reach.

### Unaudited cryptography

Blood says its TLS and cryptography are unaudited, so production security must not depend on them.

| Path | Protected by |
|---|---|
| Browser to server | Caddy (Go's TLS) |
| Your machine to server | OpenSSH |
| Cloud APIs | OpenTofu |
| State files | OpenTofu's own state encryption, available since 1.7 **[D]** |
| App to Postgres on the same server | Loopback only. The password exchange goes through Blood's unaudited bindings to AWS-LC, so the listener must not be reachable from outside |
| **App to a managed or remote database** | **Needs TLS.** Use PgBouncer on the app server to make that connection with OpenSSL; the app speaks to it over loopback. hemo sends its statement timeout as a connection option, which PgBouncer may refuse, so this needs a test |

This doesn't make Blood ready for production. Its own documentation says not to use it there, and a crash in one request still stops the process. hemo should repeat that at the first production deploy.

## Architecture

```text
infra/production.toml
      | strict parse, then validation
      v
   typed spec ----> provision:  provider folder -> OpenTofu -> hosts.json
      |                                                          |
      |             (an existing server skips straight here) ----+
      |                                                          v
      +-----------> configure:  Ansible roles over SSH, from the enabled policies
      |                                                          |
      +-----------> release:    build -> upload -> migrate -> start -> check -> switch
      |                                                          |
      +-----------> audit:      read-only facts over SSH -> policy checks -> report
```

The four stages share only the spec and `hosts.json`. `release` never knows which provider made a server. `audit` never asks Ansible what it did; it looks at the server.

### Directory structure

In this repository:

```text
ops/                      # new Blood package, hemo_ops, used only by the CLI
  spec/                   # configuration types, parsing, validation
  tofu/                   # runs tofu, reads plans and outputs
  configure/              # runs ansible-playbook
  release/                # deployment steps and state machine
  policy/                 # facts, policies, reports
  ssh.blood  secrets.blood
providers/                # one folder per provider
  digitalocean/  hetzner/  ...
ansible/                  # roles: base, ssh, firewall, app, caddy, postgres, backup
```

`hemo_ops` is separate so that a web app never carries permission to run programs or use SSH.

In an application:

```text
infra/
  staging.toml  production.toml     # committed
  providers/                        # optional: your own providers
  .state/                           # ignored by git: encrypted state, hosts.json, known_hosts
```

## Configuration

TOML instead of YAML: values can't change type by accident, and hemo already uses Blood's TOML parser through `config`. Each environment has one complete file. There is no inheritance, so what you read is what you get.

```toml
app = "my_app"
environment = "production"
profile = "minimal"            # minimal | standard | high_availability | custom

[target]
provider = "digitalocean"      # or "server" for a machine you already have
region = "sgp1"
size = "small"                 # hemo's name, or the provider's own, such as "s-2vcpu-4gb"
servers = 1
# hosts = ["203.0.113.10"]     # only with provider = "server"

[web]
domain = "example.com"
proxy = "caddy"
max_body = "1MiB"

[database]
mode = "same_server"           # same_server | managed | external

[security]
profile = "standard"           # standard | hardened | custom
ssh_from = ["198.51.100.7/32"]
disable = []                   # policy ids; every one appears in audit reports

[backup]
schedule = "daily"
keep_days = 14
destination = "s3://my-app-backups"

[release]
keep = 5
health_timeout_s = 30
```

Validation runs in this order and reports everything it finds: unknown or badly typed fields; values that contradict each other (`servers = 2` with a `same_server` database); values the provider can't supply (from its manifest); and credentials in the file, which are always refused.

```text
infra/production.toml: 2 problems
  database.mode: "same_server" allows only one server, but target.servers is 2.
      Use "managed", or set servers = 1.
  security.ssh_from: 0.0.0.0/0 exposes SSH to everyone. Give your own address,
      or add "ssh.source" to security.disable to accept the risk.
```

`hemo setup` asks questions and writes this file. `hemo setup --provider digitalocean --profile minimal --environment production` does the same without questions.

## Provider contract

```text
providers/digitalocean/
  provider.toml      # manifest
  main.tf            # resources; pinned provider version
  variables.tf  outputs.tf
  discover/          # data sources only: regions, sizes, and whether the credentials work
  .terraform.lock.hcl
```

```toml
name = "digitalocean"
contract = 1
credentials = ["DIGITALOCEAN_TOKEN"]          # environment variable names only
supports = ["server", "firewall", "network", "managed_postgres", "dns"]
[sizes]
small = "s-1vcpu-2gb"
```

**Inputs**, the same for every provider: `name`, `environment`, `region`, `size`, `servers`, `ssh_public_key`, `ssh_from`, `open_ports`, `managed_postgres`, `cloud_init`.

**Outputs**, also the same:

```text
hosts     [{ name, public_ip, private_ip, arch }]
database  { host, port, name, user, password } or null     (sensitive)
```

hemo passes inputs as generated JSON and reads outputs as JSON, so it never writes HCL. A shared test suite checks every provider: the manifest matches the module, the outputs have the right shape, and no database port is open to the internet in the plan.

"Other providers supported by OpenTofu" therefore means anyone can add a folder. It doesn't mean they all work.

### OpenTofu commands

**Built, smaller than the plan below:**

- **The commands are `plan`, `apply` and `destroy`.** `plan` exits with 2 if anything differs, which also shows drift. There is no `--approve` for CI.
- **A provider has no manifest and no `discover` folder.** Regions and sizes are the provider's own names, and its plugin reads its own credentials.
- **One server, no managed database, no cloud-init.** State stays on your machine.
- **`destroy` warns that backups on the server go too,** but doesn't check that there are others.
- **Any network is accepted in `ssh_from`,** including 0.0.0.0/0, if you write it.

| Command | Behaviour |
|---|---|
| `infra init`, `validate` | Check tool versions, credentials and configuration |
| `infra plan` | Saves the plan and summarises what is created, changed and **destroyed** |
| `infra apply` | Applies only that saved plan, after you type the environment's name. A plan that destroys a database or volume needs a separate confirmation |
| `infra destroy` | Same confirmation, and refuses while a database has no recent backup unless forced |
| `infra drift` | A read-only plan; exit code 2 if anything changed |
| `infra status`, `outputs` | Sensitive values are always hidden |

In CI, `apply` needs `--approve <plan id>`, never a bare `--yes`.

**State** is always encrypted, and hemo refuses to run without the key, because state contains database passwords. It is local by default, with a warning. Shared state uses an S3-compatible bucket with OpenTofu's `use_lockfile`. DigitalOcean documents that setting for Spaces **[D]**, but some S3-compatible services don't honour the conditional writes it relies on, so each one needs a two-writer test before hemo recommends it.

**Versions:** OpenTofu is at 1.13.14, licensed MPL-2.0. hemo would accept a tested range, refuse others, and commit the provider lock file.

## Server configuration

cloud-init does only what must happen before the first login: create the `deploy` user, install its key, and turn off password and root login. Ansible does the rest, for three reasons: its modules are idempotent, `--check --diff` previews a change, and it is widely reviewed. The price is Ansible on the machine that deploys. `scripts/install-ansible.sh` installs a pinned version with its own Python, because Ansible 2.22 needs Python 3.13 and Ubuntu 24.04 has 3.12. It is tested on Ubuntu.

Start with **Ubuntu 24.04 LTS**, x64. It is what Blood tests on. Add other systems only when tests run on them.

On the first connection hemo records the server's SSH host key in `infra/.state/known_hosts` and refuses any later change. That first connection is trusted without proof; the hardened profile asks you for the fingerprint instead.

## Releases

**Built, with these changes to the plan below:**

- **The steps run in one script on the server,** `deploy/hemo-release`, instead of in a Blood state machine on your machine. A lost connection then can't leave a deploy half done.
- **Caddy isn't reloaded.** It reads the address of the serving release from a file for each request. Reloading closed idle connections and lost 3 of 128,493 requests in a test.
- **The two slots are `127.0.0.2` and `127.0.0.3`,** both on port 3000, because Caddy's configuration can't take a port from a file.
- **A release is the binary alone.** Its id is the time and the commit. There is no manifest or `--release` option yet; `hemo rollback ENV RELEASE` picks an older one.
- **The public address is checked but never undoes a release,** because DNS or a first certificate may simply not be ready.
- **A server can be shared with other sites** through `[shared]`. There, slots are containers and an existing Caddy container serves the app; see decisions 41 and 42.
- **The configuration file has only what is used:** no `profile`, `provider` or `security` section yet.


A release is a tarball of the binary, migrations included, with a manifest: git commit, Blood version, target system and checksum. The same tarball goes to staging and then production: `hemo deploy production --release <id>`.

```text
/srv/my_app/releases/<id>/        # root-owned, read-only to the app
/srv/my_app/current  -> releases/<id>
/etc/hemo/my_app.env              # secrets; readable by root only, loaded by systemd
my_app@blue.service   127.0.0.1:3001
my_app@green.service  127.0.0.1:3002
```

| State | Work | If it fails |
|---|---|---|
| Checked | Configuration, tools, clean git tree, server reachable, disk space | Stop; nothing changed |
| Built | Tests, build, package | Stop; nothing changed |
| Uploaded | Copy, verify checksum | Delete the upload |
| Locked | One deploy at a time per environment | Say who holds the lock |
| Migrated | New binary runs `db migrate` | Stop; the old version keeps serving |
| Started | New version starts on the idle port | Stop it; the old version keeps serving |
| Healthy | `/ready` passes repeatedly | Same, and show its last log lines |
| Switched | Caddy reloads to the new port | Reload the old configuration |
| Verified | A request through the public address succeeds | Switch back automatically |
| Finished | Old version drains and stops; old releases removed; history recorded | Warn only |

**Rollback** starts a kept release and switches to it. It never reverses migrations, because that can destroy data written since.

**Zero downtime** holds when Caddy's reload and hemo's draining work as expected (to be measured under load) and when the old version can run on the new schema. hemo can't check the second. Renaming a column takes three deploys: add, move, remove. hemo should say so when a deploy contains migrations.

**systemd** gives each app its own user, restart limits, memory limits and a sandbox (`ProtectSystem=strict`, `NoNewPrivileges`, `PrivateTmp`). systemd's stop timeout must be longer than `HEMO_DRAIN_MS`.

### Where Linux builds happen

| Option | For | Against |
|---|---|---|
| **Cross-compile with Zig** (built) | No Docker; x64 is as fast as arm64 | A 420 MB download; hemo has to translate a few compiler options |
| A Linux container on your machine | The usual tools | Needs Docker or similar; slow for x64 on Apple silicon |
| CI | Clean and native | Needs a pipeline before the first deploy |
| Build on the server | Simple | Puts a compiler on production and competes with the app |

## Secrets

- `hemo secrets set production DATABASE_URL` asks without echoing and sends the value over SSH on stdin. No copy stays on your machine.
- `hemo secrets list` shows names and when they changed, never values.
- Provider credentials come from the environment. hemo names the missing variable and never stores it.
- Everything hemo prints from other tools passes through a filter for known secret values. This is a safety net: the first defence is not passing secrets to those tools.
- Changing a secret takes effect on the next release, or with `hemo deploy restart`.
- Provider secret managers come later, behind the same commands.

## Security policies

**Built as `hemo audit`,** in a simpler form than below: the checks are one function in `cli/audit.blood`, there is one level instead of Standard and Hardened, and `scan` and `report` are part of the same command. The Hardened column is built, except for the AppArmor profile, fewer packages, and an outbound list for the whole server: only the app is limited. The original design:

```blood
pub struct Policy {
    pub id: str,                 // "ssh.no-root-login"
    pub severity: Severity,
    pub since: Profile,          // Standard or Hardened
    pub owner: Owner,            // Hemo, Provider or You
    pub why: str,
    pub fix: str,
    pub check: fn(Facts) -> Verdict,
}

pub enum Verdict { Pass { evidence: str }, Fail { evidence: str }, Unknown { reason: str } }
```

- **Applying and checking are separate.** Ansible applies a policy by its id. The check judges facts read from the server with read-only commands such as `sshd -T` and `ss -ltn`.
- **`Unknown` never counts as a pass.** If a check can't run, the report says so.
- **Outside view:** the audit also connects from your machine, because a firewall that looks right on the server may still be open.
- **Disabled policies stay in the report** as accepted risks.
- Every policy has tests with facts that pass, fail and are missing.

`security scan` checks from outside only. `security audit` adds the server's own facts. `security report` saves the last audit as Markdown or JSON. All of them end with what was not checked. None of them says a server is secure.

| | Standard | Hardened adds |
|---|---|---|
| SSH | Keys only, no root | Allowed addresses required, known fingerprint |
| Network | Only 80, 443 and SSH; databases private | Outbound allow-list |
| System | Automatic security updates, time sync | AppArmor profile for the app, `auditd`, fewer packages |
| App | Own user, sandboxed service, private secrets | Tighter system-call filter |
| Data | Private listener, password login, backups | Encrypted backups, required restore test |

The cloud provider secures its data centres and managed services. hemo configures what is in the file. You remain responsible for your code, account access, domain, and who holds keys.

## Profiles

| | Minimal | Standard | High availability |
|---|---|---|---|
| Servers | 1 | 1 app; managed or same-server Postgres | 2 or more, with a load balancer |
| If the app crashes | systemd restarts it; requests in progress are lost | Same | Other servers continue |
| If a server dies | Down until you rebuild | Down; managed data survives | Continues with less capacity |
| Could lose (RPO) | Everything since the last backup | Same, or the provider's figure if managed | The provider's figure |
| Cost | Lowest | Adds managed database and backup storage | Several times higher |
| Possible | First | After backups and monitoring | Last |

`minimal` with a database on the server still needs backups. A nightly dump means up to a day of lost data; promising less needs continuous archiving, which is a later addition. Backups must go to another provider or account to survive losing the server or the account. A backup counts as verified only after hemo has restored it somewhere and read it.

## Testing

| Level | What | Where |
|---|---|---|
| Unit | Parsing, validation, policy verdicts, release state machine including a failure at every step, plan summaries | `blood test`, no network |
| Contract | Every provider folder: `tofu validate` and a mocked plan | CI |
| Server | Real Ubuntu VM: configure twice (the second run changes nothing), deploy under load, broken release, rollback, audit | Local VM or CI |
| Cloud | Create, deploy, audit, destroy, with a spending limit and a clean-up job | On request only, in a dedicated test account |

A container isn't enough for the server tests: it shares the host's kernel, so firewalls, AppArmor and systemd sandboxing behave differently.

A provider is called *supported* only after its cloud test has passed. Until then the CLI labels it *experimental*.

## Roadmap

| Step | Scope | Exit test |
|---|---|---|
| **I0. Ground work** | Linux build; hemo's tests on Linux; `/ready` checks the database | All tests pass on Ubuntu 24.04 x64 |
| **I1. Deploy to your own server (MVP)** | Config for `provider = "server"`, Ansible roles, Caddy HTTPS, same-server Postgres with a nightly off-server dump, secrets, `deploy`, `rollback`, `status`, `logs` | On a fresh VM: deploy under load loses no request; a broken release never receives traffic; rollback works; a dump restores |
| **I2. OpenTofu and DigitalOcean** | Provider contract, `infra *`, encrypted state, DNS, `hemo setup` | An empty account to a working HTTPS site, then destroyed, with no manual step |
| **I3. Security** | Audit, reports, drift (`setup --check`). The hardened profile, except AppArmor | **Passed:** each deliberately broken setting is found |
| **I4. More providers** | Hetzner, then AWS. Azure, GCP, Vultr, Linode and Proxmox on demand | Cloud test for each |
| **I5. Operations** | Managed databases through PgBouncer, metrics, alerts, restore tests, secret managers | A lost server is rebuilt from backup within the stated time |
| **I6. Several servers** | Load balancer, rolling release | One server is killed under load and the site stays up |

Changes from your order, and why:

- **Your own server comes before OpenTofu.** The release process is the same everywhere and is the hardest part to get right.
- **The standard security profile ships in I1.** Only the audit and the hardened profile wait for I3.
- **Backups move from phase 5 to I1,** because a database without one isn't ready for real data.
- **Seven clouds become three at first.** Each needs a paid account and permanent testing. One that hasn't been tested would break the rule against claiming unsupported features.
- **Redis waits** until hemo can use it.

## Risks

| Risk | Response |
|---|---|
| Blood isn't ready for production | Label everything experimental and say so at deploy |
| Linux builds prove difficult | I0 comes first and stops the work if it fails |
| Scope: this is as large as the framework itself | Each step is useful alone; stop after any of them |
| hemo destroys something valuable | Saved plans, typed confirmation, a separate check for data |
| Python and Ansible are a heavy dependency | Isolate behind `configure/`, so it can be replaced |

## Decisions

1. Start with your own server, then DigitalOcean.
2. Ansible configures servers. A script installs it for people without Python.
3. TOML, with one complete file per environment.
4. Tests run on a local Ubuntu VM with Lima. DigitalOcean needs a test account and a spending limit first.
5. Order: Linux, then login and permissions, then observability, then deployment.
6. The repository is public.

## Sources

Versions and licence were read from the GitHub API on 2026-12-31.

- [OpenTofu releases](https://github.com/opentofu/opentofu/releases) and [state encryption in 1.7](https://www.linuxfoundation.org/press/opentofu-launches-1-7-release-including-long-requested-state-encryption)
- [OpenTofu S3 backend](https://opentofu.org/docs/language/settings/backends/s3/)
- [DigitalOcean Spaces as a state backend](https://docs.digitalocean.com/products/spaces/reference/terraform-backend/)
- [A service where `use_lockfile` doesn't lock](https://itnext.io/use-lockfile-true-on-stackit-object-storage-gives-you-a-lock-file-not-a-lock-24a9506bfd17)
- [kamal-proxy](https://github.com/basecamp/kamal-proxy), for the health-check, switch and drain sequence
- Blood: `docs/targets.md` and `pkg/sql/pg/README.md` at v0.0.28
