# Argo CD — browser shows "Not secure"

TLS is terminated at **edge nginx** on the WordPress VM (`192.168.100.12`). Argo inside the cluster speaks HTTP on NodePort **30080** only.

## Correct URL

Use **exactly**:

**https://argocd.wp.cloud-ip.cc**

Run from your laptop: `bash scripts/argocd-check-browser-tls.sh`

| Do not use | Why |
|------------|-----|
| `http://…` | Browser labels HTTP as "Not secure" |
| `https://51.158.200.91` | Certificate is for the hostname, not the IP |
| `https://192.168.100.20:30443` | Hostname mismatch |
| Old bookmark `:8443` only on cicd | Use `:443` or edge `:8443` (see below) |

## From your LAN

Public DNS points `argocd.wp.cloud-ip.cc` at the public IP. Some routers break **hairpin NAT**, so the browser may hit the wrong host or certificate.

Add on your PC (once):

```text
192.168.100.12  argocd.wp.cloud-ip.cc
```

Then open **https://argocd.wp.cloud-ip.cc** again.

## After fixes on the server

1. Clear site data for `argocd.wp.cloud-ip.cc` (old self-signed or wrong port cached).
2. Or use a private/incognito window.

## Proxmox

- **443** → WordPress VM `192.168.100.12:443` (shared with WordPress; SNI selects Argo vhost).
- **8443** → WordPress VM `192.168.100.12:8443` (optional; same Argo cert).

Renew cert: `bash scripts/argocd-issue-tls-acme.sh` on the WordPress VM.

## Chrome DevTools: CSP / `unsafe-eval`

That message is **not** the address-bar “Not secure” warning. Argo’s UI needs `script-src 'unsafe-eval'`; this is set in `k8s/argocd/values.yaml` as `server.content.security.policy`. After `helm upgrade`, hard-refresh the page (Ctrl+Shift+R).

If **Incognito is secure** but normal Chrome is not, clear site data for `argocd.wp.cloud-ip.cc` (padlock → Site settings → Clear data).
