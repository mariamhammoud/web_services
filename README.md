# Web Services

Production-style **WordPress** platform on a **k3s** cluster hosted on **Proxmox**, with **GitOps** delivery (GitHub Actions → Argo CD → Helm), observability (Prometheus + Grafana), and documented backup and disaster-recovery procedures.

| Environment | Public URL |
|-------------|------------|
| Development | https://dev.wp.cloud-ip.cc |
| Production | https://wp.cloud-ip.cc |
| Argo CD | https://argocd.wp.cloud-ip.cc |
| Grafana | https://grafana.wp.cloud-ip.cc |

---

## Overview

The application is **WordPress** served by **nginx** in a custom container image, backed by **MariaDB**. Two logical environments run in one Kubernetes cluster:

- **`dev` namespace** — full stack including in-cluster MariaDB (`mariadb.enabled=true`).
- **`prod` namespace** — WordPress deployment; database schema `wordpress_prod` on the shared MariaDB instance.

**Git** holds desired state (Helm chart, Kubernetes platform manifests, Terraform). **Argo CD** continuously reconciles `helm/wordpress` into `dev` and `prod`. **GitHub Actions** runs tests, security scans, image builds, secret refresh, and Argo CD image-parameter updates — it does **not** replace Argo with manual `helm upgrade` for those releases.

Persistent data (WordPress files, database) is protected by scheduled logical backups and optional off-site sync to the Terraform runner VM.

---

## Architecture diagrams (mandatory)

Full narrative and Mermaid sources: **[docs/architecture.md](docs/architecture.md)**.

### Application components

![Application components](docs/images/application-components.svg)

Users reach **Ingress** (TLS via cert-manager). WordPress pods read/write a **PVC** and connect to **MariaDB**. **Argo CD** syncs the Helm chart from Git; credentials live in **Kubernetes Secrets** populated by CI.

### Infrastructure

![Infrastructure](docs/images/infrastructure.svg)

**Proxmox** hosts Ubuntu VMs on `192.168.100.0/24`. A public IP on `vmbr0` DNATs HTTP/HTTPS (and selected ports) to the WordPress edge node. **Terraform** provisions VMs; guest networking uses **netplan** ([docs/setup.md](docs/setup.md)).

### Kubernetes architecture

![Kubernetes architecture](docs/images/k8s-architecture.svg)

Single **k3s** cluster: one server (`k8s-master`), specialized agents (MariaDB, WordPress, CI/CD, monitoring). Workloads are isolated by **namespace**; storage uses **local-path** ReadWriteOnce volumes.

### CI/CD pipeline

![CI/CD pipeline](docs/images/cicd-pipeline.svg)

Push to **`dev`** deploys only to development. Push to **`main`** updates dev, runs integration tests, then **`deploy-prod`** after GitHub **production** environment approval. Details: [docs/cicd-pipeline.md](docs/cicd-pipeline.md).

---

## Tech stack

| Layer | Technologies |
|-------|----------------|
| Application | WordPress, PHP, nginx, MariaDB 11.x |
| Containers | Dockerfiles in `app/docker/`, `db/`; images in **GHCR** |
| Orchestration | **k3s** (Kubernetes), Helm 3 |
| GitOps / CD | **Argo CD**, Helm chart `helm/wordpress/` |
| CI | **GitHub Actions** (ubuntu-latest + self-hosted runner on `k8s-worker-cicd`) |
| Security scanning | **Trivy** (IaC, images, SARIF), dependency review workflow |
| TLS | **cert-manager**, Let's Encrypt ClusterIssuer |
| Ingress | nginx Ingress Controller |
| IaC | **Terraform** (Proxmox provider), optional remote state |
| Monitoring | **Prometheus**, **Grafana**, node-exporter, kube-state-metrics, blackbox probes |
| Testing | `pytest` (unit / integration / e2e), `scripts/ci-test.sh`, `scripts/ci-integration-test.sh` |
| Hypervisor | Proxmox VE, QEMU guest agent, iptables DNAT |

---

## Setup steps

End-to-end setup is split across focused guides. Typical order:

1. **Network & VMs** — Static IPs and netplan on each guest: [docs/setup.md](docs/setup.md). Verify: `bash scripts/verify-network-plan.sh`.
2. **Terraform runner** — VM 110 at `192.168.100.40`: [docs/terraform-runner-vm.md](docs/terraform-runner-vm.md).
3. **Proxmox VMs (optional IaC)** — Import or create VMs: [docs/terraform.md](docs/terraform.md), [docs/proxmox-api-token.md](docs/proxmox-api-token.md).
4. **k3s cluster** — Server on master, agents on workers, label nodes: [k8s/README.md](k8s/README.md).
5. **Platform** — Namespaces, cert-manager, Argo CD: [k8s/argocd/README.md](k8s/argocd/README.md).
6. **Monitoring** — Prometheus/Grafana overlay: [k8s/monitoring/README.md](k8s/monitoring/README.md), [docs/monitoring-integration.md](docs/monitoring-integration.md).
7. **Secrets** — GitHub repository secrets and cluster Secrets: [docs/secrets-management.md](docs/secrets-management.md), [helm/wordpress/README.md](helm/wordpress/README.md#github-actions-secrets-deploy-workflows).
8. **Self-hosted runner** (for deploy jobs): [docs/github-self-hosted-runner.md](docs/github-self-hosted-runner.md).
9. **Proxmox NAT** — Public access to WordPress, Argo, Grafana: [docs/proxmox-nat.md](docs/proxmox-nat.md).

Clone the repository on operational hosts (master, cicd, terraform-runner):

```bash
git clone <your-repo-url> ~/web_services
cd ~/web_services
```

Validate configuration locally (same checks as CI):

```bash
bash scripts/ci-test.sh
```

---

## How to deploy (dev & prod)

### Automated (recommended)

| Branch | Result |
|--------|--------|
| `dev` | CI → build/push images → `deploy-dev` → Argo sync **`wordpress-dev`** → integration tests |
| `main` | Same through dev → **`deploy-prod`** after **production** environment approval → Argo sync **`wordpress-prod`** |

Configure GitHub **Settings → Environments → production** with required reviewers. Required repository secrets are listed in [helm/wordpress/README.md](helm/wordpress/README.md#github-actions-secrets-deploy-workflows).

Workflow entry point: [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml).

### Manual / emergency (Helm without changing GitOps ownership)

Use only when Argo CD is unavailable or for initial bootstrap. Copy secrets examples, then:

**Development**

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
# Edit secrets file (gitignored), then:
helm upgrade --install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

**Production**

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
helm upgrade --install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

When Argo CD is healthy, prefer `argocd app sync` and image pins via CI — see [docs/cicd-pipeline.md](docs/cicd-pipeline.md).

---

## CI/CD explanation

Pipeline stages:

1. **Test** — Lint, Helm validation, shell checks, Python unit tests (`scripts/ci-test.sh`).
2. **Trivy IaC** — Dockerfiles, Helm chart, Kubernetes manifests (CRITICAL/HIGH gate on Dockerfiles).
3. **Build & push** — WordPress and MariaDB images to GHCR (tags: branch name + commit SHA).
4. **Trivy image scan** — Container CVE gate + SARIF + SBOM upload.
5. **deploy-dev** — Self-hosted runner applies Secrets, `argocd app set` image tags, sync `wordpress-dev`.
6. **integration-test-dev** — Live HTTPS, pod health, REST API, admin publish E2E.
7. **deploy-prod** (main only) — Manual approval → prod secrets + `wordpress-prod` sync.

Argo CD reads `helm/wordpress` from Git (`targetRevision: dev` or `main`), enables **self-heal**, and owns Helm releases. Deploy workflows refresh secrets and trigger sync — they do **not** run `helm upgrade` for Argo-managed apps.

Branch diagrams and tables: [docs/cicd-pipeline.md](docs/cicd-pipeline.md).

---

## Monitoring explanation

Observability runs **in-cluster** on `k8s-worker-monitoring` (`192.168.100.30`):

| Component | Purpose |
|-----------|---------|
| **Prometheus** | Scrapes node-exporter, kube-state-metrics, ingress-nginx, Argo CD metrics, blackbox HTTPS probes |
| **Grafana** | Dashboards for Production / Development / Infrastructure folders |
| **blackbox-exporter** | Uptime for `wp.cloud-ip.cc` and `dev.wp.cloud-ip.cc` |

Prod vs dev are **views** in one Grafana/Prometheus stack (namespace and URL variables), not separate clusters. Optional RBAC for a dev-only viewer: `scripts/grafana-bootstrap-teams-rbac.sh`.

**Security note:** Prometheus is **not** exposed on the public internet by default; use Grafana or LAN (`192.168.100.30:9090`).

Apply or update monitoring:

```bash
kubectl apply -k k8s/monitoring
bash scripts/monitoring-check-targets.sh
```

Full guide: [docs/monitoring-integration.md](docs/monitoring-integration.md), [k8s/monitoring/README.md](k8s/monitoring/README.md).

---

## Security considerations

| Area | Practice in this project |
|------|---------------------------|
| **Secrets** | GitHub Actions repository secrets → `kubectl apply` generated Secrets; no plaintext passwords in Git. See [docs/secrets-management.md](docs/secrets-management.md). |
| **Registry** | Private GHCR images; `ghcr-credentials` pull secret per namespace. |
| **TLS** | Let's Encrypt via cert-manager; force SSL redirect on Ingress. |
| **CI gates** | Trivy blocks fixable CRITICAL/HIGH on Dockerfiles and images; IaC SARIF for Helm/K8s. |
| **Prod deploy** | GitHub **production** environment with required reviewers. |
| **Network** | Private LAN for API and nodes; selective DNAT on Proxmox; Prometheus not publicly NAT'd. |
| **Argo CD** | HTTPS with valid cert; admin token/password in GitHub secrets only. |
| **Backups** | Off-site rsync to terraform-runner; SSH key setup via `scripts/backup-setup-offsite.sh`. |
| **Alternatives documented** | Vault / AWS SSM described as optional central stores — not deployed on this Proxmox/k3s stack. |

Hardening NAT for monitoring: `scripts/proxmox-harden-monitoring-nat.sh`. Argo TLS options: [docs/argocd-tls.md](docs/argocd-tls.md).

---

## Disaster recovery (DR)

| Objective | Target |
|-----------|--------|
| **RPO** | Up to 24 hours (daily cron); run manual backup before risky changes |
| **RTO** | Minutes for pod/node recovery (Kubernetes + Argo self-heal); hours for full cluster rebuild |

**Backup:** `scripts/backup-mariadb.sh`, `scripts/backup-wordpress-pvc.sh`, `scripts/backup-all.sh`, optional off-site sync (`scripts/backup-sync-offsite.sh`).

**Recover:** Pod/node failure — automatic reschedule; node loss — rejoin k3s and restore from logical backups if PVC data is lost.

**Rebuild infrastructure:** Terraform apply → k3s install → Argo CD → restore DB/PVC from `backups/`.

**Rollback application:** Argo CD history rollback, pin image tag via `argocd app set`, or Git revert on `main`/`dev`.

Full procedures: [docs/disaster-recovery.md](docs/disaster-recovery.md).

---

## Testing

| Command | What it runs |
|---------|----------------|
| `bash scripts/ci-test.sh` | Lint + Helm validation + unit tests (CI default) |
| `bash scripts/ci-integration-test.sh` | Post-deploy: integration + E2E |
| `pytest` | Unit tests only (`pytest.ini` selects `-m unit`) |
| `pytest -m integration` | Live deployment tests |
| `pytest -m e2e` | Admin publish flow (needs `WORDPRESS_ADMIN_PASSWORD`) |
| `bash tests/run_smoke_tests.sh` | Bash smoke tests against a running site |

Integration tests require a configured environment:

```bash
source tests/set_test_env.sh
pytest -m integration
```

---

## Documentation index

| Topic | Document |
|-------|----------|
| **Architecture (diagrams)** | [docs/architecture.md](docs/architecture.md) |
| Application image (`app/`) | [app/README.md](app/README.md) |
| Database image (`db/`) | [db/README.md](db/README.md) |
| CI/CD folder index (`cicd/`) | [cicd/README.md](cicd/README.md) |
| Edge nginx / netplan (`infra/`) | [infra/README.md](infra/README.md) |
| Security tooling index | [security/README.md](security/README.md) |
| Cluster networking | [docs/setup.md](docs/setup.md) |
| Terraform (Proxmox) | [docs/terraform.md](docs/terraform.md) |
| Terraform runner VM | [docs/terraform-runner-vm.md](docs/terraform-runner-vm.md) |
| Terraform operations / state backup | [docs/terraform-operations.md](docs/terraform-operations.md) |
| Proxmox API token | [docs/proxmox-api-token.md](docs/proxmox-api-token.md) |
| Proxmox NAT | [docs/proxmox-nat.md](docs/proxmox-nat.md) |
| Cluster health | [docs/cluster-health.md](docs/cluster-health.md) |
| **CI/CD pipeline** | [docs/cicd-pipeline.md](docs/cicd-pipeline.md) |
| **Disaster recovery** | [docs/disaster-recovery.md](docs/disaster-recovery.md) |
| **Secrets management** | [docs/secrets-management.md](docs/secrets-management.md) |
| Self-hosted GitHub Actions runner | [docs/github-self-hosted-runner.md](docs/github-self-hosted-runner.md) |
| Monitoring integration | [docs/monitoring-integration.md](docs/monitoring-integration.md) |
| k3s cluster & platform | [k8s/README.md](k8s/README.md) |
| Argo CD | [k8s/argocd/README.md](k8s/argocd/README.md) |
| WordPress Helm chart | [helm/wordpress/README.md](helm/wordpress/README.md) |

---

## Repository layout

| Path | Description |
|------|-------------|
| `app/` | WordPress + nginx image (`app/docker/`) — [app/README.md](app/README.md) |
| `db/` | MariaDB image and DB layer — [db/README.md](db/README.md) |
| `cicd/` | CI/CD layout reference (workflows in `.github/`) — [cicd/README.md](cicd/README.md) |
| `infra/` | Edge nginx and netplan snippets — [infra/README.md](infra/README.md) |
| `security/` | Security tooling index — [security/README.md](security/README.md) |
| `helm/wordpress/` | Application Helm chart |
| `k8s/` | Cluster support: cert-manager, Argo CD, monitoring, examples |
| `terraform/` | Proxmox VM / network IaC |
| `monitoring/` | Shared monitoring config pointers |
| `scripts/` | k3s install, backups, CI helpers, Terraform wrappers |
| `.github/workflows/` | **Active** CI/CD and dependency review |
| `tests/` | Unit, integration, and E2E tests |
| `docs/` | Operational and architecture documentation |
