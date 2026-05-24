#!/usr/bin/env bash
# Align WordPress admin password with the cluster secret (source of truth for CI E2E).
set -euo pipefail

namespace="${INTEGRATION_K8S_NAMESPACE:-dev}"
release="${INTEGRATION_HELM_RELEASE:-wordpress}"
user="${WORDPRESS_ADMIN_USER:-admin}"
password="${WORDPRESS_ADMIN_PASSWORD:-}"

if [ -z "${password}" ]; then
  echo "WORDPRESS_ADMIN_PASSWORD is not set; skipping admin password sync." >&2
  exit 0
fi

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found; skipping admin password sync." >&2
  exit 0
fi

pod="$(
  kubectl get pods -n "${namespace}" \
    -l "app.kubernetes.io/instance=${release}" \
    --field-selector=status.phase=Running \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true
)"
if [ -z "${pod}" ]; then
  echo "No running WordPress pod in ${namespace}; skipping admin password sync." >&2
  exit 1
fi

echo "[SYNC] Updating WordPress admin password for ${user} in ${namespace}/${pod}"
kubectl exec -n "${namespace}" "${pod}" -- \
  env WORDPRESS_ADMIN_PASSWORD="${password}" WORDPRESS_ADMIN_USER="${user}" \
  su -m www-data -s /bin/sh -c \
  'cd /var/www/html && wp user update "$WORDPRESS_ADMIN_USER" --user_pass="$WORDPRESS_ADMIN_PASSWORD" --skip-email'

echo "[SYNC] WordPress admin password synced"
