# Terraform operations (step by step)

Run commands on **terraform-runner** (`vm@192.168.100.40`) unless noted.

```bash
cd ~/web_services/terraform
```

---

## Step 1 — Back up state (do now)

State is only on this VM until you configure a remote backend.

```bash
cd ~/web_services
git pull origin dev
bash scripts/terraform-state-backup.sh
```

Creates:

- `terraform/terraform.tfstate.backup` (latest copy)
- `terraform/state-backups/terraform.tfstate.<timestamp>` (history)

Optional cron on 110 (daily at 03:00 local time):

```bash
bash scripts/terraform-state-backup-install-cron.sh
crontab -l
```

Logs: `terraform/state-backups/cron.log`. Re-run the install script to change schedule (`CRON_SCHEDULE='0 4 * * *' bash ...`).

---

## Step 2 — Remote backend (later, optional)

Keep **local state** until you have S3-compatible storage. See [terraform/backends.remote.s3.example.hcl](../terraform/backends.remote.s3.example.hcl).

When ready:

1. Create a private bucket and credentials (state only).
2. Edit `terraform/versions.tf` — replace `backend "local"` with `backend "s3"` (see example file).
3. On terraform-runner:

```bash
cd ~/web_services/terraform
terraform init -migrate-state
bash ../scripts/terraform-state-backup.sh
terraform plan
```

---

## Step 3 — WordPress node (`192.168.100.12`)

### 3a. Confirm VM ID on Proxmox

On **sd-178529**:

```bash
qm list
qm config 105 | grep -E '^name:|^scsi0:'   # change 105 if your ID differs
ping -c1 192.168.100.12
```

Note the real **VM ID** and **name** from Proxmox.

### 3b. Enable in `terraform.tfvars`

On **terraform-runner**, edit `~/web_services/terraform/terraform.tfvars`:

```hcl
cluster_vms = {
  k8s-worker-wordpress = {
    vm_id   = 105   # must match qm list
    enabled = true
    # Optional overrides if plan shows drift after import:
    # name      = "k8s-worker-wordpress"
    # cores     = 4
    # memory_mb = 8192
  }
}
```

### 3c. Import

```bash
cd ~/web_services
# if VM ID is not 105:
# export WORDPRESS_VM_ID=105
bash scripts/terraform-import-wordpress.sh
terraform plan
```

If plan shows CPU/RAM/name changes, add matching values under `k8s-worker-wordpress` in `terraform.tfvars` (same pattern as mariadb/cicd in `locals.tf`), then `terraform plan` again until **No changes** or only ignored cosmetic drift.

**Do not `apply`** if plan shows **to add** (would create a second VM).

### 3d. Update checklist

In [setup.md](setup.md), mark WordPress row created/reachable when done.

---

## Step 4 — Day to day

Before any change:

```bash
cd ~/web_services/terraform
bash ../scripts/terraform-plan-safe.sh
```

| `plan` result | Action |
|---------------|--------|
| **No changes** | Nothing to do |
| **N to add** | Fix imports / config — **do not apply** |
| **N to change** | Read diff; only `apply` if you intend those changes |
| **N to destroy** | **Stop** — investigate |

Manual plan:

```bash
terraform plan
```

After intentional config edits:

```bash
terraform apply
```

Refresh state only:

```bash
terraform refresh
```

---

## Quick reference

| Task | Command |
|------|---------|
| Backup state | `bash scripts/terraform-state-backup.sh` |
| Import cluster VMs | `bash scripts/terraform-import-existing.sh` |
| Import WordPress | `bash scripts/terraform-import-wordpress.sh` |
| Safe plan check | `bash scripts/terraform-plan-safe.sh` |
