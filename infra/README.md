# Infrastructure configs (host-level)

Host and edge configuration that sits **outside** the Kubernetes API but supports the platform: **nginx on the WordPress VM**, example **netplan** for the Terraform runner, and TLS/ACME plumbing for public hostnames.

| Topic | Document |
|-------|----------|
| VM IPs and bridges | [docs/setup.md](../docs/setup.md) |
| Proxmox DNAT (public → LAN) | [docs/proxmox-nat.md](../docs/proxmox-nat.md) |
| Terraform VMs | [docs/terraform.md](../docs/terraform.md) |
| k8s Ingress + cert-manager | [k8s/README.md](../k8s/README.md) |

## Layout

| Path | Purpose |
|------|---------|
| `nginx/wordpress-edge.conf` | Main edge vhost on `k8s-worker-wordpress` (:80/:443) |
| `nginx/wordpress-http.conf` | HTTP-only variant |
| `nginx/wordpress-https.conf` | HTTPS server block patterns |
| `nginx/argocd-edge.inc` | Snippet: proxy Argo CD (:8443) |
| `nginx/grafana-edge.inc` | Snippet: proxy Grafana |
| `nginx/install-nginx-config.sh` | Legacy installer (prefer repo script below) |
| `netplan/terraform-runner.yaml.example` | Static IP example for VM 110 (`192.168.100.40`) |

## Edge nginx (WordPress VM)

Public traffic hits **Proxmox DNAT** → **`192.168.100.12`** (edge nginx) → **Ingress NodePort** (WordPress) or **:8443** (Argo CD) / Grafana paths.

**Apply from the repo** (on `k8s-worker-wordpress` or via SSH):

```bash
cd ~/web_services
bash scripts/wordpress-apply-edge-nginx.sh
```

**ACME / cert-manager:** Edge nginx must proxy `/.well-known/acme-challenge/` to the ingress controller NodePort (**31125** by default), not serve a stale static webroot. Otherwise cert-manager stays `Ready=False` and browsers see the ingress fake certificate. Details: [k8s/README.md](../k8s/README.md#tls).

Related scripts:

- `scripts/argocd-issue-tls-acme.sh` — Let’s Encrypt for Argo CD
- `scripts/grafana-issue-tls-acme.sh` — Grafana TLS on edge
- `scripts/proxmox-harden-monitoring-nat.sh` — Do not expose Prometheus publicly

## Netplan (terraform-runner)

Copy and edit on guest **110**:

```bash
sudo cp infra/netplan/terraform-runner.yaml.example /etc/netplan/01-netcfg.yaml
sudo netplan apply
```

Full VM bootstrap: [docs/terraform-runner-vm.md](../docs/terraform-runner-vm.md).

## Relationship to Terraform

**Proxmox VMs and networking** are defined in [`terraform/`](../terraform/), not in this folder. `infra/` is for **guest OS** config snippets applied after VMs exist.
