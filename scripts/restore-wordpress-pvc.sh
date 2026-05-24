#!/usr/bin/env bash
# Restore WordPress files from a tar.gz created by backup-wordpress-pvc.sh.
#
#   bash scripts/restore-wordpress-pvc.sh prod backups/wordpress/prod/wordpress-pvc.<timestamp>.tar.gz
#
# Scales the deployment to 0 so the RWO volume is not mounted by two pods.
set -euo pipefail

NS="${1:?namespace (e.g. dev or prod)}"
ARCHIVE="${2:?path to wordpress-pvc.<timestamp>.tar.gz}"
DEPLOY="${WORDPRESS_DEPLOYMENT:-wordpress}"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi
if [[ ! -f "$ARCHIVE" ]]; then
  echo "Archive not found: $ARCHIVE" >&2
  exit 1
fi

echo "==> Scaling $NS/$DEPLOY to 0"
kubectl scale deployment/"$DEPLOY" -n "$NS" --replicas=0
kubectl wait --for=delete pod -n "$NS" -l "app.kubernetes.io/name=${DEPLOY}" --timeout=120s || true

POD="restore-$(date +%s)"
PVC="${DEPLOY}-wordpress-pvc"

echo "==> Restore pod $POD mounting PVC $PVC"
kubectl run "$POD" -n "$NS" --restart=Never \
  --image=busybox:1.36 \
  --overrides="$(cat <<EOF
{
  "spec": {
    "containers": [{
      "name": "restore",
      "image": "busybox:1.36",
      "command": ["sleep", "600"],
      "volumeMounts": [{
        "name": "data",
        "mountPath": "/var/www/html"
      }]
    }],
    "volumes": [{
      "name": "data",
      "persistentVolumeClaim": {"claimName": "${PVC}"}
    }]
  }
}
EOF
)"

kubectl wait --for=condition=Ready pod/"$POD" -n "$NS" --timeout=120s
kubectl exec -n "$NS" "$POD" -- sh -c 'rm -rf /var/www/html/* /var/www/html/.[!.]* 2>/dev/null || true'
cat "$ARCHIVE" | kubectl exec -i -n "$NS" "$POD" -- tar xzf - -C /var/www/html
kubectl delete pod "$POD" -n "$NS" --wait=true

echo "==> Scaling $NS/$DEPLOY back to 1"
kubectl scale deployment/"$DEPLOY" -n "$NS" --replicas=1
kubectl rollout status deployment/"$DEPLOY" -n "$NS" --timeout=300s

echo "Done."
