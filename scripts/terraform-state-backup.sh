#!/usr/bin/env bash
# Backup terraform.tfstate (run on terraform-runner from terraform/ or repo root).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/terraform"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_DIR="${TF_BACKUP_DIR:-$TF_DIR/state-backups}"

if [[ ! -f "$TF_DIR/terraform.tfstate" ]]; then
  echo "No state file at $TF_DIR/terraform.tfstate" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
cp -a "$TF_DIR/terraform.tfstate" "$BACKUP_DIR/terraform.tfstate.$STAMP"
cp -a "$TF_DIR/terraform.tfstate" "$TF_DIR/terraform.tfstate.backup"

if [[ -f "$TF_DIR/.terraform.lock.hcl" ]]; then
  cp -a "$TF_DIR/.terraform.lock.hcl" "$BACKUP_DIR/.terraform.lock.hcl.$STAMP"
fi

echo "Backed up state:"
echo "  $BACKUP_DIR/terraform.tfstate.$STAMP"
echo "  $TF_DIR/terraform.tfstate.backup"
ls -la "$BACKUP_DIR"/terraform.tfstate.* 2>/dev/null | tail -5
