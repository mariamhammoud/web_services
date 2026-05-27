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
echo "==> alertmanager (email alerts; needs Secret alertmanager-smtp)"
kubectl get deploy,svc -n monitoring -l app.kubernetes.io/name=alertmanager 2>/dev/null || true
kubectl get secret -n monitoring alertmanager-smtp 2>/dev/null || \
  echo "    WARN: Secret alertmanager-smtp missing — cp k8s/monitoring/examples/alertmanager-smtp.secret.example.yaml"

echo ""
echo "==> node-exporter on terraform-runner (192.168.100.40:9100)"
if command -v curl >/dev/null 2>&1; then
  if curl -sf --max-time 3 http://192.168.100.40:9100/metrics >/dev/null 2>&1; then
    echo "    OK: metrics reachable from this host"
  else
    echo "    WARN: cannot reach :9100 — on terraform-runner run: sudo bash scripts/install-node-exporter-terraform-vm.sh"
  fi
else
  echo "    (install node-exporter on terraform-runner; see docs/monitoring-integration.md)"
fi

echo ""
echo "==> Open in browser: http://192.168.100.30:9090/targets"
echo "    Expect UP: node-exporter-external, blackbox-wordpress, blackbox-exporter, alertmanager, ingress-nginx, kubernetes-services (Argo)"
echo "    Alerts: docs/alerting.md — Prometheus → http://192.168.100.30:9090/alerts , Alertmanager → :9093"
