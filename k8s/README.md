# Kubernetes Manifests

This directory contains Kubernetes manifests for the WordPress application deployment and cluster support resources.

## Contents

- `namespaces.yaml` — Namespace definitions for the cluster.
- `cert-manager/` — Certificate management resources for issuing TLS certificates.
- `dev/` — Development manifests (`configmap`, `deployment`, `service`, `ingress`, `mariadb` StatefulSet + headless Service). Real `secret.yaml`, `mariadb-secret.yaml`, and `secret.env` live under `k8s/dev/` locally and are gitignored; copy from `k8s/examples/dev/`.
- `examples/` — Non-deployed templates (e.g. Secret examples) so `kubectl apply -f k8s/dev/` does not apply placeholders.
- `prod/` — Not checked in here; use the Helm chart with `helm/wordpress/values-prod.yaml`, or add a `k8s/prod/` tree alongside `dev/` if you want raw manifests for production.

## Three-node layout (example, k3s)

This repo assumes a [k3s](https://docs.k3s.io/) cluster: one **server** runs the API and control plane; **agents** join the server and run workloads.

| Node (example name) | IP             | Role |
|---------------------|----------------|------|
| `k8s-master`        | `192.168.100.10` | k3s **server** (API, etcd or embedded datastore). |
| `k8s-worker-mariadb` | `192.168.100.11` | k3s **agent**; MariaDB **StatefulSet** (`nodeSelector`: `role: mariadb`). |
| `k8s-worker-wordpress` | `192.168.100.12` | k3s **agent**; WordPress **Deployment** (`nodeSelector`: `role: wordpress`). |

k3s servers can still schedule pods unless you taint them; if you want the server to stay “control plane only,” add a taint to the server node or pass server install flags such as `--node-taint` (see [k3s server CLI](https://docs.k3s.io/cli/server)). The `nodeSelector` labels in the manifests still pin MariaDB and WordPress to the two agents.

## What you run on the cluster (k3s)

1. **Install k3s on the first VM (192.168.100.10) as the server.** There is no `kubeadm` and no separate CNI step: k3s ships with a CNI (default [Flannel](https://docs.k3s.io/networking/basic-network-options)). Typical install:

   ```bash
   curl -sfL https://get.k3s.io | sh -s - server --write-kubeconfig-mode 644
   ```

   If clients reach the API by IP, add a SAN, for example:

   ```bash
   curl -sfL https://get.k3s.io | sh -s - server --write-kubeconfig-mode 644 --tls-san 192.168.100.10
   ```

   See [Quick-Start](https://docs.k3s.io/quick-start) and [Server configuration](https://docs.k3s.io/cli/server) for hardened or air-gapped setups.

2. **Install k3s on each worker as an agent** and join the server. On the server, read the join token:

   ```bash
   sudo cat /var/lib/rancher/k3s/server/node-token
   ```

   On **192.168.100.11** and **192.168.100.12**:

   ```bash
   curl -sfL https://get.k3s.io | K3S_URL=https://192.168.100.10:6443 K3S_TOKEN="<NODE_TOKEN>" sh -s - agent
   ```

3. **Use `kubectl` against the cluster.** On the server, `/etc/rancher/k3s/k3s.yaml` is the kubeconfig. From another machine, copy that file to `~/.kube/config` and set `clusters[0].cluster.server` to `https://192.168.100.10:6443` if needed.

4. **Wait until agents are `Ready`**, then **label** the database and app nodes. Names must match `kubectl get nodes` (often the VM hostname):

   ```bash
   kubectl label node k8s-worker-mariadb role=mariadb --overwrite
   kubectl label node k8s-worker-wordpress role=wordpress --overwrite
   ```

   If your node names differ, substitute them (for example `kubectl label node <your-node-name> role=mariadb --overwrite`).

5. **Create secrets** in namespace `dev`: `wordpress-secret` and `mariadb-secret`. **`MARIADB_PASSWORD` must equal `WORDPRESS_DB_PASSWORD`** so WordPress can log in to MariaDB. Copy from `k8s/examples/dev/` into `k8s/dev/` as described in [Usage](#usage) below.

6. **Apply manifests** (after both secrets exist):

   ```bash
   kubectl apply -f k8s/namespaces.yaml
   kubectl apply -f k8s/dev/
   ```

7. **Storage for MariaDB:** k3s normally installs the **`local-path` StorageClass** automatically, so the StatefulSet PVC in `k8s/dev/mariadb.yaml` can bind without extra setup. If your cluster has no default StorageClass, install one or set `storageClassName` under `volumeClaimTemplates` in `mariadb.yaml` so the PVC can bind on the MariaDB node.

8. **MariaDB bootstrap:** the in-cluster StatefulSet uses the official `mariadb` image with **`MARIADB_*` environment variables** from `mariadb-secret`, not `db/Dockerfile` + `init.sql`. That keeps credentials in Kubernetes Secrets only. You can still run MariaDB in Docker on the VM instead of this StatefulSet if you prefer.

9. **Ingress and other system workloads:** k3s may install **Traefik** by default; you can disable it and use another ingress (for example the NGINX Ingress in this repo’s cert-manager flow). CoreDNS, the ingress controller, cert-manager, and similar components need schedulable nodes. If only **.11** and **.12** should run user workloads, ensure the server is tainted or accept that some system pods may run on the server—either way, confirm `kubectl get pods -A` is healthy before relying on ingress and TLS.

## Usage

The steps below cover namespaces, cert-manager, secrets, and applying `k8s/dev/`. **Install the k3s server and agents, kubeconfig, node labels, and storage expectations first** (see [What you run on the cluster (k3s)](#what-you-run-on-the-cluster-k3s)).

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

   Apply order is fine if you apply the whole directory after both secrets exist. For MariaDB PVC binding, see [checklist step 7](#what-you-run-on-the-cluster-k3s) (StorageClass / `local-path` on k3s).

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