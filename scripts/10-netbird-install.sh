#!/usr/bin/env bash
# 10-netbird-install.sh <netbird.yourdomain.com> [letsencrypt-email]
# Wraps the official NetBird self-hosted quickstart (getting-started.sh).
# Current quickstarts ship a single netbird-server container with an EMBEDDED IdP
# (local users) — the old Zitadel-based getting-started-with-zitadel.sh is legacy.
# Prereqs: 00-base-setup.sh done; DNS A record for $1 pointing at this host;
#          ports 443/tcp + 3478/udp publicly reachable (80/tcp optional, HTTP->HTTPS redirect only).
set -euo pipefail

DOMAIN="${1:?usage: $0 netbird.yourdomain.com [letsencrypt-email]}"
LE_EMAIL="${2:-}"
INSTALL_DIR=/opt/netbird

mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# getting-started.sh (NetBird >= v0.77.1) reads these instead of prompting.
export NETBIRD_DOMAIN="$DOMAIN"
if [[ -n "$LE_EMAIL" ]]; then
  export NETBIRD_LETSENCRYPT_EMAIL="$LE_EMAIL"
fi

curl -fsSL https://github.com/netbirdio/netbird/releases/latest/download/getting-started.sh -o install.sh

echo "==> Script downloaded to $INSTALL_DIR/install.sh — review it, then it will be executed."
less "$INSTALL_DIR/install.sh" || true
read -r -p "Run install for ${DOMAIN}? [y/N] " ans
[[ "$ans" =~ ^[Yy]$ ]] || { echo "aborted"; exit 1; }

echo
echo "==> When the quickstart prompts you:"
echo "    - Reverse proxy:      choose [0] Traefik (default — included in the compose stack)"
echo "    - NetBird Proxy:      answer N (optional exposure service — not used here)"
echo "    - CrowdSec:           answer N (optional — not used here)"
echo

bash "$INSTALL_DIR/install.sh"

echo
echo "==> NetBird is up at https://${DOMAIN}"
echo "    - Open https://${DOMAIN} — you are redirected to /setup to create the FIRST admin user."
echo "      (The embedded IdP starts empty; no credentials are printed by the installer anymore.)"
echo "    - Create a reusable SETUP KEY: Dashboard -> Setup Keys -> Add (groups: 'servers')."
echo "    - Enrol this host itself:  curl -fsSL https://pkgs.netbird.io/install.sh | sh && netbird up --setup-key <KEY>"
echo "    - Enrol project VMs and your laptop the same way."
echo "    - Post-install: back up $INSTALL_DIR (config.yaml, docker-compose.yml, .env, certs) — see scripts/backup-volumes.sh"
