#!/usr/bin/env bash
# Install daily cron for MariaDB + WordPress PVC backups (run on k8s-master or admin host).
#
#   bash scripts/backup-install-cron.sh
#
set -euo pipefail

REPO="${REPO:-$HOME/web_services}"
CRON_SCHEDULE="${CRON_SCHEDULE:-0 2 * * *}"
LOG_FILE="${BACKUP_CRON_LOG:-$REPO/backups/cron.log}"
MARKER="backup-all.sh (web_services)"

if [[ ! -f "$REPO/scripts/backup-all.sh" ]]; then
  echo "Repo not found at $REPO (set REPO=...)" >&2
  exit 1
fi

mkdir -p "$(dirname "$LOG_FILE")"

CRON_LINE="${CRON_SCHEDULE} cd ${REPO} && bash scripts/backup-all.sh >> ${LOG_FILE} 2>&1"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

crontab -l 2>/dev/null | grep -vF "${MARKER}" | grep -vF "backup-all.sh" >"$tmp" || true
echo "${CRON_LINE}  # ${MARKER}" >>"$tmp"
crontab "$tmp"

echo "Installed crontab for $(whoami):"
crontab -l | grep -F "${MARKER}" || crontab -l
echo ""
echo "Schedule: ${CRON_SCHEDULE} (server local time)"
echo "Log:      ${LOG_FILE}"
