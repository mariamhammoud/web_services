# Integrating monitoring with the project

Prometheus and Grafana run **in-cluster** (`k8s/monitoring/`).

## Architecture

```text
Prometheus (monitoring namespace)
  ├── node-exporter (all k3s nodes)
  ├── node-exporter-external → terraform-runner (192.168.100.40)
  ├── kube-state-metrics
  ├── ingress-nginx controller :10254 (if installed)
  ├── Argo CD metrics Services (after helm upgrade)
  └── blackbox-exporter → https://wp.cloud-ip.cc, https://dev.wp.cloud-ip.cc
```

## Apply app metrics (Step 3)

Run on **k8s-master** or **k8s-worker-cicd**:

```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
cd ~/web_services
git pull origin dev

# 1) blackbox + updated Prometheus config
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/prometheus

# 2) Argo CD metrics Services (helm upgrade)
helm repo add argo https://argoproj.github.io/argo-helm && helm repo update
helm upgrade argocd argo/argo-cd -n argocd -f k8s/argocd/values.yaml --wait

# 3) Verify
bash scripts/monitoring-check-targets.sh
```

Open **http://192.168.100.30:9090/targets** and confirm:

| Job | Expected |
|-----|----------|
| `blackbox-wordpress` | **UP** (2 probes: prod + dev URLs) |
| `ingress-nginx` | **UP** if ingress-nginx controller is installed |
| `kubernetes-services` | **UP** for Argo `*-metrics` services |
| `node-exporter` | **UP** on each k3s node |
| `node-exporter-external` | **UP** (`terraform-runner` @ 192.168.100.40) |
| `kube-state-metrics` | **UP** |

### Terraform runner VM (192.168.100.40)

Not a k3s node; scrape it with a static Prometheus job and show **Terraform runner** in Grafana.

**On terraform-runner** (once):

```bash
cd ~/web_services
git pull origin dev
sudo bash scripts/install-node-exporter-terraform-vm.sh
```

**On k8s-master or cicd**:

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/prometheus
kubectl -n monitoring rollout restart deployment/grafana
bash scripts/monitoring-check-targets.sh
```

Grafana: **Dashboards → Infrastructure → Terraform runner** (not the imported Node Exporter dashboard — that only lists k3s nodes).

Provisioned folders: **Production**, **Development**, **Infrastructure**. WordPress dashboards use template variables **`namespace`** (`prod` \| `dev`) and **`site`** (probe URLs).

Verify metrics exist:

```bash
# On master — expect instance="terraform-runner"
kubectl -n monitoring exec deploy/prometheus -- \
  wget -qO- 'http://127.0.0.1:9090/api/v1/query?query=up{job="node-exporter-external"}' | head -c 400
echo
```

If the dashboard is missing after `kubectl apply -k k8s/monitoring`, restart Grafana and hard-refresh the browser:

```bash
kubectl -n monitoring rollout restart deployment/grafana
```

**Datasource UID:** provisioned Prometheus uses `uid: prometheus`. In Grafana → Connections → Data sources → Prometheus, set **UID** to `prometheus` if panels show “no data” but targets are UP.

## Grafana folders, variables, and RBAC

| Folder | Dashboards | Default variable |
|--------|------------|------------------|
| Production | WordPress Kubernetes, WordPress uptime | `namespace=prod`, prod site URL |
| Development | WordPress Kubernetes, WordPress uptime | `namespace=dev`, dev site URL |
| Infrastructure | Terraform runner | — |

Restrict who sees which folder (optional, idempotent):

```bash
bash scripts/grafana-bootstrap-teams-rbac.sh
# DEV_GRAFANA_USER=dev-monitor DEV_GRAFANA_PASSWORD='...'  # optional Viewer account
```

Assign users to teams in Grafana (**Administration → Teams**) or via the script. Dev accounts must use org role **Viewer**; **Editor** bypasses folder ACLs in Grafana OSS.

## Grafana dashboards to import

| ID | Use |
|----|-----|
| *(provisioned)* | **Terraform runner** — Infrastructure folder |
| *(provisioned)* | **WordPress Kubernetes / uptime** — Production & Development folders |
| **13626** | Blackbox / uptime (optional; provisioned dashboards cover WordPress URLs) |
| **9614** | NGINX Ingress controller (if `ingress-nginx` job is UP) |
| **19993** | Argo CD (if Argo metrics services are UP) |

**Explore queries:**

```promql
probe_success{job="blackbox-wordpress"}
```

`1` = site reachable, `0` = down.

```promql
kube_pod_status_phase{namespace="prod"}
```

WordPress pod health via kube-state-metrics (no WordPress-specific exporter).

## ingress-nginx

The repo uses `ingressClassName: nginx`. Prometheus discovers controller pods with labels:

- `app.kubernetes.io/name=ingress-nginx`
- `app.kubernetes.io/component=controller`

If **ingress-nginx** job stays empty, install the controller or check labels:

```bash
kubectl get pods -A -l app.kubernetes.io/name=ingress-nginx
```

## Argo CD

`k8s/argocd/values.yaml` enables metrics on controller (**8082**), server (**8083**), and repo-server (**8084**) with `prometheus.io/scrape` annotations. Requires **`helm upgrade argocd`** after pulling this repo.

## WordPress

No Prometheus metrics inside PHP. This setup uses:

1. **blackbox** — HTTPS uptime for `wp.cloud-ip.cc` and `dev.wp.cloud-ip.cc`
2. **kube-state-metrics** — pod restarts, CPU/memory limits in `dev` / `prod` namespaces
3. **Node Exporter** — VM resources on `k8s-worker-wordpress`

To change probe URLs, edit `k8s/monitoring/config/prometheus.yml` (`blackbox-wordpress` job), then:

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/prometheus
```

## MariaDB (optional, not included)

Deploy **mysqld_exporter** in `dev`/`prod` and add `prometheus.io/scrape` on its Service.

## Operations

```bash
kubectl -n monitoring rollout restart deployment/prometheus
kubectl -n monitoring logs -l app.kubernetes.io/name=blackbox-exporter -f
```

Deploy guide: [k8s/monitoring/README.md](../k8s/monitoring/README.md).
