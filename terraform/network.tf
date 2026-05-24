# Network layer (rubric: VPC / subnets).
# On Proxmox this maps to Linux bridges and the cluster LAN — not AWS VPC.
# vmbr1 + 192.168.100.0/24 is the private "VPC"; public ingress uses vmbr0 DNAT (see docs/proxmox-nat.md).

locals {
  vpc = {
    name        = "cluster-lan"
    cidr        = var.cluster_lan_cidr
    gateway     = var.gateway_ipv4
    bridge      = var.lan_bridge
    dns_servers = var.dns_servers
  }

  # Subnet roles (documentation + outputs; guests use netplan per docs/setup.md).
  subnets = {
    control_plane = {
      name  = "k8s-control"
      cidr  = var.cluster_lan_cidr
      nodes = [for k, vm in local.managed_vms : vm.ipv4 if k == "k8s-master"]
    }
    workers = {
      name  = "k8s-workers"
      cidr  = var.cluster_lan_cidr
      nodes = [for k, vm in local.managed_vms : vm.ipv4 if k != "k8s-master"]
    }
  }

  k8s_master_ipv4 = try(local.managed_vms["k8s-master"].ipv4, "")
}

variable "cluster_lan_cidr" {
  type        = string
  description = "Cluster private network CIDR (VPC equivalent on Proxmox vmbr1)."
  default     = "192.168.100.0/24"
}

# Optional: declare the LAN bridge in Terraform (disabled by default — bridge usually exists on the host).
resource "proxmox_network_linux_bridge" "cluster" {
  count = var.manage_linux_bridge ? 1 : 0

  node_name = var.proxmox_node_name
  name      = var.lan_bridge
  comment   = "Terraform-managed cluster LAN (rubric: VPC/subnet)"
  autostart = true

  lifecycle {
    prevent_destroy = true
  }
}
