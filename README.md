# vps-management

Infrastructure-as-code for the Oracle Cloud Always Free server running:

- **NetBird** — self-hosted zero-trust mesh (WireGuard control plane: management, signal, STUN/TURN relay, dashboard)
- **Wazuh** — single-node XDR/SIEM (manager + indexer + dashboard)
- **Portainer CE** — container management + GitOps stacks from this repo

Target host: `VM.Standard.A1.Flex` (ARM64), **2 OCPU / 12 GB RAM**, Ubuntu 24.04 (aarch64), 100 GB boot volume.

> Oracle halved the Always Free A1 allowance from 4 OCPU/24 GB to **2 OCPU/12 GB** in June 2026 —
> **older guides citing 24 GB are outdated.** Every compose file here sets memory limits sized for
> 12 GB. Verify your own tenancy under *Governance → Limits, Quotas and Usage* before provisioning.

## Layout

```
├── scripts/
│   ├── 00-base-setup.sh        # Docker, firewall, hardening
│   ├── 10-netbird-install.sh   # NetBird quickstart wrapper
│   ├── 15-wazuh-install.sh     # Wazuh single-node deploy (wazuh-docker + override)
│   ├── 20-portainer-install.sh # Portainer CE stack deploy
│   └── backup-volumes.sh       # restic → OCI Object Storage (free 20 GB)
├── netbird/                    # notes + post-install hardening (quickstart writes its own compose)
├── wazuh/
│   └── docker-compose.override.yml  # heap caps + NetBird-only agent ports (copy into wazuh-docker/single-node/)
├── portainer/
│   └── docker-compose.yml
└── .github/workflows/deploy.yml     # self-hosted-runner GitOps redeploy
```

## OCI + host firewall matrix

| Port | Proto | Purpose | Exposure |
|---|---|---|---|
| 22 | TCP | SSH | Your home IP only; close entirely after NetBird is up |
| 80 | TCP | ACME redirect (Traefik) | Public |
| 443 | TCP | NetBird dashboard + management + signal + TLS-ALPN-01 cert | Public |
| 3478 | UDP | STUN | Public |
| 49152–65535 | UDP | TURN relay fallback | Public |
| 1514, 1515 | TCP | Wazuh agents → manager | **NetBird mesh only** (bound to mesh IP, see override) |
| 5601 | TCP | Wazuh dashboard | **NetBird mesh only** (443 stays with Traefik) |
| 55000 | TCP | Wazuh API | localhost only |
| 9443 | TCP | Portainer | localhost only (SSH tunnel or mesh IP) |

Open these in **both** the OCI security list/NSG *and* the host firewall (`scripts/00-base-setup.sh` uses ufw).

## Deploy order

1. `sudo bash scripts/00-base-setup.sh`
2. Create DNS `A` record `netbird.example.com → <public IP>`
3. `sudo bash scripts/10-netbird-install.sh netbird.example.com` → create admin, then **setup keys**
4. Enrol this VM, all project VMs and your laptop: `netbird up --setup-key <KEY>`
5. Verify mesh (`netbird status`), then restrict/close public SSH
6. Wazuh: `sudo bash scripts/15-wazuh-install.sh` (manual steps in `wazuh/README.md`)
7. Portainer: `sudo bash scripts/20-portainer-install.sh` → add this repo as a Git stack (polling)
8. `scripts/backup-volumes.sh` on a cron (see header comments)

## Rebuild-from-scratch (idle-reclaim insurance)

Oracle may reclaim instances idle under 20% CPU/net/mem for 7 days. If the box dies:

1. New A1 instance, same shape
2. `git clone` this repo, run steps 1–3 above with the same domain
3. `restic restore latest --target /` (credentials in your password manager, **not** this repo)
4. Re-enrol peers with a fresh setup key

Total rebuild time: under an hour.
