# Disaster recovery

Every real system must plan for failure. This document describes how **web_services** backs up stateful data and how to recover workloads, infrastructure, and application versions.

It complements [cluster-health.md](cluster-health.md), [terraform-operations.md](terraform-operations.md), and [cicd-pipeline.md](cicd-pipeline.md).

## What must survive a failure

| Layer | Stateful? | Recovery source |
|-------|-----------|-----------------|
| **WordPress container** | No | GHCR image + Argo CD / Helm |
| **WordPress PVC** (`/var/www/html`) | Yes | Logical file backup (`backup-wordpress-pvc.sh`) |
| **MariaDB data** | Yes | Logical DB backup (`backup-mariadb.sh`) |
| **Kubernetes manifests** | No | Git (`helm/`, `k8s/`) + Argo CD |
| **Cluster secrets** | Yes | GitHub Actions secrets + `scripts/generate-helm-secrets-yaml.py` |
| **Proxmox VMs / network** | Yes | Terraform state + [terraform.md](terraform.md) |
| **Terraform state** | Yes | [terraform-operations.md](terraform-operations.md) |

**RPO (recovery point objective):** up to 24 hours for scheduled backups (daily cron). Run manual backups before risky changes.

**RTO (recovery time objective):** pod/node failures — minutes (Kubernetes + Argo CD self-heal). Full cluster rebuild — hours (Terraform + k3s + Argo CD + restore from backup).

---

## Backup strategy

Run backup scripts from a host with **admin kubeconfig** (typically `k8s-master` or `k8s-worker-cicd`).

```bash
cd ~/web_services
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # or your admin kubeconfig
```

### Databases

MariaDB runs as a **StatefulSet** in the `dev` namespace when `mariadb.enabled=true` (see [helm/wordpress/values-dev.yaml](../helm/wordpress/values-dev.yaml)). Production uses the same MariaDB pod with a separate schema (`wordpress_prod`).

| Environment | MariaDB pod namespace | Database name |
|-------------|----------------------|---------------|
| Dev | `dev` | `wordpress` |
| Prod | `dev` (shared mock host) | `wordpress_prod` |

**Method:** logical backup with `mariadb-dump` (MariaDB 11.x; falls back to a temporary client pod if the server image has no dump binary).

```bash
# Dev schema
bash scripts/backup-mariadb.sh dev wordpress

# Prod schema (same MariaDB pod, different database)
bash scripts/backup-mariadb.sh dev wordpress_prod
```

Output: `backups/mariadb/<namespace>/<database>.<timestamp>.sql.gz`

**Retention:** keep selected by `BACKUP_RETAIN_DAYS` (default `14`). Older files are deleted after each run.

**Off-site copy:** after `backup-setup-offsite.sh`, use `scripts/backup-sync-offsite.sh` or enable it in cron (`BACKUP_OFFSITE_SYNC=1 bash scripts/backup-install-cron.sh`). Default target: `vm@192.168.100.40:~/web_services-backups/`.

Manual rsync:

```bash
bash scripts/backup-sync-offsite.sh
```

Also back up [Terraform state](terraform-operations.md) separately — it describes VM topology, not WordPress content.

### Persistent storage

WordPress stores uploaded media, plugins, themes, and seeded core files on a **ReadWriteOnce PVC** (`wordpress-wordpress-pvc`, 5 Gi by default). MariaDB uses a StatefulSet volume claim template (8 Gi).

| Volume | Backup approach |
|--------|-----------------|
| WordPress PVC | File-level tar via `backup-wordpress-pvc.sh` |
| MariaDB PVC | Prefer **database dump** (above); raw volume copy is a fallback only |
| Monitoring PVCs | Redeploy from Git; metrics are ephemeral. Reconfigure Grafana dashboards if customized outside Git |

```bash
bash scripts/backup-wordpress-pvc.sh dev
bash scripts/backup-wordpress-pvc.sh prod
```

Output: `backups/wordpress/<namespace>/wordpress-pvc.<timestamp>.tar.gz`

**Note:** k3s default storage (`local-path`) binds data to a **node disk**. Node loss without a logical backup means data loss. Logical backups are required.

### Run all backups

```bash
bash scripts/backup-all.sh
```

### Scheduled backups (cron)

On **k8s-master** (recommended — backups are written under `~/web_services/backups/`):

```bash
cd ~/web_services
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# One-time: passwordless SSH to terraform-runner for off-site copy
bash scripts/backup-setup-offsite.sh

# Daily backup at 02:00 + rsync to 192.168.100.40
BACKUP_OFFSITE_SYNC=1 bash scripts/backup-install-cron.sh
crontab -l
```

Default schedule: daily at **02:00** local time. Logs: `backups/cron.log`.

**Off-site only (manual):**

```bash
bash scripts/backup-sync-offsite.sh
```

Remote path: `vm@192.168.100.40:~/web_services-backups/` (30-day retention on the runner by default).

---

## Recover from container or node failure

Kubernetes and Argo CD are designed to survive routine failures without manual restore.

### Single pod crash

Controllers recreate failed pods automatically:

| Workload | Controller | Expected recovery |
|----------|------------|-------------------|
| WordPress | `Deployment` | New pod on `k8s-worker-wordpress` |
| MariaDB | `StatefulSet` | Same pod name `wordpress-mariadb-0` on `k8s-worker-mariadb` |
| Argo CD | `Application` with `selfHeal: true` | Resync from Git |

Check status:

```bash
kubectl get pods -n dev -o wide
kubectl get pods -n prod -o wide
kubectl describe pod -n dev -l app.kubernetes.io/name=wordpress
```

If a pod stays **Pending**, see [cluster-health.md](cluster-health.md) and run:

```bash
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress k8s-worker-monitoring
bash scripts/reschedule-workloads.sh
```

### Node failure (worker VM)

1. **WordPress / MariaDB worker down** — workloads reschedule once another labeled node is Ready, or repair the VM.
2. **Repair or reprovision the VM** — if the node is lost, use Terraform (see below) or Proxmox console, then rejoin k3s:

```bash
# On k8s-master
sudo bash scripts/k3s-print-join-token.sh

# On the replacement worker (root)
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<TOKEN>' \
  bash scripts/k3s-install-agent.sh
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress
```

3. **Restore data** only if the node disk is unrecoverable **and** PVCs were on that node — use [database](#databases) and [PVC](#persistent-storage) backups.

### Control plane (k8s-master) failure

The k3s **server** holds cluster state. Recover the VM, reinstall k3s, rejoin workers. Workers keep running briefly; API loss stops scheduling. Restore master from Terraform / backup, then rejoin agents per [k8s/README.md](../k8s/README.md).

### Argo CD unavailable

Argo CD runs in-cluster. If only Argo is broken, fix with Helm ([k8s/argocd/README.md](../k8s/argocd/README.md)). Application data (WordPress) keeps running; CD pauses until Argo returns.

---

## Redeploy infrastructure from IaC

Infrastructure is defined in **Terraform** ([terraform/](../terraform/)) and bootstrapped with **k3s scripts** ([k8s/README.md](../k8s/README.md)).

### 1. Proxmox VMs and network

On **terraform-runner** (`192.168.100.40`):

```bash
cd ~/web_services
git pull origin dev
bash scripts/terraform-state-backup.sh

cd terraform
bash ../scripts/terraform-init.sh
bash ../scripts/terraform-plan-safe.sh
# Fix imports until plan shows no unexpected creates, then:
terraform apply
```

If VMs already exist, **import** instead of create — see [terraform.md](terraform.md) and [terraform-operations.md](terraform-operations.md).

After VMs boot, apply **netplan** on each guest per [setup.md](setup.md).

### 2. Kubernetes cluster

On each VM:

```bash
# k8s-master
sudo bash scripts/k3s-install-server.sh

# Each worker — token from k3s-print-join-token.sh
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='...' \
  bash scripts/k3s-install-agent.sh
bash scripts/k3s-label-nodes.sh k8s-worker-mariadb k8s-worker-wordpress k8s-worker-monitoring
```

### 3. Platform services

```bash
kubectl apply -f k8s/namespaces.yaml
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
helm upgrade --install argocd argo/argo-cd -n argocd -f k8s/argocd/values.yaml --wait
kubectl apply -f k8s/argocd/applications/wordpress-dev.yaml
kubectl apply -f k8s/argocd/applications/wordpress-prod.yaml
```

Recreate secrets before sync — [secrets-management.md](secrets-management.md).

### 4. Application data

Restore from backup **after** MariaDB and WordPress pods are healthy:

```bash
# Database — pick the latest .sql.gz for the schema
bash scripts/restore-mariadb.sh dev wordpress backups/mariadb/dev/wordpress.<timestamp>.sql.gz

# WordPress files
# WordPress files
bash scripts/restore-wordpress-pvc.sh prod backups/wordpress/prod/wordpress-pvc.<timestamp>.tar.gz
```

Or re-run GitHub Actions deploy workflow once secrets exist; Argo CD syncs the chart.

---

## Roll back to a previous version

Application version = **container image tag** + **Helm values in Git**. Argo CD tracks both.

### Option A — Argo CD UI (fastest)

1. Open **https://argocd.wp.cloud-ip.cc**
2. Select `wordpress-dev` or `wordpress-prod`
3. **History and rollback** → choose a previous revision → **Rollback**

CLI:

```bash
argocd login argocd.wp.cloud-ip.cc:30443 --grpc-web --username admin
argocd app history wordpress-prod
argocd app rollback wordpress-prod <revision-id>
```

### Option B — Pin an older image tag (CI deploy path)

Images are tagged by branch (`dev`, `main`) and commit SHA in GHCR. Pin the last known-good tag:

```bash
argocd app set wordpress-prod \
  -p image.repository=ghcr.io/mariamhammoud/wordpress-nginx \
  -p image.tag=main
# Or a specific SHA from GHCR package history:
# -p image.tag=sha-abc1234
argocd app sync wordpress-prod
argocd app wait wordpress-prod --sync --health --timeout 600
```

For dev MariaDB image, also set `mariadb.image.tag` if the DB layer changed.

### Option C — Git revert (declarative rollback)

1. Revert the bad commit on `main` or `dev`
2. Push — CI rebuilds (optional) and updates image tags
3. Argo CD syncs reverted Helm values automatically (`targetRevision: main` / `dev`)

```bash
git revert <bad-commit>
git push origin main
# Approve production deploy in GitHub Actions if on main
```

### Option D — Helm rollback (manual / emergency, no Argo)

Only if Argo CD is down and you install with Helm directly:

```bash
helm history wordpress -n prod
helm rollback wordpress <revision> -n prod
```

Do **not** mix `helm upgrade` with Argo-managed releases when Argo is healthy — it causes drift.

### Rollback vs data restore

Rolling back the **app image** does not undo **database migrations** or content edits. If a deploy corrupted data, restore from [database](#databases) and [PVC](#persistent-storage) backups instead of (or in addition to) an image rollback.

---

## Related documentation

| Topic | Document |
|-------|----------|
| Cluster health and node fixes | [cluster-health.md](cluster-health.md) |
| Terraform state backup | [terraform-operations.md](terraform-operations.md) |
| Terraform VM layout | [terraform.md](terraform.md) |
| CI/CD flow | [cicd-pipeline.md](cicd-pipeline.md) |
| Secrets after rebuild | [secrets-management.md](secrets-management.md) |
| Argo CD | [k8s/argocd/README.md](../k8s/argocd/README.md) |
