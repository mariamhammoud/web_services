# Kubernetes Manifests

This directory contains Kubernetes manifests for the WordPress application deployment and cluster support resources.

## Contents

- `namespaces.yaml` — Namespace definitions for the cluster.
- `cert-manager/` — Certificate management resources for issuing TLS certificates.
- `dev/` — Development manifests (`configmap`, `deployment`, `service`, `ingress`, `mariadb` StatefulSet + headless Service). Real `secret.yaml`, `mariadb-secret.yaml`, and `secret.env` live under `k8s/dev/` locally and are gitignored; copy from `k8s/examples/dev/`.
- `examples/` — Non-deployed templates (e.g. Secret examples) so `kubectl apply -f k8s/dev/` does not apply placeholders.
- `prod/` — Not checked in here; use the Helm chart with `helm/wordpress/values-prod.yaml`, or add a `k8s/prod/` tree alongside `dev/` if you want raw manifests for production.

## Three-node layout (example, k3s)

This repo assumes a [k3s](https://docs.k3s.io/) cluster (not kubeadm): one **server** runs the Kubernetes API and control plane; **agents** join the server and run workloads.

| Node (example name) | IP             | Role |
|---------------------|----------------|------|
| `k8s-master`        | `192.168.100.10` | k3s **server** (API, etcd or embedded datastore). |
| `k8s-worker-mariadb` | `192.168.100.11` | k3s **agent**; MariaDB **StatefulSet** (`nodeSelector`: `role: mariadb`). |
| `k8s-worker-wordpress` | `192.168.100.12` | k3s **agent**; WordPress **Deployment** (`nodeSelector`: `role: wordpress`). |

On the first VM install the server (see [Quick-Start](https://docs.k3s.io/quick-start) for flags and TLS options). On each worker install an agent, pointing at the server URL and using the node token from the server (for example `/var/lib/rancher/k3s/server/node-token`):

```bash
curl -sfL https://get.k3s.io | K3S_URL=https://192.168.100.10:6443 K3S_TOKEN="<NODE_TOKEN>" sh -s - agent
```

Use `kubectl` from the server or copy `/etc/rancher/k3s/k3s.yaml` to your workstation as `~/.kube/config` (set `server:` to `https://192.168.100.10:6443` if you connect remotely).

After agents are `Ready`, label them so workloads schedule on the right host (use your real node names from `kubectl get nodes`):

```bash
kubectl label node k8s-worker-mariadb role=mariadb --overwrite
kubectl label node k8s-worker-wordpress role=wordpress --overwrite
```

k3s servers can still schedule pods unless you taint them; if you want the server to stay “control plane only,” add a taint to the server node or pass server install flags such as `--node-taint` (see [k3s server CLI](https://docs.k3s.io/cli/server)). The `nodeSelector` labels above still pin MariaDB and WordPress to the two agents.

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