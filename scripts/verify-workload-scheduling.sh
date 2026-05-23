#!/usr/bin/env bash
# Verify pods run on nodes matching Helm/K8s nodeSelector role= labels.
# Run on k8s-master (kubectl). Labels: bash scripts/k3s-label-nodes.sh
set -euo pipefail

FAIL=0

warn() { echo "WARN: $*" >&2; FAIL=1; }
ok() { echo "OK: $*"; }

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found. Run on k8s-master." >&2
  exit 1
fi

echo "========== Node labels (role) =========="
kubectl get nodes -L role

check_pods() {
  local desc="$1"
  local ns="$2"
  local selector="$3"
  local want_role="$4"

  local pods
  pods="$(kubectl get pods -n "$ns" -l "$selector" -o json 2>/dev/null || echo '{"items":[]}')"
  local count
  count="$(echo "$pods" | python3 -c "import json,sys; print(len(json.load(sys.stdin).get('items',[])))")"
  if [[ "$count" -eq 0 ]]; then
    echo "  (skip $desc — no pods in $ns)"
    return 0
  fi

  echo ""
  echo "========== $desc (want node role=$want_role) =========="
  kubectl get pods -n "$ns" -l "$selector" -o wide 2>/dev/null || true

  local bad
  bad="$(echo "$pods" | python3 -c "
import json, sys
want = sys.argv[1]
data = json.load(sys.stdin)
nodes = {i['metadata']['name']: (i.get('metadata',{}).get('labels') or {}).get('role','')
         for i in json.loads(__import__('subprocess').check_output(
             ['kubectl','get','nodes','-o','json'], text=True))['items']}
bad = []
for p in data.get('items', []):
    phase = p.get('status', {}).get('phase', '')
    name = p['metadata']['name']
    node = p.get('spec', {}).get('nodeName') or ''
    if phase == 'Pending':
        bad.append(f'{name}: Pending on node={node or \"<none>\"}')
        continue
    if not node:
        continue
    got = nodes.get(node, '')
    if got != want:
        bad.append(f'{name}: on {node} (role={got or \"<none>\"}, want {want})')
if bad:
    print(chr(10).join(bad))
" "$want_role" 2>/dev/null || true)"

  if [[ -n "$bad" ]]; then
    warn "$desc — misplaced or Pending:"
    echo "$bad" | sed 's/^/    /'
  else
    ok "$desc scheduled on role=$want_role"
  fi
}

check_pods "Dev WordPress" "dev" "app.kubernetes.io/name=wordpress" "wordpress"
check_pods "Dev MariaDB" "dev" "app.kubernetes.io/component=mariadb" "mariadb"
check_pods "Prod WordPress" "prod" "app.kubernetes.io/name=wordpress" "wordpress"
check_pods "Monitoring Prometheus" "monitoring" "app.kubernetes.io/name=prometheus" "monitoring"
check_pods "Monitoring Grafana" "monitoring" "app.kubernetes.io/name=grafana" "monitoring"
check_pods "Argo CD server" "argocd" "app.kubernetes.io/name=argocd-server" "cicd"

echo ""
echo "========== Pending pods (all namespaces) =========="
PENDING="$(kubectl get pods -A --field-selector=status.phase=Pending --no-headers 2>/dev/null || true)"
if [[ -n "$PENDING" ]]; then
  warn "Pods still Pending:"
  echo "$PENDING" | sed 's/^/    /'
  echo "  Fix: bash scripts/reschedule-workloads.sh"
else
  ok "No Pending pods"
fi

echo ""
if [[ "$FAIL" -eq 0 ]]; then
  echo "Scheduling check passed."
  exit 0
fi
echo "Scheduling check reported issues — run: bash scripts/reschedule-workloads.sh"
exit 1
