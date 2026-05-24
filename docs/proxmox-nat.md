# Proxmox NAT / port forwarding

Public IP **`51.158.200.91`** on **`vmbr0`**. Cluster LAN **`192.168.100.0/24`** on **`vmbr1`** (gateway **`192.168.100.1`** on the Proxmox host).

Proxmox only **DNAT**s inbound traffic; each VM runs its own app (nginx, Argo, Docker, etc.).

## Port map (recommended / as-built)

| Public port | Destination | Service |
|-------------|-------------|---------|
| **80** | `192.168.100.12:80` | WordPress HTTP |
| **443** | `192.168.100.12:443` | WordPress HTTPS |
| **8443** | `192.168.100.12:8443` | Argo CD HTTPS (edge nginx on WordPress VM; same cert as :443) |
| **13000** | `192.168.100.12:13000` (HTTPS) or `192.168.100.30:3000` (HTTP legacy) | Grafana — prefer **`https://grafana.wp.cloud-ip.cc`** on **443** |
| ~~**19090**~~ | ~~`192.168.100.30:9090`~~ | **Not public by default** — Prometheus has no login; use LAN or Grafana |

**Prometheus (no public port):** `http://192.168.100.30:9090` from the LAN, or query via Grafana. To expose **19090** on the internet anyway, see [Optional public Prometheus](#optional-public-prometheus-not-recommended).

**LAN access (no DNAT):**

| Service | URL |
|---------|-----|
| WordPress | `https://192.168.100.12` |
| Argo | `https://192.168.100.20:30443` |
| Grafana | `http://192.168.100.30:3000` |
| Prometheus | `http://192.168.100.30:9090` |

**Hairpin:** From inside `192.168.100.0/24`, `http://51.158.200.91:…` may not work; use the LAN URLs above.

**Browser shows “Not secure” on LAN but TLS tests pass on `192.168.100.12`:** Your PC resolves `wp.cloud-ip.cc` to `51.158.200.91`. Without hairpin NAT, `:443` to that IP from inside the LAN can fail or fall back to HTTP (Chrome labels HTTP as “Not secure”). Fixes:

1. **Quick (one PC):** `/etc/hosts` → `192.168.100.12 wp.cloud-ip.cc dev.wp.cloud-ip.cc`
2. **LAN DNS:** Internal zone pointing those names to `192.168.100.12`
3. **Proxmox hairpin (recommended):** On the host, also DNAT when traffic to the public IP arrives on `vmbr1`:

```text
post-up   iptables -t nat -A PREROUTING -i vmbr1 -d 51.158.200.91 -p tcp --dport 80 -j DNAT --to-destination 192.168.100.12:80
post-up   iptables -t nat -A PREROUTING -i vmbr1 -d 51.158.200.91 -p tcp --dport 443 -j DNAT --to-destination 192.168.100.12:443
```

Then `ifreload -a` or reboot. External users are unchanged; LAN clients can use the public hostname over HTTPS.

---

## Rules of thumb (avoid duplicates)

1. **LAN outbound MASQUERADE** — define **only once**, on **`vmbr1`**:
   `post-up iptables -t nat -A POSTROUTING -s 192.168.100.0/24 -o vmbr0 -j MASQUERADE`
2. **Per-service MASQUERADE** — on **`vmbr0`** `post-up` only (ports 80, 443, 30443, 3000 — not 9090 if Prometheus is LAN-only).
3. **Do not** add the same `iptables` line manually and in `interfaces` — use one source of truth.
4. After edits: `ifreload -a` then `iptables -t nat -L POSTROUTING -n --line-numbers` — expect **6** POSTROUTING lines (1 LAN + 5 per-service), **not** two LAN lines.

**One-time cleanup on the host:**

```bash
cd /path/to/web_services
sudo bash scripts/proxmox-harden-monitoring-nat.sh
```

Removes duplicate LAN MASQUERADE and public **19090** DNAT. To keep public Prometheus: `sudo ALLOW_PUBLIC_PROMETHEUS=1 bash scripts/proxmox-harden-monitoring-nat.sh`

---

## `/etc/network/interfaces` example (Option B, hardened)

Backup first: `cp /etc/network/interfaces /etc/network/interfaces.bak`.

**Important:** The **`192.168.100.0/24` MASQUERADE** block appears **only under `vmbr1`**, not under `vmbr0`.

```text
auto lo
iface lo inet loopback

iface eno1 inet manual
iface eno2 inet manual

auto vmbr0
iface vmbr0 inet static
        address 51.158.200.91/24
        gateway 51.158.200.1
        bridge-ports eno1
        bridge-stp off
        bridge-fd 0
        hwaddress c8:1f:66:c7:db:63

        # --- WordPress (192.168.100.12) ---
        post-up   iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 80 -j DNAT --to-destination 192.168.100.12:80
        post-down iptables -t nat -D PREROUTING -i vmbr0 -p tcp --dport 80 -j DNAT --to-destination 192.168.100.12:80
        post-up   iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 80 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 80 -j MASQUERADE
        post-up   iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 443 -j DNAT --to-destination 192.168.100.12:443
        post-down iptables -t nat -D PREROUTING -i vmbr0 -p tcp --dport 443 -j DNAT --to-destination 192.168.100.12:443
        post-up   iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 443 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 443 -j MASQUERADE

        # --- Argo CD Option B (192.168.100.20:30443) ---
        post-up   iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 8443 -j DNAT --to-destination 192.168.100.12:8443
        post-down iptables -t nat -D PREROUTING -i vmbr0 -p tcp --dport 8443 -j DNAT --to-destination 192.168.100.12:8443
        post-up   iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 8443 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.12 --dport 8443 -j MASQUERADE

        # --- Grafana only on monitoring VM (192.168.100.30:3000) ---
        post-up   iptables -t nat -A PREROUTING -i vmbr0 -p tcp --dport 13000 -j DNAT --to-destination 192.168.100.30:3000
        post-down iptables -t nat -D PREROUTING -i vmbr0 -p tcp --dport 13000 -j DNAT --to-destination 192.168.100.30:3000
        post-up   iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.30 --dport 3000 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.30 --dport 3000 -j MASQUERADE

        # --- FORWARD (optional if policy ACCEPT) ---
        post-up   iptables -A FORWARD -p tcp -d 192.168.100.12 -m multiport --dports 80,443 -j ACCEPT
        post-down iptables -D FORWARD -p tcp -d 192.168.100.12 -m multiport --dports 80,443 -j ACCEPT
        post-up   iptables -A FORWARD -p tcp -d 192.168.100.12 --dport 8443 -j ACCEPT
        post-down iptables -D FORWARD -p tcp -d 192.168.100.12 --dport 8443 -j ACCEPT
        post-up   iptables -A FORWARD -p tcp -d 192.168.100.30 --dport 3000 -j ACCEPT
        post-down iptables -D FORWARD -p tcp -d 192.168.100.30 --dport 3000 -j ACCEPT

auto vmbr1
iface vmbr1 inet static
        address 192.168.100.1/24
        bridge-ports none
        bridge-stp off
        bridge-fd 0
        # Outbound NAT: LAN VMs -> internet (ONLY place for this rule)
        post-up   iptables -t nat -A POSTROUTING -s 192.168.100.0/24 -o vmbr0 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -s 192.168.100.0/24 -o vmbr0 -j MASQUERADE
```

Argo via nginx on cicd (`8443 -> :8443`) is documented in [CICD-NGINX-EDGE.md](../k8s/argocd/edge/CICD-NGINX-EDGE.md) — use **either** that **or** Option B above, not both.

---

## Optional public Prometheus (not recommended)

Prometheus has **no authentication**. Prefer LAN + Grafana (`http://192.168.100.30:9090` / Explore in Grafana).

If you still need a public port, uncomment in `interfaces` or run with `ALLOW_PUBLIC_PROMETHEUS=1` in the hardening script, and restrict by source IP:

```text
        # Replace YOUR_PUBLIC_IP with e.g. 203.0.113.50/32
        post-up   iptables -t nat -A PREROUTING -i vmbr0 -p tcp -s YOUR_PUBLIC_IP --dport 19090 -j DNAT --to-destination 192.168.100.30:9090
        post-down iptables -t nat -D PREROUTING -i vmbr0 -p tcp -s YOUR_PUBLIC_IP --dport 19090 -j DNAT --to-destination 192.168.100.30:9090
        post-up   iptables -t nat -A POSTROUTING -o vmbr1 -p tcp -d 192.168.100.30 --dport 9090 -j MASQUERADE
        post-down iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.30 --dport 9090 -j MASQUERADE
```

Without `-s`, the whole internet can scrape metrics.

---

## Grafana credentials

Grafana runs in-cluster on **`k8s-worker-monitoring`**. Create the admin Secret **before** the Grafana pod starts:

```bash
cp k8s/monitoring/examples/grafana-admin.secret.example.yaml /tmp/grafana-admin.secret.yaml
# Edit admin-password (long random value), then:
kubectl apply -f /tmp/grafana-admin.secret.yaml
rm /tmp/grafana-admin.secret.yaml
kubectl apply -k k8s/monitoring
```

Never commit real passwords. Public Grafana (`:13000` or `https://grafana.wp.cloud-ip.cc`) relies on this login — use a strong password.

Full deploy guide: [k8s/monitoring/README.md](../k8s/monitoring/README.md).

---

## Apply and verify

```bash
sudo sysctl -w net.ipv4.ip_forward=1
sudo bash /path/to/web_services/scripts/proxmox-harden-monitoring-nat.sh
sudo ifreload -a
```

**Expected after hardening:**

| Chain | Count / notes |
|--------|----------------|
| PREROUTING | **4** DNAT (80, 443, 8443, 13000) — no 19090 |
| POSTROUTING | **6** lines — one `192.168.100.0/24` MASQUERADE + five per-service |
| FORWARD | **3** ACCEPT rules (WP, Argo 30443, Grafana 3000) |

```bash
iptables -t nat -L PREROUTING -n --line-numbers
iptables -t nat -L POSTROUTING -n --line-numbers
iptables -L FORWARD -n --line-numbers
```

| Test | URL |
|------|-----|
| WordPress | `https://wp.cloud-ip.cc` |
| Argo | `https://argocd.wp.cloud-ip.cc:8443` |
| Grafana | `https://grafana.wp.cloud-ip.cc` (or `:13000` if DNAT to WordPress edge TLS) |
| Prometheus (LAN) | `http://192.168.100.30:9090` |
| Prometheus (public) | Should **fail** after hardening |

Open **80**, **443**, **8443**, **13000** in any cloud security group (not **19090** unless you re-enable it).

---

## Troubleshooting duplicates

Delete from **highest line number first**:

```bash
iptables -t nat -D POSTROUTING 7   # duplicate LAN MASQUERADE only if still present
```

Or use `scripts/proxmox-harden-monitoring-nat.sh`.
