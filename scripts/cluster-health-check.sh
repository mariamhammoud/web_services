#!/usr/bin/env bash
# Cluster health: node versions, cert-manager, TLS certificates, core apps.
# Run on k8s-master with kubectl access.
set -euo pipefail

FAIL=0

warn() {
  echo "WARN: $*" >&2
  FAIL=1
}

ok() {
  echo "OK: $*"
}

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found. Run on k8s-master." >&2
  exit 1
fi

echo "========== Nodes =========="
kubectl get nodes -o wide
VERSIONS="$(kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.nodeInfo.kubeletVersion}{"\n"}{end}')"
UNIQUE="$(echo "$VERSIONS" | awk '{print $2}' | sort -u | wc -l)"
if [[ "$UNIQUE" -gt 1 ]]; then
  warn "k3s/kubelet version skew detected:"
  echo "$VERSIONS"
  echo "  Fix: bash scripts/k3s-align-cluster-versions.sh"
else
  ok "All nodes on same kubelet version"
fi

echo ""
echo "========== cert-manager =========="
kubectl get pods -n cert-manager -o wide
for pod in cert-manager cert-manager-webhook cert-manager-cainjector; do
  restarts="$(kubectl get pods -n cert-manager -l app.kubernetes.io/name="${pod}" -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || \
    kubectl get pods -n cert-manager --no-headers 2>/dev/null | awk -v p="$pod" '$1 ~ p {print $4}' | head -1)"
  if [[ -n "${restarts:-}" && "${restarts}" != "0" ]]; then
    warn "cert-manager pod $pod restartCount=$restarts (often OK after node reboot; check logs if increasing)"
  fi
done

echo ""
echo "========== Certificates (all namespaces) =========="
if ! kubectl get crd certificates.cert-manager.io &>/dev/null; then
  warn "cert-manager CRD not found — install cert-manager first"
else
  kubectl get certificate -A 2>/dev/null || true
  NOT_READY="$(kubectl get certificate -A -o json 2>/dev/null | python3 -c "
import json,sys
d=json.load(sys.stdin)
bad=[]
for i in d.get('items',[]):
  ready=False
  for c in i.get('status',{}).get('conditions',[]):
    if c.get('type')=='Ready' and c.get('status')=='True':
      ready=True
  if not ready:
    bad.append(f\"{i['metadata']['namespace']}/{i['metadata']['name']}\")
print('\n'.join(bad))
" 2>/dev/null || true)"
  if [[ -n "$NOT_READY" ]]; then
    warn "Certificates not Ready:"
    echo "$NOT_READY"
    echo "  kubectl describe certificate -n <ns> <name>"
    echo "  kubectl describe challenge -n <ns>"
  else
    ok "All certificates Ready (or none issued yet)"
  fi
fi

echo ""
echo "========== Core apps =========="
kubectl get pods -n argocd --no-headers 2>/dev/null | awk '$3!="Running" && $3!="Completed" {print "argocd: "$0; bad=1} END{exit bad+0}' && ok "argocd pods Running" || warn "argocd pods not all Running"
kubectl get pods -n ingress-nginx --no-headers 2>/dev/null | awk '$3!="Running" {print "ingress: "$0; bad=1} END{exit bad+0}' && ok "ingress-nginx Running" || warn "ingress-nginx not Running"
for ns in dev prod default; do
  if kubectl get ns "$ns" &>/dev/null; then
    wp="$(kubectl get pods -n "$ns" -l app.kubernetes.io/name=wordpress --no-headers 2>/dev/null | head -1)"
    if [[ -n "$wp" ]]; then
      echo "  wordpress ($ns): $wp"
    fi
  fi
done

echo ""
if [[ "$FAIL" -eq 0 ]]; then
  echo "Health check passed (review any WARN above)."
  exit 0
fi
echo "Health check reported warnings — see messages above."
exit 1
