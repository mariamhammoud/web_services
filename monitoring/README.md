# Prometheus + Grafana (shared config)

Shared monitoring assets for the **k3s** stack. Prometheus and Grafana run **in-cluster** on **`k8s-worker-monitoring`** (`192.168.100.30`, `role=monitoring`).

| Topic | Guide |
|-------|--------|
| **Deploy on Kubernetes** | [k8s/monitoring/README.md](../k8s/monitoring/README.md) |
| **Integration checklist** | [docs/monitoring-integration.md](../docs/monitoring-integration.md) |
| **Email alerting** | [docs/alerting.md](../docs/alerting.md) |
| **Prod vs dev in Grafana** | [Mental model](../docs/monitoring-integration.md#mental-model-prod-vs-dev-in-grafana) |

## Layout

| Path | Purpose |
|------|---------|
| `prometheus/prometheus-k8s.yml` | Reference copy of in-cluster scrape config (canonical: `k8s/monitoring/config/prometheus.yml`) |
| `grafana/provisioning/` | Reference Grafana provisioning (canonical: `k8s/monitoring/config/`) |

Edit **`k8s/monitoring/config/`** for live changes, then `kubectl apply -k k8s/monitoring` (or sync the Argo CD `monitoring` application).

## Quick start

1. Join **`k8s-worker-monitoring`** as a k3s agent ([k8s/README.md](../k8s/README.md) §3–4).
2. Label the node: `kubectl label node k8s-worker-monitoring role=monitoring --overwrite`
3. Create the Grafana admin Secret and apply the overlay — full steps in [k8s/monitoring/README.md](../k8s/monitoring/README.md).

## Access

| Where | URL |
|-------|-----|
| HTTPS (recommended) | `https://grafana.wp.cloud-ip.cc` |
| LAN | `http://192.168.100.30:3000` (Grafana), `http://192.168.100.30:9090` (Prometheus) |

## Public access via Proxmox

DNAT on the Proxmox host should forward **13000 → Grafana** only. **Do not** expose **19090** (Prometheus has no login); use LAN or Grafana Explore.

```bash
sudo bash scripts/proxmox-harden-monitoring-nat.sh
```

Details: [docs/proxmox-nat.md](../docs/proxmox-nat.md).

## Security

- Create **`grafana-admin`** Secret before first deploy (see `k8s/monitoring/examples/grafana-admin.secret.example.yaml`). Never commit real passwords.
- Keep Prometheus off the public internet; query it from Grafana or the LAN.

## Remove Docker from the monitoring VM (optional)

After monitoring runs in k3s, **Docker Engine is not required** on `k8s-worker-monitoring` (k3s uses containerd). To uninstall packages left from an old Compose bootstrap:

```bash
# on k8s-worker-monitoring
cd ~/web_services
bash scripts/uninstall-docker-monitoring-vm.sh
```

Then from **k8s-master**, confirm pods are still **Running**.
