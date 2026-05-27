# Alerting (Prometheus + Alertmanager → email)

Production alerts are defined in Git and delivered by **Alertmanager** over **SMTP email**. Grafana remains for dashboards only (no duplicate Grafana alert rules for the same conditions).

| Component | Location |
|-----------|----------|
| Alert rules | [`k8s/monitoring/config/alerts.yml`](../k8s/monitoring/config/alerts.yml) |
| Alertmanager routing | [`k8s/monitoring/config/alertmanager.yml`](../k8s/monitoring/config/alertmanager.yml) |
| SMTP credentials | Kubernetes Secret `alertmanager-smtp` (from [example](../k8s/monitoring/examples/alertmanager-smtp.secret.example.yaml)) |

## What fires today

| Alert | Severity | Meaning |
|-------|----------|---------|
| `WordPressSiteDown` | critical | Blackbox HTTPS probe failed for 2m (`wp.cloud-ip.cc` or `dev.wp.cloud-ip.cc`) |
| `WordPressProbeSlow` | warning | Probe duration > 5s for 10m |
| `BlackboxExporterDown` | critical | Cannot scrape blackbox-exporter |
| `PrometheusTargetDown` | warning | kube-state-metrics, blackbox-exporter, or alertmanager target down |
| `KubePodCrashLooping` | critical | Pod in `prod`/`dev` in CrashLoopBackOff |
| `KubePodHighRestartRate` | warning | > 5 restarts in 1h |
| `KubeDeploymentReplicasMismatch` | warning | Deployment not fully available for 15m |

`WordPressSiteDown` is **inhibited** when `BlackboxExporterDown` is firing (probe failure is a symptom).

## One-time setup

Run on **k8s-master** or **k8s-worker-cicd** (`export KUBECONFIG=...`).

### 1. SMTP Secret (required before Alertmanager starts)

```bash
cd ~/web_services
cp k8s/monitoring/examples/alertmanager-smtp.secret.example.yaml /tmp/alertmanager-smtp.secret.yaml
# Edit SMTP_SMARTHOST, SMTP_FROM, SMTP_AUTH_*, ALERT_EMAIL_TO
kubectl apply -f /tmp/alertmanager-smtp.secret.yaml
rm /tmp/alertmanager-smtp.secret.yaml
```

| Key | Example |
|-----|---------|
| `SMTP_SMARTHOST` | `smtp.gmail.com:587` |
| `SMTP_FROM` | `alerts@yourdomain.com` |
| `SMTP_AUTH_USERNAME` | same as FROM for most providers |
| `SMTP_AUTH_PASSWORD` | provider app password (not your login password) |
| `ALERT_EMAIL_TO` | `you@example.com` (comma-separated addresses allowed) |

**Gmail:** create an [App Password](https://support.google.com/accounts/answer/185833); use `smtp.gmail.com:587`.

### 2. Apply monitoring stack

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/prometheus
kubectl -n monitoring rollout status deployment/alertmanager
kubectl -n monitoring rollout status deployment/prometheus
```

### 3. Apply deployment fix (if Alertmanager CrashLoopBackOff)

Alertmanager **does not** support Prometheus’s `--config.expand-env` flag. The deployment uses an **init container** to render `alertmanager.yml` from the Secret. After `git pull origin dev`:

```bash
kubectl apply -k k8s/monitoring
kubectl -n monitoring rollout restart deployment/alertmanager
```

If the pod still crashes, check the init container: `kubectl -n monitoring logs deploy/alertmanager -c render-alertmanager-config`.

### 4. Verify

```bash
# Rules loaded
kubectl -n monitoring exec deploy/prometheus -- \
  wget -qO- 'http://127.0.0.1:9090/api/v1/rules' | head -c 500
echo

# Alertmanager healthy
kubectl -n monitoring get pods -l app.kubernetes.io/name=alertmanager
# UI (LAN): http://192.168.100.30:9093
```

Open Prometheus → **Alerts** — rules should be green (inactive) when healthy.

**Test email (optional):** in Alertmanager UI → **Silences** / send a test alert, or temporarily set a rule `for: 0s` in a branch (revert after).

## Troubleshooting

| Symptom | Cause | Fix |
|---------|--------|-----|
| `CrashLoopBackOff`, exits immediately | Unknown flag `--config.expand-env` on Alertmanager | `git pull` and re-apply `k8s/monitoring` (init container render) |
| `localhost:8080` connection refused | `kubectl` on **k8s-worker-monitoring** | Run `kubectl` on **k8s-master** or **k8s-worker-cicd** with `KUBECONFIG` set |
| Init container `render-alertmanager-config` failed | Secret missing or wrong key names | Keys must match example: `SMTP_SMARTHOST`, `SMTP_FROM`, … |

```bash
kubectl -n monitoring logs deploy/alertmanager -c render-alertmanager-config
kubectl -n monitoring logs deploy/alertmanager -c alertmanager --tail=30
```

## Change alerts or routing

1. Edit `k8s/monitoring/config/alerts.yml` and/or `alertmanager.yml`.
2. `kubectl apply -k k8s/monitoring`
3. `kubectl -n monitoring rollout restart deployment/prometheus` (reload rules)
4. `kubectl -n monitoring rollout restart deployment/alertmanager` (if routing changed)

Commit changes through your normal Git / Argo CD flow for the `monitoring` application.

## Security

- Do **not** commit `alertmanager-smtp.secret.yaml` (gitignored).
- Alertmanager is **ClusterIP only** — not exposed on Proxmox public DNAT (same as Prometheus).
- Use a dedicated mailbox or app password for SMTP.

## Related

- [Monitoring integration](monitoring-integration.md)
- [k8s/monitoring/README.md](../k8s/monitoring/README.md)
- [CI/CD pipeline](cicd-pipeline.md) — workflow failure notifications are separate (GitHub Actions / environment settings).
