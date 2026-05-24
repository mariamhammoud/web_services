#!/usr/bin/env bash
# Restore MariaDB from a gzip dump created by backup-mariadb.sh.
#
#   bash scripts/restore-mariadb.sh dev wordpress backups/mariadb/dev/wordpress.<timestamp>.sql.gz
#
# Env: MARIADB_POD, MARIADB_HOST, MARIADB_CLIENT_IMAGE
set -euo pipefail

NS="${1:?namespace where MariaDB pod runs}"
DB_NAME="${2:?database name}"
DUMP_FILE="${3:?path to .sql.gz backup}"
CLIENT_IMAGE="${MARIADB_CLIENT_IMAGE:-mariadb:11.4}"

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

mariadb_host() {
  if [[ -n "${MARIADB_HOST:-}" ]]; then
    printf '%s' "$MARIADB_HOST"
    return
  fi
  local release="${MARIADB_RELEASE:-wordpress}"
  printf '%s-mariadb.%s.svc.cluster.local' "$release" "$NS"
}

restore_in_pod() {
  local client_bin="$1"
  gunzip -c "$DUMP_FILE" | kubectl exec -i -n "$NS" "$POD" -- \
    "$client_bin" -uroot -p"${ROOT_PW}" "$DB_NAME"
}

restore_via_client_pod() {
  local host job stamp
  host="$(mariadb_host)"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  job="mariadb-restore-${stamp}"
  kubectl run "$job" -n "$NS" --restart=Never --image="$CLIENT_IMAGE" \
    --env="MYSQL_PWD=${ROOT_PW}" --command -- sleep 600
  kubectl wait --for=condition=Ready "pod/$job" -n "$NS" --timeout=120s
  gunzip -c "$DUMP_FILE" | kubectl exec -i -n "$NS" "$job" -- \
    mariadb -h "$host" -uroot "$DB_NAME"
  kubectl delete pod "$job" -n "$NS" --wait=false
}

echo "==> Restoring $DB_NAME into $NS/$POD from $DUMP_FILE"
echo "    WARNING: this overwrites data in database $DB_NAME"
read -r -p "Continue? [y/N] " confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
  echo "Aborted."
  exit 0
fi

client_cmd=""
for candidate in mariadb mysql; do
  if kubectl exec -n "$NS" "$POD" -- sh -c "command -v ${candidate}" >/dev/null 2>&1; then
    client_cmd="$candidate"
    break
  fi
done

if [[ -n "$client_cmd" ]]; then
  echo "    using ${client_cmd} in pod"
  restore_in_pod "$client_cmd"
else
  echo "    no client binary in pod; using temporary client pod (${CLIENT_IMAGE})"
  restore_via_client_pod
fi

echo "Done. Verify with: kubectl exec -n $NS $POD -- mariadb -uroot -p'***' -e 'SHOW TABLES IN $DB_NAME'"
