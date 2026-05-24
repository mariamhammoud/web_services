# WordPress Helm Chart

This chart deploys WordPress for dev and prod. It manages the WordPress Deployment, Service, ConfigMap, Secret, PVC, and Ingress. When `mariadb.enabled=true`, it also manages a MariaDB headless Service, Secret, StatefulSet, and StatefulSet PVC template.

Dev and prod share the same container image from `values.yaml` (default `wordpress-nginx:latest` with `IfNotPresent`). Override `image` only in an extra values file if you need a different tag or registry.

When `certManager.enabled=true`, the chart creates cert-manager `Certificate` resources for the TLS entries in `ingress.tls`. The default values use the `letsencrypt-prod` ClusterIssuer.

## Secrets management

Architecture (assignment context, Vault/SSM alternatives, full flow): **[docs/secrets-management.md](../../docs/secrets-management.md)**.

## GitHub Actions secrets (deploy workflows)

CI/CD pipeline diagrams and `dev` / `main` branch flow: **[docs/cicd-pipeline.md](../../docs/cicd-pipeline.md)**.

Deploy workflows **do not run `helm upgrade`**. **Argo CD** reconciles the Helm chart from Git; Actions **refresh cluster secrets** and **trigger** `argocd app sync`.

Repository **Secrets** (Settings → Secrets and variables → Actions):

| Secret | What to paste |
|--------|----------------|
| `KUBE_CONFIG` | **Base64 (one line)** of kubeconfig (e.g. `base64 -w0 /etc/rancher/k3s/k3s.yaml`). |
| `REGISTRY_USERNAME` | Registry user (GHCR: usually your **GitHub username**). |
| `REGISTRY_TOKEN` | Classic PAT with **`read:packages`** for pulling private images. |
| `WORDPRESS_DB_PASSWORD` | MySQL password for WordPress user `wpuser` (written into `wordpress-helm-credentials` Secret). |
| `ARGOCD_SERVER` | Argo CD API URL (in-cluster), e.g. `https://192.168.100.12:30443` (NodePort) or your Ingress URL (**grpc-web** / **--insecure** as in workflows). |
| `ARGOCD_PASSWORD` | Argo CD **admin** password (from initial install secret), **unless** you use `ARGOCD_AUTH_TOKEN` instead. |
| `ARGOCD_AUTH_TOKEN` | **Optional.** Long-lived Argo CD session token; if set, login with admin password is skipped. |

**Optional variable:** `REGISTRY_SERVER` (defaults to `ghcr.io`).

**Local Helm only (not used by Actions deploy):** to generate a gitignored `values-*.secrets.yaml` including `mariadb.rootPassword`, set `MYSQL_ROOT_PASSWORD` and run  
`python3 scripts/generate-helm-secrets-yaml.py helm path/to/values.secrets.yaml`.

**How to add a secret:** Settings → Secrets and variables → Actions → **Secrets** → **New repository secret** → exact name → value → **Add secret**.

What deploy jobs do: decode `KUBE_CONFIG`, apply `ghcr-credentials`, render and `kubectl apply` the **`wordpress-helm-credentials`** Secret (`scripts/generate-helm-secrets-yaml.py k8s-secret`), then **`argocd app sync`** for `wordpress-dev` or `wordpress-prod`.

## GitHub Container Registry (GHCR)

Set `image.repository` in your values (for example `ghcr.io/my-org/my-image`) and `image.tag`. Build and push from CI or your workstation:

```bash
docker login ghcr.io -u GITHUB_USERNAME -p YOUR_GITHUB_PAT
docker build -t ghcr.io/my-org/my-image:latest -f app/docker/Dockerfile app/docker
docker push ghcr.io/my-org/my-image:latest
```

GHCR image paths must be **lowercase**. For private images, the deploy workflows use `REGISTRY_USERNAME` / `REGISTRY_TOKEN` to create the pull secret above.

## Secrets (local Helm)

Do not commit real passwords or salts. See **[docs/secrets-management.md](../../docs/secrets-management.md)** for the GitOps / CI path. Copy the matching example file to a gitignored local file, edit it, and pass it as an extra `-f` values file.

Dev:

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
```

Prod:

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
```

For dev, `mariadb.password` can stay empty to reuse `wordpress.dbPassword` for the `wpuser` MariaDB account. Set `mariadb.rootPassword` separately.

### GitOps secrets (`wordpress.existingSecret`)

Dev and prod values set **`wordpress.existingSecret: wordpress-helm-credentials`**. Create that `Secret` per namespace before sync (see `k8s/examples/wordpress-helm-credentials.secret.example.yaml` or `scripts/generate-helm-secrets-yaml.py k8s-secret`).

## Install Or Upgrade

Before installing the chart, install cert-manager and apply the shared ClusterIssuer:

```bash
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
```

Dev:

```bash
helm upgrade --install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

Prod:

```bash
helm upgrade --install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

## Persistence

WordPress persistence is controlled by `persistence.enabled`. MariaDB persistence is created from the StatefulSet `volumeClaimTemplates` when `mariadb.enabled=true`.

Backup and restore: **[docs/disaster-recovery.md](../../docs/disaster-recovery.md)** (`scripts/backup-all.sh`, `scripts/backup-mariadb.sh`, `scripts/backup-wordpress-pvc.sh`).

```yaml
persistence:
  enabled: true
  size: 5Gi

mariadb:
  enabled: true
  size: 8Gi
```

## Validate

```bash
bash scripts/ci-lint.sh
```

## Uninstall

```bash
helm uninstall wordpress --namespace dev
```
