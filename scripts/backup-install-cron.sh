#!/usr/bin/env bash
# Install daily cron for MariaDB + WordPress PVC backups (run on k8s-master or admin host).
#
#   bash scripts/backup-install-cron.sh
#   BACKUP_OFFSITE_SYNC=1 bash scripts/backup-install-cron.sh   # also rsync to terraform-runner
#
# Env:
#   REPO, CRON_SCHEDULE (default 0 2 * * *), BACKUP_CRON_LOG
#   KUBECONFIG — auto-set to /etc/rancher/k3s/k3s.yaml if present and unset
#   BACKUP_OFFSITE_SYNC=1 — append backup-sync-offsite.sh after backup-all.sh
set -euo pipefail

REPO="${REPO:-$HOME/web_services}"
CRON_SCHEDULE="${CRON_SCHEDULE:-0 2 * * *}"
LOG_FILE="${BACKUP_CRON_LOG:-$REPO/backups/cron.log}"
MARKER="backup-all.sh (web_services)"
KCFG="${KUBECONFIG:-}"
if [[ -z "$KCFG" && -f /etc/rancher/k3s/k3s.yaml ]]; then
  KCFG="/etc/rancher/k3s/k3s.yaml"
fi

if [[ ! -f "$REPO/scripts/backup-all.sh" ]]; then
  echo "Repo not found at $REPO (set REPO=...)" >&2
  exit 1
fi

mkdir -p "$(dirname "$LOG_FILE")"

JOB="cd ${REPO}"
if [[ -n "$KCFG" ]]; then
  JOB="${JOB} && export KUBECONFIG=${KCFG}"
fi
JOB="${JOB} && bash scripts/backup-all.sh"
if [[ "${BACKUP_OFFSITE_SYNC:-}" == "1" ]]; then
  if [[ ! -f "$REPO/scripts/backup-sync-offsite.sh" ]]; then
    echo "backup-sync-offsite.sh missing" >&2
    exit 1
  fi
  JOB="${JOB} && bash scripts/backup-sync-offsite.sh"
  MARKER="${MARKER} + offsite"
fi
JOB="${JOB} >> ${LOG_FILE} 2>&1"

CRON_LINE="${CRON_SCHEDULE} ${JOB}  # ${MARKER}"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

crontab -l 2>/dev/null | grep -vF "${MARKER}" | grep -vF "backup-all.sh" | grep -vF "backup-sync-offsite.sh" >"$tmp" || true
echo "${CRON_LINE}" >>"$tmp"
crontab "$tmp"

echo "Installed crontab for $(whoami):"
crontab -l | grep -F "web_services" || crontab -l
echo ""
echo "Schedule: ${CRON_SCHEDULE} (server local time)"
echo "Log:      ${LOG_FILE}"
if [[ -n "$KCFG" ]]; then
  echo "KUBECONFIG: ${KCFG}"
fi
if [[ "${BACKUP_OFFSITE_SYNC:-}" == "1" ]]; then
  echo "Off-site:   enabled (backup-sync-offsite.sh after backup-all.sh)"
else
  echo "Off-site:   disabled (run BACKUP_OFFSITE_SYNC=1 to include terraform-runner rsync)"
fi
