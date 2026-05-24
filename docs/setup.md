# Cluster Networking Setup

This document describes the static IP networking plan for all virtual machines in the Kubernetes cluster.

**Design vs. as-built:** The table below is the *target* layout. Git cannot know whether Proxmox VMs exist until you either (1) [verify reachability](#verify-vms-match-this-plan) from the network, or (2) [tick the checklist](#vm-provision-checklist-as-built) when each VM is created and commit the update.

**Proxmox as code:** VM IDs and names are also declared in [`terraform/`](../terraform/) ([terraform.md](terraform.md)). Import existing VMs before changing hardware with Terraform.

## Proxmox Node
- **Bridge vmbr0**: Public interface, external IP `51.158.200.91/24`
- **Bridge vmbr1**: Private LAN, gateway `192.168.100.1/24`
- **Inbound DNAT** (WordPress, Argo CD, Grafana, Prometheus): [proxmox-nat.md](proxmox-nat.md) — `post-up` rules for `/etc/network/interfaces`
- **Monitoring integration** (in-cluster Prometheus/Grafana): [monitoring-integration.md](monitoring-integration.md)

## VM Networking Plan

| VM Name     | VM ID | Interface | Static IP        | Gateway        | DNS Servers      | Bridge |
|-------------|-------|-----------|------------------|----------------|------------------|--------|
| k8s-master  | 101   | ens18     | 192.168.100.10/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| k8s-worker1 | 102   | ens18     | 192.168.100.11/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| k8s-worker-cicd | 103 | ens18     | 192.168.100.20/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| k8s-worker-monitoring | 104 | ens18 | 192.168.100.30/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| k8s-worker-wordpress | 105* | ens18 | 192.168.100.12/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| terraform-runner | 110 | ens18 | 192.168.100.40/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |

\*WordPress edge node — see [k8s/README.md](../k8s/README.md). Confirm VM ID in Proxmox (`qm list`); enable in `terraform/terraform.tfvars` when provisioned.

**terraform-runner** — Proxmox/IaC workstation only ([terraform-runner-vm.md](terraform-runner-vm.md)). Not part of k3s.

## Proxmox VM display names and guest hostnames

On the Proxmox host (`qm list` should match VM IDs below):

```bash
qm set 103 --name k8s-worker-cicd
qm set 104 --name k8s-worker-monitoring
```

**`192.168.100.20` (cicd)** — OS hostname and k3s node name should be **`k8s-worker-cicd`** (`kubectl get nodes`). If the guest still shows `cicd`, from **k8s-master**:

```bash
bash scripts/set-node-hostname-via-k8s.sh k8s-worker-cicd k8s-worker-cicd
```

**`192.168.100.30` (monitoring)** — set guest hostname before joining k3s (console or SSH from a host that has keys, e.g. Proxmox):

```bash
# on the monitoring VM (copy the script from this repo first)
sudo bash scripts/bootstrap-monitoring-vm.sh
# Or join k3s in the same step:
sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<token>' bash scripts/bootstrap-monitoring-vm.sh
```

With **qemu-guest-agent** installed in the VM, from Proxmox:

```bash
qm guest exec 104 -- hostnamectl set-hostname k8s-worker-monitoring
```

After the monitoring VM joins k3s as a node named **`k8s-worker-monitoring`**, you can also run `scripts/set-node-hostname-via-k8s.sh` from **k8s-master** (same pattern as cicd).

## Verify VMs match this plan

From any machine that can reach `192.168.100.0/24` (for example the Proxmox node, a bastion, or your workstation on the same VLAN/VPN):

```bash
bash scripts/verify-network-plan.sh
```

The script sends one ICMP ping per planned VM IP and exits non-zero if any address does not reply. (If ping is blocked by a host firewall but SSH works, treat that as a separate check: `ssh user@192.168.100.10 true`, and so on.)

On the Proxmox shell you can also confirm VMs exist:

```bash
qm list
```

Match **VM ID** and running state to the table above.

## VM provision checklist (as-built)

Update this section when VMs are created in Proxmox and reachable, then commit so the repo reflects reality.

| VM Name     | VM ID | IP               | Created in Proxmox | Reachable (ping/SSH) |
|-------------|-------|------------------|--------------------|----------------------|
| k8s-master  | 101   | 192.168.100.10   | [x]                | [x]                  |
| k8s-worker1 | 102   | 192.168.100.11   | [x]                | [x]                  |
| k8s-worker-cicd | 103 | 192.168.100.20   | [x]                | [x]                  |
| k8s-worker-monitoring | 104 | 192.168.100.30   | [x]                | [x]                  |
| terraform-runner | 110 | 192.168.100.40   | [x]                | [x]                  |

## Netplan Configuration Example
Each VM uses Ubuntu Server with netplan. Example for k8s-master:

```yaml
network:
  version: 2
  ethernets:
    ens18:
      addresses:
        - 192.168.100.10/24
      routes:
        - to: default
          via: 192.168.100.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 1.1.1.1
```

Replace the IP address for each VM with the one in the table above.

## Guest Agent
To allow Proxmox to display VM IPs in the web interface, install and enable the QEMU Guest Agent inside each VM:

```bash
sudo apt update
sudo apt install qemu-guest-agent -y
sudo systemctl enable qemu-guest-agent
sudo systemctl start qemu-guest-agent
```

This setup ensures consistent static IPs across the cluster, reliable DNS resolution, and visibility of VM IPs in the Proxmox interface.
