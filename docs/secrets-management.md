# Secrets management

This document describes how sensitive values are stored, delivered to the cluster, and consumed by workloads. It is the canonical reference for the project’s secrets architecture.

## Assignment options (pick one backend)

Project requirements often list:

- **Kubernetes Secrets**
- **HashiCorp Vault**
- **AWS SSM Parameter Store**

These are **alternatives for where secrets are authored**, not three systems you must deploy together. In every common design, **pods still read Kubernetes `Secret` objects** (environment variables or volumes). The difference is **how those Secrets are populated** without committing plaintext to Git.

| Approach | Role in this project |
|----------|----------------------|
| **Kubernetes Secrets** | **Implemented.** In-cluster objects (`wordpress-helm-credentials`, `wordpress-mariadb-secret`, `ghcr-credentials`, TLS secrets). |
| **Vault** | Not deployed. Would act as a central store; CI or [External Secrets Operator](https://external-secrets.io/) would sync into K8s Secrets. Suitable for multi-app, rotation, and audit at scale. |
| **SSM Parameter Store** | Not deployed. AWS equivalent of a central store; typical on EKS with IAM and an operator or CI sync. |

This repo runs on **Proxmox / k3s** (not AWS), so **GitHub Actions repository secrets → Kubernetes Secrets** is the chosen backend.

## End-to-end flow (implemented)

```text
GitHub (repository secrets)
    → GitHub Actions deploy job (self-hosted runner on LAN)
        → kubectl apply (Secret manifests)
            → Kubernetes Secret in namespace (dev / prod)
                → Helm chart references existingSecret
                    → Pod (env / secretRef)
```

1. **Source of truth (CI/CD):** Passwords and tokens live in **GitHub → Settings → Secrets and variables → Actions** (for example `WORDPRESS_DB_PASSWORD`, `MYSQL_ROOT_PASSWORD`, `KUBE_CONFIG`, `REGISTRY_*`, `ARGOCD_*`). They are **not** stored in the Git repository.
2. **Delivery:** Workflows in `.github/workflows/` decode `KUBE_CONFIG`, apply registry and application Secrets, then trigger Argo CD sync. See [cicd-pipeline.md](cicd-pipeline.md) and [github-self-hosted-runner.md](github-self-hosted-runner.md).
3. **Cluster objects:** `scripts/generate-helm-secrets-yaml.py` renders `Secret` YAML (modes `k8s-secret`, `mariadb-k8s-secret`) for `kubectl apply`. Examples without real values: `k8s/examples/wordpress-helm-credentials.secret.example.yaml`.
4. **GitOps:** Chart values set `wordpress.existingSecret` and `mariadb.existingSecret` so Argo CD reconciles Deployments/StatefulSets **without** putting passwords in Helm values in Git. The chart skips rendering `templates/secret.yaml` when `existingSecret` is set.
5. **Runtime:** WordPress and MariaDB consume cluster Secrets via `secretRef` / env in the chart templates.

**Argo CD** owns Helm releases from Git; deploy workflows **only refresh Secrets and sync** — they do not run `helm upgrade` for the same release. See [k8s/argocd/README.md](../k8s/argocd/README.md).

## What must not be in Git

- Real database passwords, WordPress salts, or admin passwords
- Kubeconfig or registry tokens with production access
- Filled-in copies of `values-*-secrets.yaml` or `k8s/**/secret.yaml` (use `*.example.yaml` / `*.secrets.example.yaml` and gitignored local files)

Local Helm installs may use a gitignored `values-dev.secrets.yaml` / `values-prod.secrets.yaml` generated from env vars; CI uses the GitHub → `k8s-secret` path instead.

## Operational reference

| Item | Location |
|------|----------|
| GitHub secret names and deploy steps | [helm/wordpress/README.md](../helm/wordpress/README.md#github-actions-secrets-deploy-workflows) |
| Argo CD prerequisites (Secrets before sync) | [k8s/argocd/README.md](../k8s/argocd/README.md#4-secrets-before-sync) |
| Secret generator script | `scripts/generate-helm-secrets-yaml.py` |
| Example manifest | `k8s/examples/wordpress-helm-credentials.secret.example.yaml` |

## Local development (without GitHub Actions)

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
# Edit values-dev.secrets.yaml (gitignored), then helm upgrade with -f that file.

# Or apply a cluster Secret manually:
WORDPRESS_DB_PASSWORD='...' python3 scripts/generate-helm-secrets-yaml.py k8s-secret --namespace dev | kubectl apply -f -
```

Prod and dev values files set `wordpress.existingSecret: wordpress-helm-credentials` (and MariaDB `existingSecret` in dev when in-cluster DB is enabled).
