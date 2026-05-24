#!/usr/bin/env bash
# Logical MariaDB backup (mariadb-dump / mysqldump) from the in-cluster StatefulSet.
#
#   bash scripts/backup-mariadb.sh dev wordpress
#   bash scripts/backup-mariadb.sh dev wordpress_prod
#
# Env: BACKUP_DIR, BACKUP_RETAIN_DAYS, MARIADB_POD, MARIADB_HOST, MARIADB_CLIENT_IMAGE
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NS="${1:?namespace where MariaDB pod runs (e.g. dev)}"
DB_NAME="${2:?database name (e.g. wordpress or wordpress_prod)}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT/backups/mariadb/$NS}"
RETAIN_DAYS="${BACKUP_RETAIN_DAYS:-14}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$BACKUP_DIR/${DB_NAME}.${STAMP}.sql.gz"
CLIENT_IMAGE="${MARIADB_CLIENT_IMAGE:-mariadb:11.4}"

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
  POD="wordpress-mariadb-0"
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

mariadb_host() {
  if [[ -n "${MARIADB_HOST:-}" ]]; then
    printf '%s' "$MARIADB_HOST"
    return
  fi
  local release="${MARIADB_RELEASE:-wordpress}"
  printf '%s-mariadb.%s.svc.cluster.local' "$release" "$NS"
}

dump_from_pod() {
  local dump_bin="$1"
  kubectl exec -n "$NS" "$POD" -- \
    "$dump_bin" -uroot -p"${ROOT_PW}" --single-transaction --routines --triggers "$DB_NAME"
}

dump_via_client_pod() {
  local host job
  host="$(mariadb_host)"
  job="mariadb-backup-${STAMP}"
  kubectl run "$job" -n "$NS" --restart=Never --image="$CLIENT_IMAGE" \
    --env="MYSQL_PWD=${ROOT_PW}" --command -- sleep 600
  kubectl wait --for=condition=Ready "pod/$job" -n "$NS" --timeout=120s
  kubectl exec -n "$NS" "$job" -- \
    mariadb-dump -h "$host" -uroot --single-transaction --routines --triggers "$DB_NAME"
  kubectl delete pod "$job" -n "$NS" --wait=false
}

mkdir -p "$BACKUP_DIR"
echo "==> dump $NS/$POD database=$DB_NAME -> $OUT"

dump_cmd=""
for candidate in mariadb-dump mysqldump; do
  if kubectl exec -n "$NS" "$POD" -- sh -c "command -v ${candidate}" >/dev/null 2>&1; then
    dump_cmd="$candidate"
    break
  fi
done

if [[ -n "$dump_cmd" ]]; then
  echo "    using ${dump_cmd} in pod"
  dump_from_pod "$dump_cmd" | gzip -c >"$OUT"
else
  echo "    no dump binary in pod; using temporary client pod (${CLIENT_IMAGE})"
  dump_via_client_pod | gzip -c >"$OUT"
fi

if [[ ! -s "$OUT" ]]; then
  echo "Backup file is empty: $OUT" >&2
  rm -f "$OUT"
  exit 1
fi

echo "==> Backup size: $(du -h "$OUT" | awk '{print $1}')"

if [[ "$RETAIN_DAYS" =~ ^[0-9]+$ ]] && [[ "$RETAIN_DAYS" -gt 0 ]]; then
  find "$BACKUP_DIR" -name "${DB_NAME}.*.sql.gz" -type f -mtime "+${RETAIN_DAYS}" -delete 2>/dev/null || true
  echo "==> Pruned dumps older than ${RETAIN_DAYS} days in $BACKUP_DIR"
fi

echo "Done: $OUT"
