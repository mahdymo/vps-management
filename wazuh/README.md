# Wazuh (single-node) on 2 OCPU / 12 GB

Wazuh's official Docker deployment ships its own compose files; this folder provides an
**override** that (a) caps the indexer heap so it can't starve NetBird, and (b) binds the
agent-facing ports to the NetBird mesh IP only — nothing SIEM-related touches the public internet.

## Install

```bash
sudo mkdir -p /opt/wazuh && cd /opt/wazuh
sudo git clone https://github.com/wazuh/wazuh-docker.git
cd wazuh-docker
sudo git checkout "$(git tag -l 'v*' | sort -V | tail -1)"   # latest stable tag
cd single-node

# certs (required once)
sudo docker compose -f generate-indexer-certs.yml run --rm generator

# apply our sizing/network override
sudo cp /path/to/vps-management/wazuh/docker-compose.override.yml .
# edit the override: set NETBIRD_IP to this host's mesh IP (from `netbird status`)

sudo docker compose up -d
```

Dashboard: `https://<mesh-ip>:443` (over NetBird) — default creds `admin:SecretPassword`, change immediately.

## Deploy agents (on every project VM + your laptop)

```bash
curl -s https://packages.wazuh.com/4.x/apt/pool/main/w/wazuh-agent/ | grep -o 'wazuh-agent_[0-9.]*-1_arm64.deb' | sort -V | tail -1   # find latest arm64 build
# or via repo:
curl -s https://packages.wazuh.com/key/GPG-KEY-WAZUH | sudo gpg --dearmor -o /usr/share/keyrings/wazuh.gpg
echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" | sudo tee /etc/apt/sources.list.d/wazuh.list
sudo apt update && sudo WAZUH_MANAGER="<manager-mesh-ip>" apt install -y wazuh-agent
sudo systemctl enable --now wazuh-agent
```

Agents reach the manager on **1514/1515 over the mesh** — verify with `netbird status` and
`sudo ss -tlnp | grep -E '1514|1515'` on the server (should show the mesh IP, not `0.0.0.0`).

## Memory budget

| Container | Heap/limit |
|---|---|
| wazuh.indexer | `-Xms1g -Xmx1g`, hard limit 2 GB |
| wazuh.manager | 2 GB limit |
| wazuh.dashboard | 512 MB limit |

If the indexer still OOMs, fall back to manager-only mode (skip indexer/dashboard; ship alerts
to syslog or the Wazuh API + a lighter frontend).
