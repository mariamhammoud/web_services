#!/usr/bin/env bash
# File-level backup of the WordPress persistent volume (/var/www/html).
#
#   bash scripts/backup-wordpress-pvc.sh dev
#   bash scripts/backup-wordpress-pvc.sh prod
#
# Env: BACKUP_DIR, BACKUP_RETAIN_DAYS, WORDPRESS_DEPLOYMENT (default wordpress)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NS="${1:?namespace (e.g. dev or prod)}"
DEPLOY="${WORDPRESS_DEPLOYMENT:-wordpress}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT/backups/wordpress/$NS}"
RETAIN_DAYS="${BACKUP_RETAIN_DAYS:-14}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$BACKUP_DIR/wordpress-pvc.${STAMP}.tar.gz"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

POD="$(kubectl get pods -n "$NS" -l "app.kubernetes.io/name=${DEPLOY}" \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if [[ -z "$POD" ]]; then
  echo "WordPress pod not found in namespace $NS" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
echo "==> tar $NS/$POD:/var/www/html -> $OUT"
kubectl exec -n "$NS" "$POD" -- tar czf - -C /var/www/html . >"$OUT"

echo "==> Backup size: $(du -h "$OUT" | awk '{print $1}')"

if [[ "$RETAIN_DAYS" =~ ^[0-9]+$ ]] && [[ "$RETAIN_DAYS" -gt 0 ]]; then
  find "$BACKUP_DIR" -name 'wordpress-pvc.*.tar.gz' -type f -mtime "+${RETAIN_DAYS}" -delete 2>/dev/null || true
  echo "==> Pruned archives older than ${RETAIN_DAYS} days in $BACKUP_DIR"
fi

echo "Done: $OUT"
