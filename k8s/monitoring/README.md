# Monitoring on Kubernetes

Prometheus and Grafana for the k3s cluster, scheduled on the monitoring worker (`k8s-worker-monitoring`, `role=monitoring`).

Config and Grafana provisioning live under `monitoring/`; this directory adds Deployments, Services, PVCs, and RBAC.

## Prerequisites

- k3s cluster with a node labeled `role=monitoring` (see below)
- `kubectl` on an **admin** host (not required on `k8s-worker-monitoring`)
- Grafana admin `Secret` (required before Grafana starts)

### Where to run `kubectl`

The monitoring VM only runs workloads (k3s agent). It does **not** ship with `kubectl` or a kubeconfig.

Run cluster commands from **`k8s-master`** or **`k8s-worker-cicd`**:

```bash
# On k8s-master (control plane):
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# On k8s-worker-cicd (CI / admin):
export KUBECONFIG=/opt/argocd/kubeconfig   # or ~/.kube/config → https://192.168.100.10:6443
```

Then `kubectl get nodes` should list all nodes **Ready**.

## 1. Label the monitoring node

From **master** or **cicd** (with `KUBECONFIG` set as above):

```bash
kubectl label node k8s-worker-monitoring role=monitoring --overwrite
```

Or from the repo on that admin host:

```bash
cd ~/web_services
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress k8s-worker-monitoring
```

## 2. Create Grafana credentials

```bash
cp k8s/monitoring/examples/grafana-admin.secret.example.yaml /tmp/grafana-admin.secret.yaml
# Edit admin-password, then:
kubectl apply -f /tmp/grafana-admin.secret.yaml
rm /tmp/grafana-admin.secret.yaml
```

## 3. Deploy

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring get pods,svc,pvc
```

## Access

**Port-forward (no Ingress):**

```bash
kubectl -n monitoring port-forward svc/grafana 3000:3000
kubectl -n monitoring port-forward svc/prometheus 9090:9090
```

| Service    | URL (via port-forward)   |
|------------|--------------------------|
| Grafana    | http://localhost:3000    |
| Prometheus | http://localhost:9090    |

**Ingress (optional):**

1. Edit `k8s/monitoring/ingress.yaml` — set the Grafana hostname.
2. Set `root-url` in `grafana-env-configmap.yaml` to `https://<your-host>`.
3. Add `ingress.yaml` to `kustomization.yaml` `resources`, then `kubectl apply -k k8s/monitoring`.

## Prometheus discovery

`monitoring/prometheus/prometheus-k8s.yml` scrapes:

- Prometheus itself
- Pods and Services with annotations:
  - `prometheus.io/scrape: "true"`
  - `prometheus.io/port: "8080"` (your metrics port)
  - `prometheus.io/path: "/metrics"` (optional)

Reload after ConfigMap changes:

```bash
kubectl -n monitoring rollout restart deployment/prometheus
# or: curl -X POST http://localhost:9090/-/reload  (with port-forward)
```

## Argo CD

Apply the Application (edit `repoURL` / `targetRevision` first):

```bash
kubectl apply -f k8s/argocd/applications/monitoring.yaml
```

Create the `grafana-admin` Secret out-of-band (or sealed-secrets); do not commit real credentials.

## Remove

```bash
kubectl delete -k k8s/monitoring
# PVCs are removed with the stack unless you keep them:
# kubectl -n monitoring get pvc
```
