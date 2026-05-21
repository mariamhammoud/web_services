# Integrating monitoring with the project

Prometheus and Grafana run **in-cluster** (`k8s/monitoring/`). Docker Compose under `monitoring/` remains for a standalone VM without k3s.

## Architecture

```text
Internet → Proxmox DNAT :13000 → 192.168.100.30:3000 (Grafana hostPort)
                                    ↓
                              Prometheus (in-cluster, hostPort :9090 LAN)
                                    ↓ scrapes
              ┌─────────────────────┼─────────────────────┐
              node-exporter (all nodes)  kube-state-metrics  annotated pods/services
              WordPress / Argo / ingress (when annotated)
```

## Setup checklist

| Step | Action |
|------|--------|
| 1 | Join `k8s-worker-monitoring` to k3s; label `role=monitoring` |
| 2 | `docker compose down` on monitoring VM if migrating from Docker |
| 3 | `kubectl apply` grafana secret + `kubectl apply -k k8s/monitoring` |
| 4 | Confirm `http://192.168.100.30:9090/targets` shows **up** jobs |
| 5 | Import Grafana dashboards (see `k8s/monitoring/README.md`) |
| 6 | Add `prometheus.io/*` annotations to app Helm charts |

## Verify targets

From LAN or port-forward:

```text
http://192.168.100.30:9090/targets
```

Expect **up**:

- `prometheus`
- `kube-state-metrics`
- `node-exporter` (one per node)
- Optional: `kubernetes-pods` / `kubernetes-services` after you annotate apps

## Next integrations (project-specific)

### ingress-nginx

Find the controller Service namespace (often `ingress-nginx` or `kube-system`), enable metrics, annotate:

```yaml
prometheus.io/scrape: "true"
prometheus.io/port: "10254"
```

### Argo CD

Argo exposes metrics on the application controller Service — add scrape annotations or a static job in `prometheus-k8s.yml` pointing at the metrics port (see [Argo CD metrics](https://argo-cd.readthedocs.io/en/stable/operator-manual/metrics/)).

### WordPress

PHP/WordPress has no native Prometheus metrics. Use:

- **kube-state-metrics** for pod restarts, CPU limits, OOM
- **blackbox_exporter** HTTP probe for `https://wp.cloud-ip.cc` / dev host (add to `k8s/monitoring/` later)

### MariaDB

Deploy **mysqld_exporter** in `dev`/`prod` namespace and annotate the Service.

## Files to change in this repo

| File | When |
|------|------|
| `monitoring/prometheus/prometheus-k8s.yml` | New scrape jobs |
| `k8s/monitoring/*.yaml` | New exporters, resources |
| `helm/wordpress/values*.yaml` | `podAnnotations` for app metrics |
| `docs/proxmox-nat.md` | Public Grafana only (no **19090**) |

## Operations

```bash
# reload config
kubectl -n monitoring rollout restart deployment/prometheus

# logs
kubectl -n monitoring logs -l app.kubernetes.io/name=prometheus -f
kubectl -n monitoring logs -l app.kubernetes.io/name=grafana -f
```

Full deploy guide: [k8s/monitoring/README.md](../k8s/monitoring/README.md).
