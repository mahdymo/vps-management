#!/usr/bin/env bash
# backup-volumes.sh — restic backup of all persistent state to OCI Object Storage (S3-compatible).
# OCI Always Free includes 20 GB object storage — plenty for configs + Portainer + small indexes.
#
# Setup (once):
#   1. OCI Console → Object Storage → Create bucket (e.g. "vps-backups")
#   2. Identity → your user → Customer Secret Keys → generate S3 keypair
#   3. sudo apt install restic
#   4. Create /root/.restic-env (chmod 600) with the values below, then:
#        source /root/.restic-env && restic init
#   5. Cron: 17 3 * * * /opt/vps-management/scripts/backup-volumes.sh >> /var/log/backup.log 2>&1
#
# Rebuild path after Oracle reclaims the instance:
#   source /root/.restic-env && restic restore latest --target /

set -euo pipefail
source /root/.restic-env   # defines the four vars below

: "${AWS_ACCESS_KEY_ID:?missing}"         # OCI customer secret key - access key
: "${AWS_SECRET_ACCESS_KEY:?missing}"     # OCI customer secret key - secret
: "${RESTIC_PASSWORD:?missing}"           # restic repo encryption password
: "${RESTIC_REPOSITORY:?missing}"         # s3:https://<namespace>.compat.objectstorage.<region>.oraclecloud.com/<bucket>

echo "==> $(date -Is) backup start"

# Stop nothing — restic reads live volumes fine for config data.
# (For Wazuh indexer consistency, snapshots are enough at this scale.)
restic backup \
  /opt/netbird \
  /opt/stacks \
  /var/lib/docker/volumes/portainer_portainer_data \
  /etc/ufw \
  --exclude-caches \
  --tag nightly

echo "==> pruning"
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune

echo "==> $(date -Is) backup done"
