# Architecture

This document is the canonical reference for system architecture. Diagrams use [Mermaid](https://mermaid.js.org/) (renders on GitHub) and static SVGs under [`images/`](images/).

## 1. Application components

WordPress runs behind **nginx** in a custom image. **MariaDB** stores posts and metadata. **cert-manager** issues TLS certificates for Ingress. **Argo CD** reconciles Helm releases from Git.

```mermaid
flowchart TB
  subgraph Users["Users & operators"]
    U1["Browser / REST clients"]
    U2["GitHub / CI operator"]
  end

  subgraph Edge["Edge (Proxmox DNAT + VM nginx)"]
    N1["HTTPS :443 — wp.cloud-ip.cc / dev.wp.cloud-ip.cc"]
    N2["HTTPS :8443 — argocd.wp.cloud-ip.cc"]
  end

  subgraph K8sApp["Kubernetes workloads"]
    subgraph NSDev["namespace: dev"]
      WPd["WordPress Deployment\n(nginx + PHP)"]
      DBd["MariaDB StatefulSet"]
      PVCd["WordPress PVC + DB PVC"]
      WPd --> DBd
      WPd --> PVCd
      DBd --> PVCd
    end
    subgraph NSProd["namespace: prod"]
      WPp["WordPress Deployment"]
      WPp --> DBd
      WPp --> PVCd
    end
    ING["Ingress (nginx class)"]
    CM["cert-manager / TLS Secrets"]
    ING --> WPd
    ING --> WPp
    CM --> ING
  end

  subgraph GitOps["GitOps control plane"]
    ARGO["Argo CD\nwordpress-dev / wordpress-prod"]
    GIT["Git repo\nhelm/wordpress"]
    ARGO --> GIT
    ARGO --> K8sApp
  end

  U1 --> N1 --> ING
  U2 --> GIT
```

| Component | Location | Role |
|-----------|----------|------|
| WordPress + nginx | `app/docker/` → GHCR image | Serves PHP/WordPress; persistent files on PVC |
| MariaDB | `db/` → GHCR image | Database for dev (`wordpress`) and prod (`wordpress_prod`) schemas |
| Helm chart | `helm/wordpress/` | Deployment, Service, Ingress, PVC, optional MariaDB StatefulSet |
| Secrets | K8s `Secret` objects | Credentials from GitHub Actions (not in Git) |
| Argo CD Applications | `k8s/argocd/applications/` | Sync chart to `dev` / `prod` namespaces |

<p align="center">
  <img src="images/application-components.png" width="920" alt="Application components diagram" />
</p>

Static diagram: [images/application-components.png](images/application-components.png) · Regenerate: `python3 scripts/render-application-components-diagram.py`

---

## 2. Infrastructure (Proxmox + network)

Physical/virtual layer: **Proxmox** hosts VMs on a private LAN (`192.168.100.0/24`). A public IP on `vmbr0` uses **DNAT** to reach cluster services.

```mermaid
flowchart TB
  Internet["Internet"]
  PubIP["Public IP 51.158.200.91\n(vmbr0)"]
  PVE["Proxmox host\nDNAT + MASQUERADE"]
  LAN["Private LAN (vmbr1)\n192.168.100.0/24"]

  Internet --> PubIP --> PVE --> LAN

  subgraph VMs["Proxmox VMs"]
    direction LR
    M["k8s-master\n192.168.100.10\nk3s server"]
    W1["k8s-worker-mariadb\n192.168.100.11"]
    W2["k8s-worker-wordpress\n192.168.100.12\nedge nginx"]
    CICD["k8s-worker-cicd\n192.168.100.20\nArgo CD + GHA runner"]
    MON["k8s-worker-monitoring\n192.168.100.30\nPrometheus + Grafana"]
    TR["terraform-runner\n192.168.100.40\nTerraform + backup target"]
  end

  LAN --> VMs
```

| VM | IP | Purpose |
|----|-----|---------|
| k8s-master | 192.168.100.10 | k3s control plane, API |
| k8s-worker-mariadb | 192.168.100.11 | MariaDB StatefulSet (`role=mariadb`) |
| k8s-worker-wordpress | 192.168.100.12 | WordPress pods, edge nginx, Ingress target |
| k8s-worker-cicd | 192.168.100.20 | Argo CD, self-hosted GitHub Actions runner |
| k8s-worker-monitoring | 192.168.100.30 | Prometheus, Grafana |
| terraform-runner | 192.168.100.40 | Terraform apply host, off-site backups |

Provisioning: [terraform.md](terraform.md), networking: [setup.md](setup.md), NAT: [proxmox-nat.md](proxmox-nat.md).

<p align="center">
  <img src="images/infrastructure.png" width="920" alt="Infrastructure: Proxmox and network diagram" />
</p>

Static diagram: [images/infrastructure.png](images/infrastructure.png) · Regenerate: `python3 scripts/render-infrastructure-diagram.py`

---

## 3. Kubernetes architecture

Single **k3s** cluster with labeled workers. Storage uses **local-path** (node-bound). **Ingress** terminates TLS (with cert-manager). Platform services live in dedicated namespaces.

```mermaid
flowchart TB
  subgraph CP["Control plane — k8s-master"]
    API["Kubernetes API :6443"]
    K3S["k3s server"]
  end

  subgraph Workers["Agents"]
    Wm["k8s-worker-mariadb\nrole=mariadb"]
    Ww["k8s-worker-wordpress\nrole=wordpress"]
    Wc["k8s-worker-cicd\nrole=cicd"]
    Wmon["k8s-worker-monitoring\nrole=monitoring"]
  end

  API --- Workers

  subgraph NS["Namespaces"]
    dev["dev — WordPress + MariaDB"]
    prod["prod — WordPress"]
    argocd["argocd — Argo CD"]
    mon["monitoring — Prometheus, Grafana"]
    cm["cert-manager"]
  end

  Wm -.-> dev
  Ww -.-> dev
  Ww -.-> prod
  Wc -.-> argocd
  Wmon -.-> mon
```

Public URLs (via Ingress / edge):

| Environment | URL |
|-------------|-----|
| Development | https://dev.wp.cloud-ip.cc |
| Production | https://wp.cloud-ip.cc |
| Argo CD | https://argocd.wp.cloud-ip.cc |
| Grafana | https://grafana.wp.cloud-ip.cc |

Cluster setup: [k8s/README.md](../k8s/README.md).

<p align="center">
  <img src="images/k8s-architecture.png" width="920" alt="Kubernetes (k3s) architecture diagram" />
</p>

Static diagram: [images/k8s-architecture.png](images/k8s-architecture.png) · Regenerate: `python3 scripts/render-k8s-architecture-diagram.py`

---

## 4. CI/CD pipeline

**GitHub Actions** builds and scans images, applies secrets, and updates Argo CD parameters. **Argo CD** is the deployment engine (GitOps); workflows do not run `helm upgrade` for Argo-owned releases.

```mermaid
flowchart LR
  subgraph DevBranch["Branch: dev"]
    P1["Push"]
    T1["test + Trivy IaC"]
    B1["build/push images"]
    D1["deploy-dev → Argo wordpress-dev"]
    I1["integration-test-dev"]
    P1 --> T1 --> B1 --> D1 --> I1
  end

  subgraph MainBranch["Branch: main"]
    P2["Merge / push"]
    T2["test + scan + build"]
    D2["deploy-dev"]
    I2["integration-test-dev"]
    Ap["GitHub Environment\nproduction approval"]
    Dp["deploy-prod → Argo wordpress-prod"]
    P2 --> T2 --> D2 --> I2 --> Ap --> Dp
  end

  subgraph CD["Argo CD"]
    Sync["Helm sync\nhelm/wordpress"]
  end

  D1 --> Sync
  Dp --> Sync
  Sync --> K8s["k3s cluster"]
```

Details: [cicd-pipeline.md](cicd-pipeline.md).

<p align="center">
  <img src="images/cicd-pipeline.png" width="920" alt="CI/CD pipeline diagram" />
</p>

Static diagram: [images/cicd-pipeline.png](images/cicd-pipeline.png) · Regenerate: `python3 scripts/render-cicd-pipeline-diagram.py`

---

## 5. End-to-end system view

```mermaid
flowchart TB
  Dev["Developer"]
  GHA["GitHub Actions\nubuntu + self-hosted runner"]
  GHCR["GHCR container registry"]
  Argo["Argo CD"]
  K8s["k3s cluster"]
  Users["End users"]

  Dev -->|push dev/main| GHA
  GHA -->|build/push| GHCR
  GHA -->|secrets + argocd app set| Argo
  Argo -->|sync Helm| K8s
  GHCR -->|image pull| K8s
  Users -->|HTTPS| K8s
```

---

## Related documentation

| Topic | Document |
|-------|----------|
| Per-directory guides | [app/README.md](../app/README.md), [db/README.md](../db/README.md), [cicd/README.md](../cicd/README.md), [infra/README.md](../infra/README.md), [security/README.md](../security/README.md) |
| CI/CD branch flow | [cicd-pipeline.md](cicd-pipeline.md) |
| Secrets flow | [secrets-management.md](secrets-management.md) |
| Security overview | [security.md](security.md) |
| Monitoring scrape model | [monitoring-integration.md](monitoring-integration.md) |
| Disaster recovery | [disaster-recovery.md](disaster-recovery.md) |
| Cluster operations | [cluster-health.md](cluster-health.md) |
