#!/usr/bin/env bash
# Logical MariaDB backup (mysqldump) from the in-cluster StatefulSet.
#
#   bash scripts/backup-mariadb.sh dev wordpress
#   bash scripts/backup-mariadb.sh dev wordpress_prod
#
# Env: BACKUP_DIR, BACKUP_RETAIN_DAYS, MARIADB_POD (override pod name)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NS="${1:?namespace where MariaDB pod runs (e.g. dev)}"
DB_NAME="${2:?database name (e.g. wordpress or wordpress_prod)}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT/backups/mariadb/$NS}"
RETAIN_DAYS="${BACKUP_RETAIN_DAYS:-14}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$BACKUP_DIR/${DB_NAME}.${STAMP}.sql.gz"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

POD="${MARIADB_POD:-}"
if [[ -z "$POD" ]]; then
  POD="$(kubectl get pods -n "$NS" -l app.kubernetes.io/component=mariadb \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
fi
if [[ -z "$POD" ]]; then
  POD="${MARIADB_POD:-wordpress-mariadb-0}"
fi

if ! kubectl get pod -n "$NS" "$POD" &>/dev/null; then
  echo "MariaDB pod not found: $NS/$POD" >&2
  exit 1
fi

SECRET="${MARIADB_SECRET:-wordpress-mariadb-secret}"
ROOT_PW="$(kubectl get secret -n "$NS" "$SECRET" \
  -o jsonpath='{.data.MARIADB_ROOT_PASSWORD}' 2>/dev/null | base64 -d || true)"
if [[ -z "$ROOT_PW" ]]; then
  echo "Could not read MARIADB_ROOT_PASSWORD from secret $NS/$SECRET" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
echo "==> mysqldump $NS/$POD database=$DB_NAME -> $OUT"
kubectl exec -n "$NS" "$POD" -- \
  mysqldump -uroot -p"${ROOT_PW}" --single-transaction --routines --triggers "$DB_NAME" \
  | gzip -c >"$OUT"

echo "==> Backup size: $(du -h "$OUT" | awk '{print $1}')"

if [[ "$RETAIN_DAYS" =~ ^[0-9]+$ ]] && [[ "$RETAIN_DAYS" -gt 0 ]]; then
  find "$BACKUP_DIR" -name "${DB_NAME}.*.sql.gz" -type f -mtime "+${RETAIN_DAYS}" -delete 2>/dev/null || true
  echo "==> Pruned dumps older than ${RETAIN_DAYS} days in $BACKUP_DIR"
fi

echo "Done: $OUT"
