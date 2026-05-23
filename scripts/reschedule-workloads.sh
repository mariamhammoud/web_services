#!/usr/bin/env bash
# Restart / sync workloads so nodeSelector role= labels take effect after node rejoin.
# Run on k8s-master. Safe: rolling/recreate per controller; Argo sync is read-only reconcile.
set -euo pipefail

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found. Run on k8s-master." >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> Ensure node labels"
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress k8s-worker-monitoring
kubectl label node k8s-worker-cicd role=cicd --overwrite 2>/dev/null || true

echo ""
echo "==> Argo CD sync (wordpress dev/prod, monitoring)"
if kubectl get ns argocd &>/dev/null && command -v argocd &>/dev/null; then
  for app in wordpress-dev wordpress-prod monitoring; do
    if kubectl get application.argoproj.io "$app" -n argocd &>/dev/null; then
      echo "  argocd app sync $app"
      argocd app sync "$app" --async || argocd app sync "$app" || true
    fi
  done
elif kubectl get application.argoproj.io -n argocd &>/dev/null; then
  echo "  (install argocd CLI or sync apps from UI: wordpress-dev, wordpress-prod, monitoring)"
  kubectl get application.argoproj.io -n argocd
else
  echo "  (no Argo Applications CRD — using kubectl rollout only)"
fi

rollout() {
  local ns="$1"
  local resource="$2"
  if kubectl get -n "$ns" "$resource" &>/dev/null; then
    echo "  kubectl rollout restart -n $ns $resource"
    kubectl rollout restart -n "$ns" "$resource"
    kubectl rollout status -n "$ns" "$resource" --timeout=300s || true
  fi
}

echo ""
echo "==> Rollout restart (applies nodeSelector from live manifests)"
rollout dev deployment/wordpress
rollout dev statefulset/wordpress-mariadb
rollout prod deployment/wordpress
rollout monitoring deployment/prometheus
rollout monitoring deployment/grafana
rollout monitoring deployment/kube-state-metrics
rollout monitoring deployment/blackbox-exporter
rollout argocd deployment/argocd-server
rollout argocd deployment/argocd-repo-server
rollout argocd deployment/argocd-applicationset-controller
rollout argocd statefulset/argocd-application-controller

echo ""
echo "==> Delete Pending pods (scheduler retry)"
kubectl get pods -A --field-selector=status.phase=Pending -o name 2>/dev/null | while read -r p; do
  echo "  kubectl delete $p"
  kubectl delete "$p" --wait=false
done

echo ""
echo "==> Verify"
bash scripts/verify-workload-scheduling.sh
