#!/usr/bin/env bash
# Set OS hostname (and k3s node-name) on a k3s agent via a privileged pod on that node.
# Usage: bash scripts/set-node-hostname-via-k8s.sh <k8s-node-name> <new-hostname>
#
# Example (node must already be Ready in kubectl get nodes):
#   bash scripts/set-node-hostname-via-k8s.sh k8s-worker-monitoring k8s-worker-monitoring
set -euo pipefail

NODE="${1:?k8s node name (kubectl get nodes)}"
NEW="${2:?new hostname}"

if ! kubectl get node "$NODE" &>/dev/null; then
  echo "Node $NODE not found. Join the VM to k3s first, or fix the node name." >&2
  exit 1
fi

POD="hostname-fix-${NEW//[^a-zA-Z0-9-]/-}"
kubectl delete pod "$POD" --ignore-not-found &>/dev/null

kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: ${POD}
  namespace: default
spec:
  nodeName: ${NODE}
  hostPID: true
  hostNetwork: true
  restartPolicy: Never
  containers:
    - name: fix
      image: ubuntu:22.04
      command:
        - chroot
        - /host
        - bash
        - -c
        - |
          set -eux
          hostnamectl set-hostname "${NEW}"
          if grep -q '^127.0.1.1' /etc/hosts; then
            sed -i "s/^127.0.1.1.*/127.0.1.1 ${NEW}/" /etc/hosts
          else
            echo "127.0.1.1 ${NEW}" >> /etc/hosts
          fi
          if systemctl is-active --quiet k3s-agent 2>/dev/null; then
            mkdir -p /etc/rancher/k3s
            printf '%s\n' "node-name: ${NEW}" > /etc/rancher/k3s/config.yaml
            systemctl restart k3s-agent
          fi
          hostname
          cat /etc/hostname
      securityContext:
        privileged: true
      volumeMounts:
        - name: host
          mountPath: /host
  volumes:
    - name: host
      hostPath:
        path: /
EOF

for _ in $(seq 1 30); do
  phase=$(kubectl get pod "$POD" -o jsonpath='{.status.phase}' 2>/dev/null || true)
  [[ "$phase" == "Succeeded" || "$phase" == "Failed" ]] && break
  sleep 2
done

kubectl logs "$POD" 2>&1 || true
kubectl delete pod "$POD" --ignore-not-found &>/dev/null

echo "Nodes:"
kubectl get nodes -o wide
