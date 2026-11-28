#!/usr/bin/env bash
# 10-netbird-install.sh <netbird.yourdomain.com>
# Wraps the official NetBird self-hosted quickstart.
# Prereqs: 00-base-setup.sh done; DNS A record for $1 pointing at this host; ports 80/443/3478 open.
set -euo pipefail

DOMAIN="${1:?usage: $0 netbird.yourdomain.com}"
INSTALL_DIR=/opt/netbird

mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

export NETBIRD_DOMAIN="$DOMAIN"
curl -fsSL https://github.com/netbirdio/netbird/releases/latest/download/getting-started-with-zitadel.sh -o install.sh

echo "==> Script downloaded to $INSTALL_DIR/install.sh — review it, then it will be executed."
less "$INSTALL_DIR/install.sh" || true
read -r -p "Run install for ${DOMAIN}? [y/N] " ans
[[ "$ans" =~ ^[Yy]$ ]] || { echo "aborted"; exit 1; }

bash "$INSTALL_DIR/install.sh"

echo
echo "==> NetBird is up at https://${DOMAIN}"
echo "    - Log in with the credentials printed above and change the admin password."
echo "    - Create a reusable SETUP KEY: Dashboard -> Setup Keys -> Add (groups: 'servers')."
echo "    - Enrol this host itself:  curl -fsSL https://pkgs.netbird.io/install.sh | sh && netbird up --setup-key <KEY>"
echo "    - Enrol project VMs and your laptop the same way."
echo "    - Post-install: back up $INSTALL_DIR (config, compose, certs) — see scripts/backup-volumes.sh"
