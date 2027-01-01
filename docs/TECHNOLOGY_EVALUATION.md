# Technology evaluation

Status: **proposal, waiting for review.** Versions, licences and activity were read from GitHub on 2027-01-01. Everything about size comes from documentation or reviews, not from our own measurements. **Before any tool is adopted, its memory, disk and upgrade are measured on a test server.**

## Choices

| Need | Choice | Licence | Latest release | Instead of | When |
|---|---|---|---|---|---|
| Creating servers | **OpenTofu** | MPL-2.0 | 1.13.14, 2026-12-28 | Terraform (not open source) | In use |
| Configuring servers | **Ansible** | GPL-3.0 | 2.22.1, 2026-11-30 | Shell scripts; cloud-init | In use |
| HTTPS and proxy | **Caddy** | Apache-2.0 | 2.11.9, 2026-11-05 | nginx with certbot | In use |
| Backups | **restic** | BSD-2-Clause | 0.20.0, 2026-11-19 | Kopia | In use |
| Monitoring | **Prometheus, Grafana, Loki, Tempo** | Apache-2.0; the last three AGPL-3.0 | 2026-11 and 12 | VictoriaMetrics | In use, optional |
| Error tracking | **Built in** | MIT | - | Sentry on your own server | In use |
| Secrets in Git | **SOPS with age** | MPL-2.0, BSD-3-Clause | 3.13.3, 2026-07-23; 1.4.0, 2026-12-01 | git-crypt | P2 |
| Secrets manager | **OpenBao**, on a platform server | MPL-2.0 | 2.7.4, 2026-12-17 | HashiCorp Vault (not open source) | P2 |
| Contents of a release | **Syft**, plus hemo's own list for Blood | Apache-2.0 | 1.58.0, 2026-12-16 | Trivy | P3 |
| Known vulnerabilities | **Grype** | Apache-2.0 | 0.124.0, 2026-12-17 | Trivy | P3 |
| Signing | **Cosign**, with our own key | Apache-2.0 | 3.1.7, 2026-12-17 | Notation | P3 |
| Registry | **zot** first, **Harbor** for larger teams | Apache-2.0 | 2.1.24, 2026-12-06; 2.16.0, 2026-11-10 | CNCF Distribution | P3 |
| Secrets committed by mistake | **Gitleaks** | MIT | 8.30.1, 2026-03-21 | Trivy | P4 |
| Pipelines | **Your Git host's CI** first, then **Woodpecker** | Apache-2.0 | 3.21.0, 2026-11-25 | Forgejo Actions, GitLab Runner | P4 |
| Point-in-time recovery | **pgBackRest** | Check before use | 2.60.2, 2026-12-21 | WAL-G | P5 |
| Cache | **Valkey** | BSD-3-Clause | 9.2.2, 2026-12-09 | Redis (licence needs review) | When an app needs it |
| Login for teams | Decide in P7; **Dex** or **Authelia** before **Keycloak** | Apache-2.0 | 2026 | - | P7 |
| Cost estimates | Decide in P6 | | | Infracost | P6 |

hemo installs these unchanged and talks to them over their normal interfaces. It doesn't include their code, so their licences don't extend to hemo or to your app. Have a lawyer confirm that before selling something built on the AGPL ones.

## Where this differs from the brief

### Registry: zot first, not Harbor

The brief prefers Harbor unless an evaluation finds a better choice. For one server, it does:

| | zot | Harbor | CNCF Distribution |
|---|---|---|---|
| Parts to run | One program | Several containers, with its own database and cache | One program |
| Published minimum | None found; reviews say about 128 MB | **2 processors, 4 GB memory, 40 GB disk**; twice the memory recommended | None found; reviews say about 64 MB |
| Access per repository | Yes | Yes, with teams and roles in a web page | Needs another service |
| Retention rules | Yes | Yes, more detailed | No |
| Signatures | Verifies Cosign's | Stores and checks them | Stores them |

Our test server has 1.5 GB in all. Harbor would need a bigger machine than the app.

- **zot** is the default, on the platform server.
- **Harbor** is for teams that want its web page, roles and replication.
- **hemo talks to both through the OCI standard,** so only installation differs, and moving between them is a copy.
- **Distribution is ruled out:** access rules and retention would be ours to build.

A Blood app needs no registry at all to be deployed. The release goes over SSH, verified the same way.

### Secrets: OpenBao only with a platform server

On a single server, OpenBao would keep its data and the key that opens it on the same disk as the app. Whoever takes over that server gets both, exactly as with today's root-only file. It would also add a program that must be running and unlocked before anything else works.

So the commands are the same everywhere, and the place differs:

- **One server:** versioned files readable only by root, and SOPS with age for what belongs in Git.
- **With a platform server:** OpenBao, for short-lived database logins, separate identities and an audit log. Its agent writes the values to files on the app server, so the app starts without it.

### Scanning: Syft and Grype, not Trivy

Trivy does more in one tool. In March 2026 attackers published a malicious version 0.69.4 and replaced almost every tag of its GitHub Action, to steal credentials from pipelines. The project recovered, and any of these tools could be next. But a scanner runs exactly where the credentials are, so:

- we take the two tools that do only what we need;
- they run **without** access to secrets or the network, except to fetch vulnerability data;
- every tool is pinned by checksum, never by tag.

zot's and Harbor's own scanning uses Trivy. We leave it off.

**None of these tools is likely to understand Blood packages** (to be tested). A scan of a Blood app would then find nothing and look clean. hemo must write the list of Blood packages from `package.lock` itself, and the report must say "no vulnerability data exists for these", not "no vulnerabilities". The same goes for Semgrep: it has no Blood support that we know of, and the compiler already checks more than it would.

### Signing: our own key

Cosign can sign without a key, by logging in. That writes the signer's email address to a public log forever. hemo uses a key instead, kept in OpenBao when there is one, and no public log. The price: if the key leaks, signatures made with it prove nothing, so replacing it must be one command.

### Pipelines: start with the one you have

Everything a pipeline does becomes one command, `hemo ci`, which also runs on your laptop. hemo writes the small file that makes GitHub Actions, GitLab or Forgejo run it. That needs no server.

Woodpecker is for those who want to run their own. Its jobs usually control Docker on the machine they run on, which amounts to controlling that machine. So:

- jobs run on a **separate, disposable** machine, never on the app or platform server;
- pull requests from outside get no secrets and need approval first;
- it stays current: CVE-2024-41121 let a job take over the machine, and CVE-2026-50141 let one runner pose as another.

### Not now

| | Why |
|---|---|
| **Sentry on your own server** | Its minimum is 16 GB of memory, and its licence (FSL) is not open source. hemo's issues cover the need; exporting to Sentry stays an option |
| **Keycloak** | About 1.25 GB of memory before anyone logs in |
| **cloud-init** | Ansible already prepares every kind of server the same way. Two tools for one job would drift apart |
| **Alertmanager** | Grafana and hemo's own emails already send alerts |
| **Kopia** | Does what restic does |
| **Our own Git hosting** | hemo works with the host you have |
| **Kubernetes** | Nothing planned here needs it |
| **Search engines, vector databases, brokers** | Postgres covers search, vectors (with an extension) and queues for the apps hemo targets. Add one when a real app outgrows it |

## Keeping tools current

One file lists each tool's version and checksum. A scheduled check reports newer versions and security notices. An upgrade is a pull request that CI tests on a fresh server and on one with the old version. Anything with data of its own (Postgres, OpenBao, the registry) also needs a tested way back.

## Sources

- Harbor: [installation requirements](https://goharbor.io/docs/edge/install-config/installation-prereqs/), [older page with the hardware table](https://goharbor.io/docs/1.10/install-config/installation-prereqs)
- zot: [releases](https://github.com/project-zot/zot/releases), [comparison with Harbor and Distribution](https://www.pistack.xyz/posts/2026-05-10-container-image-lifecycle-harbor-distribution-zot-guide/) (a review, not official)
- OpenBao: [static key unseal](https://openbao.org/docs/configuration/seal/static/), [seals](https://openbao.org/docs/concepts/seal/)
- Cosign: [key management](https://docs.sigstore.dev/cosign/key_management/overview/), [signing with OpenBao and no public log](https://control-plane.io/posts/sovereign-signing-openbao-cosign-flux/)
- Trivy: [advisory](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23), [Aqua's account](https://www.aquasec.com/blog/trivy-supply-chain-attack-what-you-need-to-know/)
- Woodpecker: [CVE-2024-41121](https://nvd.nist.gov/vuln/detail/CVE-2024-41121), [CVE-2026-50141](https://www.incibe.es/index.php/en/incibe-cert/early-warning/vulnerabilities/cve-2026-50141), [the Docker socket](https://oneuptime.com/blog/post/2026-08-11-woodpecker-dind-or-host-socket/view)
- Sentry: [self-hosted requirements](https://docs.sentry.io/server/installation/docker)
- Keycloak: [sizing](https://www.keycloak.org/high-availability/concepts-memory-and-cpu-sizing)
