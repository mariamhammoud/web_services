#!/usr/bin/env bash
# Remove Argo CD resources left from "kubectl apply -f install.yaml" so Helm can install cleanly.
# Does not touch dev/prod WordPress namespaces. Run where kubectl reaches the cluster.
set -euo pipefail

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

ARGOCD_VERSION="${ARGOCD_VERSION:-v2.13.2}"
MANIFEST_URL="https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

echo "Deleting Argo CD namespace (if present)..."
kubectl delete namespace argocd --ignore-not-found --wait --timeout=180s 2>/dev/null || true

echo "Deleting install manifest resources (cluster + namespaced)..."
kubectl delete -f "${MANIFEST_URL}" --ignore-not-found --wait=false 2>/dev/null || true

echo "Deleting argoproj CRDs..."
kubectl get crd -o name 2>/dev/null | grep argoproj.io | xargs -r kubectl delete --wait=false 2>/dev/null || true

echo "Deleting leftover argocd ClusterRoles / ClusterRoleBindings..."
kubectl get clusterrole,clusterrolebinding -o name 2>/dev/null | grep argocd | xargs -r kubectl delete --ignore-not-found 2>/dev/null || true

echo "Deleting leftover webhooks (if any)..."
kubectl get validatingwebhookconfiguration,mutatingwebhookconfiguration -o name 2>/dev/null \
  | grep argocd | xargs -r kubectl delete --ignore-not-found 2>/dev/null || true

echo "Done. Wait a few seconds, then:"
echo "  helm upgrade --install argocd argo/argo-cd -n argocd --create-namespace -f k8s/argocd/values.yaml --wait"
