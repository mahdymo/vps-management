#!/usr/bin/env bash
# 20-portainer-install.sh — deploy Portainer CE using this repo's compose file.
# Run as root (or with sudo) AFTER 00-base-setup.sh (Docker required).
# Idempotent: safe to re-run — it re-syncs the compose file and reconciles the container.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACK_DIR=/opt/stacks/portainer
COMPOSE_SRC="$REPO_DIR/portainer/docker-compose.yml"

[[ $EUID -eq 0 ]] || { echo "run as root: sudo bash $0"; exit 1; }
command -v docker >/dev/null || { echo "docker not found — run scripts/00-base-setup.sh first"; exit 1; }
[[ -f "$COMPOSE_SRC" ]] || { echo "missing $COMPOSE_SRC — run from a checkout of vps-management"; exit 1; }

echo "==> Installing Portainer stack to $STACK_DIR"
mkdir -p "$STACK_DIR"
install -m 0644 "$COMPOSE_SRC" "$STACK_DIR/docker-compose.yml"

echo "==> docker compose up -d"
docker compose -f "$STACK_DIR/docker-compose.yml" up -d

echo
echo "==> Portainer is up — bound to localhost ONLY (never expose 9443 publicly)."
echo "    - Open it from your laptop via SSH tunnel:"
echo "        ssh -L 9443:localhost:9443 ubuntu@<server-public-ip>   ->  https://localhost:9443"
echo "      Or, once the NetBird mesh is up, rebind to the mesh IP (see comments in"
echo "      $STACK_DIR/docker-compose.yml) and open https://<mesh-ip>:9443 from any peer."
echo "    - Create the admin user on first login."
echo "    - Add THIS repo as a Git stack (refs/heads/main, polling GitOps updates — no webhook):"
echo "      see portainer/README.md"
echo "    - Data lives in the 'portainer_data' volume — covered by scripts/backup-volumes.sh"
