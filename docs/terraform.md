# Terraform (Proxmox VMs / optional LXC)

Terraform in this repo manages the **Proxmox layer** (VMs and optional LXC containers). Guest networking stays in **netplan** ([setup.md](setup.md)). Kubernetes, Helm, Argo CD, and Docker Compose on nodes are unchanged (`scripts/`, `helm/`, `monitoring/`).

## Layout

| Path | Purpose |
|------|---------|
| `terraform/` | **Single root module** (assignment IaC): VMs, network, firewall, k3s, Helm LB/DB |
| `terraform/locals.tf` | Default VM map (IDs/IPs aligned with [setup.md](setup.md) and [k8s/README.md](../k8s/README.md)) |
| `terraform/vms.tf` | `proxmox_virtual_environment_vm` clones from your template |
| `terraform/network.tf` | VPC/subnet locals (`192.168.100.0/24`, `vmbr1`) |
| `terraform/security_groups.tf` | Proxmox firewall rules (optional) |
| `terraform/k3s_cluster.tf` | Optional k3s server bootstrap |
| `terraform/kubernetes_platform.tf` | Helm: ingress-nginx (LB), optional MariaDB |
| `terraform/lxc.tf` | Optional LXC (e.g. terraform-runner), off by default |
| `terraform/terraform.tfvars.example` | Copy to `terraform.tfvars` (gitignored) |

**Rubric checklist:** [terraform-rubric-compliance.md](terraform-rubric-compliance.md)

## Step 0 — Create the Terraform runner VM

Create VM **110** (`terraform-runner`, `192.168.100.40`) on Proxmox **before** using Terraform here. Full steps: **[terraform-runner-vm.md](terraform-runner-vm.md)**.

```bash
# On Proxmox host (root). Clone source is always template 100.
# If clone fails, repair the template disk first:
bash scripts/proxmox-repair-template-100.sh
export TEMPLATE_VM_ID=100
bash scripts/proxmox-create-terraform-vm.sh

# On the new guest after netplan (as root)
bash scripts/bootstrap-terraform-vm.sh
```

## Prerequisites (Proxmox)

1. **API token** — [proxmox-api-token.md](proxmox-api-token.md) or `bash scripts/proxmox-create-terraform-api-token.sh` on the Proxmox host. Use `proxmox_node_name = "sd-178529"`.
2. **Template VM** — Ubuntu Server cloud image or a prepared golden image; note its **VM ID** (`template_vm_id` in tfvars).
3. **Network** — `vmbr1` and `192.168.100.0/24` per [setup.md](setup.md).

Run Terraform from a host that reaches the Proxmox API (terraform-runner VM, Proxmox host, or workstation on the LAN).

## Quick start (existing VMs — import)

Your cluster VMs likely already exist. **Import** them into state before relying on `apply`:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (endpoint, token, template_vm_id, node name)

bash ../scripts/terraform-init.sh
bash ../scripts/terraform-import-existing.sh
terraform plan
```

`terraform-import-existing.sh` imports each **enabled** entry in `cluster_vms` (see `locals.tf`). If `k8s-worker-wordpress` is disabled, import it manually after setting `enabled = true` and the correct `vm_id` in tfvars.

Manual import (one VM):

```bash
terraform import 'proxmox_virtual_environment_vm.cluster["k8s-master"]' sd-178529/101
```

Use `proxmox_node_name` from tfvars and the VM ID: `sd-178529/101` format.

**Do not run `terraform apply` while plan shows resources to create** — that would try to provision duplicate VMs. Fix imports until plan shows no creates.

After import, `terraform plan` should show **0 to add**. **`apply` is safe only when plan has no CPU/RAM/name downgrades** — `locals.tf` matches as-built specs (4 cores / 16G on mariadb, etc.). Cosmetic drift (tags, `scsi_hardware`) is ignored via `lifecycle` in `vms.tf`.

## Quick start (new VM from template)

1. Set `manage_vms = true` (default).
2. Add or enable a VM in `terraform.tfvars` under `cluster_vms` with a **free** `vm_id`.
3. `terraform apply` clones from `template_vm_id`.
4. Boot the guest, apply netplan for the IP in the table ([setup.md](setup.md)), install `qemu-guest-agent`, then run k3s scripts ([k8s/README.md](../k8s/README.md)).

## Optional Terraform runner (LXC)

Example in `terraform.tfvars.example` — container `terraform-runner` at `192.168.100.40`. Requires `lxc_template_file_id` and `optional_lxc_containers.*.enabled = true`. Install Terraform on the container after creation.

## What Terraform does *not* manage

| Layer | Tooling in this repo |
|-------|----------------------|
| Proxmox NAT / iptables | [proxmox-nat.md](proxmox-nat.md), `scripts/proxmox-*.sh` |
| k3s install / join | `scripts/k3s-*.sh` |
| Monitoring Docker stack | `monitoring/docker-compose.yml`, `scripts/bootstrap-monitoring-*.sh` |
| WordPress / Argo / K8s apps | Helm, Argo CD under `helm/`, `k8s/` |

## State and secrets

- Default: **local** state in `terraform/terraform.tfstate` (gitignored).
- **Operations guide:** [terraform-operations.md](terraform-operations.md) — backup state, WordPress import, day-to-day `plan`.
- Remote backend example: [terraform/backends.remote.s3.example.hcl](../terraform/backends.remote.s3.example.hcl).
- Never commit `terraform.tfvars` or API tokens.

## CI / lint

If `terraform` is installed locally or on a runner:

```bash
bash scripts/ci-lint.sh   # runs terraform fmt -check and validate when available
```

## Verify networking after changes

```bash
bash scripts/verify-network-plan.sh
```

Update the checklist in [setup.md](setup.md) when VMs are created or reachability changes.
