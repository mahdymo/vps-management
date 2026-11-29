#!/usr/bin/env bash
# 15-wazuh-install.sh [mesh-ip]
# Deploys Wazuh single-node (manager + indexer + dashboard) from the official
# wazuh-docker repo, with this repo's sizing/mesh-only override applied.
# Run as root AFTER 00-base-setup.sh and after this host is enrolled in NetBird
# (the mesh IP is auto-detected from `netbird status`; pass it as $1 to override).
# Idempotent: safe to re-run.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WAZUH_DIR=/opt/wazuh/wazuh-docker
NODE_DIR="$WAZUH_DIR/single-node"
OVERRIDE_SRC="$REPO_DIR/wazuh/docker-compose.override.yml"

[[ $EUID -eq 0 ]] || { echo "run as root: sudo bash $0 [mesh-ip]"; exit 1; }
command -v docker >/dev/null || { echo "docker not found — run scripts/00-base-setup.sh first"; exit 1; }
command -v git    >/dev/null || { echo "git not found — run scripts/00-base-setup.sh first"; exit 1; }

# --- mesh IP ------------------------------------------------------------------
MESH_IP="${1:-}"
if [[ -z "$MESH_IP" ]]; then
  MESH_IP="$(netbird status 2>/dev/null | awk -F': *' '/NetBird IP/ {print $2}' | cut -d/ -f1 || true)"
fi
[[ "$MESH_IP" =~ ^100\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
  echo "could not detect a valid mesh IP (got: '${MESH_IP:-none}')."
  echo "Enrol this host in NetBird first, or pass the IP explicitly: sudo bash $0 100.x.y.z"
  exit 1
}
echo "==> Mesh IP: $MESH_IP"

# --- clone wazuh-docker at latest stable tag -----------------------------------
if [[ ! -d "$NODE_DIR" ]]; then
  echo "==> Cloning wazuh-docker"
  mkdir -p /opt/wazuh
  git clone https://github.com/wazuh/wazuh-docker.git "$WAZUH_DIR"
  TAG="$(git -C "$WAZUH_DIR" tag -l 'v*' | grep -Ev 'beta|rc|alpha' | sort -V | tail -1)"
  echo "==> Checking out latest stable tag: $TAG"
  git -C "$WAZUH_DIR" checkout "$TAG"
else
  echo "==> $WAZUH_DIR exists — keeping current checkout"
fi

# --- kernel requirement ---------------------------------------------------------
echo "==> vm.max_map_count=262144 (indexer refuses to start without it)"
sysctl -w vm.max_map_count=262144 >/dev/null
echo 'vm.max_map_count=262144' > /etc/sysctl.d/99-wazuh.conf

# --- certs (once) -----------------------------------------------------------------
if [[ -d "$NODE_DIR/config/wazuh_indexer_ssl_certs" ]]; then
  echo "==> Indexer certs already present — skipping generation"
else
  echo "==> Generating indexer certs"
  (cd "$NODE_DIR" && docker compose -f generate-indexer-certs.yml run --rm generator)
fi

# --- override: copy + substitute real mesh IP ---------------------------------------
echo "==> Installing override with mesh IP $MESH_IP"
install -m 0644 "$OVERRIDE_SRC" "$NODE_DIR/docker-compose.override.yml"
sed -i "s/100\.64\.0\.10/$MESH_IP/g" "$NODE_DIR/docker-compose.override.yml"

# --- strip default port bindings from the base compose --------------------------------
# Compose MERGES port lists: the base file's 1514/1515/514/55000/5601 bindings would
# stay on 0.0.0.0 alongside the override's mesh-only ones. Remove them from the base
# file (one-time rewrite; comments in the base file are not preserved).
if ! python3 -c 'import yaml' 2>/dev/null; then
  echo "==> Installing python3-yaml (needed to edit the base compose safely)"
  apt-get update && apt-get install -y python3-yaml
fi
echo "==> Removing default port bindings from base docker-compose.yml"
python3 - "$NODE_DIR/docker-compose.yml" <<'PY'
import sys, yaml
path = sys.argv[1]
with open(path) as f:
    doc = yaml.safe_load(f)
for svc in ("wazuh.manager", "wazuh.dashboard"):
    doc.get("services", {}).get(svc, {}).pop("ports", None)
with open(path, "w") as f:
    yaml.safe_dump(doc, f, sort_keys=False)
PY

# --- up ---------------------------------------------------------------------------------
echo "==> docker compose up -d"
(cd "$NODE_DIR" && docker compose up -d)

# --- dashboard config ownership -----------------------------------------------------------
# The dashboard container runs as a non-root user; a sudo-cloned repo leaves
# config/wazuh_dashboard root-owned, and UI settings changes then fail with
# "EACCES: permission denied, open '.../wazuh.yml'".
echo "==> Making wazuh_dashboard config writable by the container user"
DUID="$(cd "$NODE_DIR" && docker compose exec -T wazuh.dashboard id -u 2>/dev/null || echo 1000)"
chown -R "$DUID":"$DUID" "$NODE_DIR/config/wazuh_dashboard"

echo
echo "==> Verifying bindings (must show $MESH_IP or 127.0.0.1 — never 0.0.0.0):"
ss -tlnp | grep -E '1514|1515|5601' || echo "    (nothing yet — containers may still be starting; re-check in a minute)"

echo
echo "==> Wazuh is up."
echo "    - Dashboard: https://$MESH_IP:5601  (reachable over the NetBird mesh only)"
echo "    - Default creds: admin:SecretPassword — CHANGE IMMEDIATELY (see wazuh/README.md)"
echo "    - Enrol agents with WAZUH_MANAGER=$MESH_IP (see wazuh/README.md)"
