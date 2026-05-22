# Create the Terraform runner VM (Proxmox)

Bootstrap a **dedicated QEMU VM** on Proxmox before you use Terraform to manage the rest of the cluster. This avoids chicken-and-egg: you create VM **110** manually (or with the script below), then run Terraform from that guest.

| Setting | Value |
|---------|--------|
| **Name** | `terraform-runner` |
| **VM ID** | `110` (change if taken — check `qm list`) |
| **IP** | `192.168.100.40/24` on `vmbr1` |
| **Gateway** | `192.168.100.1` |
| **Specs** | 2 vCPU, 4 GB RAM, 32 GB disk |
| **OS** | Ubuntu Server 22.04 or 24.04 (clone from template **100**) |

Not a k3s node — no cluster join. Only needs HTTPS to `https://192.168.100.1:8006` and SSH to other LAN VMs if you use remote-exec later.

---

## Option A — Proxmox web UI

1. **Check free VM ID**
   ```bash
   qm list | awk '{print $1}' | sort -n
   ```
   Use **110** if free.

2. **Clone template 100** (Datacenter → template VM → **Clone**)
   - **VM ID:** `110`
   - **Name:** `terraform-runner`
   - **Full clone** (recommended)
   - Target storage: same as template 100 (often `local` — run `pvesm status` on the host)

3. **Hardware** (VM 110 → Hardware)
   - **Memory:** `4096` MiB
   - **Processors:** `2` cores, type `host` if available
   - **Network:** `virtio`, bridge **`vmbr1`**
   - **Disk:** ≥ `32` GB on `scsi0`, VirtIO SCSI, discard on if thin-provisioned

4. **Options → QEMU Guest Agent:** enabled (install agent in guest after first boot)

5. **Start** the VM and open **Console**. Complete Ubuntu install if the template is not fully configured.

6. **Static IP (netplan)** — on the guest as **root**, e.g. `/etc/netplan/01-netcfg.yaml`:
   ```yaml
   network:
     version: 2
     ethernets:
       ens18:
         addresses:
           - 192.168.100.40/24
         routes:
           - to: default
             via: 192.168.100.1
         nameservers:
           addresses:
             - 8.8.8.8
             - 1.1.1.1
   ```
   Adjust `ens18` if `ip -br link` shows another name. Then:
   ```bash
   netplan apply
   ```

   Copy from repo: `infra/netplan/terraform-runner.yaml.example`

7. **Hostname** (on guest, root)
   ```bash
   hostnamectl set-hostname terraform-runner
   ```

8. **Bootstrap tooling** (copy repo to guest, then on guest as root):
   ```bash
   bash ~/web_services/scripts/bootstrap-terraform-vm.sh
   ```

9. **Verify from Proxmox or LAN**
   ```bash
   ping -c1 192.168.100.40
   ssh root@192.168.100.40 'terraform version'
   ```

10. Tick the checklist in [setup.md](setup.md) when done.

---

## Option B — Script on the Proxmox host (root shell)

On the **Proxmox node** you are already **root** — do not use `sudo` on Debian/PVE.

```bash
cd ~/web_services
git pull origin dev

export TEMPLATE_VM_ID=100

# Optional overrides
export TERRAFORM_VM_ID=110
export TERRAFORM_VM_NAME=terraform-runner
# Clone on template pool (bigstore for VM 100). Do not set STORAGE unless you need a different target.
# If full clone fails: CLONE_MODE=linked  or  STORAGE=vmdata  or  TEMPLATE_VM_ID=101
export BRIDGE=vmbr1

bash scripts/proxmox-create-terraform-vm.sh
```

Then set netplan on the guest (step 6 above) and run `bootstrap-terraform-vm.sh` as root.

---

## After the VM exists

1. Create a **Proxmox API token** (Datacenter → Permissions → API Tokens) for Terraform.
2. On **terraform-runner**:
   ```bash
   cd ~/web_services/terraform
   cp terraform.tfvars.example terraform.tfvars
   # template_vm_id = 100, endpoint, API token
   bash ../scripts/terraform-init.sh
   bash ../scripts/terraform-import-existing.sh
   terraform plan
   ```
3. Later you can add VM 110 to Terraform state (optional):
   ```bash
   terraform import 'proxmox_virtual_environment_vm.terraform_runner[0]' proxmox-ve/pve/qemu/110
   ```
   (Only after adding a `terraform_runner` resource — optional follow-up.)

---

## Troubleshooting

| Issue | Fix |
|-------|-----|
| `qm clone` fails — ID in use | Pick another ID; update this doc and `TERRAFORM_VM_ID` |
| No IP on LAN | Check bridge `vmbr1`, netplan interface name, `netplan apply` |
| Cannot reach Proxmox API | From guest: `curl -k https://192.168.100.1:8006/api2/json/version` |
| Template ID | This cluster uses template **100** (`qm list`) |
