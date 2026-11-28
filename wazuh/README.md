# Wazuh (single-node) on 2 OCPU / 12 GB

Wazuh's official Docker deployment ships its own compose files; this folder provides an
**override** that (a) caps the indexer heap so it can't starve NetBird, and (b) binds the
agent-facing ports to the NetBird mesh IP only — nothing SIEM-related touches the public internet.

## Install

```bash
sudo mkdir -p /opt/wazuh && cd /opt/wazuh
sudo git clone https://github.com/wazuh/wazuh-docker.git
cd wazuh-docker
# latest STABLE tag — exclude v5.0.0-beta*/rc pre-release tags
sudo git checkout "$(git tag -l 'v*' | grep -Ev 'beta|rc|alpha' | sort -V | tail -1)"
cd single-node

# required once: OpenSearch refuses to start with the default mmap limit
sudo sysctl -w vm.max_map_count=262144
echo 'vm.max_map_count=262144' | sudo tee /etc/sysctl.d/99-wazuh.conf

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
curl -s https://packages.wazuh.com/key/GPG-KEY-WAZUH | sudo gpg --dearmor -o /usr/share/keyrings/wazuh.gpg
echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" | sudo tee /etc/apt/sources.list.d/wazuh.list
sudo apt update && sudo WAZUH_MANAGER="<manager-mesh-ip>" apt install -y wazuh-agent
sudo systemctl enable --now wazuh-agent
```

Agents reach the manager on **1514/1515 over the mesh** — verify with `netbird status` and
`sudo ss -tlnp | grep -E '1514|1515|5601'` on the server: every listener must show the mesh IP
(or `127.0.0.1` for 55000) — **no `0.0.0.0` bindings**.

## Memory budget

| Container | Heap/limit |
|---|---|
| wazuh.indexer | `-Xms1g -Xmx1g`, hard limit 2 GB |
| wazuh.manager | 2 GB limit |
| wazuh.dashboard | 512 MB limit |

If the indexer still OOMs, fall back to manager-only mode (skip indexer/dashboard; ship alerts
to syslog or the Wazuh API + a lighter frontend).
