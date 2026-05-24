#!/usr/bin/env bash
# Restore MariaDB from a gzip mysqldump created by backup-mariadb.sh.
#
#   bash scripts/restore-mariadb.sh dev wordpress backups/mariadb/dev/wordpress.<timestamp>.sql.gz
#
set -euo pipefail

NS="${1:?namespace where MariaDB pod runs}"
DB_NAME="${2:?database name}"
DUMP_FILE="${3:?path to .sql.gz backup}"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi
if [[ ! -f "$DUMP_FILE" ]]; then
  echo "Backup file not found: $DUMP_FILE" >&2
  exit 1
fi

POD="${MARIADB_POD:-wordpress-mariadb-0}"
SECRET="${MARIADB_SECRET:-wordpress-mariadb-secret}"
ROOT_PW="$(kubectl get secret -n "$NS" "$SECRET" \
  -o jsonpath='{.data.MARIADB_ROOT_PASSWORD}' | base64 -d)"

echo "==> Restoring $DB_NAME into $NS/$POD from $DUMP_FILE"
echo "    WARNING: this overwrites data in database $DB_NAME"
read -r -p "Continue? [y/N] " confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
  echo "Aborted."
  exit 0
fi

gunzip -c "$DUMP_FILE" | kubectl exec -i -n "$NS" "$POD" -- \
  mysql -uroot -p"${ROOT_PW}" "$DB_NAME"

echo "Done. Verify with: kubectl exec -n $NS $POD -- mysql -uroot -p'***' -e 'SHOW TABLES IN $DB_NAME'"
