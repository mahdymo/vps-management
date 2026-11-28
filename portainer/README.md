# Portainer CE + GitOps from this repo

## Bring it up

```bash
sudo bash scripts/20-portainer-install.sh
```

The script copies `docker-compose.yml` to `/opt/stacks/portainer/` and runs
`docker compose up -d` there (idempotent — safe to re-run after edits).

Open `https://localhost:9443` via SSH tunnel (see compose file comments), create the admin user.

## GitOps stack (push-to-deploy from GitHub)

1. Portainer UI → **Stacks → Add stack → Repository**
2. Repository URL: `https://github.com/mahdymo/vps-management`
   - Reference: `refs/heads/main`
   - Compose path: e.g. `portainer/docker-compose.yml`
3. Enable **Automatic updates → GitOps updates (polling)** — e.g. every 5 minutes.
   **Webhooks are deliberately not used**: they require inbound exposure of Portainer to GitHub,
   which violates the mesh-only rule (§3 of SPEC.md). Polling dials out over HTTPS — zero inbound.
4. One stack per compose file (`portainer`, later any app stacks you add under `stacks/`).

Now `git push` → Portainer pulls → stack redeploys. No SSH needed for routine changes.

## Adding new app stacks

Create `stacks/<app>/docker-compose.yml` in this repo, then add it as another Git stack in
Portainer. Keep every app's `mem_limit` set — you have 12 GB for everything.
