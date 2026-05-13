# Kubernetes Cluster Support

Application resources for both dev and prod are deployed with the Helm chart in `helm/wordpress`.
This directory now only keeps cluster-level Kubernetes resources that are useful before installing the chart.

## Contents

- `namespaces.yaml` - Optional namespace definitions for the cluster.
- `cert-manager/` - Certificate management resources for issuing TLS certificates.

## Three-node Layout (Example, k3s)

This repo assumes a [k3s](https://docs.k3s.io/) cluster: one server runs the API and control plane; agents join the server and run workloads.

| Node (example name) | IP | Role |
|---------------------|----|------|
| `k8s-master` | `192.168.100.10` | k3s server |
| `k8s-worker-mariadb` | `192.168.100.11` | k3s agent for MariaDB StatefulSet (`role=mariadb`) |
| `k8s-worker-wordpress` | `192.168.100.12` | k3s agent for WordPress Deployment (`role=wordpress`) |

k3s servers can still schedule pods unless you taint them. The Helm values use node selectors in dev so MariaDB and WordPress run on the intended workers.

## Cluster Setup

Scripts in `scripts/` automate the same steps as the [k3s quick start](https://docs.k3s.io/quick-start). Clone this repo on each VM (or copy the scripts), then run as below. Extra server/agent flags can be passed via `INSTALL_K3S_EXEC` (see k3s install env docs).

### 1. Server (first node, e.g. `k8s-master` at `192.168.100.10`)

```bash
cd /path/to/web_services
sudo bash scripts/k3s-install-server.sh
```

Equivalent one-liner:

```bash
curl -sfL https://get.k3s.io | sh -s - server --write-kubeconfig-mode 644
```

### 2. Join token (server only, root)

```bash
sudo bash scripts/k3s-print-join-token.sh
```

The token is printed on **stdout** (one line); messages go to stderr so you can run `K3S_TOKEN=$(sudo bash scripts/k3s-print-join-token.sh)` on the server if you prefer. Copy the token for the next step (treat it like a password).

### 3. Agents (each worker, e.g. MariaDB and WordPress nodes)

Replace `<NODE_TOKEN>` with the output from step 2. `K3S_URL` must be the server’s Kubernetes API URL (default k3s port `6443`).

```bash
cd /path/to/web_services
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<NODE_TOKEN>' bash scripts/k3s-install-agent.sh
```

Equivalent one-liner:

```bash
curl -sfL https://get.k3s.io | K3S_URL=https://192.168.100.10:6443 K3S_TOKEN="<NODE_TOKEN>" sh -s - agent
```

### 4. Label workload nodes

Node names must match `kubectl get nodes` (hostname). Defaults match the table above; override if your workers use different names (for example from `docs/setup.md`):

```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # on the server, or use your kubeconfig
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress
```

### 5. Apply optional cluster support resources

```bash
kubectl apply -f k8s/namespaces.yaml
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
```

Install cert-manager before applying the ClusterIssuer. Edit `k8s/cert-manager/cluster-issuer.yaml` and set `spec.acme.email` to your real email address.

### Recording completion

When the cluster is up, `kubectl get nodes` should list the server and each agent **Ready**. You can paste that output into a GitHub issue or your runbook the same way as `scripts/verify-network-plan.sh` for networking.

## Deploy With Helm

Dev:

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
# Edit values-dev.secrets.yaml, then:
helm upgrade --install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

Prod:

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
# Edit values-prod.secrets.yaml, then:
helm upgrade --install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

The dev values enable an in-cluster MariaDB StatefulSet, headless Service, Secret, and persistent volume claim template. Production uses the database host configured in `values-prod.yaml` unless you set `mariadb.enabled=true`.

Both dev and prod use cert-manager with the `letsencrypt-prod` ClusterIssuer. The Helm chart creates a `Certificate` for each environment:

- Dev: `dev.wp.cloud-ip.cc` stored in `dev-wordpress-tls`
- Prod: `prod.wp.cloud-ip.cc` stored in `prod-wordpress-tls`

Make sure both DNS records point to your ingress controller before installing the chart, otherwise the Let's Encrypt HTTP-01 challenge will fail.

## Validation

```bash
helm lint ./helm/wordpress -f helm/wordpress/values-dev.yaml -f helm/wordpress/values-dev.secrets.example.yaml
helm lint ./helm/wordpress -f helm/wordpress/values-prod.yaml -f helm/wordpress/values-prod.secrets.example.yaml
helm template wordpress ./helm/wordpress --namespace dev -f helm/wordpress/values-dev.yaml -f helm/wordpress/values-dev.secrets.example.yaml
helm template wordpress ./helm/wordpress --namespace prod -f helm/wordpress/values-prod.yaml -f helm/wordpress/values-prod.secrets.example.yaml
```