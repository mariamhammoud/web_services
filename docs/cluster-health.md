# Cluster health fixes

Run on **k8s-master** (`kubectl` / `KUBECONFIG=/etc/rancher/k3s/k3s.yaml`).

## Quick check

```bash
cd ~/web_services
bash scripts/cluster-health-check.sh
bash scripts/verify-workload-scheduling.sh
```

After rejoining a worker or re-labeling nodes, reconcile scheduling:

```bash
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress k8s-worker-monitoring
kubectl label node k8s-worker-cicd role=cicd --overwrite
bash scripts/reschedule-workloads.sh
```

---

## 1. k3s version skew (monitoring on v1.35.5, others on v1.35.4)

**Goal:** all nodes on the same patch (recommend **v1.35.5+k3s1**).

```bash
bash scripts/k3s-align-cluster-versions.sh
```

On **each node** that is still on v1.35.4 (SSH as root):

```bash
cd ~/web_services
export INSTALL_K3S_VERSION=v1.35.5+k3s1
bash scripts/k3s-upgrade-node.sh
```

Order: workers **102, 103, 105, 104** first, **master 101** last.

Verify:

```bash
kubectl get nodes -o custom-columns=NAME:.metadata.name,VERSION:.status.nodeInfo.kubeletVersion
```

### k3s-agent: `Error: --server is required`

The agent lost its join URL/token (often after `curl ... sh -s - agent` **without** `K3S_URL` and `K3S_TOKEN`).

**On k8s-master** (root):

```bash
sudo bash scripts/k3s-print-join-token.sh
```

**On the worker** (replace `<TOKEN>` with the one line from above):

```bash
sudo systemctl stop k3s-agent
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<TOKEN>' \
  INSTALL_K3S_VERSION=v1.35.5+k3s1 \
  bash scripts/k3s-install-agent.sh
```

Keep `node-name` if you use a custom name:

```bash
echo 'node-name: k8s-worker-wordpress' | sudo tee /etc/rancher/k3s/config.yaml
# then run k3s-install-agent.sh as above (config merges with install)
```

Verify from master: `kubectl get node k8s-worker-wordpress`

### Worker upgraded as server (`Detected role: server`, `k3s.service` failed)

The upgrade script used to treat any `server/` directory as control-plane. On a **worker**, remove the mistaken server install and reinstall the **agent** with join env vars (token from `k3s-print-join-token.sh` on master):

```bash
sudo systemctl stop k3s k3s-agent 2>/dev/null || true
sudo /usr/local/bin/k3s-uninstall.sh 2>/dev/null || true   # removes mistaken k3s.service only
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<TOKEN>' \
  INSTALL_K3S_VERSION=v1.35.5+k3s1 \
  bash scripts/k3s-install-agent.sh
```

Then from master: `kubectl get node k8s-worker-mariadb`

### k3s-agent crash loop (`activating`, exit-code 1)

If `systemctl status k3s-agent` shows **auto-restart** and old containerd tasks in the cgroup, stop the service and clear stale processes before upgrading again.

On the **worker** (as root):

```bash
cd ~/web_services
bash scripts/k3s-restart-agent-clean.sh
```

If it still fails, read the error:

```bash
sudo journalctl -u k3s-agent -n 50 --no-pager
```

Then reinstall the target version and restart:

```bash
export INSTALL_K3S_VERSION=v1.35.5+k3s1
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${INSTALL_K3S_VERSION}" sh -s - agent
bash scripts/k3s-restart-agent-clean.sh
```

From **k8s-master**, cordon/drain before disruptive fixes on a worker (optional):

```bash
kubectl cordon k8s-worker-wordpress
kubectl drain k8s-worker-wordpress --ignore-daemonsets --delete-emptydir-data
# fix on the worker, then:
kubectl uncordon k8s-worker-wordpress
```

---

## 2. cert-manager restarts

Restarts after a **node or k3s reboot** (e.g. `restart-k3s-master` job) are normal if pods are **Running** now and restart count is not climbing.

If restarts keep increasing:

```bash
kubectl get pods -n cert-manager
kubectl logs -n cert-manager deploy/cert-manager --tail=80
kubectl logs -n cert-manager deploy/cert-manager-webhook --tail=80
kubectl get certificate -A
kubectl get challenge -A
```

**ClusterIssuer email** must be real in `k8s/cert-manager/cluster-issuer.yaml` (not `admin@example.com`), then:

```bash
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
```

**HTTP-01:** edge nginx must proxy `/.well-known/acme-challenge/` to ingress (see `k8s/README.md` TLS section).

---

## 3. WordPress and Argo CD

Already healthy if:

```bash
kubectl get pods -n argocd
kubectl get pods -n dev -l app.kubernetes.io/name=wordpress
kubectl get pods -n default -l app.kubernetes.io/name=wordpress
```

`dev` and `default` both running WordPress is expected if you use dev + prod/default namespaces.
