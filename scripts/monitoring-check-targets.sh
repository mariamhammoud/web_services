#!/usr/bin/env bash
# Quick check: Prometheus targets and ingress-nginx / Argo metrics Services.
# Run on k8s-master or cicd with KUBECONFIG set.
set -euo pipefail

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

echo "==> ingress-nginx controller pods (expect metrics on :10254)"
kubectl get pods -A -l app.kubernetes.io/name=ingress-nginx,app.kubernetes.io/component=controller -o wide 2>/dev/null || \
  echo "    (none found — install ingress-nginx or adjust prometheus ingress-nginx job)"

echo ""
echo "==> Argo CD metrics Services (argocd namespace)"
kubectl get svc -n argocd -o custom-columns=NAME:.metadata.name,ANNOTATIONS:.metadata.annotations 2>/dev/null | \
  grep -E 'NAME|metrics|808' || kubectl get svc -n argocd 2>/dev/null || echo "    argocd namespace not found"

echo ""
echo "==> blackbox-exporter"
kubectl get deploy,svc -n monitoring -l app.kubernetes.io/name=blackbox-exporter 2>/dev/null || true

echo ""
echo "==> Open in browser: http://192.168.100.30:9090/targets"
echo "    Expect UP: blackbox-wordpress, ingress-nginx (if controller exists), kubernetes-services (Argo metrics)"
