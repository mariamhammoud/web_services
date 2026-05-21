#!/usr/bin/env bash
# Label workload nodes for Helm nodeSelectors (dev MariaDB / WordPress).
# Run anywhere kubectl can reach the cluster (e.g. from repo on k8s-master).
#
# Usage:
#   bash scripts/k3s-label-nodes.sh [MARIADB_NODE_NAME] [WORDPRESS_NODE_NAME] [MONITORING_NODE_NAME]
# Defaults match k8s/README.md. Optional third arg labels role=monitoring (omit to skip).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MARIADB_NODE="${1:-k8s-worker-mariadb}"
WORDPRESS_NODE="${2:-k8s-worker-wordpress}"
MONITORING_NODE="${3:-}"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found in PATH" >&2
  exit 1
fi

kubectl label node "${MARIADB_NODE}" role=mariadb --overwrite
kubectl label node "${WORDPRESS_NODE}" role=wordpress --overwrite

msg="Labeled ${MARIADB_NODE}=role=mariadb, ${WORDPRESS_NODE}=role=wordpress"
if [[ -n "${MONITORING_NODE}" ]]; then
  kubectl label node "${MONITORING_NODE}" role=monitoring --overwrite
  msg+=", ${MONITORING_NODE}=role=monitoring"
fi
echo "$msg"
