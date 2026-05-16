# TLS on the cicd VM (no nginx on Proxmox)

**Proxmox** only does **port forwarding (DNAT)**. Each app VM terminates its own HTTPS.

| Layer | Role |
|-------|------|
| **Proxmox** | DNAT only — no nginx |
| **192.168.100.12** (WordPress) | TLS for `wp.cloud-ip.cc`, `dev.wp.cloud-ip.cc` (your existing stack) |
| **192.168.100.20** (cicd) | TLS for `argocd.wp.cloud-ip.cc` via **nginx on the cicd OS** → Argo NodePort HTTP |

Argo CD stays **`server.insecure: true`** in Helm; nginx on **cicd** talks to **`http://127.0.0.1:30080`** (or `http://192.168.100.20:30080`).

---

## 1. Proxmox DNAT (keep / adjust)

Example (interfaces **`vmbr0`** / **`vmbr1`** as on your host):

```bash
# WordPress (unchanged)
# PREROUTING -i vmbr0 -p tcp --dport 80  -j DNAT --to-destination 192.168.100.12:80
# PREROUTING -i vmbr0 -p tcp --dport 443 -j DNAT --to-destination 192.168.100.12:443

# Argo — to nginx on cicd (not straight to NodePort 30443)
iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 8443 -j DNAT --to-destination 192.168.100.20:8443
iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.20 --dport 8443 -j MASQUERADE
```

**Do not** DNAT **8443 → 192.168.100.20:30443** once nginx on cicd listens on **8443**.

Optional HTTP redirect for Argo only (if you can spare a public port, e.g. **8080**):

```bash
iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 8080 -j DNAT --to-destination 192.168.100.20:80
```

Then nginx on cicd listens **:80** only for `argocd.wp.cloud-ip.cc` → **301** to **https://argocd.wp.cloud-ip.cc:8443**.  
(Public **:80** stays on WordPress; Argo HTTP redirect uses **:8080** unless you add a redirect vhost on the **WordPress** nginx for `argocd.wp.cloud-ip.cc`.)

---

## 2. Certificate on **cicd** (DNS-01)

Port **80** on the public IP is usually WordPress, so use **DNS-01** for **`argocd.wp.cloud-ip.cc`**:

```bash
sudo apt update
sudo apt install -y nginx certbot

sudo certbot certonly --manual --preferred-challenges dns -d argocd.wp.cloud-ip.cc
# or your DNS provider plugin: certbot certonly --dns-... -d argocd.wp.cloud-ip.cc
```

Certs: `/etc/letsencrypt/live/argocd.wp.cloud-ip.cc/fullchain.pem` and `privkey.pem`.

---

## 3. Nginx on **cicd** (not in Kubernetes)

**`/etc/nginx/sites-available/argocd.wp.cloud-ip.cc`**:

```nginx
# Optional: only if you DNAT public :8080 → cicd:80 (see above)
server {
    listen 80;
    server_name argocd.wp.cloud-ip.cc;
    return 301 https://$host:8443$request_uri;
}

server {
    listen 8443 ssl http2;
    server_name argocd.wp.cloud-ip.cc;

    ssl_certificate     /etc/letsencrypt/live/argocd.wp.cloud-ip.cc/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/argocd.wp.cloud-ip.cc/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:30080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }
}
```

```bash
sudo ln -sf /etc/nginx/sites-available/argocd.wp.cloud-ip.cc /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo ufw allow 8443/tcp   # if ufw is enabled
```

---

## 4. Helm — public URL

**`k8s/argocd/values-edge-url.example.yaml`**:

```yaml
configs:
  cm:
    url: "https://argocd.wp.cloud-ip.cc:8443"
```

```bash
helm upgrade argocd argo/argo-cd -n argocd \
  -f k8s/argocd/values.yaml \
  -f k8s/argocd/values-edge-url.example.yaml \
  --wait
```

---

## 5. Test

```bash
curl -sI https://argocd.wp.cloud-ip.cc:8443/ | head -5
```

Browser should show a **Let’s Encrypt** cert (issued for `argocd.wp.cloud-ip.cc`), not **O=Argo CD**.

---

## WordPress

No change on **cicd** for WP. Keep **80/443** DNAT → **192.168.100.12** and your existing WP TLS (separate cert is fine: one for WP hostnames, one for `argocd.wp.cloud-ip.cc` on **cicd**).

---

## Alternative: no nginx on cicd either

Use **cert-manager** or a manual **`argocd-server-tls`** secret in the cluster (Option B). See **`OPTION-B-TLS.md`** — recommended default in **`values.yaml`**.
