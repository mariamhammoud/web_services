# Kubernetes Manifests

This directory contains Kubernetes manifests for the WordPress application deployment and cluster support resources.

## Contents

- `namespaces.yaml` — Namespace definitions for the cluster.
- `cert-manager/` — Certificate management resources for issuing TLS certificates.
- `dev/` — Development manifests (`configmap`, `deployment`, `service`, `ingress`, `mariadb` StatefulSet + headless Service). Real `secret.yaml`, `mariadb-secret.yaml`, and `secret.env` live under `k8s/dev/` locally and are gitignored; copy from `k8s/examples/dev/`.
- `examples/` — Non-deployed templates (e.g. Secret examples) so `kubectl apply -f k8s/dev/` does not apply placeholders.
- `prod/` — Not checked in here; use the Helm chart with `helm/wordpress/values-prod.yaml`, or add a `k8s/prod/` tree alongside `dev/` if you want raw manifests for production.

## Three-node layout (example)

| Node (example name) | IP             | Role |
|---------------------|----------------|------|
| `k8s-master`        | `192.168.100.10` | Control plane only (`kubeadm init`); workers join with `kubeadm join`. |
| `k8s-worker-mariadb` | `192.168.100.11` | Runs MariaDB **StatefulSet** (`nodeSelector`: `role: mariadb`). |
| `k8s-worker-wordpress` | `192.168.100.12` | Runs WordPress **Deployment** (`nodeSelector`: `role: wordpress`). |

After workers are `Ready`, label them so workloads schedule on the right host (use your real node names from `kubectl get nodes`):

```bash
kubectl label node k8s-worker-mariadb role=mariadb --overwrite
kubectl label node k8s-worker-wordpress role=wordpress --overwrite
```

The control plane node is usually tainted so application pods are not scheduled there; only the two workers need labels for this project.

## Usage

1. Create namespaces:

   ```bash
   kubectl apply -f k8s/namespaces.yaml
   ```

2. Install or verify Cert-Manager, then apply the issuer configuration (if using TLS). Edit `k8s/cert-manager/cluster-issuer.yaml` and set `spec.acme.email` to your address before applying.

   ```bash
   kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
   ```

3. Create the WordPress Secret **before** applying the rest of `dev/` (the Deployment expects `wordpress-secret`). If `WORDPRESS_AUTO_INSTALL` is `true` in the ConfigMap, include **`WORDPRESS_ADMIN_PASSWORD`** in the Secret (see examples) so `wp core install` can run on first start.

   - **Option A — env file + script:**  
     `cp k8s/examples/dev/secret.env.example k8s/dev/secret.env`, edit, then `bash scripts/apply-dev-secret.sh`
   - **Option B — YAML manifest:**  
     `cp k8s/examples/dev/wordpress-secret.example.yaml k8s/dev/secret.yaml`, replace placeholders, then `kubectl apply -f k8s/dev/secret.yaml`

4. Create the MariaDB Secret **before** applying `mariadb.yaml` (StatefulSet pods need `mariadb-secret`). **`MARIADB_PASSWORD` must match `WORDPRESS_DB_PASSWORD`** in the WordPress Secret.

   ```bash
   cp k8s/examples/dev/mariadb-secret.example.yaml k8s/dev/mariadb-secret.yaml
   # edit passwords, then:
   kubectl apply -f k8s/dev/mariadb-secret.yaml
   ```

5. Deploy the dev manifests (no committed application secrets in this folder):

   ```bash
   kubectl apply -f k8s/dev/
   ```

   Apply order is handled if you apply the whole directory after both secrets exist. Ensure your cluster has a default **StorageClass** (or edit `mariadb.yaml` to set `storageClassName` on the volume claim) so the MariaDB PVC can bind on `192.168.100.11`.

## Notes

- Raw manifests under `k8s/dev/` are for development; production is normally deployed via Helm (`values-prod.yaml`) unless you add `k8s/prod/`.
- `ingress.yaml` is configured for TLS and host routing.
- Real credentials must not be committed: use `k8s/examples/dev/` templates, Helm `values-*-secrets.yaml`, or CI-injected `kubectl`/`helm` flags.
- If TLS certificate issuance fails, verify that the ingress host and DNS are properly configured.

## Validation

To confirm resources are created successfully:

```bash
kubectl get namespaces
kubectl get all -n dev
kubectl get all -n prod
```