# Prometheus + Grafana

Shared config (`prometheus/`, `grafana/provisioning/`) for **Docker Compose** or **Kubernetes**.

| Platform | Guide |
|----------|--------|
| **Kubernetes (recommended)** | [k8s/monitoring/README.md](../k8s/monitoring/README.md) · [Integration checklist](../docs/monitoring-integration.md) |
| **Prod vs dev in Grafana** | [Mental model](../docs/monitoring-integration.md#mental-model-prod-vs-dev-in-grafana) (one Grafana, folders + variables — not two servers) |
| Docker Compose (VM without k3s) | Below |

## Docker Compose

Run on the monitoring VM (`192.168.100.30`) or any host with Docker.

## Prerequisites

- [Docker Engine](https://docs.docker.com/engine/install/) and Docker Compose v2 (`docker compose`)

On **`k8s-worker-monitoring`** (no k3s), use the repo bootstrap script:

```bash
cd ~/web_services
bash scripts/bootstrap-monitoring-docker.sh
# log out and back in (or: newgrp docker)
```

If `apt` fails with *"dpkg was interrupted"*, run `sudo dpkg --configure -a` then re-run the script.

## Quick start

```bash
cd monitoring
cp .env.example .env
# Edit .env and set a strong GRAFANA_ADMIN_PASSWORD

docker compose up -d
docker compose ps
```

| Service    | URL                         |
|------------|-----------------------------|
| Prometheus | http://localhost:9090       |
| Grafana    | http://localhost:3000       |

Log in to Grafana with `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` from `.env`. The Prometheus datasource is provisioned automatically.

## Operations

```bash
# View logs
docker compose logs -f

# Reload Prometheus config (after editing prometheus.yml)
curl -X POST http://localhost:9090/-/reload

# Stop and remove containers (keeps data volumes)
docker compose down

# Stop and remove containers + volumes
docker compose down -v
```

## Adding scrape targets

Edit `prometheus/prometheus.yml` and add `static_configs` or service discovery for your apps. Reload Prometheus with the curl command above, or restart:

```bash
docker compose restart prometheus
```

To scrape the Docker host from containers on Linux, add `extra_hosts: ["host.docker.internal:host-gateway"]` to the `prometheus` service in `docker-compose.yml`, then use `host.docker.internal` as the target hostname.

## Dashboards

Provisioned dashboards live under `k8s/monitoring/config/dashboards/` (Production, Development, Infrastructure folders). Docker Compose mounts that tree automatically.

Import community dashboards from [grafana.com/grafana/dashboards](https://grafana.com/grafana/dashboards/) (e.g. Prometheus stats ID `3662`).

## Persistence

TSDB and Grafana state live in Docker volumes `prometheus_data` and `grafana_data`.

## Public access via Proxmox

DNAT on the Proxmox host should forward **13000 → Grafana** only. **Do not** expose **19090** (Prometheus has no login); use LAN `http://192.168.100.30:9090` or Grafana Explore.

Apply hardened NAT on Proxmox:

```bash
sudo bash scripts/proxmox-harden-monitoring-nat.sh
```

Full `interfaces` example: [docs/proxmox-nat.md](../docs/proxmox-nat.md).

## Security

- Set a **strong** `GRAFANA_ADMIN_PASSWORD` in `.env` before `docker compose up` (required for public `:13000`).
- Keep Prometheus off the public internet; query it from Grafana or the LAN.
