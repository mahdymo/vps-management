#!/usr/bin/env bash
# 00-base-setup.sh — base provisioning for Ubuntu 24.04 (aarch64) on OCI A1.Flex
# Run as root (or with sudo) on a fresh instance.
set -euo pipefail

echo "==> apt update/upgrade"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade
apt-get -y install ca-certificates curl gnupg jq ufw fail2ban unattended-upgrades

echo "==> Docker (official repo, arm64)"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

echo "==> Firewall (ufw). NOTE: mirror these in the OCI security list / NSG."
# SSH: restrict to your home IP if static; otherwise leave open until NetBird mesh is up, then `ufw delete allow 22/tcp`
ufw allow 22/tcp comment 'SSH - restrict or remove after NetBird is up'
# NetBird
ufw allow 80/tcp  comment 'HTTP -> HTTPS redirect'
ufw allow 443/tcp comment 'NetBird dashboard/management/signal + ACME TLS-ALPN-01'
ufw allow 3478/udp comment 'NetBird STUN'
ufw allow 49152:65535/udp comment 'NetBird TURN relay'
# Wazuh agent ports (1514/1515) are NOT opened here — they bind to the NetBird mesh IP only.
ufw --force enable
ufw status verbose

echo "==> fail2ban (sshd)"
systemctl enable --now fail2ban

echo "==> Automatic security updates"
dpkg-reconfigure -plow unattended-upgrades || true

echo "==> Done. Next: point DNS at this host, then run 10-netbird-install.sh <your.domain>"
