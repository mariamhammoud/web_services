#!/usr/bin/env bash
# One-time setup: SSH key to terraform-runner + test off-site rsync.
#
# Run on k8s-master (where backups are created):
#   bash scripts/backup-setup-offsite.sh
#
# Env: BACKUP_OFFSITE_HOST (default vm@192.168.100.40)
set -euo pipefail

HOST="${BACKUP_OFFSITE_HOST:-vm@192.168.100.40}"
KEY="${HOME}/.ssh/id_ed25519"
PUB="${KEY}.pub"

echo "==> Off-site target: ${HOST}"

if [[ ! -f "$PUB" ]]; then
  echo "==> Generating SSH key at ${KEY}"
  ssh-keygen -t ed25519 -f "$KEY" -N "" -C "k8s-master-backup@$(hostname -s)"
else
  echo "==> Using existing key ${PUB}"
fi

echo ""
echo "==> Copy public key to ${HOST} (enter remote password if prompted)"
ssh-copy-id -i "$PUB" -o ConnectTimeout=10 "$HOST"

echo ""
echo "==> Test SSH (batch mode)"
ssh -o BatchMode=yes -o ConnectTimeout=10 "$HOST" "hostname; mkdir -p ~/web_services-backups && echo OK"

echo ""
echo "==> Test rsync (dry run)"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rsync -avzn "${ROOT}/backups/" "${HOST}:~/web_services-backups/" || {
  echo "Dry run failed — create backups first: bash scripts/backup-all.sh" >&2
  exit 1
}

echo ""
echo "Setup complete. Next:"
echo "  BACKUP_OFFSITE_SYNC=1 bash scripts/backup-install-cron.sh"
