# Create the Terraform runner VM (Proxmox)

Bootstrap VM **110** (`terraform-runner`) by cloning **template 100 only**. New VMs in this project do not use VM 101 as a clone source.

| Setting | Value |
|---------|--------|
| **Name** | `terraform-runner` |
| **VM ID** | `110` |
| **Clone source** | **Template `100`** (`qm clone 100 ...`) |
| **IP** | `192.168.100.40/24` on `vmbr1` |
| **Specs** | 2 vCPU, 4 GB RAM (disk from template; grow-only resize) |

---

## If template 100 clone fails (missing disk)

Config may reference `bigstore:100/base-100-disk-0.qcow2` but the file is absent (`pvesm list bigstore --vmid 100` empty). **Repair template 100 once** (restores the disk file; does not change clone policy):

```bash
cd ~/web_services
git pull origin dev

# Copies disk image from VM 101 into template 100 path (one-time repair)
bash scripts/proxmox-repair-template-100.sh
# or non-interactive: REPAIR_CONFIRM=yes bash scripts/proxmox-repair-template-100.sh
```

Then clone **only from 100**:

```bash
export TEMPLATE_VM_ID=100
bash scripts/proxmox-create-terraform-vm.sh
```

---

## Create VM 110 (script, root on Proxmox)

```bash
cd ~/web_services
git pull origin dev

export TEMPLATE_VM_ID=100
export TERRAFORM_VM_ID=110
export TERRAFORM_VM_NAME=terraform-runner
export BRIDGE=vmbr1

bash scripts/proxmox-create-terraform-vm.sh
```

Manual equivalent:

```bash
qm clone 100 110 --name terraform-runner --full 1
qm set 110 --cores 2 --memory 4096 --net0 virtio,bridge=vmbr1 --agent 1
qm start 110
```

---

## VM 110 already created from 101?

If you already cloned **110** from **101**, that VM is fine to use. Finish netplan + bootstrap on the guest. For **future** VMs, repair template **100** and use `qm clone 100` only.

To recreate **110** from template **100** after repair:

```bash
qm stop 110
qm destroy 110
export TEMPLATE_VM_ID=100
bash scripts/proxmox-create-terraform-vm.sh
```

---

## Guest setup (after VM starts)

As **root** on the guest:

1. Netplan — `infra/netplan/terraform-runner.yaml.example` → `/etc/netplan/`, then `netplan apply`
2. `hostnamectl set-hostname terraform-runner`
3. `bash ~/web_services/scripts/bootstrap-terraform-vm.sh` — full guest bootstrap (includes Terraform).
4. **Terraform only (upgrade):** `sudo bash ~/web_services/scripts/terraform-upgrade.sh` — latest from [releases.hashicorp.com](https://releases.hashicorp.com/terraform/), removes apt `terraform` so `/usr/local/bin` is used. Pin: `sudo TERRAFORM_VERSION=1.14.9 bash scripts/terraform-upgrade.sh`
5. **Grafana metrics** (optional): `sudo bash ~/web_services/scripts/install-node-exporter-terraform-vm.sh` — then on k8s-master apply `k8s/monitoring` (see [monitoring-integration.md](monitoring-integration.md))

---

## After the VM exists

1. Proxmox API token for Terraform
2. On **terraform-runner**: `terraform/terraform.tfvars` with `template_vm_id = 100`
3. `bash scripts/terraform-init.sh` and `scripts/terraform-import-existing.sh`

See [terraform.md](terraform.md).

---

## Troubleshooting

| Issue | Fix |
|-------|-----|
| `volume 'bigstore:100/base-100-disk-0.qcow2' does not exist` | `REPAIR_CONFIRM=yes bash scripts/proxmox-repair-template-100.sh` then clone from **100** |
| Repair says "already exists" but volid is `101/...` | Template 100 scsi0 points at wrong disk — rerun repair script (fixes config + file) |
| `VM 110 already exists` | Keep 110 and finish guest setup, or `qm stop 110; qm destroy 110` then clone from **100** |
| `shrinking disks is not supported` | Normal if template disk > 32G; script skips shrink |
| `110.conf does not exist` on destroy | VM was never created — safe to run create script |
