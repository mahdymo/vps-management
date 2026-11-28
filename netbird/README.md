# NetBird (self-hosted control plane)

Installed by `scripts/10-netbird-install.sh` into `/opt/netbird` using the official quickstart
(`getting-started.sh` — the older Zitadel-based `getting-started-with-zitadel.sh` is legacy).
Current releases ship a **single `netbird-server` container** (management + signal + relay +
embedded IdP/Dex with local users) plus `dashboard` and `traefik` — no external Zitadel/Keycloak
needed for a personal mesh.

During the quickstart prompts: choose reverse proxy **`[0]` Traefik** (included in the stack,
automatic Let's Encrypt via TLS-ALPN-01), and answer **N** to both the optional NetBird Proxy
service and CrowdSec — neither is part of this setup.

## Ports (must be open in OCI security list AND ufw)

| Port | Proto | Purpose |
|---|---|---|
| 80 | TCP | HTTP → HTTPS redirect |
| 443 | TCP | Dashboard, management API, signal, ACME TLS-ALPN-01 |
| 3478 | UDP | STUN |
| 49152–65535 | UDP | TURN relay fallback |

## After install

1. Open `https://<NETBIRD_DOMAIN>` — you are redirected to **`/setup`** to create the first
   admin user (the embedded IdP starts with zero users; the installer no longer prints credentials).
   Set a strong, unique password.
2. Create users directly in the dashboard (local users) — add Google/Entra SSO later only if wanted.
3. Create setup keys:
   - `servers` — reusable, unlimited use, 1-year expiry → project VMs
   - `workstations` — reusable → your laptop/desktop
4. Enrol peers:
   ```bash
   curl -fsSL https://pkgs.netbird.io/install.sh | sh      # Linux (arm64 + x86_64 supported)
   sudo netbird up --setup-key <KEY>
   ```
   Windows/macOS: installer from https://netbird.io/download, then paste the setup key in Settings.
5. `netbird status` on the server — note its mesh IP (100.x.x.x); you need it for the
   Wazuh override (`wazuh/docker-compose.override.yml`) and Portainer rebinding.
6. Once SSH works over the mesh, **close port 22 publicly**:
   ```bash
   sudo ufw delete allow 22/tcp
   sudo ufw allow from 100.64.0.0/10 to any port 22 proto tcp
   ```
   (and tighten the OCI security list the same way)

## Zero-trust hardening checklist

- [ ] ACLs: default "All ↔ All" policy removed; explicit groups only (`servers`, `workstations`)
- [ ] Setup keys set to expire; rotate every 90 days
- [ ] Peer approval enabled for new devices (dashboard → Settings)
- [ ] MFA on your NetBird admin account (and on any external IdP you add later)
- [ ] `/opt/netbird` backed up by `scripts/backup-volumes.sh` (config, certs, embedded IdP state)

## Files worth knowing (inside /opt/netbird)

- `docker-compose.yml`, `.env` — generated; re-run install script to regenerate
- `config.yaml` — management config (back this up)
- Traefik volume — Let's Encrypt certs (back this up)
