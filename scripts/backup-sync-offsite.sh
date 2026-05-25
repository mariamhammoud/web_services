#!/usr/bin/env bash
# Rsync local backups/ to terraform-runner (or another host) for off-site retention.
#
#   bash scripts/backup-sync-offsite.sh
#
# Requires passwordless SSH from this host to the remote (see backup-setup-offsite.sh).
#
# Env:
#   REPO                  — repo root (default: parent of scripts/)
#   BACKUP_OFFSITE_HOST   — rsync target (default: vm@192.168.100.40)
#   BACKUP_OFFSITE_PATH   — remote directory (default: ~/web_services-backups)
#   BACKUP_OFFSITE_RETAIN_DAYS — prune old files on remote (default: 30; 0 = skip prune)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${BACKUP_SRC:-$ROOT/backups}"
HOST="${BACKUP_OFFSITE_HOST:-vm@192.168.100.40}"
DEST="${BACKUP_OFFSITE_PATH:-~/web_services-backups}"
RETAIN_DAYS="${BACKUP_OFFSITE_RETAIN_DAYS:-30}"

if [[ ! -d "$SRC" ]]; then
  echo "No backup directory at $SRC — run backup-all.sh first" >&2
  exit 1
fi

if ! command -v rsync >/dev/null 2>&1; then
  echo "rsync not found" >&2
  exit 1
fi

echo "==> Ensure remote directory exists: ${HOST}:${DEST}"
ssh -o BatchMode=yes -o ConnectTimeout=10 "$HOST" "mkdir -p ${DEST}"

echo "==> Rsync ${SRC}/ -> ${HOST}:${DEST}/"
rsync -avz --partial "${SRC}/" "${HOST}:${DEST}/"

if [[ "$RETAIN_DAYS" =~ ^[0-9]+$ ]] && [[ "$RETAIN_DAYS" -gt 0 ]]; then
  echo "==> Prune remote files older than ${RETAIN_DAYS} days under ${DEST}"
  ssh -o BatchMode=yes "$HOST" "find ${DEST} -type f \\( -name '*.sql.gz' -o -name '*.tar.gz' \\) -mtime +${RETAIN_DAYS} -delete 2>/dev/null || true"
fi

echo "==> Remote backup listing (latest 8 files)"
ssh -o BatchMode=yes "$HOST" "find ${DEST} -type f \\( -name '*.sql.gz' -o -name '*.tar.gz' \\) -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -8 | cut -d' ' -f2- || ls -laR ${DEST} 2>/dev/null | tail -20"

echo "Done: off-site copy at ${HOST}:${DEST}"
