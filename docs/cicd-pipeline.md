# CI/CD pipeline (GitHub Actions + Argo CD)

This document describes how code moves from a Git push to running WordPress and MariaDB workloads in Kubernetes. It complements the operational guides for [secrets](secrets-management.md), the [self-hosted runner](github-self-hosted-runner.md), and [Argo CD](../k8s/argocd/README.md).

Workflow definitions live under [`.github/workflows/`](../.github/workflows/) (primary: [`ci-cd.yml`](../.github/workflows/ci-cd.yml)). Reference layout and placeholders: [`cicd/README.md`](../cicd/README.md). Architecture diagram: [`images/cicd-pipeline.png`](images/cicd-pipeline.png) and [architecture.md](architecture.md#4-cicd-pipeline).

<p align="center">
  <img src="images/cicd-pipeline.png" width="920" alt="CI/CD pipeline: GitHub Actions and Argo CD" />
</p>

Regenerate: `python3 scripts/render-cicd-pipeline-diagram.py`

**When it runs:** `ci-cd.yml` triggers on push to `dev` or `main` only when files under application, infrastructure, CI, or test paths change (not on documentation-only commits under `docs/**` or `*.md` alone). Manual redeploy: `workflow_dispatch` on [`deploy-dev.yml`](../.github/workflows/deploy-dev.yml) / [`deploy-prod.yml`](../.github/workflows/deploy-prod.yml).

## GitOps overview

Three stages: **CI in GitHub Actions**, **CD via Argo CD in the cluster**, and **runtime on Kubernetes**.

```mermaid
flowchart LR
  subgraph GHA["GitHub Actions (CI)"]
    direction TB
    A1["Push to main / dev"]
    A2["Test + scan"]
    A3["Build + push images"]
    A4["Apply K8s secrets"]
    A5["argocd app set image tags"]
    A1 --> A2 --> A3 --> A4 --> A5
  end

  subgraph Argo["Argo CD (in cluster)"]
    direction TB
    B1["Read helm/wordpress from Git"]
    B2["Render + sync to dev / prod"]
    B3["Ongoing reconcile + self-heal"]
    B1 --> B2 --> B3
  end

  subgraph K8s["Kubernetes (runtime)"]
    C1["WordPress + MariaDB workloads"]
  end

  GHA --> Argo --> K8s
```

| Stage | What happens |
|-------|----------------|
| **GitHub Actions (CI)** | Push to `main` or `dev` runs tests and scans, builds and pushes container images, applies Kubernetes secrets, and updates Argo CD application image parameters. |
| **Argo CD (CD)** | Reads `helm/wordpress` from Git, renders Helm, syncs to `dev` or `prod`, and continuously reconciles (self-heal). |
| **Kubernetes** | Runs WordPress and MariaDB workloads in the target namespace. |

Deploy jobs do **not** run `helm upgrade` for releases Argo owns; they refresh secrets and trigger `argocd app sync`. See [secrets-management.md](secrets-management.md).

## Branch flow (`dev` vs `main`)

```mermaid
flowchart TB
  subgraph DevFlow["Development (push to dev)"]
    D1["Push to dev"]
    D2["CI: test, scan, build, push images"]
    D3["deploy-dev: Actions sets image + Argo syncs wordpress-dev"]
    D4["Stop — no prod job"]
    D1 --> D2 --> D3 --> D4
  end

  subgraph MainFlow["Production (merge / push to main)"]
    M1["Merge / push to main"]
    M2["CI again on main"]
    M3["deploy-dev still runs on main"]
    M3b["integration-test-dev"]
    M4["deploy-prod: GitHub Environment approval"]
    M5["Actions: secrets + argocd app set wordpress-prod"]
    M6["Argo CD applies Helm to prod namespace"]
    M1 --> M2 --> M3 --> M3b --> M4 --> M5 --> M6
    M3 --> M3b
  end
```

### Push to `dev`

1. **CI:** test, scan (Trivy), build, push images to the registry.
2. **deploy-dev:** Actions sets image tags and Argo syncs the `wordpress-dev` application.
3. **integration-test-dev:** HTTP/TLS, cluster pod health, REST API, and admin publishing E2E checks against the live dev site.
4. **Stop** — no production deploy job runs on `dev`.

### Merge / push to `main`

1. **CI** runs again on `main` (same test/scan/build/push pipeline).
2. **deploy-dev** still runs so the dev environment matches `main`.
3. **integration-test-dev** must pass before prod deploy is offered.
4. **deploy-prod** waits on the GitHub **`production`** environment (required reviewers).
5. After approval: Actions applies prod secrets and runs `argocd app set` / sync for `wordpress-prod`.
6. **Argo CD** applies the Helm chart into the **prod** namespace.

Configure the `production` environment under **Settings → Environments** in GitHub. Prod deploy details: [helm/wordpress/README.md](../helm/wordpress/README.md#github-actions-secrets-deploy-workflows).

## Related documentation

| Topic | Document |
|-------|----------|
| Repository secrets → cluster | [secrets-management.md](secrets-management.md) |
| Self-hosted runner (deploy jobs) | [github-self-hosted-runner.md](github-self-hosted-runner.md) |
| Argo CD install and applications | [k8s/argocd/README.md](../k8s/argocd/README.md) |
| WordPress Helm chart and deploy secrets | [helm/wordpress/README.md](../helm/wordpress/README.md) |
| Disaster recovery (backups, rollback, IaC rebuild) | [disaster-recovery.md](disaster-recovery.md) |
| Architecture (all diagrams) | [architecture.md](architecture.md) |
