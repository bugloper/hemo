# Security architecture

Status: **today's rows are built; the rest is a proposal waiting for review.** Nobody has audited hemo or Blood. A passing check means that check passed, not that a system is secure or compliant.

## Who is trusted with what

| Place | Can reach | If it's taken over | Limits |
|---|---|---|---|
| **A visitor** | Caddy, then the app | - | Cross-site and login limits, size limits, security headers |
| **The app** | Its database, files and own secrets | That app's data | Own user, sandbox; in the hardened profile no shell and no outgoing connections |
| **Your machine** | Every server, as `hemo`; cloud credentials while a command runs | **Everything** | Disk encryption and your SSH key's passphrase are yours to look after |
| **The `hemo` user on a server** | That whole server | That server | Keys only. It can do everything, because setup must |
| **The platform server** (proposed) | New releases, secrets, pipelines | **All apps, at their next deploy or secret change** | Runs nothing public but HTTPS; signing key not readable, only usable |
| **A pipeline job** (proposed) | The code it builds | That build | Disposable machine; no production secrets; can't deploy to a protected environment without approval |
| **The cloud provider and DNS host** | Everything there | Everything there | Two-step login on your account; hemo can't check it |

**Weakest points today:** one developer's machine, and the single `hemo` user.

## Identities

| Who | Today | Proposed |
|---|---|---|
| A person | SSH key | SSH certificates valid for hours, from OpenBao; roles `view`, `deploy`, `admin` per environment |
| An app | Its user on the server and its own secrets | The same, plus a login of its own to OpenBao that reads only its secrets |
| A pipeline | - | A short-lived token for one project and one environment |
| A server | Its SSH fingerprint | The same |

Names follow `organisation/project/environment`. Access is granted to a project in an environment, and never inherited from development to production.

## Secrets

| Kind | Where it lives | In Git? |
|---|---|---|
| Ordinary settings | `infra/ENV.toml` | Yes |
| Values the team shares in Git | `infra/ENV.secrets.toml`, encrypted with SOPS | Yes, encrypted |
| The app's secrets in production | Root-only files on the server; OpenBao with a platform server | No |
| Cloud credentials, state passphrase | Your environment; OpenBao for pipelines | No |
| Development values | `.env` | No, ignored |

Rules, for every phase:

1. A value is typed without echo or piped in. It is never a command-line argument, where other programs could read it.
2. `hemo secrets get` shows a value only on a terminal, after asking, and the read is recorded.
3. Changing a secret keeps earlier versions for a while. Each release records which version it started with, never the value.
4. **Rotation** of a database password makes the new one work before the old one stops, so nothing goes down. For a key from another company, hemo can only store the new one and tell you where to revoke the old.
5. Output from other tools passes through a filter for known secret values. That is a safety net, not the protection.
6. No secret goes into an image, a build argument, a release or its record.

## Bootstrap and recovery

A secrets manager that needs itself to recover is a trap. So:

- **Its key is made once,** kept on the platform server and given to you as a file encrypted with a passphrase. hemo won't finish setup until you've proved that you can open that file.
- **What is needed to rebuild** never lives only in OpenBao: that key, the backup password, the OpenTofu passphrase and your SSH key. `hemo recovery kit` collects them into one encrypted file for you to keep offline.
- **OpenBao down:** apps keep their last secrets and can restart. New deploys and changes wait.
- **Emergency access:** the recovery kit opens an administrator login. Using it is recorded and raises an alert.
- **A leaked credential:** `hemo secrets revoke` stops it, and says which apps used it.

The recovery test deletes a platform server and rebuilds it from the kit and the backups. Until that test passes, the secrets manager isn't offered.

## Releases

Nothing runs in production unless the server itself has checked that the signature matches a trusted key and the contents match the digest. The check happens **on the app server**, so a changed registry can't get around it. A tag such as `latest` is never deployed.

| Finding | What happens by default |
|---|---|
| No signature, or a wrong one | Refused. There is no flag to skip it |
| A critical vulnerability with a fix available | Refused, unless accepted by name in the configuration with a date when that ends |
| A vulnerability without a fix | Reported |
| A package nobody has data for, such as Blood's | Reported as unknown, never as clean |

## Policies

There is one list of rules, in `cli/audit.blood`. Every rule has an id, and returns pass, fail or unknown; **unknown counts as a failure.** An accepted failure stays in the report.

- **Standard and hardened** choose which rules apply. A custom profile is one of those with named exceptions, not a third list.
- **Later phases add rules to this list** for images, pipelines and secrets. They don't add another engine.
- **Fixing:** `hemo setup` applies the whole configuration after showing the changes. Nothing is repaired silently.
- **Compliance reports** may map rules to a standard's sections, as evidence for an auditor. They never say "compliant".

## The twelve rules

The brief's rules, and how each is held:

| Rule | Held by | Now |
|---|---|---|
| No readable secrets in Git | `.env` is ignored, and the configuration has no field for a secret; Gitleaks later | Part |
| No secrets in images | Nothing secret is given to a build | Yes |
| No public databases or caches | Loopback only; the audit looks from outside too | Yes |
| The app never runs as root | Its own user | Yes |
| No unverified releases | Signature check on the server | No, P3 |
| No silent destruction | The plan is shown, and you type the environment's name | Yes |
| No untrusted code near production credentials | Disposable runners, no secrets for outside pull requests | No, P4 |
| No backup claims without a restore | `hemo backup check`; weekly in the hardened profile | Part: no restore command |
| No high-availability claims without tests | This document | Yes |
| No certification claims | This document | Yes |
| No invented syntax or interfaces | Checked against the compiler's own list | Yes |
| No decisions for convenience alone | Recorded in [DESIGN_DECISIONS.md](../DESIGN_DECISIONS.md) | Yes |
