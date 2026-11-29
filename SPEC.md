# SPEC — vps-management

**Audience:** autonomous coding agent (Kimi Code). This document is the source of truth for the
repository's desired end state. Reconcile the repo against it: create/update files so that every
requirement and acceptance check below passes. Do not add features beyond this spec without an
explicit new requirement. Ask (by leaving a `TODO(agent)` comment) rather than guessing values
marked `<CHOOSE>`.

---

## 1. Context

Personal zero-trust infrastructure for one operator, hosted on a single **Oracle Cloud Always Free**
instance, managed entirely through this Git repository (GitOps). Public internet exposure must be
minimal; all administration and service-to-service traffic flows over a self-hosted **NetBird**
WireGuard mesh.

## 2. Target environment (hard constraints)

| Property | Value |
|---|---|
| Cloud | Oracle Cloud Infrastructure (OCI), Always Free tier |
| Shape | `VM.Standard.A1.Flex` — **ARM64 (aarch64)**, 2 OCPU / **12 GB RAM** total |
| OS | Ubuntu 24.04 LTS (aarch64) |
| Storage | 100 GB boot volume (of 200 GB free allowance) |
| Network | 1 public IPv4; OCI security list + ufw both enforced |
| Container runtime | Docker CE + compose plugin (installed by `scripts/00-base-setup.sh`) |

**Consequences:**
- Every container image MUST support `linux/arm64`.
- Every service MUST declare `mem_limit`; the sum of all limits MUST stay ≤ 9 GB
  (3 GB reserved for OS + Docker + headroom).
- No x86-only tooling anywhere in scripts or docs.

## 3. Services and responsibilities

| Service | Role | Public exposure |
|---|---|---|
| **NetBird** (quickstart stack: `netbird-server`, `dashboard`, `traefik`) | Zero-trust mesh control plane: management, signal, STUN/TURN, admin UI | 80/tcp, 443/tcp, 3478/udp, 49152–65535/udp |
| **Wazuh** single-node (`wazuh-docker`, latest stable tag) | XDR/SIEM: manager + indexer + dashboard | **None** — mesh IP + localhost only |
| **Portainer CE** | Container management; GitOps stacks pointing at this repo | **None** — localhost (SSH tunnel) or mesh IP |

SSH (22/tcp) is open to the internet **only during initial provisioning**; after NetBird enrolment
it is restricted to the mesh range `100.64.0.0/10` in both ufw and (documented) the OCI security list.

## 4. Repository layout (required)

```
├── README.md                        # overview, firewall matrix, deploy order, rebuild plan
├── SPEC.md                          # this file
├── .gitignore                       # must exclude: .env, *.env, .restic-env, logs, OS junk
├── scripts/
│   ├── 00-base-setup.sh             # base provisioning (see §6.1)
│   ├── 10-netbird-install.sh        # NetBird quickstart wrapper (see §6.2)
│   ├── 15-wazuh-install.sh          # Wazuh single-node deploy (see §6.10)
│   ├── 20-portainer-install.sh      # Portainer CE stack deploy (see §6.9)
│   └── backup-volumes.sh            # restic → OCI Object Storage (see §6.3)
├── netbird/
│   └── README.md                    # ports, setup keys, ACL hardening checklist, SSH lockdown
├── wazuh/
│   ├── README.md                    # install steps, agent enrollment over mesh
│   └── docker-compose.override.yml  # sizing + mesh-only bindings (see §6.4)
├── portainer/
│   ├── docker-compose.yml           # Portainer CE (see §6.5)
│   └── README.md                    # GitOps stack setup (polling, not webhook)
└── .github/workflows/
    └── deploy.yml                   # self-hosted-runner redeploy (see §6.6)
```

## 5. Global engineering rules

1. **Secrets:** never committed. `.env`, credentials, keys are excluded via `.gitignore` and
   referenced only as `<CHOOSE>` placeholders or `/root/.restic-env` style host files.
2. **Scripts:** `#!/usr/bin/env bash`, `set -euo pipefail`, pass `bash -n`, idempotent where
   practical, every destructive action gated by a confirmation prompt.
3. **YAML:** must parse with a standard YAML 1.1/1.2 parser; compose files use the current Compose
   spec (no `version:` key).
4. **Docs:** every component folder has a README with copy-pasteable commands; any value the
   operator must replace is written as `<placeholder>` and mentioned in prose.
5. **Line endings:** LF (repo has `* text=auto` in `.gitattributes` — do not fight it).
6. **Placeholders:** mesh IPs appear as `100.64.0.10` with an adjacent comment telling the
   operator to substitute the output of `netbird status`; domain as `netbird.yourdomain.com`.

## 6. Component requirements

### 6.1 `scripts/00-base-setup.sh`
- apt update/upgrade; install `ca-certificates curl gnupg jq ufw fail2ban unattended-upgrades`.
- Install Docker CE from the official apt repo (arch-detected), enable service.
- ufw rules with comments: `22/tcp` (temporary, flagged for removal), `80/tcp`, `443/tcp`,
  `3478/udp`, `49152:65535/udp`; then `ufw --force enable` and print status.
- Enable fail2ban (sshd jail defaults) and unattended-upgrades.
- End with a printed pointer to `10-netbird-install.sh`.

### 6.2 `scripts/10-netbird-install.sh`
- Takes domain as `$1`, errors with usage if missing; optional `$2` = Let's Encrypt email
  (exported as `NETBIRD_LETSENCRYPT_EMAIL`).
- Installs into `/opt/netbird` using the official quickstart:
  `https://github.com/netbirdio/netbird/releases/latest/download/getting-started.sh`
  downloaded to a file, shown to the user, executed only after `y` confirmation.
  (The Zitadel-based `getting-started-with-zitadel.sh` is legacy — current releases use an
  embedded IdP with local users.)
- Tells the user how to answer the quickstart prompts: reverse proxy `[0]` Traefik,
  NetBird Proxy **N**, CrowdSec **N** (both are §8 non-goals).
- Prints next steps: create first admin at the `/setup` page (no printed credentials anymore),
  setup-key creation, peer enrolment command.

### 6.3 `scripts/backup-volumes.sh`
- restic to OCI Object Storage S3-compatible endpoint; all credentials sourced from
  `/root/.restic-env` (script fails fast if any of the four required vars is unset).
- Backs up: `/opt/netbird`, `/opt/stacks`, Portainer data volume path, `/etc/ufw`.
- Retention: `--keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune`.
- Header comments document: bucket creation, customer secret key, `restic init`, cron line
  (`17 3 * * *`), and the rebuild/restore procedure.

### 6.4 `wazuh/docker-compose.override.yml`
Designed to be copied into `wazuh-docker/single-node/` (service names: `wazuh.indexer`,
`wazuh.manager`, `wazuh.dashboard`):
- `wazuh.indexer`: `OPENSEARCH_JAVA_OPTS=-Xms1g -Xmx1g`, `mem_limit: 2g`, reservation 1g.
- `wazuh.manager`: `mem_limit: 2g`; ports **1514, 1515, 514/udp** bound to `100.64.0.10`
  (placeholder, commented); `55000` bound to `127.0.0.1`.
- `wazuh.dashboard`: `mem_limit: 512m`; port `5601:5601` bound to `100.64.0.10` (placeholder).
  Host port 443 is Traefik's (NetBird) and MUST NOT be used, not even mesh-IP-bound —
  Traefik's `0.0.0.0:443` wildcard blocks specific-IP binds on the same port.
- `wazuh/README.md` documents: clone wazuh-docker, checkout the latest **stable** tag with
  `$(git tag -l 'v*' | grep -Ev 'beta|rc|alpha' | sort -V | tail -1)` (unfiltered `tail -1`
  would select v5.0.0 pre-release tags), set `vm.max_map_count=262144` (persisted via
  `/etc/sysctl.d/99-wazuh.conf` — the indexer refuses to start without it), run
  `generate-indexer-certs.yml`, copy override, substitute real mesh IP, `docker compose up -d`;
  agent install on peers with `WAZUH_MANAGER=<mesh-ip>`; verification via
  `ss -tlnp | grep -E '1514|1515|5601'` showing no `0.0.0.0` bindings; default creds `admin:SecretPassword`
  with a "change immediately" warning.

### 6.5 `portainer/docker-compose.yml`
- Image `portainer/portainer-ce:lts`, `restart: unless-stopped`, `no-new-privileges`,
  docker.sock mounted **read-only**, named volume `portainer_data`.
- Default bind `127.0.0.1:9443:9443` with comments explaining the SSH-tunnel access pattern and
  the alternative mesh-IP rebind. `mem_limit: 256m`.
- `portainer/README.md` documents adding **this repo** (`github.com/mahdymo/vps-management`) as a
  Git stack on `refs/heads/main` with **polling** GitOps updates (webhook explicitly rejected —
  requires inbound exposure), and the convention for future app stacks under `stacks/<app>/`.

### 6.6 `.github/workflows/deploy.yml`
- Triggers: push to `main`, `workflow_dispatch`; `runs-on: self-hosted`; concurrency group with
  `cancel-in-progress: false`.
- Steps: checkout → rsync repo to `/opt/vps-management` (delete-excluded `.git`) → copy the Wazuh
  override into `/opt/wazuh/wazuh-docker/single-node/`, substitute the real mesh IP (from
  `netbird status`) for the `100.64.0.10` placeholder, and `docker compose up -d` there
  **only if that directory exists** (graceful skip otherwise).
- Header comments document one-time self-hosted runner setup (Linux ARM64, as a service).

### 6.7 `netbird/README.md`
- Port table matching §3 exactly.
- Post-install numbered list: create first admin user at the `/setup` page (strong password) →
  create `servers`/`workstations` setup keys →
  enrol commands (Linux install script + `netbird up --setup-key`) → record mesh IP → SSH lockdown
  (`ufw delete allow 22/tcp`, allow from `100.64.0.0/10`) with the same change required in the OCI
  security list.
- Zero-trust checklist: remove default allow-all ACL, expiring/rotated setup keys, peer approval,
  MFA, backups enabled.

### 6.8 Root `README.md`
- One-paragraph purpose; layout tree; firewall matrix table (port/proto/purpose/exposure);
  numbered deploy order (00 → DNS → 10 → enrol → lockdown → wazuh → portainer → backup);
  "rebuild from scratch" section (restore from restic, <1h target); note that Oracle's Always Free
  A1 is now 2 OCPU/12 GB with a warning that older guides citing 24 GB are outdated.

### 6.9 `scripts/20-portainer-install.sh`
- Requires root and Docker; fails fast with a pointer to `00-base-setup.sh` if Docker is missing.
- Copies `portainer/docker-compose.yml` to `/opt/stacks/portainer/` and runs
  `docker compose up -d` there; idempotent (safe to re-run).
- Prints next steps: SSH-tunnel / mesh-IP access, admin user creation, adding this repo as a
  polling Git stack (pointer to `portainer/README.md`), backup coverage note.

### 6.10 `scripts/15-wazuh-install.sh`
- Requires root, Docker and git; mesh IP from `$1` or auto-detected via `netbird status`
  (validated as `100.x.y.z`), fails fast with guidance if unavailable.
- Clones `wazuh/wazuh-docker` into `/opt/wazuh/wazuh-docker` at the latest stable tag
  (pre-release tags excluded) if absent; keeps an existing checkout otherwise.
- Sets and persists `vm.max_map_count=262144`; generates indexer certs only if missing
  (idempotent).
- Copies the override into `single-node/` and substitutes the real mesh IP for `100.64.0.10`.
- Strips the default `ports:` entries for `wazuh.manager`/`wazuh.dashboard` from the base
  compose (compose merges port lists — without this the agent ports stay on `0.0.0.0`).
- Runs `docker compose up -d`, then chowns `config/wazuh_dashboard` to the dashboard
  container's uid (a root-owned clone makes the UI fail settings saves with `EACCES`),
  prints the `ss -tlnp` binding verification and next steps
  (dashboard URL, default-cred warning, agent enrolment pointer).

## 7. Acceptance criteria (agent must self-verify)

Run and paste results in the final summary:

1. `python3 -c "import yaml,glob; [yaml.safe_load(open(f)) for f in glob.glob('**/*.yml',recursive=True)]"` — exits 0.
2. `bash -n scripts/*.sh` — exits 0.
3. `grep -rn "0.0.0.0" wazuh/ portainer/ --include='*.yml'` — no service port bound to `0.0.0.0`
   (placeholder `100.64.0.10` / `127.0.0.1` only).
4. Sum of all `mem_limit` values across compose files ≤ 9 GB.
5. `grep -rniE "(password|secret|token|key)\s*[:=]\s*['\"]?[A-Za-z0-9/+]{16,}" --include='*.yml' --include='*.sh' .`
   finds no real secrets (documented placeholders are fine).
6. Every directory in §4 exists with the listed files.

## 8. Explicit non-goals

- No Kubernetes/k3s, no Terraform/Ansible, no external IdP (Zitadel/Keycloak/Authentik) —
  NetBird's embedded local users only.
- No CrowdSec or NetBird Proxy optional services.
- No monitoring stack (Prometheus/Grafana) — deliberately deferred; Uptime Kuma may be proposed
  later as a separate spec.
- No webhook-based Portainer updates, no public Portainer, no public Wazuh.
