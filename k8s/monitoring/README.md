# Monitoring on Kubernetes

In-cluster **Prometheus** + **Grafana** for the k3s cluster. Workloads run on **`k8s-worker-monitoring`** (`role=monitoring`). **hostPort** `3000` / `9090` keeps existing Proxmox DNAT (`13000` → Grafana) and LAN Prometheus access on **`192.168.100.30`**.

Config: `k8s/monitoring/config/` (reference copy: `monitoring/prometheus/prometheus-k8s.yml`).

## Prerequisites

1. **`k8s-worker-monitoring` joined as a k3s agent**.
2. Node label: `kubectl label node k8s-worker-monitoring role=monitoring --overwrite`
3. **`kubectl`** on **k8s-master** or **k8s-worker-cicd** (`export KUBECONFIG=...`).
4. Grafana admin **Secret** before Grafana starts.
5. Ports **3000** and **9090** free on the monitoring VM (used by Grafana/Prometheus **hostPort**).

### Join the monitoring VM to k3s (if not already)

On **k8s-master**:

```bash
sudo bash scripts/k3s-print-join-token.sh
```

On **k8s-worker-monitoring** (hostname + optional k3s join in one step):

```bash
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<token>' bash scripts/bootstrap-monitoring-vm.sh
```

Or install the agent only:

```bash
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<token>' bash scripts/k3s-install-agent.sh
```

## Deploy

Run **only on k8s-master or k8s-worker-cicd** — not on `k8s-worker-monitoring`.

On an agent, `/etc/rancher/k3s/k3s.yaml` is missing or useless and `kubectl` falls back to `http://localhost:8080` (**connection refused**). Use the control plane or cicd host instead.

```bash
# from your laptop, or SSH to 192.168.100.10 (master) or 192.168.100.20 (cicd)
ssh vm@192.168.100.10   # example
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # master
# export KUBECONFIG=/opt/argocd/kubeconfig  # cicd, if that is how it is set up
kubectl cluster-info   # must show https://192.168.100.10:6443 — not localhost:8080
```

```bash
# admin host (master or cicd)
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # or /opt/argocd/kubeconfig
cd ~/web_services
git pull origin dev    # must include k8s/monitoring/

kubectl label node k8s-worker-monitoring role=monitoring --overwrite
kubectl label node k8s-worker-cicd role=cicd --overwrite

cp k8s/monitoring/examples/grafana-admin.secret.example.yaml /tmp/grafana-admin.secret.yaml
# edit admin-password, then:
kubectl apply -f /tmp/grafana-admin.secret.yaml
rm /tmp/grafana-admin.secret.yaml

cp k8s/monitoring/examples/alertmanager-smtp.secret.example.yaml /tmp/alertmanager-smtp.secret.yaml
# edit SMTP_* and ALERT_EMAIL_TO, then:
kubectl apply -f /tmp/alertmanager-smtp.secret.yaml
rm /tmp/alertmanager-smtp.secret.yaml

kubectl apply -k k8s/monitoring
kubectl -n monitoring get pods -o wide
kubectl -n monitoring get svc
```

`kubectl label ... not labeled` means the label **already matched** — that is OK.

Wait until pods are **Running** (Prometheus, Grafana, kube-state-metrics on `.30`; node-exporter on **every** node).

**ConfigMap note:** Kubernetes rejects `/` in ConfigMap keys, so dashboards use three maps (`grafana-dashboard-production`, `-development`, `-infrastructure`) mounted as subdirs. After upgrading from the single `grafana-dashboard-files` map:

```bash
kubectl -n monitoring delete configmap grafana-dashboard-files --ignore-not-found
```

## What gets scraped

| Job | Source |
|-----|--------|
| `prometheus` | Self |
| `kube-state-metrics` | Cluster object metrics (deployments, pods, nodes, …) |
| `node-exporter` | CPU/RAM/disk on **each** k3s node |
| `node-exporter-external` | **terraform-runner** `192.168.100.40` (host `prometheus-node-exporter`) |
| `kubernetes-pods` | Pods with `prometheus.io/scrape: "true"` |
| `kubernetes-services` | Services with `prometheus.io/scrape: "true"` |
| `blackbox-exporter` | Exporter health |
| `alertmanager` | Alertmanager health |
| `blackbox-wordpress` | HTTPS uptime for prod + dev WordPress URLs |

**Email alerts:** Prometheus rules + Alertmanager — see [docs/alerting.md](../../docs/alerting.md). Requires Secret `alertmanager-smtp` before Alertmanager can start.

Reload after editing `config/prometheus.yml` or `config/alerts.yml`:

```bash
kubectl -n monitoring rollout restart deployment/prometheus
```

## Access

| Where | URL |
|-------|-----|
| Browser (HTTPS) | **`https://grafana.wp.cloud-ip.cc`** (edge nginx on WordPress VM, Let’s Encrypt) |
| LAN direct | `http://192.168.100.30:3000` (Grafana), `http://192.168.100.30:9090` (Prometheus) |
| Public legacy port | `https://grafana.wp.cloud-ip.cc:13000` only if Proxmox DNAT **13000 → 192.168.100.12:13000** (see `docs/proxmox-nat.md`) |

### TLS (first time or renewal)

On the **WordPress VM** (`192.168.100.12`), after DNS points `grafana.wp.cloud-ip.cc` at your public IP:

```bash
cd ~/web_services
bash scripts/wordpress-apply-edge-nginx.sh
bash scripts/grafana-issue-tls-acme.sh
kubectl apply -f k8s/monitoring/grafana-env-configmap.yaml
kubectl -n monitoring rollout restart deployment/grafana
```

DNS **A record:** `grafana.wp.cloud-ip.cc` → public IP (`51.158.200.91`).

**Port-forward** (optional):

```bash
kubectl -n monitoring port-forward svc/grafana 3000:3000
kubectl -n monitoring port-forward svc/prometheus 9090:9090
```

## Grafana folders and dashboards (provisioned)

| Folder | Dashboards |
|--------|------------|
| **Production** | WordPress Kubernetes (`namespace` default **prod**), WordPress uptime (default prod URL) |
| **Development** | Same titles; defaults **dev** / `dev.wp.cloud-ip.cc` |
| **Infrastructure** | Terraform runner |

Both WordPress dashboards expose variables **`namespace`** (`prod` \| `dev`) and **`site`** (HTTPS URLs) so you can still compare environments from either folder.

### Prod vs dev mental model (summary)

**One Grafana, one Prometheus** — not two installs. Prod and dev are the same cluster (`prod` / `dev` namespaces and two HTTPS URLs). Grafana separates them with **folders**, **dashboard variables**, and optional **teams** — not with two Grafana URLs or two required logins.

```text
  One Grafana + one Prometheus
       ├── Folder Production  (defaults: namespace=prod, prod URL)
       ├── Folder Development (defaults: namespace=dev, dev URL)
       └── Folder Infrastructure (terraform-runner)
```

| Login | Role | Sees |
|-------|------|------|
| `admin` (Secret `grafana-admin`) | Admin | Everything |
| `dev-monitor` (optional) | Viewer on `development-operators` | Development + Infrastructure only |

Details, diagrams, and isolation notes: [docs/monitoring-integration.md — Mental model](../../docs/monitoring-integration.md#mental-model-prod-vs-dev-in-grafana).

### Teams and folder RBAC (optional)

After deploy, restrict folder access by team (dev users must be org **Viewer**, not Editor):

```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
bash scripts/grafana-bootstrap-teams-rbac.sh

# Optional dedicated dev login:
export DEV_GRAFANA_USER=dev-monitor DEV_GRAFANA_PASSWORD='...'
bash scripts/grafana-bootstrap-teams-rbac.sh
```

Creates teams `production-operators` and `development-operators`, sets folder ACLs, and optionally a Viewer user in the dev team.

## Grafana dashboards (import by ID)

Community dashboards (import into the right folder in the UI):

| ID | Use |
|----|-----|
| **3662** | Prometheus stats |
| **1860** | Node Exporter Full |
| **15757** | Kubernetes / Views (kube-state-metrics) |

**Explore** → check `up`, `kube_pod_status_phase{namespace="$namespace"}`, `probe_success{job="blackbox-wordpress"}`.

## App metrics (WordPress / Argo / ingress)

Included in this overlay:

| Component | How |
|-----------|-----|
| **WordPress** | `blackbox-wordpress` probes `https://wp.cloud-ip.cc` and `https://dev.wp.cloud-ip.cc` |
| **ingress-nginx** | `ingress-nginx` job discovers controller pods on **:10254** |
| **Argo CD** | Enable metrics in `k8s/argocd/values.yaml`, then `helm upgrade argocd` |

Apply and verify: [docs/monitoring-integration.md](../../docs/monitoring-integration.md)

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/prometheus
helm upgrade argocd argo/argo-cd -n argocd -f k8s/argocd/values.yaml --wait
bash scripts/monitoring-check-targets.sh
```

Grafana import: **13626** (blackbox), **9614** (ingress), **19993** (Argo).

## Argo CD

```bash
kubectl apply -f k8s/argocd/applications/monitoring.yaml
```

Create `grafana-admin` and `alertmanager-smtp` Secrets out-of-band; do not commit real passwords. Alerting guide: [docs/alerting.md](../../docs/alerting.md).

## Remove

```bash
kubectl delete -k k8s/monitoring
```
