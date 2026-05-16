# Argo CD (in-cluster, Kubernetes)

Argo CD runs **inside the k3s cluster** as Helm-managed workloads (not Docker Compose). Use **`kubectl`** from any admin host (e.g. `cicd` at `192.168.100.20` with `KUBECONFIG` pointing at the API on `.10`).

## 1. Prerequisites

- Cluster up; `kubectl get nodes` shows all nodes **Ready**.
- **`cicd` joined as a k3s agent** and labeled for Argo CD scheduling:

```bash
kubectl label node cicd role=cicd --overwrite
```

  If you put a **`NoSchedule` taint** on `cicd`, add matching **tolerations** in the Helm chart or Argo CD pods will stay **Pending**.

- WordPress workers still use `scripts/k3s-label-nodes.sh` (`role=mariadb` / `role=wordpress`); that is independent of Argo’s `role=cicd` label.
- `helm` installed on the machine where you run commands.

## 2. Install Argo CD (Helm)

Run from **cicd** (or any host) with a kubeconfig whose `server:` URL reaches the cluster API (for LAN k3s that is usually **`https://192.168.100.10:6443`**, not `localhost:8080`). On the control plane you can use `KUBECONFIG=/etc/rancher/k3s/k3s.yaml` instead.

```bash
cd ~/web_services   # or the path where this repo is cloned
export KUBECONFIG=/opt/argocd/kubeconfig   # or ~/.kube/config pointing at the API

helm repo add argo https://argoproj.github.io/argo-helm
helm repo update

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install argocd argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  -f k8s/argocd/values.yaml \
  --wait
```

After a **full uninstall** (CRDs removed), keep **`crds.install: true`** in `values.yaml` so Helm recreates `*.argoproj.io` CRDs. If CRDs already exist from another method and Helm errors on ownership, set **`crds.install: false`** and align with `scripts/argocd-cleanup-manifest-install.sh` / docs.

**Scheduling:** `k8s/argocd/values.yaml` sets **`global.nodeSelector.role: cicd`** so Argo CD runs on the **`cicd`** node (after `kubectl label node cicd role=cicd`). To run on **`k8s-worker-wordpress`** instead, set **`role: wordpress`** there and ensure that node is labeled. To allow any node, remove the **`role:`** line under `global.nodeSelector`.

**Access (defaults in `values.yaml`):** NodePort **HTTP 30080**, **HTTPS 30443** on a node IP (with Argo on **`cicd`**, use e.g. **`http://192.168.100.20:30080`** or **`https://192.168.100.20:30443`**). For production, prefer **Ingress + TLS** and turn off `server.insecure`.

### Public HTTPS (Proxmox / nginx) — HTTP→HTTPS and a real certificate

If you DNAT **`https://PUBLIC_IP:8443`** to Argo’s NodePort, the browser still sees **Argo’s self-signed** cert (or cleartext if you use HTTP NodePort). For **HTTP→HTTPS redirect** and a **trusted** certificate:

1. Create a **DNS name** (e.g. `argocd.example.com`) pointing to **`51.158.200.91`**. **Let’s Encrypt does not issue for a bare public IP** with normal HTTP-01.
2. On the edge host (Proxmox or a tiny VM), run **certbot** (or **acme.sh**) for that hostname and install **nginx** (or Caddy/Traefik) using the generated **`fullchain.pem` / `privkey.pem`**.
3. Use **`k8s/argocd/edge/nginx-argocd.conf.example`**: nginx listens **`:8443` ssl**, redirects **`:80` → `https://$host:8443$request_uri`**, and **`proxy_pass`** to **`http://192.168.100.20:30080`** (keep **`server.insecure: true`** in Helm so Argo serves HTTP to nginx).
4. Merge **`k8s/argocd/values-edge-url.example.yaml`** (copy, set **`configs.cm.url`** to the same **`https://fqdn:8443`**) so Argo CD’s **`url`** matches the browser and redirects/OIDC stay correct:

```bash
helm upgrade argocd argo/argo-cd -n argocd \
  -f k8s/argocd/values.yaml \
  -f k8s/argocd/values-edge-url.example.yaml \
  --wait
```

**Hairpin:** LAN clients curling **`https://PUBLIC_IP:8443`** may not hit **`-i vmbr0`** DNAT; use the **DNS name** or **`https://192.168.100.20:30443`** internally.

**Health check after install:**

```bash
kubectl get pods -n argocd -o wide
kubectl describe node cicd | sed -n '/Conditions:/,/Addresses/p'
```

Initial admin password:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

Local UI without NodePort:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
# https://localhost:8080
```

## 3. Register Git and Applications

1. UI → **Settings** → **Repositories** — add your repo (PAT if private).
2. Edit **`repoURL`** / **`targetRevision`** in:
   - `k8s/argocd/applications/wordpress-dev.yaml`
   - `k8s/argocd/applications/wordpress-prod.yaml`
3. Apply:

```bash
kubectl apply -f k8s/argocd/applications/wordpress-dev.yaml
kubectl apply -f k8s/argocd/applications/wordpress-prod.yaml
```

## 4. Secrets before sync

- `kubectl apply -f k8s/namespaces.yaml`
- WordPress credentials: `k8s/examples/wordpress-helm-credentials.secret.example.yaml` or  
  `python3 scripts/generate-helm-secrets-yaml.py k8s-secret --namespace dev | kubectl apply -f -`
- Registry pull secret `ghcr-credentials` per namespace if images are private.

Dev/prod Helm values already set `wordpress.existingSecret: wordpress-helm-credentials`.

## 5. GitHub Actions

Set **`ARGOCD_SERVER`** to a URL reachable from the runner (e.g. `https://192.168.100.12:30443` with NodePort, or your Ingress hostname). Use **`--grpc-web --insecure`** if TLS is self-signed or HTTP NodePort as configured.

| Secret | Purpose |
|--------|---------|
| `KUBE_CONFIG` | Base64 kubeconfig (for applying Secrets) |
| `ARGOCD_SERVER` | Argo CD API URL |
| `ARGOCD_PASSWORD` or `ARGOCD_AUTH_TOKEN` | Login |
| `REGISTRY_*`, `WORDPRESS_DB_PASSWORD` | Deploy jobs |

Do **not** run `helm upgrade` for the same release from Actions if Argo owns it — workflows only refresh Secrets and `argocd app sync`.

## Troubleshooting Helm install (leftover `install.yaml`)

If Helm errors on **`applications.argoproj.io`** ownership and CRDs were applied outside Helm, set **`crds.install: false`** in `values.yaml` so Helm does not try to adopt those CRDs.

If instead Helm errors on **ClusterRole** `argocd-*`, run a cluster cleanup then install:

```bash
export KUBECONFIG=/opt/argocd/kubeconfig
bash scripts/argocd-cleanup-manifest-install.sh
sleep 10
helm upgrade --install argocd argo/argo-cd -n argocd --create-namespace -f k8s/argocd/values.yaml --wait
```

**Nuclear option:** delete all Argo CRDs (only if you have no `Application` objects to keep), set **`crds.install: true`** in `values.yaml`, then Helm install:

```bash
kubectl get crd -o name | grep argoproj.io | xargs -r kubectl delete
```

WordPress namespaces **`dev`** and **`prod`** are unrelated to **`argocd`**.

## Do not use Docker Compose for Argo CD

This repo does **not** ship `docker/argocd/`. If you previously scaled in-cluster Argo to zero for Compose, reinstall with the Helm command above (step 2).
