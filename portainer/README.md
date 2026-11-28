# Portainer CE + GitOps from this repo

## Bring it up

```bash
sudo mkdir -p /opt/stacks && cd /opt/stacks
sudo docker compose -f /path/to/vps-management/portainer/docker-compose.yml up -d
```

Open `https://localhost:9443` via SSH tunnel (see compose file comments), create the admin user.

## GitOps stack (push-to-deploy from GitHub)

1. Portainer UI → **Stacks → Add stack → Repository**
2. Repository URL: `https://github.com/mahdymo/vps-management`
   - Reference: `refs/heads/main`
   - Compose path: e.g. `portainer/docker-compose.yml`
3. Enable **Automatic updates**:
   - **GitOps updates** (poll every N minutes), or
   - **Webhook**: copy the webhook URL and add it in GitHub → repo *Settings → Webhooks*
     (content type `application/json`, just the push event). Webhooks need Portainer reachable
     from GitHub — prefer polling if you keep Portainer on localhost/mesh.
4. One stack per compose file (`portainer`, later any app stacks you add under `stacks/`).

Now `git push` → Portainer pulls → stack redeploys. No SSH needed for routine changes.

## Adding new app stacks

Create `stacks/<app>/docker-compose.yml` in this repo, then add it as another Git stack in
Portainer. Keep every app's `mem_limit` set — you have 12 GB for everything.
