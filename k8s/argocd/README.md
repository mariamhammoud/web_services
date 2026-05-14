# Argo CD (GitOps)

This folder adds **Argo CD `Application`** manifests so WordPress is deployed from Git with Helm, without committing database passwords or salts.

## Prerequisites

- A running Kubernetes cluster (this repo assumes [k3s](https://k3s.io/) elsewhere in `k8s/README.md`).
- [Argo CD](https://argo-cd.readthedocs.io/) installed in the cluster (commonly namespace `argocd`).
- Your application Git repository reachable from the cluster (HTTPS or SSH) and registered in Argo CD.
- For the **three-node layout** in `k8s/README.md`, label workers first (`scripts/k3s-label-nodes.sh`) so `role=wordpress` exists on the WordPress node before applying the values below.

## Install Argo CD (Helm, typical)

On a machine with `kubectl` configured for the cluster:

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
helm upgrade --install argocd argo/argo-cd --namespace argocd \
  -f k8s/argocd/values-wordpress-node.yaml --wait
```

**Scheduling:** `values-wordpress-node.yaml` sets **`global.nodeSelector`** to `role=wordpress` and `kubernetes.io/os: linux`, so every Argo CD workload (server, repo-server, controller, Redis, etc.) runs on the **same k3s agent as WordPress**, matching this repo’s node labels. To use another node, change or drop that file’s `nodeSelector` and re-run `helm upgrade`.

If you already installed Argo CD without this file, add the same `-f k8s/argocd/values-wordpress-node.yaml` on the next **`helm upgrade --install`** so Deployments/StatefulSets pick up the selector (pods may reschedule).

Follow upstream docs for **initial admin password**, **Ingress**, and **TLS**. For a quick UI tunnel:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

## WordPress chart + secrets (no secrets in Git)

The Helm chart supports **`wordpress.existingSecret`**: when set, the chart **does not** create the WordPress `Secret`; the Deployment reads env vars from your pre-created Secret instead.

1. **Files in Git (safe):**
   - `helm/wordpress/values-dev.yaml` / `values-prod.yaml` — non-secret settings.
   - `helm/wordpress/values-dev.argocd.yaml` / `values-prod.argocd.yaml` — set `wordpress.existingSecret: wordpress-helm-credentials`.

2. **Once per namespace**, create the Secret **`wordpress-helm-credentials`** with the same keys as the chart would have used. Start from:

   `k8s/argocd/examples/wordpress-helm-credentials.secret.example.yaml`

   Copy it, replace placeholders, set `namespace:` to `dev` or `prod`, then:

   ```bash
   kubectl apply -f your-filled-secret.yaml
   ```

   Or generate a local `values-*.secrets.yaml` with `scripts/generate-helm-secrets-yaml.py`, convert keys to a Kubernetes `Secret` manifest, and apply (do not commit real values).

3. **Optional:** registry pull credentials (`ghcr-credentials` etc.) — create the same way you would for a normal Helm install; keep them out of Git if they are sensitive.

## Register the Git repository in Argo CD

If the repo is **private**, add credentials in the Argo CD UI (**Settings → Repositories**) or via `argocd repo add` with a PAT/SSH key.

## Apply the Applications

Edit **`repoURL`** and **`targetRevision`** in:

- `k8s/argocd/applications/wordpress-dev.yaml` — default branch `dev`.
- `k8s/argocd/applications/wordpress-prod.yaml` — default branch `main`.

Then:

```bash
kubectl apply -f k8s/argocd/applications/wordpress-dev.yaml
kubectl apply -f k8s/argocd/applications/wordpress-prod.yaml
```

Open the Argo CD UI → Applications → confirm **Synced / Healthy**.

## GitHub Actions + Argo CD together

| Layer | Tool | Responsibility |
|-------|------|----------------|
| **CI/CD on push** | **`.github/workflows/ci-cd.yml`** | Checkout → install deps → `scripts/ci-lint.sh` → build `app/docker` → Trivy scan → push to GHCR (`ghcr.io/<repo>/wordpress-nginx:<sha>` plus `:dev` or `:main`) → apply cluster Secrets → **`argocd app set`** Helm `image.repository` / `image.tag` → **`argocd app sync`** for `wordpress-dev`; on `main`, **`wordpress-prod`** runs after a **GitHub Environment** approval (see below). |
| **Desired state (Helm)** | **Argo CD** | Syncs `helm/wordpress` from Git (`Application` manifests). Owns Deployments, Services, Ingress, etc. Image overrides from Actions are stored on the Application as Helm parameters. |
| **Manual re-sync** | **`deploy-dev.yml` / `deploy-prod.yml`** | `workflow_dispatch` only: Secrets + `argocd app sync` without changing image parameters. |

### Prod manual approval (GitHub)

Create a **GitHub Environment** named **`production`** (Settings → Environments → New environment). Enable **Required reviewers** (and optional wait timers). The `deploy-prod` job in `ci-cd.yml` uses `environment: production`, so pushes to **`main`** pause there until someone approves.

Do **not** run **`helm upgrade`** from Actions for the same release Argo manages — that would fight Argo’s state. The workflows in this repo follow the table above.

## Validation

After editing Application YAML locally:

```bash
helm template wordpress ./helm/wordpress \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.argocd.yaml
```

You should **not** see a `Secret` named `wordpress-secret` from the chart when `existingSecret` is set (only your manually applied `wordpress-helm-credentials` should supply WordPress env).
