# TLS inside Argo CD

Argo terminates **HTTPS** using a **Let’s Encrypt** cert in the Kubernetes secret **`argocd-server-tls`**. Port **8443** on cicd is served by **`k8s/argocd/edge/nginx-8443.yaml`** (same cert). Proxmox **DNAT**s public **8443** → **`192.168.100.20:8443`**.

## Prerequisites

- DNS: **`argocd.wp.cloud-ip.cc`** → **`51.158.200.91`**
- Argo CD installed via Helm (`k8s/argocd/values.yaml` with **`server.insecure: false`**)
- **`kubectl`** / **`helm`** from **cicd** with working **`KUBECONFIG`**

## 1. Obtain a certificate (on **cicd** VM)

Public **:80** is used by WordPress, so use **DNS-01**:

```bash
sudo apt update
sudo apt install -y certbot

sudo certbot certonly --manual --preferred-challenges dns -d argocd.wp.cloud-ip.cc
```

Follow prompts (add the **TXT** record your DNS provider shows).  
Files end up under:

`/etc/letsencrypt/live/argocd.wp.cloud-ip.cc/fullchain.pem`  
`/etc/letsencrypt/live/argocd.wp.cloud-ip.cc/privkey.pem`

## 2. Create the Kubernetes TLS secret

From **cicd** (repo root):

```bash
export KUBECONFIG="$HOME/.kube/config"

bash scripts/argocd-install-server-tls-secret.sh argocd.wp.cloud-ip.cc
```

This creates/updates **`argocd-server-tls`** in namespace **`argocd`** and restarts **`argocd-server`**.

## 3. Helm upgrade (TLS mode + public URL)

```bash
cd ~/web_services

helm upgrade argocd argo/argo-cd \
  -n argocd \
  -f k8s/argocd/values.yaml \
  --wait
```

`values.yaml` sets:

- **`configs.params.server.insecure: "false"`** — Argo serves real HTTPS; HTTP redirects to HTTPS
- **`configs.cm.url: https://argocd.wp.cloud-ip.cc:8443`** — must match what users type in the browser

## 4. Proxmox DNAT

Ensure **8443** goes to Argo’s **NodePort**, not nginx on cicd:

```text
tcp dpt:8443 → 192.168.100.20:8443
```

**Do not** DNAT **8443 → :8443** on cicd unless you run nginx there.

## 5. Verify

```bash
curl -vk https://argocd.wp.cloud-ip.cc:8443/ 2>&1 | grep -E 'subject:|issuer:|HTTP/'
```

Expect **issuer** like **Let's Encrypt**, not **O=Argo CD**.

Browser: **https://argocd.wp.cloud-ip.cc:8443** — padlock should be valid.

CLI (no `--insecure` once cert is trusted):

```bash
argocd login argocd.wp.cloud-ip.cc:8443 --username admin --grpc-web
```

## 6. Renewal (every ~90 days)

```bash
sudo certbot renew
bash scripts/argocd-install-server-tls-secret.sh argocd.wp.cloud-ip.cc
```

Optional cron on **cicd**:

```cron
0 3 * * * certbot renew --quiet && /home/vm/web_services/scripts/argocd-install-server-tls-secret.sh argocd.wp.cloud-ip.cc
```

## Optional: cert-manager instead of certbot

If you install **cert-manager** with a **DNS-01 ClusterIssuer**, you can set **`server.certificate.enabled: true`** in Helm instead of the manual secret script. This repo defaults to **manual certbot + secret** to avoid an extra cluster dependency.

## Troubleshooting

| Issue | Check |
|-------|--------|
| Still **O=Argo CD** cert | Secret missing/wrong name; **`server.insecure`** still **true**; restart **`argocd-server`** |
| **x509** name mismatch | Cert must include **`argocd.wp.cloud-ip.cc`** as SAN |
| Redirect to wrong port | **`configs.cm.url`** must include **`:8443`** |
| Connection refused on public URL | DNAT to **30443**; **`kubectl get pods -n argocd`**; firewall on cicd |
