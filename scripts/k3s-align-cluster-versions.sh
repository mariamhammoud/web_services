#!/usr/bin/env bash
# Print k3s version skew and upgrade commands for each node (run from k8s-master).
set -euo pipefail

TARGET="${INSTALL_K3S_VERSION:-v1.35.5+k3s1}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "Run on k8s-master with kubectl (KUBECONFIG=/etc/rancher/k3s/k3s.yaml)" >&2
  exit 1
fi

echo "==> Node versions (target: ${TARGET})"
kubectl get nodes -o custom-columns=NAME:.metadata.name,VERSION:.status.nodeInfo.kubeletVersion,STATUS:.status.conditions[-1].type

echo ""
echo "Upgrade each node that is NOT on ${TARGET} (as root on that VM):"
echo ""
cat <<EOF
  cd ${ROOT}
  git pull origin dev   # optional
  export INSTALL_K3S_VERSION=${TARGET}
  bash scripts/k3s-upgrade-node.sh
EOF

echo ""
echo "Suggested order: workers first (102, 103, 105, 104), then master (101) last."
echo "Re-check: kubectl get nodes"
