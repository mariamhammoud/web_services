#!/usr/bin/env bash
# Install daily cron for terraform state backup (run as vm on terraform-runner).
#
#   bash scripts/terraform-state-backup-install-cron.sh
#
set -euo pipefail

REPO="${REPO:-$HOME/web_services}"
CRON_SCHEDULE="${CRON_SCHEDULE:-0 3 * * *}"
LOG_FILE="${TF_BACKUP_CRON_LOG:-$REPO/terraform/state-backups/cron.log}"
MARKER="terraform-state-backup.sh (web_services)"

if [[ ! -f "$REPO/scripts/terraform-state-backup.sh" ]]; then
  echo "Repo not found at $REPO (set REPO=...)" >&2
  exit 1
fi

mkdir -p "$(dirname "$LOG_FILE")"

CRON_LINE="${CRON_SCHEDULE} cd ${REPO} && bash scripts/terraform-state-backup.sh >> ${LOG_FILE} 2>&1"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# Keep existing crontab entries except our backup job (idempotent).
crontab -l 2>/dev/null | grep -vF "${MARKER}" | grep -vF "terraform-state-backup.sh" >"$tmp" || true
echo "${CRON_LINE}  # ${MARKER}" >>"$tmp"
crontab "$tmp"

echo "Installed crontab for $(whoami):"
crontab -l | grep -F "${MARKER}" || crontab -l
echo ""
echo "Schedule: ${CRON_SCHEDULE} (server local time)"
echo "Log:      ${LOG_FILE}"
