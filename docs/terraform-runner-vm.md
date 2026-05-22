# Create the Terraform runner VM (Proxmox)

Bootstrap a **dedicated QEMU VM** on Proxmox before you use Terraform to manage the rest of the cluster. This avoids chicken-and-egg: you create VM **110** manually (or with the script below), then run Terraform from that guest.

| Setting | Value |
|---------|--------|
| **Name** | `terraform-runner` |
| **VM ID** | `110` (change if taken — check `qm list`) |
| **IP** | `192.168.100.40/24` on `vmbr1` |
| **Gateway** | `192.168.100.1` |
| **Specs** | 2 vCPU, 4 GB RAM, 32 GB disk |
| **OS** | Ubuntu Server 22.04 or 24.04 (same template as k8s nodes) |

Not a k3s node — no cluster join. Only needs HTTPS to `https://192.168.100.1:8006` and SSH to other LAN VMs if you use remote-exec later.

---

## Option A — Proxmox web UI

1. **Check free VM ID**
   ```bash
   qm list | awk '{print $1}' | sort -n
   ```
   Use **110** if free.

2. **Clone template** (Datacenter → your template VM → **Clone**)
   - **VM ID:** `110`
   - **Name:** `terraform-runner`
   - **Full clone** (recommended)
   - Target storage: same as other nodes (e.g. `local-lvm`)

3. **Hardware** (VM 110 → Hardware)
   - **Memory:** `4096` MiB
   - **Processors:** `2` cores, type `host` if available
   - **Network:** `virtio`, bridge **`vmbr1`**
   - **Disk:** ≥ `32` GB on `scsi0`, VirtIO SCSI, discard on if thin-provisioned

4. **Options → QEMU Guest Agent:** enabled (install agent in guest after first boot)

5. **Start** the VM and open **Console**. Complete Ubuntu install if the template is not fully configured.

6. **Static IP (netplan)** — on the guest, e.g. `/etc/netplan/01-netcfg.yaml`:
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
   sudo netplan apply
   ```

   Copy from repo: `infra/netplan/terraform-runner.yaml.example`

7. **Hostname**
   ```bash
   sudo hostnamectl set-hostname terraform-runner
   ```

8. **Bootstrap tooling** (from your workstation, copy repo or clone on guest):
   ```bash
   scp -r /path/to/web_services user@192.168.100.40:~/
   ssh user@192.168.100.40 'cd ~/web_services && sudo bash scripts/bootstrap-terraform-vm.sh'
   ```

9. **Verify from Proxmox or LAN**
   ```bash
   ping -c1 192.168.100.40
   ssh user@192.168.100.40 'terraform version'
   ```

10. Tick the checklist in [setup.md](setup.md) when done.

---

## Option B — Script on the Proxmox host

On the **Proxmox node** (SSH or shell), after cloning this repo or copying the script:

```bash
# Required: ID of your Ubuntu template (cloud image or golden VM)
export TEMPLATE_VM_ID=9000   # example — use qm list

# Optional overrides
export TERRAFORM_VM_ID=110
export TERRAFORM_VM_NAME=terraform-runner
export STORAGE=local-lvm
export BRIDGE=vmbr1

sudo bash /path/to/web_services/scripts/proxmox-create-terraform-vm.sh
```

Then set netplan on the guest (step 6 above) and run `bootstrap-terraform-vm.sh`.

---

## After the VM exists

1. Create a **Proxmox API token** (Datacenter → Permissions → API Tokens) for Terraform.
2. On **terraform-runner**:
   ```bash
   cd ~/web_services/terraform
   cp terraform.tfvars.example terraform.tfvars
   # Edit endpoint, token, template_vm_id, node name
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
| Template ID unknown | `qm list` — note template VM ID; same as k8s clones |
